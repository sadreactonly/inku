import 'dart:typed_data';
import 'dart:io';

mixin ShelfData {
  static const epub = bool.fromEnvironment('EPUB_BENCH');
  static const width = epub ? 144 : 96, height = epub ? 192 : 128;
  static final books = epub
      ? File('books.tsv').readAsLinesSync().map((line) {
          final parts = line.split('\t');
          return (parts.first, parts.last);
        }).toList()
      : _samples;
  static const _samples = [
    ('North Light', 'M. Vale'),
    ('The Crossing', 'O. Park'),
    ('After Rain', 'I. Stone'),
    ('Night Ferry', 'A. Reed'),
    ('Field Notes', 'S. Rowan'),
    ('Low Tide', 'J. Birch'),
    ('Still Water', 'K. Moss'),
    ('The Island', 'D. Lake'),
    ('East Wind', 'N. Hill'),
    ('Blue Hour', 'T. Page'),
    ('Sea Glass', 'B. Cole'),
    ('Wild Coast', 'G. Dale'),
  ];
  // Reuse small grayscale thumbnails across rebuilds.
  late final _source = File('covers.y8').readAsBytesSync();
  final covers = <int, Uint8List>{};
  Uint8List cover(int i) => covers.putIfAbsent(i, () {
    if (epub) {
      final length = width * height;
      return Uint8List.sublistView(_source, i * length, (i + 1) * length);
    }
    final data = Uint8List(96 * 128);
    for (int y = 0; y < 128; y++) {
      for (int x = 0; x < 96; x++) {
        final dx = x - 25 - i * 13 % 48, dy = y - 32 - i * 7 % 24;
        final ridge = 55 + (x - 20 - i * 19 % 60).abs() ~/ 2;
        int gray = 216 - i % 4 * 32;
        if (dx * dx + dy * dy < 324) gray = 255;
        if (y > ridge) gray = 72;
        if (y > 108 - (x + i * 7) % 120 ~/ 3) gray = 24;
        if (y > 112 && y % 4 == 0) gray = 128;
        data[y * 96 + x] = gray;
      }
    }
    return data;
  });
}
