import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/diagnostic/diagnostic.dart';

import 'kindle_fit.dart';
import 'widget_catalog.dart' show scanSdk;

class References extends RecursiveAstVisitor<void> {
  final symbols = <String, Set<String>>{};

  void add(Element? e) {
    if (e == null ||
        e is LocalVariableElement ||
        e is FormalParameterElement ||
        e is TypeParameterElement)
      return;
    Element owner = e.baseElement;
    while (owner.enclosingElement != null &&
        owner.enclosingElement is! LibraryElement) {
      owner = owner.enclosingElement!;
    }
    final uri = owner.library?.uri.toString();
    final name = owner.name;
    if (uri == null || name == null || name.isEmpty) return;
    (symbols[uri] ??= {}).add(name);
  }

  @override
  void visitComment(Comment node) {}

  @override
  void visitNamedType(NamedType node) {
    add(node.element);
    super.visitNamedType(node);
  }

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    add(node.element);
    super.visitSimpleIdentifier(node);
  }
}

const imports = """
import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:ink_ui/ink.dart';
""";
const callbacks = """
typedef VoidCallback = void Function();
typedef ValueChanged<T> = void Function(T value);
typedef ValueGetter<T> = T Function();
typedef WidgetBuilder = Widget Function(BuildContext context);
typedef IndexedWidgetBuilder = Widget Function(BuildContext context, int index);
typedef TransitionBuilder = Widget Function(BuildContext context, Widget? child);
typedef StateSetter = void Function(VoidCallback fn);
""";

List<String> sorted(Iterable<String> names) => names.toList()..sort();

class Probe {
  Probe(this.name, this.path, this.existing, this.line);
  final String name, path;
  final bool existing;
  final int line;
  final helpers = <String>{};
  final dependencies = <String, Set<String>>{};
  final missingWidgets = <String>{};
  final matchedWidgets = <String>{};
  final source = StringBuffer();
  final errors = <String>[];
  int originalErrors = 0;
}

List<String> libraryUiPath(LibraryElement start) {
  final queue = <List<LibraryElement>>[
    [start],
  ];
  final visited = {start.uri};
  for (var i = 0; i < queue.length; i++) {
    final path = queue[i];
    final library = path.last;
    for (final next in [
      ...library.exportedLibraries,
      for (final fragment in library.fragments) ...fragment.importedLibraries,
    ]) {
      if (!visited.add(next.uri)) continue;
      final step = [...path, next];
      if (next.uri.toString() == 'dart:ui') {
        return step.map((e) => e.uri.toString()).toList();
      }
      if (next.uri.scheme == 'package') queue.add(step);
    }
  }
  return [];
}

Future<List<Probe>> collect(
  String lib,
  Map<String, List<String>> files,
  Set<String> widgets,
  Set<String> ink,
  Map<String, List<String>> libraries,
) async {
  final contexts = AnalysisContextCollection(includedPaths: [lib]);
  final probes = <Probe>[];
  try {
    final session = contexts.contextFor('$lib/widgets.dart').currentSession;
    for (final name in sorted(
      Directory(lib)
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .map((f) => f.uri.pathSegments.last),
    )) {
      final result =
          await session.getLibraryByUri('package:flutter/$name')
              as LibraryElementResult;
      libraries[name] = libraryUiPath(result.element);
    }
    for (final file in files.entries) {
      final path = '$lib/${file.key.substring("flutter/".length)}';
      final library =
          await session.getResolvedLibrary(path) as ResolvedLibraryResult;
      final sources = <CompilationUnitMember, ResolvedUnitResult>{};
      final local = <String, CompilationUnitMember>{};
      for (final result in library.units) {
        for (final node in result.unit.declarations) {
          sources[node] = result;
          if (node is TopLevelVariableDeclaration) {
            for (final variable in node.variables.variables) {
              local[variable.name.lexeme] = node;
            }
          } else {
            final name = node.declaredFragment?.element.name;
            if (name != null) local[name] = node;
          }
        }
      }
      final cache = <CompilationUnitMember, References>{};
      for (final name in file.value) {
        final root = local[name];
        if (root is! ClassDeclaration)
          throw StateError('Cannot locate $name in $path');
        final result = sources[root]!;
        final probe = Probe(
          name,
          'flutter/${result.path.substring(lib.length + 1)}',
          ink.contains(name),
          result.lineInfo.getLocation(root.classKeyword.offset).lineNumber,
        );
        final visited = <CompilationUnitMember>{};
        void follow(CompilationUnitMember node) {
          if (!visited.add(node)) return;
          probe.source.writeln(
            sources[node]!.content.substring(node.beginToken.offset, node.end),
          );
          final refs = cache.putIfAbsent(node, () {
            final visitor = References();
            node.accept(visitor);
            return visitor;
          });
          for (final entry in refs.symbols.entries) {
            final uri = entry.key;
            if (uri.startsWith('dart:') && !uri.startsWith('dart:ui')) continue;
            for (final symbol in entry.value) {
              if (uri == 'package:${file.key}') {
                final helper = local[symbol];
                if (helper != null && visited.contains(helper)) continue;
                if (helper != null &&
                    (symbol.startsWith('_') || helper is TypeAlias)) {
                  probe.helpers.add(symbol);
                  follow(helper);
                  continue;
                }
              }
              if (uri.startsWith('package:flutter/') &&
                  widgets.contains(symbol)) {
                (ink.contains(symbol)
                        ? probe.matchedWidgets
                        : probe.missingWidgets)
                    .add(symbol);
              }
              final layer = uri.startsWith('package:flutter/src/')
                  ? uri.split('/')[2]
                  : uri;
              (probe.dependencies[layer] ??= {}).add(symbol);
            }
          }
        }

        follow(root);
        probes.add(probe);
      }
    }
  } finally {
    await contexts.dispose();
  }
  return probes;
}

