import 'package:ink_documents/ink_documents.dart';
import 'package:test/test.dart';
import 'reading_fixtures.dart';

Future<DocumentLayout> layout(Plain b) async {
  final session = await openReader(b);
  addTearDown(session.close);
  return session.layout(const FixedLayout());
}

Matcher failure(DocumentFailure f) =>
    throwsA(isA<DocumentException>().having((e) => e.failure, 'category', f));

void main() {
  test(
    'logical offsets, RTL ink, combining marks, ligature, whitespace and fractional crop',
    () async {
      final b = FixedBook()
        ..pages = ['א😀e\u0301 fi\nB', '']
        ..custom = [
          (start: 0, end: 1, boxes: [PageRect(5, 0, 6, 1)]),
          (start: 1, end: 3, boxes: [PageRect(3, 0, 5, 1)]),
          (start: 3, end: 5, boxes: [PageRect(1, 0, 3, 1)]),
          (start: 5, end: 6, boxes: []),
          (
            start: 6,
            end: 8,
            boxes: [PageRect(0, 2, 1, 3), PageRect(1, 2, 2, 3)],
          ),
          (start: 9, end: 10, boxes: [PageRect(2, 2, 3, 3)]),
        ];
      final s = await openReader(b);
      addTearDown(s.close);
      final l = await s.layout(const FixedLayout());
      final page = await l.page(0);
      final t = await l.text(page);
      expect(t.hitTest((x: 3.0, y: 0.0))!.start, 1);
      expect(t.hitTest((x: 0.0, y: 1.0)), isNull);
      expect(t.select(1, t, 1), isNull);
      expect(() => t.select(2, t, 3), throwsArgumentError);
      expect(() => t.clusters.first.boxes.clear(), throwsUnsupportedError);
      final fragment = await t.select(7, t, 4)!.fragment(0);
      expect(fragment.text, 'e\u0301 fi');
      expect(fragment.boxes, hasLength(3));
      final drag = t.drag((x: 2.5, y: 2.5), t, (x: 5.0, y: 0.0))!;
      expect((await drag.fragment(0)).text, t.text);
      expect(b.renders, 0);
      final crop = await s.render(
        page,
        width: 20,
        height: 10,
        source: PageRect(1.5, .5, 3.5, 1.5),
      );
      final visible = fragment.visibleBoxes(crop.region).single;
      expect(
        (visible.left, visible.top, visible.right, visible.bottom),
        (0, 0, 15, 5),
      );
      b.custom = [];
      final empty = await l.text(await l.page(1));
      expect(empty.text, isEmpty);
      expect(empty.hitTest((x: 0.0, y: 0.0)), isNull);
      expect(t.select(10, empty, 0), isNull);
    },
  );

  test(
    'rejects broken Unicode, excessive text, overlapping or invalid clusters',
    () async {
      final b = FixedBook()..pages = ['😀a'];
      final l = await layout(b);
      final p = await l.page(0);
      for (final c in <List<TextCluster>>[
        [(start: 0, end: 1, boxes: [])],
        [(start: 0, end: 3, boxes: []), (start: 2, end: 3, boxes: [])],
        [(start: 0, end: 4, boxes: [])],
        [
          (start: 0, end: 2, boxes: [PageRect(0, 0, 51, 1)]),
        ],
      ]) {
        b.custom = c;
        await expectLater(l.text(p), failure(DocumentFailure.malformed));
      }
      for (final text in ['\ud800', 'a' * 65537]) {
        b.pages = [text];
        await expectLater(l.search('a'), failure(DocumentFailure.malformed));
      }
    },
  );

  test(
    'plain text supports navigation without geometry or durable ranges',
    () async {
      final b = Plain(['😀Åaa']);
      final s = await openReader(b);
      addTearDown(s.close);
      final l = await s.layout(const FixedLayout());
      expect(s.capabilities.search, isTrue);
      expect(s.capabilities.geometry, isFalse);
      final t = await l.text(await l.page(0));
      expect(() => t.select(0, t, 0), failure(DocumentFailure.unsupported));
      expect((await l.search('å')).hits, isEmpty);
      final hit = (await l.search('å', caseSensitive: false)).hits.single;
      expect(hit.range.start, (page: 0, offset: 2));
      expect(hit.range.end, (page: 0, offset: 3));
      expect((await hit.range.fragment(0)).boxes, isEmpty);
      expect((await l.page(hit.range.start.page)).index, 0);
      await expectLater(
        s.captureRange(hit.range),
        failure(DocumentFailure.unsupported),
      );
    },
  );

  test(
    'tiny batches equal full scan through empty pages, repeats, separators and partial matches',
    () async {
      final b = Plain(['aa', '', 'aaa', 'baabaabaab']);
      final l = await layout(b);
      final all = await l.search('aab');
      expect(all.hits.map((h) => (h.range.start, h.range.end)), [
        ((page: 2, offset: 1), (page: 3, offset: 1)),
        ((page: 3, offset: 1), (page: 3, offset: 4)),
        ((page: 3, offset: 4), (page: 3, offset: 7)),
        ((page: 3, offset: 7), (page: 3, offset: 10)),
      ]);
      b.reads.clear();
      SearchCursor? next;
      final tiny = <SearchHit>[];
      do {
        final n = b.reads.length;
        final batch = await l.search(
          'aab',
          cursor: next,
          maxPages: 1,
          maxHits: 1,
        );
        expect(b.reads.length, n + 1);
        tiny.addAll(batch.hits);
        next = batch.next;
      } while (next != null);
      expect(
        tiny.map((h) => (h.range.start, h.range.end, h.snippet)),
        all.hits.map((h) => (h.range.start, h.range.end, h.snippet)),
      );
      expect((await l.search('zz')).hits, isEmpty);
      expect(b.renders, 0);
      final other = Plain(['one', 'two', 'three'])..separator = '\n';
      final separate = await layout(other);
      final first = await separate.search('one\ntwo', maxPages: 1);
      expect(first.hits, isEmpty);
      expect(first.next, isNotNull);
      await Future<void>.value();
      expect(other.reads, [0]);
      final second = await separate.search(
        'one\ntwo',
        cursor: first.next,
        maxPages: 1,
      );
      final phrase = second.hits.single.range;
      expect((await phrase.fragment(0)).text, 'one\n');
      expect((await phrase.fragment(1)).text, 'two');
      expect((await separate.search('onetwo')).hits, isEmpty);
      final newline = (await separate.search('\n', maxHits: 1)).hits.single;
      expect(newline.range.end, (page: 1, offset: 0));
    },
  );

  test(
    'ring wrap, supplementary text, case, bounded queries and cursor identity',
    () async {
      final b = Plain(['X' * 65532 + '😀😀', 'A']);
      final l = await layout(b);
      final batch = await l.search('😀', maxHits: 1);
      expect(batch.hits.single.snippet, 'X' * 32 + '😀');
      expect(batch.hits.single.range.start.offset, 65532);
      final cursor = batch.next!;
      final more = await l.search('😀', cursor: cursor);
      expect(more.hits.single.range.end.offset, 65536);
      expect(
        (await l.search('😀', cursor: cursor)).hits.single.snippet,
        more.hits.single.snippet,
      );
      final foreign = await layout(Plain(['x']));
      await expectLater(foreign.search('😀', cursor: cursor), throwsStateError);
      await expectLater(l.search('x', cursor: cursor), throwsArgumentError);
      await expectLater(
        l.search('😀', cursor: cursor, caseSensitive: false),
        throwsArgumentError,
      );
      for (final q in ['', 'x' * 513, '\udc00']) {
        await expectLater(l.search(q), throwsArgumentError);
      }
      await expectLater(l.search('x', maxHits: 0), throwsArgumentError);
      await expectLater(l.search('x', maxPages: 33), throwsArgumentError);
      final repeat = await layout(Plain(['aaaaa']));
      expect(
        (await repeat.search('aa')).hits.map((h) => h.range.start.offset),
        [0, 2],
      );
    },
  );

  test(
    'a separator and a supplementary character can straddle hit and page limits',
    () async {
      final b = Plain(['😀😀', '😀', '😀'])..separator = ' ';
      final l = await layout(b);
      final first = await l.search('😀', maxPages: 1, maxHits: 2);
      expect(first.hits.map((h) => h.range.start.offset), [0, 2]);
      final after = await l.search(
        '😀',
        maxPages: 1,
        maxHits: 2,
        cursor: first.next,
      );
      expect(after.hits, isEmpty);
      expect(after.next, isNotNull);
      final last = await l.search('😀', cursor: after.next);
      expect(last.hits.map((h) => h.range.start.page), [1, 2]);
      final split = await l.search('😀 😀', maxPages: 1);
      final match = await l.search('😀 😀', maxPages: 1, cursor: split.next);
      expect(match.hits.single.range.start, (page: 0, offset: 2));
      expect(match.hits.single.range.end, (page: 1, offset: 2));
      expect(match.hits.single.snippet, '😀😀 😀');
    },
  );
}
