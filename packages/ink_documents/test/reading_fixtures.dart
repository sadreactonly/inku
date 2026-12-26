import 'dart:async';
import 'dart:typed_data';
import 'package:ink_documents/ink_documents.dart';
import 'fixtures.dart';

class ReaderEngine implements DocumentEngine {
  ReaderEngine(this.create);
  final FixtureBackend Function() create;
  @override
  String namespace = 'reader';
  late FixtureBackend last;
  @override
  Future<DocumentBackend> open(String path) async => last = create();
}

Future<DocumentSession> openReader(
  FixtureBackend backend, {
  String key = 'revision',
}) =>
    DocumentSession.open(ReaderEngine(() => backend), 'file', documentKey: key);

LayoutOptions options(bool flow, [double size = 12]) => flow
    ? ReflowLayout(width: 50, height: 30, fontSize: size)
    : const FixedLayout();

class Plain extends FixtureBackend implements TextBackend {
  Plain(this.pages);
  List<String> pages;
  String separator = '';
  final reads = <int>[];
  Completer<void>? wait;
  bool syncError = false;
  @override
  Future<int> layout(LayoutOptions options) async =>
      countOverride ?? pages.length;
  @override
  Future<PageRect> bounds(int index) async => PageRect(0, 0, 50, 30);
  @override
  Future<TextData> text(int page, DocumentLimits limits) {
    reads.add(page);
    if (syncError) throw Exception('private data');
    if (!started.isCompleted) started.complete();
    return (wait?.future ?? Future<void>.value()).then(
      (_) => (text: pages[page], separator: separator),
    );
  }
}

class Illustrated extends Plain
    implements
        GeometryBackend,
        MetadataBackend,
        CoverBackend,
        OutlineBackend,
        LinkBackend {
  Illustrated() : super(['abcd', 'efgh', 'ijkl']);
  List<TextCluster>? custom;
  BookDetails info = (
    language: 'sr',
    publisher: 'Ink',
    identifiers: ['ID'],
    contributors: ['Ana', 'B'],
  );
  CoverImage? image = (
    width: 2,
    height: 1,
    bytes: Uint8List.fromList([0, 255]),
  );
  OutlineData? outlineOverride;
  List<LinkData>? linkOverride;
  DocumentTarget get target => const FixedTarget(1, point: (x: .5, y: .25));
  @override
  Future<BookDetails> details(DocumentLimits limits) async => info;
  @override
  Future<CoverImage?> cover(int w, int h, int budget) async => image;
  @override
  Future<OutlineData> outline(
    int offset,
    int limit,
    DocumentLimits limits,
  ) async {
    final items = <OutlineItem>[
      (depth: 0, label: 'Book', target: null),
      (depth: 1, label: 'Second', target: target),
    ];
    return outlineOverride ??
        (
          items: items.skip(offset).take(limit).toList(),
          next: offset + limit < items.length ? offset + limit : null,
        );
  }

  @override
  Future<List<LinkData>> links(int page, DocumentLimits limits) async =>
      linkOverride ??
      [
        (boxes: [PageRect(0, 0, 2, 1), PageRect(3, 0, 4, 1)], target: target),
        (
          boxes: [PageRect(1, 0, 3, 1)],
          target: this is ReflowBackend
              ? const PassageTarget('0')
              : const FixedTarget(0),
        ),
      ];
  @override
  Future<List<TextCluster>> clusters(int page, DocumentLimits limits) async =>
      custom ??
      [
        for (var i = 0; i < pages[page].length; i++)
          (
            start: i,
            end: i + 1,
            boxes: [PageRect(i.toDouble(), 0, i + 1.0, 1)],
          ),
      ];
}

final class FixedBook extends Illustrated implements FixedRangeBackend {}

final class FlowBook extends Illustrated implements ReflowRangeBackend {
  int width = 4;
  int calls = 0;
  @override
  DocumentTarget get target => const PassageTarget('6');
  @override
  Future<int> layout(LayoutOptions options) async {
    if (countOverride != null) return countOverride!;
    width = (options as ReflowLayout).fontSize > 12 ? 3 : 4;
    const full = 'abcdefghijkl';
    pages = [for (var i = 0; i < 12; i += width) full.substring(i, i + width)];
    return pages.length;
  }

  @override
  Future<String> pageStart(int index) async => '${index * width}';
  @override
  Future<int?> locate(String anchor) async {
    final n = int.tryParse(anchor);
    return n == null || n < 0 || n >= 12 ? null : n ~/ width;
  }

  @override
  Future<String> textAnchor(
    TextPosition position, {
    required bool exclusiveEnd,
    required DocumentLimits limits,
  }) async => 'p${position.page * width + position.offset}';
  @override
  Future<TextPosition?> textPosition(
    String anchor, {
    required bool exclusiveEnd,
    required DocumentLimits limits,
  }) async {
    calls++;
    if (!anchor.startsWith('p')) return null;
    final n = int.tryParse(anchor.substring(1));
    if (n == null || n < 0 || n > 12) return null;
    final page = (exclusiveEnd && n > 0 ? n - 1 : n) ~/ width;
    return (page: page, offset: n - page * width);
  }
}
