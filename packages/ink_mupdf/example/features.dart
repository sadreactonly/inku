// Headless public API consumer. Run twice with the same output directory.
import 'dart:convert';
import 'dart:io';
import 'package:ink_documents/ink_documents.dart';
import 'package:ink_mupdf/ink_mupdf.dart';

import '../tool/expected.dart';

void check(bool ok, String scenario) {
  if (!ok) throw StateError('Failed PDF check: $scenario');
}

const phrase = 'across\npages';
const oldBookmark = {
  'version': 1,
  'adapter': 'ink_mupdf',
  'document': 'fixture',
  'payload': {'page': 1, 'x': 0.625, 'y': 0.25},
};

Future<String> selected(TextSelection range) async {
  final result = StringBuffer();
  for (int i = range.start.page; i <= range.end.page; i++) {
    result.write((await range.fragment(i)).text);
  }
  return result.toString();
}

PagePoint center(PageRect box) =>
    (x: (box.left + box.right) / 2, y: (box.top + box.bottom) / 2);

bool ink(PageRaster raster, PageRect rect) {
  for (int y = rect.top.floor(); y < rect.bottom.ceil(); y++) {
    for (int x = rect.left.floor(); x < rect.right.ceil(); x++) {
      if (raster.bytes[y * raster.width + x] < 180) return true;
    }
  }
  return false;
}

Future<void> legacy(DocumentEngine engine, String root) async {
  final s = await DocumentSession.open(
    engine,
    '$root/Ink sample.pdf',
    documentKey: 'fixture',
  );
  try {
    final layout = await s.layout(const FixedLayout());
    final saved = DocumentLocation.fromJson(oldBookmark);
    final page = await layout.resolve(saved);
    check(
      page.index == 1 &&
          saved.point == (x: .625, y: .25) &&
          (await layout.text(page)).text.contains('Rotated and cropped'),
      'v1 location',
    );
    check(
      jsonEncode(await s.capture(page, point: saved.point)) ==
          jsonEncode(oldBookmark),
      'v1 round-trip',
    );
  } finally {
    await s.close();
  }
}

Future<void> emptyStates(DocumentEngine engine, String root) async {
  final s = await DocumentSession.open(
    engine,
    '$root/optional-missing-all.pdf',
    documentKey: 'empty',
  );
  try {
    final meta = await s.metadata;
    check(
      meta.title == null &&
          meta.author == null &&
          meta.language == null &&
          meta.publisher == null &&
          meta.identifiers.isEmpty &&
          meta.contributors.isEmpty &&
          await s.cover(maxWidth: 40, maxHeight: 60) == null,
      'absent fields',
    );
    final layout = await s.layout(const FixedLayout());
    check(
      (await layout.outline()).entries.isEmpty &&
          (await layout.links(await layout.page(0))).links.isEmpty,
      'empty navigation',
    );
  } finally {
    await s.close();
  }
}

Future<TextSelection> findPhrase(DocumentLayout layout) async {
  final first = await layout.search(phrase, maxPages: 1, maxHits: 1);
  check(first.hits.isEmpty && first.next != null, 'empty continuation');
  final second = await layout.search(
    phrase,
    maxPages: 1,
    maxHits: 1,
    cursor: first.next,
  );
  final range = second.hits.single.range;
  check(
    (range.start.page, range.start.offset) == featureCrossPageHit.start &&
        (range.end.page, range.end.offset) == featureCrossPageHit.end,
    'search offsets',
  );
  return range;
}

Future<void> highlight(
  DocumentSession session,
  DocumentLayout layout,
  TextSelection range,
  bool zoom,
) async {
  check(await selected(range) == phrase, 'restored passage');
  for (final i in [0, 1]) {
    final page = await layout.page(i);
    final fragment = await range.fragment(i);
    final first = fragment.boxes.first;
    final crop = PageRect(
      first.left + .25,
      first.top + .125,
      fragment.boxes.last.right,
      first.bottom,
    );
    final raster = await session.render(
      page,
      width: zoom ? 307 : 481,
      height: zoom ? 83 : 321,
      source: zoom ? crop : null,
    );
    final boxes = fragment.visibleBoxes(raster.region);
    check(
      boxes.length == fragment.boxes.length &&
          boxes.every((r) => ink(raster, r)),
      'highlight ink',
    );
    if (zoom) check(boxes.first.left == 0 && boxes.first.top == 0, 'clip edge');
  }
}

