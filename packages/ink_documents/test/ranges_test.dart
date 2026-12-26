import 'dart:convert';

import 'package:ink_documents/ink_documents.dart';
import 'package:test/test.dart';

import '../example/reader.dart';
import 'reading_fixtures.dart';

final invalid = throwsA(
  isA<DocumentException>().having(
    (e) => e.failure,
    'failure',
    DocumentFailure.invalidLocation,
  ),
);

Future<String> contents(TextSelection r) async {
  final buffer = StringBuffer();
  for (var i = r.start.page; i <= r.end.page; i++) {
    buffer.write((await r.fragment(i)).text);
  }
  return buffer.toString();
}

void main() {
  for (final flow in [false, true]) {
    final engine = ReaderEngine(() => flow ? FlowBook() : FixedBook());
    group(flow ? 'reflow' : 'fixed', () {
      test(
        'public reader follows links, selects, reopens, and maps restored highlights',
        () async {
          Future<DocumentSession> open() =>
              DocumentSession.open(engine, 'file', documentKey: 'edition');
          final first = await open();
          addTearDown(first.close);
          expect((await first.metadata).publisher, 'Ink');
          expect((await first.cover(maxWidth: 4, maxHeight: 2))!.bytes, [
            0,
            255,
          ]);
          final layout = await first.layout(options(flow));
          final chapter = (await layout.outline()).entries.last.destination!;
          final page = await layout.resolve(chapter);
          expect(page.index, 1);
          final destination = (await layout.links(
            await layout.page(0),
          )).hitTest((x: .5, y: .5))!;
          expect((await layout.resolve(destination)).index, 1);
          final hit = (await layout.search('defghi')).hits.single;
          final a = await layout.text(await layout.page(hit.range.start.page));
          final b = await layout.text(await layout.page(hit.range.end.page));
          final selection = b.drag((x: .5, y: .5), a, (x: 3.5, y: .5))!;
          expect(await contents(selection), 'defghi');
          expect(selection.start, hit.range.start);
          expect(selection.end, hit.range.end);
          final saved = jsonEncode(await first.captureRange(selection));
          final original = DocumentRange.fromJson(jsonDecode(saved));
          expect(jsonEncode(await first.captureRange(hit.range)), saved);
          await first.close();
          expect(() => a.text, throwsStateError);
          final second = await open();
          addTearDown(second.close);
          await expectLater(second.captureRange(selection), throwsStateError);
          for (final size in [18.0, 12.0, 18.0]) {
            final l = await second.layout(options(flow, size));
            final changed = flow && size == 18;
            expect((await l.resolve(destination)).index, changed ? 2 : 1);
            expect((await l.resolve(chapter)).index, changed ? 2 : 1);
            final r = await l.resolveRange(original);
            expect(await contents(r), 'defghi');
            expect(
              r.start,
              changed ? (page: 1, offset: 0) : (page: 0, offset: 3),
            );
            expect(
              r.end,
              changed ? (page: 2, offset: 3) : (page: 2, offset: 1),
            );
            final firstPart = await r.fragment(r.start.page);
            final source = PageRect(0, 0, 4, 1);
            for (final zoom in [2, 4]) {
              final image = await second.render(
                await l.page(r.start.page),
                width: 4 * zoom,
                height: zoom,
                source: source,
              );
              final boxes = firstPart.visibleBoxes(image.region);
              expect(boxes.length, changed ? 3 : 1);
              expect(boxes.first.left, changed ? 0 : 3 * zoom);
              expect(boxes.last.right, changed ? 3 * zoom : 4 * zoom);
            }
            expect(jsonEncode(original), saved);
          }
        },
      );

      test(
        'compiled example searches, saves, restores and always closes',
        () async {
          final found = await readPassage(
            engine,
            'book',
            'id',
            options(flow),
            query: 'ijkl',
          );
          expect(found!.page, 2);
          expect(engine.last.closes, 1);
          final restored = await readPassage(
            engine,
            'book',
            'id',
            options(flow, 18),
            query: '',
            saved: found.saved,
          );
          expect(restored!.snippet, flow ? 'i' : 'ijkl');
          expect(restored.saved, found.saved);
          expect(engine.last.closes, 1);
          await expectLater(
            readPassage(
              engine,
              'book',
              'other',
              options(flow),
              query: '',
              saved: found.saved,
            ),
            invalid,
          );
          expect(engine.last.closes, 1);
        },
      );
    });
  }

  test(
    'identity checks precede adapter access, unresolved and reversed text anchors fail',
    () async {
      final backend = FlowBook();
      final s = await openReader(backend);
      addTearDown(s.close);
      final l = await s.layout(options(true));
      final range = await s.captureRange(
        (await l.search('abcdefghijkl')).hits.single.range,
      );
      final data = range.toJson();
      expect(data['end'], 'p12');
      expect(await contents(await l.resolveRange(range)), 'abcdefghijkl');
      backend.calls = 0;
      for (final field in ['document', 'adapter']) {
        await expectLater(
          l.resolveRange(DocumentRange.fromJson({...data, field: 'foreign'})),
          invalid,
        );
      }
      expect(backend.calls, 0);
      for (final patch in <Map<String, Object>>[
        {'version': 2},
        {'version': 1.0},
        {'kind': 'fixed'},
        {'end': data['start']!},
        {'start': ''},
        {'end': 'x' * 4097},
        {
          'start': {'page': 0, 'offset': 0},
        },
        {'extra': true},
      ]) {
        expect(() => DocumentRange.fromJson({...data, ...patch}), invalid);
      }
      for (final patch in [
        {'start': 'p10', 'end': 'p1'},
        {'end': 'vanished'},
        {'end': 'p99'},
      ]) {
        await expectLater(
          l.resolveRange(DocumentRange.fromJson({...data, ...patch})),
          invalid,
        );
      }
    },
  );

  test(
    'validates fixed offsets, empty spans, stale snapshots and bounded endpoint work',
    () async {
      final b = FixedBook()..pages = ['😀', ...List.filled(10000, '')];
      final s = await openReader(b);
      addTearDown(s.close);
      final l = await s.layout(options(false));
      final hit = (await l.search('😀', maxHits: 1)).hits.single;
      final data = (await s.captureRange(hit.range)).toJson();
      for (final offset in [0, -1, 65537]) {
        expect(
          () => DocumentRange.fromJson({
            ...data,
            'end': {'page': 0, 'offset': offset},
          }),
          invalid,
        );
      }
      for (final end in [
        {'page': 0, 'offset': 1},
        {'page': 0, 'offset': 3},
        {'page': 10001, 'offset': 0},
      ]) {
        await expectLater(
          l.resolveRange(DocumentRange.fromJson({...data, 'end': end})),
          invalid,
        );
      }
      b.reads.clear();
      final empty = DocumentRange.fromJson({
        ...data,
        'start': {'page': 0, 'offset': 2},
        'end': {'page': 10000, 'offset': 0},
      });
      await expectLater(l.resolveRange(empty), invalid);
      expect(b.reads, [0, 10000]);
      await s.layout(options(false));
      await expectLater(s.captureRange(hit.range), throwsStateError);
      await expectLater(hit.range.fragment(0), throwsStateError);
    },
  );
}
