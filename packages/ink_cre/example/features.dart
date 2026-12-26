// Headless consumer of the generated EPUBs. Run once to save and again to restore.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ink_cre/ink_cre.dart';
import 'package:ink_documents/ink_documents.dart';

void check(bool ok, String message) {
  if (!ok) throw StateError(message);
}

String passage(int i) =>
    'Passage${i.toString().padLeft(3, '0')} through the inlet.';
final phrase = [for (var i = 10; i <= 20; i++) passage(i)].join(' ');
final standard = ReflowLayout(width: 360, height: 450, fontSize: 22);

Future<String> selected(TextSelection selection) async {
  final text = StringBuffer();
  for (var i = selection.start.page; i <= selection.end.page; i++) {
    text.write((await selection.fragment(i)).text);
  }
  return text.toString();
}

Future<SearchHit> find(DocumentLayout layout, String query) async {
  SearchCursor? cursor;
  do {
    final batch = await layout.search(
      query,
      maxPages: 1,
      maxHits: 1,
      cursor: cursor,
    );
    if (batch.hits.isNotEmpty) return batch.hits.first;
    cursor = batch.next;
  } while (cursor != null);
  throw StateError('Expected a matching passage');
}

PagePoint center(PageRect box) =>
    (x: (box.left + box.right) / 2, y: (box.top + box.bottom) / 2);
bool ink(Uint8List bytes, int width, PageRect box) {
  for (int y = box.top.floor(); y < box.bottom.ceil(); y++) {
    for (int x = box.left.floor(); x < box.right.ceil(); x++) {
      if (bytes[y * width + x] < 192) return true;
    }
  }
  return false;
}

void chart(Uint8List pixels, int stride, int x, int y, int w, int h) {
  final samples = [
    for (final dy in [1, 3])
      for (final dx in [1, 3])
        pixels[(y + h * dy ~/ 4) * stride + x + w * dx ~/ 4],
  ];
  for (var i = 0; i < 4; i++) {
    check(
      (samples[i] - [255, 0, 96, 192][i]).abs() <= 6,
      'Incorrect artwork patch',
    );
  }
}

