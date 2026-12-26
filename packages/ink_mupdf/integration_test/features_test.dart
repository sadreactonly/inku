import 'dart:ffi';
import 'dart:io';
import 'package:ink_documents/ink_documents.dart';
import 'package:ink_mupdf/ink_mupdf.dart';
import 'package:test/test.dart';
import '../example/features.dart' as demo;
import '../tool/expected.dart';

const root = 'build/ink_mupdf';
late DocumentEngine engine;
late int Function(int) count;
Future<DocumentSession> open([String name = 'features']) async {
  final s = await DocumentSession.open(
    engine,
    '$root/$name.pdf',
    documentKey: 'sample',
  );
  addTearDown(s.close);
  return s;
}

Matcher fails(DocumentFailure failure) => throwsA(
  isA<DocumentException>().having((e) => e.failure, 'failure', failure),
);
final malformed = fails(DocumentFailure.malformed);
void main() {
  late Directory temp;
  setUpAll(() {
    temp = Directory(root).createTempSync('feature-tests-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final library = File(
      '$root/mac/libink_mupdf.dylib',
    ).copySync('${temp.path}/features.dylib');
    engine = MuPdfEngine(libraryPath: library.absolute.path);
    final bridge = DynamicLibrary.open(library.absolute.path);
    addTearDown(bridge.close);
    count = bridge.lookupFunction<Int32 Function(Int32), int Function(int)>(
      'ink_pdf_test_count',
    );
  });
  tearDown(
    () => expect(count(-1), 0, reason: 'unreleased native book or output'),
  );
  test(
    'public example, four rotations, legacy bookmark and persisted ranges',
    () async {
      await demo.legacy(engine, root);
      await demo.emptyStates(engine, root);
      for (int i = 0; i < 2; i++) {
        await demo.workflow(engine, root, File('${temp.path}/highlights.json'));
      }
    },
  );
  test(
    'XMP fallback, optional fields, masks and retry after decode errors',
    () async {
      final xmp = await open('xmp-only');
      final meta = await xmp.metadata;
      expect(
        [meta.title, meta.author, meta.language],
        ['XMP 文', 'Žana', 'fr-FR'],
      );
      expect(meta.contributors, ['Žana', '李明', 'Αλέξης']);
      final author = await open('optional-missing');
      expect((await author.metadata).contributors, ['Unsplit / Author']);
      for (final name in ['optional-blank', 'optional-hostile']) {
        final s = await open(name);
        expect((await s.metadata).title, isNull);
        expect(s.author, isNull);
      }
      final long = await open('optional-long');
      await expectLater(long.metadata, malformed);
      expect((await long.layout(const FixedLayout())).pageCount, 2);
      final rotated = await open('thumbnail-rotated');
      expect((await rotated.cover(maxWidth: 3, maxHeight: 2))!.bytes, [
        0,
        32,
        64,
        128,
        160,
        192,
      ]);
      for (final name in [
        'optional-damaged',
        'optional-oversized',
        'optional-mask',
      ]) {
        final s = await open(name);
        final l = await s.layout(const FixedLayout());
        for (int i = 0; i < 2; i++) {
          await expectLater(s.cover(maxWidth: 80, maxHeight: 40), malformed);
          final p = await l.page(1);
          expect((await l.text(p)).text, 'Recovery page');
          expect(
            (await s.render(p, width: 260, height: 370)).bytes,
            contains(0),
          );
        }
      }
    },
  );
  test(
    'copy restriction preserves rendering and omits extraction capabilities',
    () async {
      final s = await open('copy-restricted');
      final caps = s.capabilities;
      expect(caps.text || caps.search || caps.ranges || caps.geometry, isFalse);
      expect(caps.metadata && caps.links && caps.cover && caps.outline, isTrue);
      final l = await s.layout(const FixedLayout());
      final p = await l.page(0);
      await expectLater(l.text(p), fails(DocumentFailure.unsupported));
      expect(
        (await s.render(p, width: 200, height: 100)).bytes[84 * 200 + 16],
        0,
      );
    },
  );
  test('bounded search requests no geometry, rasters or extra pages', () async {
    final s = await open();
    final l = await s.layout(const FixedLayout());
    final before = [
      for (final op in [0, 5, 6]) count(op),
    ];
    final miss = await l.search('absent', maxPages: 1, maxHits: 1);
    expect(miss.hits, isEmpty);
    expect(miss.next, isNotNull);
    await Future<void>.delayed(Duration.zero);
    expect(count(5), before[1] + 1);
    for (final budget in [1, 16]) {
      final hits = <(int, int, int)>[];
      SearchCursor? cursor;
      do {
        final batch = await l.search(
          'Ink',
          caseSensitive: false,
          maxPages: budget,
          maxHits: budget,
          cursor: cursor,
        );
        for (final h in batch.hits) {
          hits.add((
            h.range.start.page,
            h.range.start.offset,
            h.range.end.offset,
          ));
        }
        cursor = batch.next;
      } while (cursor != null);
      expect(hits, featureCaseInsensitiveHits);
    }
    expect((await l.search('Ink')).hits.map((h) => h.range.start.offset), [
      0,
      8,
    ]);
    await demo.findPhrase(l);
    expect(count(0), before[0]);
    expect(count(6), before[2]);
  });
  test(
    'outline replay, link edges, gaps, overlapping boxes and Fit variants',
    () async {
      final s = await open();
      final l = await s.layout(const FixedLayout());
      final first = await l.outline(limit: 1);
      for (int i = 0; i < 2; i++) {
        final rest = await l.outline(cursor: first.next);
        expect(rest.entries.map((e) => e.depth), [1, 1, 0]);
        expect(rest.next, isNull);
      }
      final links = await l.links(await l.page(0));
      final a = links.links.first.boxes.single;
      expect((
        left: a.left,
        top: a.top,
        right: a.right,
        bottom: a.bottom,
      ), featureLink);
      expect(links.hitTest((x: 0.0, y: 32.75))!.point, (x: .25, y: .75));
      expect(links.hitTest((x: 25.0, y: 50.0))!.point, (x: .25, y: .75));
      expect(links.hitTest((x: 49.75, y: 40.0)), isNull);
      expect(links.hitTest((x: 20.0, y: 60.75)), isNull);
      final other = links.hitTest((x: 55.0, y: 50.0))!;
      expect((await l.resolve(other)).index, featureOtherTarget.page);
      expect(other.point!.x, closeTo(featureOtherTarget.x, 1e-6));
      expect(other.point!.y, closeTo(featureOtherTarget.y, 1e-6));
      expect(links.links.last.boxes.length, 2);
      expect(links.hitTest((x: 120.0, y: 58.0)), isNull);
      for (final box in links.links.last.boxes) {
        expect((await l.resolve(links.hitTest(demo.center(box))!)).index, 3);
      }
      final fit = await l.links(await l.page(1));
      expect(fit.links.map((e) => e.destination.point), [
        (x: .25, y: 0.0),
        (x: 0.0, y: .75),
        (x: .25, y: .25),
        (x: .25, y: 0.0),
        (x: 0.0, y: 0.0),
      ]);
    },
  );
  test(
    'limits and damage reject partial results while other pages work',
    () async {
      for (final name in [
        'outline-cycle',
        'outline-depth',
        'outline-label',
        'excess-links',
        'excess-text',
        'excess-boxes',
        'damaged-recovery',
      ]) {
        final s = await open(name);
        final l = await s.layout(const FixedLayout());
        final p = await l.page(0);
        if (name.startsWith('outline')) {
          await expectLater(l.outline(limit: 64), malformed);
          await expectLater(l.outline(limit: 64), malformed);
        } else if (name == 'excess-links') {
          await expectLater(l.links(p), malformed);
        } else {
          await expectLater(l.text(p), malformed);
          if (name == 'excess-text') {
            await expectLater(l.text(await l.page(1)), malformed);
            await expectLater(l.search('A'), malformed);
          }
        }
        expect(
          (await l.text(await l.page(l.pageCount - 1))).text,
          'Recovery page',
        );
        await s.close();
      }
    },
  );
  test(
    'ligature hit, multi-line selection and stale or corrupt offsets',
    () async {
      final s = await open();
      final l = await s.layout(const FixedLayout());
      final page = await l.text(await l.page(2));
      expect(page.hitTest((x: 2.0, y: 2.0)), isNull);
      expect(await demo.selected(page.select(52, page, 53)!), 'fi');
      final hit = (await l.search('fi')).hits.single.range;
      final part = (await l.search(
        'f',
        maxHits: 128,
      )).hits.firstWhere((h) => h.range.start.offset == 51).range;
      expect(await demo.selected(part), 'f');
      expect(
        (await part.fragment(2)).boxes.single.width,
        (await hit.fragment(2)).boxes.single.width,
      );
      final multiline = page.select(0, page, 20)!;
      expect(await demo.selected(multiline), 'Left top\nLeft bottom');
      final newline = (await l.search('\npages')).hits.single.range;
      final range = await s.captureRange(newline);
      final json = range.toJson();
      final fresh = await s.layout(const FixedLayout());
      await expectLater(s.captureRange(newline), throwsStateError);
      expect(await demo.selected(await fresh.resolveRange(range)), '\npages');
      for (final patch in <Map<String, Object>>[
        {'adapter': 'foreign'},
        {'document': 'foreign'},
        {'version': 2},
        {
          'end': {'page': 6, 'offset': 0},
        },
        {
          'end': {'page': 1, 'offset': 999},
        },
        {
          'end': {'page': 2, 'offset': 55},
        },
        {'start': json['end']!},
      ]) {
        await expectLater(
          () => fresh.resolveRange(DocumentRange.fromJson({...json, ...patch})),
          fails(DocumentFailure.invalidLocation),
        );
      }
      final tail = await open('optional-missing-all');
      final end = await tail.layout(const FixedLayout());
      final last = (await end.search('Recovery page')).hits.single.range;
      expect(
        await demo.selected(
          await end.resolveRange(await tail.captureRange(last)),
        ),
        'Recovery page',
      );
    },
  );
}
