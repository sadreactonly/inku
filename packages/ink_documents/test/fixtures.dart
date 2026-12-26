import 'dart:async';
import 'dart:typed_data';

import 'package:ink_documents/ink_documents.dart';

final class FixtureEngine implements DocumentEngine {
  FixtureEngine(this.kind);
  final LayoutKind kind;
  final opened = <FixtureBackend>[];
  FixtureBackend get last => opened.last;
  @override
  String get namespace => 'fixture.${kind.name}';

  LayoutOptions options([double size = 12]) => kind == LayoutKind.fixed
      ? const FixedLayout()
      : ReflowLayout(width: 50, height: 30, fontSize: size);

  @override
  Future<DocumentBackend> open(String path) async {
    final backend = kind == LayoutKind.fixed ? FixtureBackend() : Chapters();
    opened.add(backend);
    try {
      if (path == 'private') throw Exception('private diagnostics');
      if (path == 'locked')
        throw const DocumentException(DocumentFailure.locked);
      if (path == 'badLimit' || path == 'dual') backend.maxPixels = 0;
      backend.failClose = path == 'dual';
      return backend;
    } catch (_) {
      await backend.close();
      rethrow;
    }
  }
}

class FixtureBackend implements DocumentBackend {
  @override
  String get title => 'Test book';
  @override
  String? get author => null;
  @override
  int maxPixels = 1024;
  int closes = 0, renders = 0;
  bool failClose = false, badBytes = false, badBounds = false;
  int? countOverride;
  Completer<void>? gate;
  final started = Completer<void>();

  @override
  Future<void> close() async {
    closes++;
    if (failClose) throw Exception('private close error');
  }

  @override
  Future<int> layout(LayoutOptions options) async => countOverride ?? 2;
  @override
  Future<PageRect> bounds(int index) async => badBounds
      ? PageRect(1, 0, 2, 2)
      : index == 0
      ? PageRect(0, 0, 4, 3)
      : PageRect(0, 0, 3, 5);

  @override
  Future<Uint8List> render(int index, RenderRegion region) async {
    renders++;
    if (!started.isCompleted) started.complete();
    if (gate != null) await gate!.future;
    if (badBytes) return Uint8List(1);
    final pixels = Uint8List(region.width * region.height);
    for (var i = 0; i < pixels.length; i++) {
      final p = region.toPage((
        x: i % region.width + .5,
        y: i ~/ region.width + .5,
      ));
      pixels[i] = index * 100 + p.y.floor() * 10 + p.x.floor();
    }
    return pixels;
  }
}

/// Two twelve-word chapters, each starting on a fresh page.
final class Chapters extends FixtureBackend implements ReflowBackend {
  late int perPage;
  @override
  Future<int> layout(LayoutOptions options) async {
    if (countOverride != null) return countOverride!;
    perPage = (options as ReflowLayout).fontSize > 12 ? 4 : 6;
    return 24 ~/ perPage;
  }

  @override
  Future<PageRect> bounds(int index) async => PageRect(0, 0, 50, 30);
  @override
  Future<String> pageStart(int index) async {
    final word = index * perPage;
    return '${word ~/ 12}:${word % 12}';
  }

  @override
  Future<int?> locate(String anchor) async {
    final match = RegExp(r'^([01]):([0-9]|1[01])$').firstMatch(anchor);
    if (match == null) return null;
    return (int.parse(match[1]!) * 12 + int.parse(match[2]!)) ~/ perPage;
  }
}
