import 'dart:io';
import 'package:ink_documents/ink_documents.dart';
import 'package:ink_mupdf/ink_mupdf.dart';

void check(bool ok, String scenario) {
  if (!ok) throw StateError('Failed PDF check: $scenario');
}

Future<void> main() async {
  final engine = MuPdfEngine(libraryPath: './libink_mupdf.so');
  final doc = await DocumentSession.open(
    engine,
    'Ink sample.pdf',
    documentKey: 'fixture',
  );
  try {
    final layout = await doc.layout(const FixedLayout());
    check(layout.pageCount == 2, 'count');
    final first = await layout.page(0);
    check(first.bounds.width == 200 && first.bounds.height == 300, 'portrait');
    final watch = Stopwatch()..start();
    final page = await doc.render(first, width: 400, height: 600);
    watch.stop();
    print('First render (400 x 600): ${watch.elapsedMicroseconds} us');
    check(
      page.bytes.length == 240000 &&
          page.bytes[4000 + 10] == 0 &&
          page.bytes[40000 + 100] == 255,
      'full raster',
    );
    final second = await layout.page(1);
    check(
      second.bounds.width == 320 && second.bounds.height == 160,
      'rotation',
    );
    final clip = await doc.render(
      second,
      width: 100,
      height: 40,
      source: PageRect(270, 0, 320, 20),
    );
    check(
      clip.bytes.length == 4000 &&
          clip.bytes.first == 255 &&
          (clip.bytes.last - 128).abs() <= 1,
      'cropped top right',
    );
    final rss = ProcessInfo.currentRss;
    for (var i = 0; i < 20; i++) {
      final raster = await doc.render(second, width: 640, height: 320);
      check((raster.bytes[300 * 640 + 10] - 191).abs() <= 1, 'bottom left');
    }
    print(
      '20 renders (640 x 320), RSS bytes: $rss -> ${ProcessInfo.currentRss}',
    );
  } finally {
    await doc.close();
  }
  try {
    final unexpected = await DocumentSession.open(
      engine,
      'other.txt',
      documentKey: 'text',
    );
    await unexpected.close();
    throw StateError('Non-PDF accepted');
  } on DocumentException catch (e) {
    check(e.failure == DocumentFailure.unsupported, 'non-PDF error');
  }
  print('Dart ARM PDF smoke passed');
}
