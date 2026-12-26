import 'dart:convert';
import 'dart:io';

import 'package:ink_documents/ink_documents.dart';
import 'package:ink_mupdf/ink_mupdf.dart';
import 'package:test/test.dart';

const root = 'build/ink_mupdf';
final engine = MuPdfEngine(libraryPath: '$root/mac/libink_mupdf.dylib');
Future<DocumentSession> open([String name = 'Ink sample.pdf']) =>
    DocumentSession.open(engine, '$root/$name', documentKey: 'fixture');

Matcher fails(DocumentFailure failure) => throwsA(
  isA<DocumentException>().having((e) => e.failure, 'failure', failure),
);

void main() {
  test('open failures are classified and safe to retry', () async {
    for (final file in {
      'missing.pdf': DocumentFailure.unreadable,
      'other.txt': DocumentFailure.unsupported,
      'invalid.pdf': DocumentFailure.malformed,
      'locked.pdf': DocumentFailure.locked,
    }.entries) {
      await expectLater(open(file.key), fails(file.value));
    }
    await (await open()).close();
  });

  test(
    'a damaged content stream fails without poisoning the next page',
    () async {
      final doc = await open('damaged.pdf');
      addTearDown(doc.close);
      final layout = await doc.layout(const FixedLayout());
      final bad = await layout.page(0);
      await expectLater(
        doc.render(bad, width: 200, height: 300),
        fails(DocumentFailure.rendering),
      );
      final good = await layout.page(1);
      expect((await doc.render(good, width: 320, height: 160)).bytes.first, 0);
    },
  );

  test('normalized pages, full and partial rasters survive close', () async {
    final doc = await open();
    addTearDown(doc.close);
    expect(doc.kind, LayoutKind.fixed);
    final layout = await doc.layout(const FixedLayout());
    expect(layout.pageCount, 2);
    for (final (index, w, h) in [(0, 200, 300), (1, 320, 160)]) {
      final page = await layout.page(index);
      expect((page.bounds.width, page.bounds.height), (w, h));
      final full = await doc.render(page, width: w * 2, height: h * 2);
      int sample(int x, int y) => full.bytes[y * full.width + x];
      expect(full.bytes.length, w * h * 4);
      expect(sample(20, 20), 0);
      expect(sample(w * 2 - 20, 20), closeTo(128, 1));
      expect(sample(20, h * 2 - 20), closeTo(191, 1));
      expect(sample(w * 2 - 20, h * 2 - 20), closeTo(64, 1));
      expect(sample(100, 100), 255);
      final clip = await doc.render(
        page,
        width: 101,
        height: 91,
        source: PageRect(w - 50.5, 0, w.toDouble(), 45.5),
      );
      for (final y in [0, 20, 78, 85, 90]) {
        for (final x in [0, 10, 30, 70, 100]) {
          expect(clip.bytes[y * 101 + x], sample(w * 2 - 101 + x, y));
        }
      }
      const point = (x: 31.5, y: 7.0);
      expect(clip.region.toPixels(clip.region.toPage(point)), point);
      final tiny = await doc.render(
        page,
        width: 16,
        height: 16,
        source: PageRect(10, 10, 10.01, 10.01),
      );
      expect(tiny.bytes, everyElement(0));
      final scaled = await doc.render(
        page,
        width: w * 5 ~/ 4,
        height: h * 5 ~/ 4,
      );
      expect(scaled.bytes[scaled.width * 10 + 10], 0);
      if (index == 1) await doc.close();
      expect(sample(20, 20), 0);
      expect(clip.bytes.last, 255);
    }
  });

  test(
    'viewport survives a new session and zoom, bad locations fail',
    () async {
      final doc = await open();
      addTearDown(doc.close);
      final first = await doc.layout(const FixedLayout());
      final page = await first.page(1);
      const point = (x: 0.6, y: 0.25);
      final saved = await doc.capture(page, point: point);
      final json =
          jsonDecode(jsonEncode(saved.toJson())) as Map<String, dynamic>;
      await doc.close();
      final next = await open();
      addTearDown(next.close);
      final layout = await next.layout(const FixedLayout());
      final location = DocumentLocation.fromJson(json);
      final resumed = await layout.resolve(location);
      expect(resumed.index, 1);
      await next.render(resumed, width: 480, height: 240);
      expect(location.point, point);
      expect(
        (await next.capture(resumed, point: location.point)).toJson(),
        json,
      );
      for (final patch in [
        {'adapter': 'other'},
        {'document': 'other'},
        {
          'payload': {'page': 2, 'x': 0, 'y': 0},
        },
        {
          'payload': {'anchor': 'bad'},
        },
      ]) {
        await expectLater(
          layout.resolve(DocumentLocation.fromJson({...json, ...patch})),
          fails(DocumentFailure.invalidLocation),
        );
      }
    },
  );

  test('rejects invalid, stale and foreign requests', () async {
    final doc = await open();
    addTearDown(doc.close);
    final other = await open();
    addTearDown(other.close);
    await expectLater(
      doc.layout(ReflowLayout(width: 1, height: 1, fontSize: 1)),
      throwsArgumentError,
    );
    final layout = await doc.layout(const FixedLayout());
    await expectLater(layout.page(-1), throwsRangeError);
    await expectLater(layout.page(2), throwsRangeError);
    final page = await layout.page(0);
    await expectLater(
      doc.render(page, width: doc.maxPixels + 1, height: 1),
      throwsArgumentError,
    );
    await expectLater(
      doc.render(page, width: 0, height: 1),
      throwsArgumentError,
    );
    await expectLater(
      doc.render(page, width: 10, height: 10, source: PageRect(0, 0, 201, 300)),
      throwsArgumentError,
    );
    expect(() => PageRect(0, 0, double.nan, 1), throwsArgumentError);
    expect(() => PageRect(1, 0, 1, 1), throwsArgumentError);
    await other.layout(const FixedLayout());
    await expectLater(
      other.render(page, width: 10, height: 10),
      throwsStateError,
    );
    await doc.layout(const FixedLayout());
    await expectLater(
      doc.render(page, width: 10, height: 10),
      throwsStateError,
    );
  });

  test('close waits for rendering and rejects new work', () async {
    final doc = await open();
    final layout = await doc.layout(const FixedLayout());
    final page = await layout.page(0);
    final pending = doc.render(page, width: 400, height: 600);
    final overlap = expectLater(layout.page(1), throwsStateError);
    final close = doc.close();
    expect(identical(doc.close(), close), isTrue);
    await expectLater(layout.page(0), throwsStateError);
    await overlap;
    final result = await pending;
    await close;
    expect(result.bytes.first, 0);
    await expectLater(doc.render(page, width: 1, height: 1), throwsStateError);
  });

  test('100 open/render/close cycles', () async {
    final rss = <int>[];
    for (var i = 0; i <= 100; i++) {
      if (i % 25 == 0) rss.add(ProcessInfo.currentRss);
      if (i == 100) break;
      final doc = await open();
      try {
        final layout = await doc.layout(const FixedLayout());
        final page = await layout.page(i % 2);
        final image = await doc.render(page, width: 400, height: 600);
        expect(image.bytes.first, 0);
      } finally {
        await doc.close();
      }
    }
    print('macOS RSS bytes at 0/25/50/75/100 cycles: $rss');
  });
}
