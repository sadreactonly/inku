// Run against the generated fixture with the test bridge. Each invocation
// restores the original page-start anchor in a fresh Dart process.
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:ink_cre/ink_cre.dart';
import 'package:ink_documents/ink_documents.dart';

bool contains(String library, int page, String marker) {
  final inspect = DynamicLibrary.open(File(library).absolute.path)
      .lookupFunction<
        Int32 Function(Int32, Pointer<Utf8>),
        int Function(int, Pointer<Utf8>)
      >('cre_test_contains');
  return using(
    (arena) => inspect(page, marker.toNativeUtf8(allocator: arena)) == 1,
  );
}

void check(bool condition, String message) {
  if (!condition) throw StateError(message);
}

Future<void> main(List<String> args) async {
  final [library, font, book, output] = args;
  final engine = CreEngine(libraryPath: library, fontPath: font);
  final saved = File('$output/location.json');
  final original = DocumentLocation.fromJson(
    jsonDecode(saved.readAsStringSync()),
  );
  final timer = Stopwatch()..start();
  final session = await DocumentSession.open(
    engine,
    book,
    documentKey: 'journal',
  );
  try {
    int? initial;
    int? count;
    for (final (width, size) in [(480, 22), (480, 30), (360, 30), (480, 22)]) {
      final layout = await session.layout(
        ReflowLayout(width: width, height: 610, fontSize: size.toDouble()),
      );
      final page = await layout.resolve(original);
      final bytes = (await session.render(
        page,
        width: width,
        height: 610,
      )).bytes;
      final elapsed = timer.elapsedMicroseconds;
      check(
        contains(library, page.index, 'Harbour048'),
        'lost the bookmarked passage',
      );
      check(bytes.contains(0) && bytes.contains(255), 'blank raster');
      initial ??= page.index;
      count ??= layout.pageCount;
      if (size == 22) {
        check(
          page.index == initial && layout.pageCount == count,
          'anchor drifted',
        );
      } else {
        check(
          page.index != initial && layout.pageCount != count,
          'no pagination change',
        );
      }
      print(
        'width=$width font=$size page=${page.index}/${layout.pageCount} bytes=${bytes.length} us=$elapsed',
      );
      timer.reset();
    }
  } finally {
    await session.close();
  }
  final resources = DynamicLibrary.open(
    File(library).absolute.path,
  ).lookupFunction<Int32 Function(Int32), int Function(int)>('cre_test_count');
  final rss = <int>[];
  final turns = <int>[];
  for (var i = 0; i < 30; i++) {
    final s = await DocumentSession.open(engine, book, documentKey: 'journal');
    try {
      final l = await s.layout(
        ReflowLayout(width: 480, height: 610, fontSize: 22),
      );
      for (var j = 0; j < 4; j++) {
        timer.reset();
        final bytes = (await s.render(
          await l.page(j),
          width: 480,
          height: 610,
        )).bytes;
        if (j > 0) turns.add(timer.elapsedMicroseconds);
        check(bytes.length == 480 * 610, 'wrong size');
      }
    } finally {
      await s.close();
    }
    check(resources(-1) == 0, 'Outstanding native book or query allocation');
    if ((i + 1) % 5 == 0) rss.add(ProcessInfo.currentRss);
  }
  turns.sort();
  print(
    'turns=${turns.length} median_us=${turns[turns.length ~/ 2]} rss_bytes_every_5_cycles=$rss peak=${ProcessInfo.maxRss} outstanding=${resources(-1)}',
  );
}