// Analyze temporary standalone libraries, without Flutter package resolution.
Future<void> analyze(
  List<Probe> probes,
  Directory dir, {
  required bool aliases,
}) async {
  final active = probes.where((p) => !aliases || p.originalErrors > 0).toList();
  for (final p in active) {
    File(
      '${dir.path}/${p.name}.dart',
    ).writeAsStringSync('$imports${aliases ? callbacks : ""}\n${p.source}');
  }
  final contexts = AnalysisContextCollection(includedPaths: [dir.path]);
  try {
    for (final p in active) {
      final path = '${dir.path}/${p.name}.dart';
      final session = contexts.contextFor(path).currentSession;
      final unit = await session.getResolvedUnit(path) as ResolvedUnitResult;
      final diagnostics = unit.diagnostics.where(
        (d) => d.severity == Severity.error,
      );
      if (diagnostics.any((d) => d.message.contains('Target of URI'))) {
        throw StateError('Probe imports failed: ${diagnostics.first.message}');
      }
      final errors = diagnostics.map((d) => d.message).toList();
      if (!aliases) p.originalErrors = errors.length;
      if (!aliases || errors.length < p.errors.length) {
        p.errors
          ..clear()
          ..addAll(errors);
      }
    }
  } finally {
    await contexts.dispose();
  }
}

Future<void> main(List<String> args) async {
  final smoke = args.contains('--smoke');
  final sdk = await scanSdk(args.where((a) => a != '--smoke').toList());
  final files = <String, List<String>>{};
  for (final entry in sdk.flutter.entries) {
    if (entry.value.kind != 'Alias') {
      (files[entry.value.source] ??= []).add(entry.key);
    }
  }
  final libraries = <String, List<String>>{};
  final graph = await collect(
    sdk.lib,
    files,
    sdk.flutter.keys.toSet(),
    sdk.ink.keys.toSet(),
    libraries,
  );
  final probes = graph.where((p) {
    final type = sdk.flutter[p.name]!;
    return type.kind == 'Constructible' && !type.deprecated;
  }).toList();
  if (!probes.any((p) => p.dependencies.containsKey('dart:ui')))
    throw StateError('dart:ui was not resolved. Check sky_engine in the SDK.');
  stdout.writeln('Resolved ${probes.length} widgets in ${files.length} files.');
  final dir = Directory.systemTemp.createTempSync('ink-widget-probes-');
  try {
    final config = File('.dart_tool/package_config.json').absolute;
    final packages = jsonDecode(config.readAsStringSync());
    for (final p in packages['packages']) {
      p['rootUri'] = config.uri.resolve(p['rootUri']).toString();
    }
    Directory('${dir.path}/.dart_tool').createSync();
    File(
      '${dir.path}/.dart_tool/package_config.json',
    ).writeAsStringSync(jsonEncode(packages));
    await analyze(probes, dir, aliases: false);
    await analyze(probes, dir, aliases: true);
    if (smoke) await verifyStatefulBuilder(dir);
  } finally {
    dir.deleteSync(recursive: true);
  }
  report(probes, sdk.version, libraries, {for (final p in graph) p.name: p});
}

