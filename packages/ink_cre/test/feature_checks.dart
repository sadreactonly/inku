import 'dart:ffi';
import 'dart:io';

import 'package:ink_cre/ink_cre.dart';
import 'package:ink_documents/ink_documents.dart';
import 'package:test/test.dart';

import '../example/features.dart' as demo;

void featureChecks(String root) {
  final library = '$root/host/libink_cre.dylib';
  final font = '$root/Roboto-Regular.ttf';
  final engine = CreEngine(
    libraryPath: library,
    fontPath: font,
    fallbackPath: '$root/DejaVuSans.ttf',
    fallbackFace: 'DejaVu Sans',
  );
  final alternate = CreEngine(
    libraryPath: library,
    fontPath: '$root/DejaVuSans.ttf',
    fontFace: 'DejaVu Sans',
    lineSpacing: 125,
  );
  Future<DocumentSession> open(String name, [DocumentEngine? adapter]) async {
    final s = await DocumentSession.open(
      adapter ?? engine,
      '$root/$name.epub',
      documentKey: 'journal',
    );
    addTearDown(s.close);
    return s;
  }

  Matcher fails(DocumentFailure reason) => throwsA(
    isA<DocumentException>().having((e) => e.failure, 'failure', reason),
  );
  test('public EPUB workflows across both fonts', () async {
    final temp = Directory(root).createTempSync();
    addTearDown(() => temp.deleteSync(recursive: true));
    for (var i = 0; i < 2; i++) {
      await demo.verify(engine, alternate, root, temp);
    }
  });
  test('pre-upgrade Field Journal XPointer survives reflow', () async {
    final s = await open(
      'book',
      CreEngine(libraryPath: library, fontPath: font),
    );
    final saved = DocumentLocation.fromJson({
      'version': 1,
      'adapter': 'ink_cre.xpointer.v1',
      'document': 'journal',
      'payload': {
        'anchor': '/body[1]/DocFragment[2]/body[1]/p[49]/text()[1].0',
      },
    });
    for (final width in [480, 360]) {
      final l = await s.layout(
        ReflowLayout(width: width, height: 610, fontSize: 30),
      );
      expect(
        (await l.text(await l.resolve(saved))).text,
        contains('Harbour048'),
      );
    }
  });
  test(
    'search obeys page and hit limits without geometry or raster work',
    () async {
      final s = await open('features-v3');
      final calls = DynamicLibrary.open(library)
          .lookupFunction<Int32 Function(Int32), int Function(int)>(
            'cre_test_count',
          );
      final l = await s.layout(demo.standard);
      final first = await l.search('absent', maxPages: 1, maxHits: 1);
      expect(first.hits, isEmpty);
      expect(first.next, isNotNull);
      await Future<void>.delayed(Duration.zero);
      expect(calls(5), 1);
      expect(calls(6), 0);
      expect(calls(0), 0);
      for (final sensitive in [true, false]) {
        final hits = (await l.search(
          'echo',
          caseSensitive: sensitive,
          maxPages: 1,
        )).hits;
        expect(hits.length, sensitive ? 2 : 3);
      }
      final positions = <TextPosition>[];
      SearchCursor? cursor;
      do {
        final batch = await l.search(
          'Passage',
          maxPages: 1,
          maxHits: 1,
          cursor: cursor,
        );
        positions.addAll(batch.hits.map((h) => h.range.start));
        cursor = batch.next;
      } while (cursor != null);
      expect(calls(6), 0);
      expect(calls(0), 0);
      final expected = <TextPosition>[];
      final text = StringBuffer();
      for (var i = 0; i < l.pageCount; i++) {
        final page = await l.text(await l.page(i));
        for (final m in 'Passage'.allMatches(page.text)) {
          expected.add((page: i, offset: m.start));
        }
        text
          ..write(page.text)
          ..write(page.separator);
      }
      expect(
        text.toString(),
        contains(List.generate(256, demo.passage).join(' ')),
      );
      expect(positions, hasLength(256));
      expect(positions, expected);
    },
  );
  test('soft wrap positions normalize to the selected side', () async {
    final s = await open('features-v2');
    final layout = await s.layout(demo.standard);
    final a = await layout.text(await layout.page(1));
    final b = await layout.text(await layout.page(2));
    expect(a.separator, isEmpty);
    for (final selection in [
      a.select(a.text.length, b, 12)!,
      a.select(a.text.length - 12, b, 0)!,
    ]) {
      final saved = await s.captureRange(selection);
      final restored = await layout.resolveRange(saved);
      expect(await demo.selected(restored), await demo.selected(selection));
    }
    await s.close();
    final count = DynamicLibrary.open(library)
        .lookupFunction<Int32 Function(Int32), int Function(int)>(
          'cre_test_count',
        );
    expect(count(-1), 0);
  });
  test(
    'paragraph and chapter separators keep their affinity across reflow',
    () async {
      final s = await open('breaks');
      final l = await s.layout(demo.standard);
      final last = await s.captureRange(
        (await demo.find(l, 'Plain passage.')).range,
      );
      final ranges = <DocumentRange>[];
      final hits = (await l.search('\n', maxHits: 64, maxPages: 16)).hits;
      expect(hits, hasLength(64));
      for (final hit in hits) {
        ranges.add(await s.captureRange(hit.range));
      }
      final changed = await s.layout(
        ReflowLayout(width: 300, height: 230, fontSize: 26),
      );
      var moved = false;
      for (var i = 0; i < ranges.length; i++) {
        final restored = await changed.resolveRange(ranges[i]);
        expect(await demo.selected(restored), '\n');
        moved |=
            (hits[i].range.start.page == hits[i].range.end.page) !=
            (restored.start.page == restored.end.page);
      }
      expect(moved, isTrue);
      expect(
        await demo.selected(await changed.resolveRange(last)),
        'Plain passage.',
      );
    },
  );
  test('reject foreign and malformed range endpoints and recover', () async {
    final s = await open('features-v2');
    final l = await s.layout(demo.standard);
    final range = await s.captureRange((await demo.find(l, 'splitword')).range);
    for (final patch in [
      {'document': 'other'},
      {'adapter': 'other'},
      {'start': '1st/body[1]'},
      {'end': '1et/body[99999999999999999]'},
      {'end': range.toJson()['start']!},
      {'start': '1st/body[1]/DocFragment[1]/body[1]/p[1]/text()[1].99999'},
    ]) {
      await expectLater(
        () => l.resolveRange(
          DocumentRange.fromJson({...range.toJson(), ...patch}),
        ),
        fails(DocumentFailure.invalidLocation),
      );
    }
    expect(await demo.selected(await l.resolveRange(range)), 'splitword');
  });
  test(
    'invalid fallback, unsafe paths, excessive text and damaged artwork',
    () async {
      await expectLater(
        open(
          'book',
          CreEngine(
            libraryPath: library,
            fontPath: font,
            fallbackPath: '$root/missing.ttf',
            fallbackFace: 'DejaVu Sans',
          ),
        ),
        fails(DocumentFailure.unsupported),
      );
      await expectLater(open('unsafe'), fails(DocumentFailure.malformed));
      await expectLater(open('unknown'), fails(DocumentFailure.malformed));
      {
        final s = await open('broken-idat');
        await expectLater(
          s.cover(maxWidth: 24, maxHeight: 24),
          fails(DocumentFailure.malformed),
        );
        await s.close();
      }
      final inline = await open('inline');
      final layout = await inline.layout(demo.standard);
      expect((await layout.text(await layout.page(0))).text, 'Safe');
      await inline.render(await layout.page(0), width: 360, height: 450);
      await inline.close();
      final dense = await open('dense');
      final huge = await dense.layout(
        ReflowLayout(width: 4096, height: 4096, fontSize: 6),
      );
      await expectLater(huge.search('word'), fails(DocumentFailure.malformed));
      final small = await dense.layout(demo.standard);
      expect((await small.search('word', maxHits: 1)).hits, hasLength(1));
    },
  );
}