Future<void> inspectBook(
  DocumentEngine engine,
  String path,
  int version,
  File saved,
) async {
  final session = await DocumentSession.open(
    engine,
    path,
    documentKey: 'atlas-$version',
  );
  late CoverImage retained;
  try {
    final caps = session.capabilities;
    check(
      caps.metadata &&
          caps.cover &&
          caps.text &&
          caps.search &&
          caps.geometry &&
          caps.links &&
          caps.ranges &&
          caps.outline,
      'Missing capability',
    );
    final info = await session.metadata;
    check(
      info.title == 'Ink Atlas' &&
          info.language == 'en' &&
          info.publisher == 'Ink Press' &&
          info.contributors.join('|') == 'Ada Vale|Luka Ilić' &&
          info.identifiers.join('|') == 'urn:ink:atlas|isbn:9780000000002',
      'Incorrect OPF metadata',
    );
    retained = (await session.cover(maxWidth: 12, maxHeight: 12))!;
    check(retained.width == 12 && retained.height == 8, 'Preview aspect ratio');
    final layout = await session.layout(standard);
    final entries = <OutlineEntry>[];
    OutlineCursor? cursor;
    do {
      final batch = await layout.outline(limit: 1, cursor: cursor);
      entries.addAll(batch.entries);
      cursor = batch.next;
    } while (cursor != null);
    final expected = version == 2
        ? '0North|1Nested inlet|0Harbour'
        : '0North|1Nested inlet|1Chart notes|2Inlet details|0Harbour';
    check(
      entries.map((item) => '${item.depth}${item.label}').join('|') == expected,
      'Outline mismatch',
    );
    if (version == 3)
      check(
        entries[2].destination == null,
        'Non-clickable parent acquired a target',
      );
    final north = await layout.resolve(entries.first.destination!);
    final snapshot = await layout.text(north);
    check(
      snapshot.text.startsWith(
        'North marker\nCafé 😀 e\u0301 שלום fi\nOne space splitword softhyphen.',
      ),
      'Logical text mismatch',
    );
    final raster = await session.render(north, width: 360, height: 450);
    TextCluster at(int offset) =>
        snapshot.clusters.firstWhere((c) => c.start == offset);
    for (final sample in ['North', '😀', 'e\u0301', 'ש', 'fi']) {
      final cluster = at(snapshot.text.indexOf(sample));
      check(
        cluster.boxes.any((box) => ink(raster.bytes, 360, box)),
        'Glyph has no corresponding ink',
      );
      if (sample != 'North')
        check(
          cluster.end - cluster.start == sample.length,
          'Split combined glyph',
        );
    }
    final rtl = snapshot.text.indexOf('שלום');
    check(
      at(rtl).boxes.first.left > at(rtl + 1).boxes.first.left,
      'Incorrect visual direction',
    );
    check(snapshot.hitTest((x: 1.0, y: 1.0)) == null, 'Margin was selectable');
    final links = await layout.links(north);
    final link = links.links.single;
    check(
      link.boxes.map((r) => r.top).toSet().length > 1,
      'Expected wrapped link',
    );
    final target = links.hitTest(center(link.boxes.last))!;
    final harbour = await layout.resolve(target);
    check(
      (await layout.resolve(entries.last.destination!)).index ==
              harbour.index &&
          (await layout.text(harbour)).text.startsWith('Harbour target'),
      'Wrong internal destination',
    );
    final image = await layout.page(layout.pageCount - 1);
    check(
      (await layout.text(image)).text.isEmpty,
      'Image-only page contains text',
    );
    final full = await session.render(image, width: 360, height: 450);
    chart(full.bytes, 360, 8, 8, 48, 32);
    final crop = await session.render(
      image,
      width: 24,
      height: 16,
      source: PageRect(8, 8, 56, 40),
    );
    chart(crop.bytes, 24, 0, 0, 24, 16);
    final hit = (await find(layout, phrase)).range;
    check(
      hit.start.page < hit.end.page && await selected(hit) == phrase,
      'Cross-page match',
    );
    final a = await layout.text(await layout.page(hit.start.page));
    final b = await layout.text(await layout.page(hit.end.page));
    final from = center(
      a.clusters.firstWhere((c) => c.start == hit.start.offset).boxes.first,
    );
    final to = center(
      b.clusters.firstWhere((c) => c.end == hit.end.offset).boxes.last,
    );
    final drag = b.drag(to, a, from)!;
    check(
      await selected(drag) == phrase &&
          await selected(a.drag(from, b, to)!) == phrase,
      'Drag endpoints',
    );
    final range = await session.captureRange(hit);
    final dragged = await session.captureRange(drag);
    final json = jsonEncode([range, dragged]);
    if (!saved.existsSync()) saved.writeAsStringSync(json);
    check(saved.readAsStringSync() == json, 'Unstable anchors after reopen');
    final part = await hit.fragment(hit.start.page);
    final first = part.boxes.first;
    final region = PageRect(
      first.left + .25,
      first.top + .25,
      first.right,
      first.bottom,
    );
    final zoom = await session.render(
      a.page,
      width: 60,
      height: 72,
      source: region,
    );
    final visible = part.visibleBoxes(zoom.region);
    check(
      visible.isNotEmpty && ink(zoom.bytes, 60, visible.first),
      'Clipped highlight missed ink',
    );
    print(
      'EPUB $version pages=${layout.pageCount} outline=${entries.length} selection=${hit.start.page}–${hit.end.page}',
    );
  } finally {
    await session.close();
  }
  chart(retained.bytes, 12, 0, 0, 12, 8);
}