Future<void> workflow(DocumentEngine engine, String root, File file) async {
  final session = await DocumentSession.open(
    engine,
    '$root/features.pdf',
    documentKey: 'features-v1',
  );
  late CoverImage thumb;
  late PageRaster retained;
  try {
    final caps = session.capabilities;
    check(
      caps.metadata &&
          caps.cover &&
          caps.outline &&
          caps.links &&
          caps.text &&
          caps.search &&
          caps.geometry &&
          caps.ranges,
      'capabilities',
    );
    final meta = await session.metadata;
    check(
      meta.title == 'Titre Ω' &&
          meta.author == 'Zoë & 李' &&
          meta.language == 'sr-Latn' &&
          meta.publisher == 'Čitač Press' &&
          meta.contributors.join('|') == 'Žana|李明|Αλέξης' &&
          meta.identifiers.join('|') == 'urn:ink:one|isbn:9780000000002',
      'metadata',
    );
    thumb = (await session.cover(maxWidth: 8, maxHeight: 10))!;
    check(thumb.width == 8 && thumb.height == 4, 'thumbnail aspect ratio');
    final layout = await session.layout(const FixedLayout());
    check(layout.pageCount == 6, 'page count');
    final pages = <PageText>[];
    for (int i = 0; i < layout.pageCount; i++) {
      final page = await layout.page(i);
      check(
        (page.bounds.width, page.bounds.height) == featurePageBounds[i],
        'page dimensions $i',
      );
      final data = await layout.text(page);
      pages.add(data);
      check(
        data.text == featurePageTexts[i] &&
            data.separator == (i < 4 ? '\n' : ''),
        'logical text $i',
      );
      final raster = await session.render(
        page,
        width: page.bounds.width.ceil(),
        height: page.bounds.height.ceil(),
      );
      if (i == 0) retained = raster;
      if (i >= 4) {
        check(
          data.clusters.isEmpty && raster.bytes.any((x) => x < 160) == (i == 5),
          'blank and scanned pages',
        );
        continue;
      }
      final patches = [
        for (final y in [8, raster.height - 8])
          for (final x in [8, raster.width - 8])
            raster.bytes[y * raster.width + x],
      ];
      for (int j = 0; j < 4; j++) {
        check(
          (patches[j] - featureCornerGray[j]).abs() <= 2,
          'rotation patches $i/$j',
        );
      }
      final first = data.clusters.first.boxes.first;
      final glyph = await data.select(0, data, 1)!.fragment(i);
      check(
        ink(raster, glyph.visibleBoxes(raster.region).first),
        'glyph pixels $i',
      );
      if (i == 3) check(first.left == 0, 'clipped glyph');
    }
    final unicode = pages[2];
    for (final (sample, start, end) in featureUnicodeClusters) {
      final c = unicode.clusters.firstWhere((c) => c.start == start);
      check(
        c.end == end &&
            c.boxes.isNotEmpty &&
            unicode.text.substring(start, end) == sample,
        'Unicode cluster',
      );
    }
    final rtl = unicode.text.indexOf('אבג');
    double x(int offset) =>
        unicode.clusters.firstWhere((c) => c.start == offset).boxes.first.left;
    check(x(rtl) > x(rtl + 1) && x(rtl + 1) > x(rtl + 2), 'RTL order');
    final entries = <OutlineEntry>[];
    OutlineCursor? cursor;
    do {
      final batch = await layout.outline(limit: 1, cursor: cursor);
      entries.addAll(batch.entries);
      cursor = batch.next;
    } while (cursor != null);
    check(
      entries.map((e) => '${e.depth}${e.label}').join('|') ==
              '0Chapters|1Rotated chapter|1Other chapter|0Appendix' &&
          entries.first.destination == null,
      'outline order',
    );
    final links = await layout.links(pages.first.page);
    check(links.links.length == 3, 'internal actions only');
    final clip = await session.render(
      pages.first.page,
      width: 160,
      height: 80,
      source: PageRect(.25, 30.75, 80.25, 70.75),
    );
    final link = links.hitTest(clip.region.toPage((x: 50.0, y: 30.0)))!;
    for (final location in [entries[1].destination!, link]) {
      final target = await layout.resolve(location);
      check(
        target.index == featureNamedTarget.page &&
            location.point ==
                (x: featureNamedTarget.x, y: featureNamedTarget.y),
        'named destination',
      );
      final raster = await session.render(target, width: 480, height: 240);
      check(raster.bytes[180 * 480 + 120] == 0, 'destination marker');
    }
    final hit = await findPhrase(layout);
    final a = pages[0], b = pages[1];
    final from = center(
      a.clusters.firstWhere((c) => c.start == 12).boxes.first,
    );
    final to = center(b.clusters.firstWhere((c) => c.end == 5).boxes.last);
    final drag = b.drag(to, a, from)!;
    check(
      await selected(a.drag(from, b, to)!) == phrase &&
          await selected(drag) == phrase,
      'drag direction',
    );
    final ranges = [
      await session.captureRange(hit),
      await session.captureRange(drag),
    ];
    final encoded = jsonEncode(ranges);
    final reopening = file.existsSync();
    if (!reopening) file.writeAsStringSync(encoded);
    final saved = file.readAsStringSync();
    check(saved == encoded, 'stable offsets');
    final fresh = await session.layout(const FixedLayout());
    for (final value in jsonDecode(saved) as List) {
      final range = await fresh.resolveRange(DocumentRange.fromJson(value));
      await highlight(session, fresh, range, reopening);
    }
    print(
      'PDF pages=${fresh.pageCount} outline=${entries.length} highlights=${ranges.length} reopened=$reopening',
    );
  } finally {
    await session.close();
  }
  check(
    thumb.bytes.join(',') == featureThumbnail.join(',') &&
        retained.bytes[8 * retained.width + 8] == 0,
    'owned buffers',
  );
}

