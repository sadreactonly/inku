import 'dart:io';
import 'dart:typed_data';
import 'package:ink_storage/ink_storage.dart';
import 'package:test/test.dart';
import 'helpers.dart';

void main() {
  late Directory root;
  late InkCache cache;
  Future<InkCache> open({int bytes = 5, int count = 3}) =>
      InkCache.open(root, maxBytes: bytes, maxEntries: count);
  Uint8List data(int n) => Uint8List(n);
  void check(int count, int size) {
    final files = root
        .listSync(followLinks: false)
        .whereType<File>()
        .where((f) => f.path.endsWith('.bin'))
        .toList();
    expect(cache.entryCount, count);
    expect(cache.sizeBytes, size);
    expect(files.length, count);
    expect(files.fold<int>(0, (n, f) => n + f.lengthSync()), size);
  }

  setUp(() async {
    root = Directory('${temporaryRoot().path}/cache');
    cache = await open();
  });

  test(
    'validates limits and keys, persists detached bytes in isolated roots',
    () async {
      await expectLater(open(bytes: 0), throwsArgumentError);
      await expectLater(open(count: -1), throwsArgumentError);
      await expectLater(
        InkCache.open(Directory('relative'), maxBytes: 1, maxEntries: 1),
        throwsArgumentError,
      );
      for (final key in invalidKeys) {
        await expectLater(cache.put(key, data(1)), throwsArgumentError);
      }
      check(0, 0);
      cache = await open(bytes: 20, count: 10);
      for (final key in validKeys) {
        final input = Uint8List.fromList([255, key.length]);
        final put = cache.put(key, input);
        input[0] = 0;
        final read = cache.get(key);
        await put;
        (await read)![0] = 1;
      }
      cache = await open(bytes: 20, count: 10);
      for (final key in validKeys) {
        expect(await cache.get(key), [255, key.length]);
      }
      check(6, 12);
      expect(root.parent.listSync(), hasLength(1));
      expect(
        (await InkCache.open(
          root.parent,
          maxBytes: 1,
          maxEntries: 1,
        )).entryCount,
        0,
      );
    },
  );

  test(
    'hits change eviction order without disk writes, replacements adjust size',
    () async {
      await cache.put('a', data(2));
      final a = root.listSync().single as File;
      a.setLastModifiedSync(DateTime.utc(2001));
      final stamp = a.lastModifiedSync();
      await cache.put('b', data(3));
      await cache.get('a');
      expect(a.lastModifiedSync(), stamp);
      await cache.put('c', data(1));
      expect(await cache.get('b'), isNull);
      check(2, 3);
      await cache.put('a', data(4));
      check(2, 5);
      await cache.put('a', data(1));
      check(2, 2);
      await expectLater(cache.put('a', data(6)), throwsArgumentError);
      await expectLater(blockRename(() => cache.put('a', data(3))), ioFailure);
      expect(await cache.get('a'), [0]);
      check(2, 2);
      await cache.remove('a');
      await cache.remove('a');
      check(1, 1);
    },
  );

  test(
    'zero-length entries count and reopening resolves ties by key',
    () async {
      for (final key in ['d', 'c', 'b', 'a']) {
        await cache.put(key, data(0));
      }
      expect(await cache.get('d'), isNull);
      check(3, 0);
      for (final file in root.listSync().whereType<File>()) {
        file.setLastModifiedSync(DateTime.utc(2000));
      }
      cache = await open(count: 2);
      expect(await cache.get('a'), isNull);
      check(2, 0);
      await cache.put('b', data(3));
      await cache.put('c', data(2));
      cache = await open(bytes: 1, count: 1);
      check(0, 0);
    },
  );

  test('missing or oversized files are discarded before reading', () async {
    await cache.put('a', data(1));
    root.listSync().single.deleteSync();
    expect(await cache.get('a'), isNull);
    check(0, 0);
    await cache.put('b', data(1));
    (root.listSync().single as File).writeAsBytesSync(data(6));
    expect(await cache.get('b'), isNull);
    check(0, 0);
  });

  test(
    'partial eviction reconciles counters and protects links and unrelated files',
    () async {
      final outside = File('${root.parent.path}/outside')
        ..writeAsStringSync('safe');
      final other = File('${root.path}/cache-61.bin.tmp-x')..createSync();
      await cache.put('a', data(1));
      await cache.put('b', data(1));
      File('${root.path}/cache-62.bin').deleteSync();
      final link = Link('${root.path}/cache-62.bin')..createSync(outside.path);
      await expectLater(cache.put('c', data(5)), ioFailure);
      check(1, 5);
      await expectLater(cache.get('b'), ioFailure);
      await expectLater(cache.put('b', data(1)), ioFailure);
      await expectLater(cache.remove('b'), ioFailure);
      await cache.clear();
      check(0, 0);
      expect(link.existsSync(), isTrue);
      expect(other.existsSync(), isTrue);
      expect(outside.readAsStringSync(), 'safe');
    },
  );

  test('failed replacement preserves in-session recency', () async {
    cache = await open(count: 2);
    await cache.put('a', data(1));
    final a = root.listSync().single as File;
    a.setLastModifiedSync(DateTime.utc(2000));
    await cache.put('b', data(1));
    await cache.get('a');
    await expectLater(blockRename(() => cache.put('c', data(1))), ioFailure);
    await cache.put('c', data(1));
    expect(await cache.get('a'), [0]);
    expect(await cache.get('b'), isNull);
    check(2, 2);
  });

  test('reopen trims by oldest timestamp before comparing keys', () async {
    await cache.put('a', data(1));
    await cache.put('b', data(2));
    File('${root.path}/cache-62.bin').setLastModifiedSync(DateTime.utc(2000));
    cache = await open(count: 1);
    expect(await cache.get('b'), isNull);
    check(1, 1);
  });
}