// Stop traversal at existing ink_ui widgets, which replace Flutter subtrees.
// Never use the lack of a path as proof of independence from the engine.
List<String> uiPath(Probe start, Map<String, Probe> graph) {
  final pending = <List<String>>[
    [start.name],
  ];
  final seen = {start.name};
  for (var i = 0; i < pending.length; i++) {
    final path = pending[i];
    final node = graph[path.last];
    if (node == null) continue;
    final ui = node.dependencies['dart:ui'];
    if (ui != null) return [...path, 'dart:ui.${sorted(ui).first}'];
    for (final next in sorted(node.missingWidgets)) {
      if (seen.add(next)) pending.add([...path, next]);
    }
  }
  return [];
}

void report(
  List<Probe> probes,
  Map version,
  Map<String, List<String>> libraries,
  Map<String, Probe> graph,
) {
  final rows = [
    for (final p in probes)
      {
        'name': p.name,
        'path': p.path,
        'line': p.line,
        'existing': p.existing,
        'helpers': sorted(p.helpers),
        'missing': sorted(p.missingWidgets),
        'matches': sorted(p.matchedWidgets),
        'layers': {
          for (final layer in sorted(p.dependencies.keys))
            layer: sorted(p.dependencies[layer]!),
        },
        'originalErrors': p.originalErrors,
        'errors': p.errors.length,
        'examples': p.errors.toSet().take(5).toList(),
        'reviewed': !p.existing && (kindleFit[p.name]?.reviewed ?? false),
        'fit': p.existing ? '' : kindleFit[p.name]?.tier ?? 'Unreviewed',
        'reason': p.existing ? null : kindleFit[p.name]?.reason,
        'priority': !p.existing && kindleFit[p.name]?.tier == 'Prioritize'
            ? kindleFit[p.name]?.reason
            : null,
        'uiPath': uiPath(p, graph),
      },
  ]..sort((a, b) => (a['name'] as String).compareTo(b['name'] as String));
  Directory('docs').createSync();
  final data = jsonEncode({
    'version': version['frameworkVersion'],
    'revision': version['frameworkRevision'],
    'libraries': libraries,
    'rows': rows,
  });
  File('docs/widget_dependencies.json').writeAsStringSync(data);
  final template = File(
    'packages/ink_ui/tool/widget_dependencies.template.html',
  ).readAsStringSync();
  File('docs/widget_dependencies.html').writeAsStringSync(
    template.replaceFirst('/*REPORT*/', data.replaceAll('<', r'\u003c')),
  );
}

Future<void> verifyStatefulBuilder(Directory dir) async {
  final file = File('${dir.path}/smoke.dart');
  file.writeAsStringSync(r"""
import 'dart:typed_data';
import 'package:ink_ui/ink.dart';
import 'package:ink_ui/src/framework.dart' show InkTree;
import 'StatefulBuilder.dart' as extracted;

void main() {
  var value = 10;
  final root = extracted.StatefulBuilder(builder: (_, update) =>
    GestureDetector(onTap: () => update(() { value++; }),
      child: Container(width: 8, height: 8, background: value)));
  final pixels = Uint8List(256);
  final tree = InkTree(root,16,16,Uint8List(1024));
  try {
    tree.draw(pixels);
    if (pixels.first != 10) throw StateError('initial paint');
    tree.tap(3,3);
    final damage = tree.draw(pixels);
    if (pixels.first != 11 || damage != (x:0,y:0,w:8,h:8)) throw StateError('update failed');
  } finally {
    tree.dispose();
  }
}
""");
  final result = await Process.run(Platform.resolvedExecutable, [
    '--packages=${dir.path}/.dart_tool/package_config.json',
    file.path,
  ], workingDirectory: dir.path);
  if (result.exitCode != 0) throw StateError(result.stderr.toString());
  stdout.writeln(
    'Extracted StatefulBuilder passed initial paint, tap and 8x8 repaint.',
  );
}