Future<void> stress(DocumentEngine engine, String root, int count) async {
  final rss = <int>[], times = <int>[];
  for (int i = 0; i < count; i++) {
    final timer = Stopwatch()..start();
    final s = await DocumentSession.open(
      engine,
      '$root/features.pdf',
      documentKey: 'cycles',
    );
    try {
      check(
        (await s.metadata).contributors.length == 3 &&
            await s.cover(maxWidth: 8, maxHeight: 4) != null,
        'cycle information',
      );
      final l = await s.layout(const FixedLayout());
      final page = await l.page(0);
      check(
        (await l.outline()).entries.length == 4 &&
            (await l.links(page)).links.length == 3,
        'cycle navigation',
      );
      final match = await findPhrase(l);
      final a = await l.text(page), b = await l.text(await l.page(1));
      final selection = a.select(match.start.offset, b, match.end.offset)!;
      final restored = await l.resolveRange(await s.captureRange(selection));
      check(await selected(restored) == phrase, 'cycle restore');
      check(
        (await s.render(page, width: 400, height: 600)).bytes.first == 0,
        'cycle raster',
      );
    } finally {
      await s.close();
    }
    times.add(timer.elapsedMicroseconds);
    if ((i + 1) % (count ~/ 4) == 0) rss.add(ProcessInfo.currentRss);
  }
  final first = times.removeAt(0);
  times.sort();
  print(
    'cycles=$count first_us=$first warm_median_us=${times[times.length ~/ 2]} rss_quarters=$rss peak=${ProcessInfo.maxRss}',
  );
}

Future<void> main(List<String> args) async {
  final [library, root, dest, cycles] = args;
  final engine = MuPdfEngine(libraryPath: library);
  final file = File('$dest/highlights.json');
  final again = file.existsSync();
  await legacy(engine, root);
  await emptyStates(engine, root);
  await workflow(engine, root, file);
  if (again) await stress(engine, root, int.parse(cycles));
}
