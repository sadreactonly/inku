import 'dart:convert';
import 'dart:io';

import 'files.dart';

enum Entries {
  records('record-', '.json'),
  cache('cache-', '.bin');

  const Entries(this.prefix, this.suffix);
  final String prefix;
  final String suffix;

  File file(Directory root, String key) {
    if (key.isEmpty || key.length > 100)
      throw ArgumentError('Invalid key length');
    final bytes = utf8.encode(key);
    if (bytes.length > 100 || utf8.decode([0, ...bytes]).substring(1) != key) {
      throw ArgumentError('Expected 1–100 bytes of Unicode');
    }
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return File('${root.path}/$prefix$hex$suffix');
  }

  Stream<(String, File)> list(Directory root) async* {
    await for (final entry in root.list(followLinks: false)) {
      if (entry is! File) continue;
      final name = entry.uri.pathSegments.last;
      if (!name.startsWith(prefix) || !name.endsWith(suffix)) continue;
      final hex = name.substring(prefix.length, name.length - suffix.length);
      if (hex.isEmpty ||
          hex.length > 200 ||
          hex.length.isOdd ||
          hex.contains(RegExp('[^a-f0-9]')))
        continue;
      try {
        // Prefix a byte so a leading U+FEFF in the key survives UTF-8 decoding.
        final key = utf8
            .decode([
              0,
              for (var i = 0; i < hex.length; i += 2)
                int.parse(hex.substring(i, i + 2), radix: 16),
            ])
            .substring(1);
        yield (key, entry);
      } on FormatException {
        continue;
      }
    }
  }
}

Future<void> prepare(Directory root) async {
  requireAbsolute(root);
  await root.create(recursive: true);
}

Future<void> deleteEntry(File file) async {
  await rejectLink(file);
  try {
    await file.delete();
  } on PathNotFoundException {
    // Already absent.
  }
}
