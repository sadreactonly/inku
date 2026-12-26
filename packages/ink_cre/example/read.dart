import 'dart:convert';
import 'dart:io';

import 'package:ink_cre/ink_cre.dart';
import 'package:ink_documents/ink_documents.dart';

Future<void> main(List<String> args) async {
  if (args.length != 8) {
    stderr.writeln(
      'Usage: read LIBRARY FONT EPUB OUTPUT WIDTH HEIGHT FONT_SIZE DOCUMENT_KEY',
    );
    exitCode = 2;
    return;
  }
  final engine = CreEngine(libraryPath: args[0], fontPath: args[1]);
  await read(
    engine,
    args[2],
    Directory(args[3]),
    ReflowLayout(
      width: int.parse(args[4]),
      height: int.parse(args[5]),
      fontSize: double.parse(args[6]),
    ),
    args[7],
  );
}

Future<void> read(
  DocumentEngine engine,
  String path,
  Directory output,
  ReflowLayout options,
  String key,
) async {
  output.createSync(recursive: true);
  final bookmark = File('${output.path}/location.json');
  final session = await DocumentSession.open(engine, path, documentKey: key);
  try {
    final layout = await session.layout(options);
    final page = bookmark.existsSync()
        ? await layout.resolve(
            DocumentLocation.fromJson(jsonDecode(bookmark.readAsStringSync())),
          )
        : await layout.page(layout.pageCount * 3 ~/ 4);
    if (!bookmark.existsSync()) {
      bookmark.writeAsStringSync(jsonEncode(await session.capture(page)));
    }
    for (final index in [
      page.index,
      if (page.index + 1 < layout.pageCount) page.index + 1,
    ]) {
      final raster = await session.render(
        await layout.page(index),
        width: options.width,
        height: options.height,
      );
      final file = File(
        '${output.path}/page-$index.pgm',
      ).openSync(mode: FileMode.write);
      try {
        file.writeStringSync('P5\n${raster.width} ${raster.height}\n255\n');
        file.writeFromSync(raster.bytes);
      } finally {
        file.closeSync();
      }
      print(
        'page=$index count=${layout.pageCount} bytes=${raster.bytes.length}',
      );
    }
  } finally {
    await session.close();
  }
}
