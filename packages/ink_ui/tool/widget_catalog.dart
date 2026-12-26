import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';

import 'kindle_fit.dart';

typedef Entry = ({String source, String kind, bool deprecated});

Future<Map<String, Entry>> inventory(
  String path,
  String package,
  List<String> libraries,
) async {
  final contexts = AnalysisContextCollection(includedPaths: [path]);
  try {
    final session = contexts
        .contextFor('$path/${libraries.first}.dart')
        .currentSession;
    final symbols = <String, Element>{};
    for (final library in libraries) {
      final uri = 'package:$package/$library.dart';
      final result = await session.getLibraryByUri(uri);
      if (result is! LibraryElementResult)
        throw StateError('Cannot resolve $uri. Run pub get first.');
      symbols.addAll(result.element.exportNamespace.definedNames2);
    }
    final base = symbols['Widget'] as ClassElement;
    final widgets = <String, Entry>{};
    for (final entry in symbols.entries) {
      final element = entry.value;
      final type = switch (element) {
        ClassElement() => element,
        TypeAliasElement(aliasedType: InterfaceType(:final element)) => element,
        _ => null,
      };
      if (type is! ClassElement ||
          (type != base && !type.allSupertypes.any((t) => t.element == base)))
        continue;
      final usable = type.constructors.any(
        (c) => !c.isPrivate && (!type.isAbstract || c.isFactory),
      );
      widgets[entry.key] = (
        source: element.library!.uri.path,
        kind: element is TypeAliasElement
            ? 'Alias'
            : usable
            ? 'Constructible'
            : 'Base or restricted',
        deprecated: element.metadata.hasDeprecated,
      );
    }
    return widgets;
  } finally {
    await contexts.dispose();
  }
}

Future<
  ({
    String root,
    String lib,
    Map version,
    Map<String, Entry> flutter,
    Map<String, Entry> ink,
  })
>
scanSdk(List<String> args) async {
  final root = args.isNotEmpty
      ? Directory(args.single).resolveSymbolicLinksSync()
      : File(
          Platform.resolvedExecutable,
        ).parent.parent.parent.parent.parent.path;
  final Map version = jsonDecode(
    File('$root/bin/cache/flutter.version.json').readAsStringSync(),
  );
  final lib = '$root/packages/flutter/lib';
  final libraries =
      Directory(lib)
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .map((f) => f.uri.pathSegments.last.split('.').first)
          .toList()
        ..sort();
  final flutter = await inventory(lib, 'flutter', libraries);
  final ink = await inventory(
    '${Directory.current.path}/packages/ink_ui/lib',
    'ink_ui',
    ['ink'],
  );
  for (final name in [
    'Widget',
    'Text',
    'CupertinoButton',
    'Scaffold',
    'SliverList',
  ]) {
    if (!flutter.containsKey(name))
      throw StateError('Incomplete Flutter inventory: missing $name');
  }
  return (root: root, lib: lib, version: version, flutter: flutter, ink: ink);
}

Future<void> main(List<String> args) async {
  final (:version, :flutter, :ink, root: _, lib: _) = await scanSdk(args);
  final rows = <Map<String, Object>>[];
  for (final name in flutter.keys.toList()..sort()) {
    final entry = flutter[name]!;
    final family = entry.source.split('/')[2];
    final match = ink.containsKey(name);
    final review = !match && entry.kind == 'Constructible' && !entry.deprecated;
    final fit = review ? kindleFit[name] : null;
    rows.add({
      'name': name,
      'family': family,
      'kind': entry.kind,
      'deprecated': entry.deprecated,
      'status': match ? 'Name match' : 'Missing',
      'reviewed': fit?.reviewed ?? false,
      'fit': review ? fit?.tier ?? 'Unreviewed' : '',
      'why': fit?.reason ?? '',
      'path': entry.source,
    });
  }
  final data = {
    'version': version['frameworkVersion'],
    'revision': version['frameworkRevision'],
    'extra': ink.keys.toSet().difference(flutter.keys.toSet()).toList()..sort(),
    'rows': rows,
  };
  final template = File(
    'packages/ink_ui/tool/widget_catalog.template.html',
  ).readAsStringSync();
  Directory('docs').createSync();
  File('docs/widgets.html').writeAsStringSync(
    template.replaceFirst(
      '/*CATALOG*/',
      jsonEncode(data).replaceAll('<', r'\u003c'),
    ),
  );
  final matches = rows.where((r) => r['status'] == 'Name match').length;
  print(
    'Flutter ${data['version']}: ${rows.length} public widget types, $matches name matches.',
  );
  final current = rows.where(
    (row) => row['kind'] == 'Constructible' && row['deprecated'] == false,
  );
  final remaining = current.where((row) => row['status'] == 'Missing').length;
  print(
    '$remaining of ${current.length} current constructible widgets missing.',
  );
  for (final family in ['widgets', 'material', 'cupertino']) {
    final group = rows.where((r) => r['family'] == family);
    print(
      '$family: ${group.length} types, ${group.where((r) => r['kind'] == 'Constructible' && r['deprecated'] == false).length} current constructible',
    );
  }
}
