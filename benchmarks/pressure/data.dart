import 'dart:io';
import 'dart:typed_data';

const perPage = 9;

class Library<T extends Object> {
  final file = File('covers.bin').openSync();
  final items = File(
    'books.tsv',
  ).readAsLinesSync().map((line) => line.split('\t')).toList();
  final cache = <int, T>{};
  final void Function(T)? release;
  Library({this.release}) {
    if (items.length != 252) throw StateError('Expected 252 covers');
  }
  // Decoding finishes before the next read. Keep compressed input out of the LRU.
  late final _scratch = Uint8List(
    items.map((row) => int.parse(row[1])).reduce((a, b) => a > b ? a : b),
  );
  Uint8List read(int i) {
    file.setPositionSync(int.parse(items[i][0]));
    final size = int.parse(items[i][1]);
    if (const bool.fromEnvironment('MEMORY_PRESSURE')) {
      if (file.readIntoSync(_scratch, 0, size) != size)
        throw StateError('Truncated JPEG');
      return Uint8List.sublistView(_scratch, 0, size);
    }
    final bytes = file.readSync(size);
    if (bytes.length != size) throw StateError('Truncated JPEG');
    return bytes;
  }

  Future<void> load(int page, Future<T> Function(Uint8List) decode) async {
    final timer = Stopwatch()..start();
    int misses = 0, evicted = 0;
    for (int i = page * perPage; i < (page + 1) * perPage; i++) {
      final old = cache.remove(i);
      if (old != null) {
        cache[i] = old;
        continue;
      }
      if (cache.length == 18) {
        final removed = cache.remove(cache.keys.first)!;
        release?.call(removed);
        evicted++;
      }
      cache[i] = await decode(read(i));
      misses++;
    }
    print(
      'load page=$page decoded=$misses evicted=$evicted us=${timer.elapsedMicroseconds}',
    );
  }

  String title(int i) => '${i + 1}. ${items[i][2]}';
  String author(int i) => items[i][3];
}