Future<void> restore(
  DocumentEngine engine,
  String path,
  int version,
  File saved,
) async {
  final ranges = (jsonDecode(saved.readAsStringSync()) as List)
      .map(DocumentRange.fromJson)
      .toList();
  final s = await DocumentSession.open(
    engine,
    path,
    documentKey: 'atlas-$version',
  );
  try {
    final counts = <int>[];
    for (final options in [
      standard,
      ReflowLayout(width: 285, height: 450, fontSize: 28),
      standard,
    ]) {
      final layout = await s.layout(options);
      counts.add(layout.pageCount);
      for (final range in ranges) {
        final selection = await layout.resolveRange(range);
        check(
          await selected(selection) == phrase,
          'Restored selection drifted',
        );
        final fragment = await selection.fragment(selection.start.page);
        final raster = await s.render(
          await layout.page(selection.start.page),
          width: options.width,
          height: options.height,
        );
        check(
          ink(raster.bytes, raster.width, fragment.boxes.first),
          'Restored highlight missed ink',
        );
      }
    }
    check(
      counts.first != counts[1] && counts.last == counts.first,
      'Layout rollback drift',
    );
    print('Reflow pages=$counts');
  } finally {
    await s.close();
  }
}

Future<void> verify(
  DocumentEngine primary,
  DocumentEngine alternate,
  String root,
  Directory output,
) async {
  for (final name in ['malformed', 'oversized', 'damaged-cover']) {
    try {
      final bad = await DocumentSession.open(
        primary,
        '$root/$name.epub',
        documentKey: 'bad',
      );
      await bad.close();
      throw StateError('Invalid input accepted');
    } on DocumentException catch (e) {
      check(
        e.failure == DocumentFailure.malformed,
        'Invalid input misclassified',
      );
    }
  }
  final bare = await DocumentSession.open(
    primary,
    '$root/bare.epub',
    documentKey: 'minimal',
  );
  try {
    check(
      await bare.cover(maxWidth: 24, maxHeight: 16) == null,
      'Unexpected cover',
    );
    final l = await bare.layout(standard);
    check(
      (await l.outline()).entries.isEmpty &&
          (await l.links(await l.page(0))).links.isEmpty,
      'Invented navigation',
    );
  } finally {
    await bare.close();
  }
  for (final version in [2, 3]) {
    final path = '$root/features-v$version.epub';
    final file = File('${output.path}/ranges-$version.json');
    final reopening = file.existsSync();
    await inspectBook(primary, path, version, file);
    if (reopening) {
      await restore(alternate, path, version, file);
      await restore(primary, path, version, file);
    }
  }
}

Future<void> stress(DocumentEngine engine, String root) async {
  final timer = Stopwatch()..start();
  final rss = <int>[];
  for (var i = 0; i < 15; i++) {
    final s = await DocumentSession.open(
      engine,
      '$root/features-v3.epub',
      documentKey: 'cycles',
    );
    try {
      final layout = await s.layout(standard);
      final result = await find(layout, 'North marker');
      final text = await layout.text(
        await layout.page(result.range.start.page),
      );
      final selection = text.select(0, text, 12)!;
      final range = await s.captureRange(selection);
      final restored = await layout.resolveRange(range);
      check(await selected(restored) == 'North marker', 'Cycle range');
      final raster = await s.render(text.page, width: 360, height: 450);
      check(
        ink(raster.bytes, 360, text.clusters.first.boxes.first),
        'Cycle render',
      );
    } finally {
      await s.close();
    }
    if (i % 5 == 4) rss.add(ProcessInfo.currentRss);
  }
  print(
    'feature_cycles=15 mean_us=${timer.elapsedMicroseconds ~/ 15} rss_every_5=$rss peak=${ProcessInfo.maxRss}',
  );
}

Future<void> main(List<String> args) async {
  final [library, root, dest] = args;
  final primary = CreEngine(
    libraryPath: library,
    fontPath: '$root/Roboto-Regular.ttf',
    fallbackPath: '$root/DejaVuSans.ttf',
    fallbackFace: 'DejaVu Sans',
  );
  final alternate = CreEngine(
    libraryPath: library,
    fontPath: '$root/DejaVuSans.ttf',
    fontFace: 'DejaVu Sans',
    lineSpacing: 125,
  );
  final output = Directory(dest)..createSync(recursive: true);
  final again = File('$dest/ranges-3.json').existsSync();
  await verify(primary, alternate, root, output);
  if (again) await stress(primary, root);
}
