import 'dart:io';
import 'dart:typed_data';

import 'package:ink_storage/ink_storage.dart';

Future<void> main() async {
  final root = await Directory.systemTemp.createTemp('ink-example-');
  try {
    final settings = File('${root.path}/settings.json');
    final positions = Directory('${root.path}/positions');
    Future<InkCache> thumbnails() => InkCache.open(
      Directory('${root.path}/thumbnails'),
      maxBytes: 1024,
      maxEntries: 1,
    );

    final prefs = await InkPreferences.open(settings);
    await prefs.replaceAll({'fontSize': 24, 'theme': 'paper'});
    final books = await InkStore.open(positions);
    await books.put('book/1', {'chapter': 3, 'offset': 42});
    final cache = await thumbnails();
    await cache.put('book/1', Uint8List.fromList([0, 128, 255]));

    final reopened = await thumbnails();
    final image = await reopened.get('book/1');
    if (image == null ||
        image.length != 3 ||
        image[0] != 0 ||
        image[1] != 128 ||
        image[2] != 255) {
      throw StateError('Thumbnail did not survive reopen');
    }
    await reopened.put('book/2', Uint8List(3));
    final saved = await InkPreferences.open(settings);
    final record = await (await InkStore.open(positions)).get('book/1');
    if (await reopened.get('book/1') != null ||
        saved.get('fontSize') != 24 ||
        saved.get('theme') != 'paper' ||
        record?['chapter'] != 3 ||
        record?['offset'] != 42) {
      throw StateError('Expected only the first thumbnail to be evicted');
    }
    print('Settings and reading position survived thumbnail eviction.');
  } finally {
    await root.delete(recursive: true);
  }
}
