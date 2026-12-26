import 'dart:io';
import 'package:ink_storage/ink_storage.dart';
import 'package:test/test.dart';
import 'helpers.dart';

void main() {
  late Directory root;
  late InkStore store;
  setUp(() async {
    root = Directory('${temporaryRoot().path}/records');
    store = await InkStore.open(root);
  });

  test('queued reads and updates use detached records', () async {
    final input = [1];
    final put = store.put('a', {'list': input});
    input.clear();
    final read = store.get('a');
    final update = store.put('a', {
      'x': [2],
    });
    await put;
    expect(await read, {
      'list': [1],
    });
    await update;
    ((await store.get('a'))!['x'] as List).clear();
    await blockRename(
      () => store.put('a', {
        'x': [2],
      }),
    );
    await expectLater(blockRename(() => store.put('a', {})), ioFailure);
    expect(root.listSync(), hasLength(1));
    expect(await store.get('a'), {
      'x': [2],
    });
    await store.put('a', {'y': true});
    expect(await (await InkStore.open(root)).get('a'), {'y': true});
    await store.remove('a');
    await store.remove('a');
    expect(await store.get('a'), isNull);
  });

  test('opaque keys, isolated roots and sorted enumeration', () async {
    await expectLater(
      InkStore.open(Directory('relative')),
      throwsArgumentError,
    );
    for (final id in invalidKeys) {
      await expectLater(store.put(id, {}), throwsArgumentError);
    }
    await expectLater(store.put('a', {'x': Object()}), throwsArgumentError);
    expect(root.listSync(), isEmpty);
    for (final id in validKeys) {
      await store.put(id, {'id': id});
    }
    File('${root.path}/record-ff.json').createSync();
    File('${root.path}/record-61.json.tmp-1').createSync();
    expect(await (await InkStore.open(root)).ids(), [...validKeys]..sort());
    for (final id in validKeys) {
      expect(await store.get(id), {'id': id});
    }
    expect(root.parent.listSync(), hasLength(1));
    expect(await (await InkStore.open(root.parent)).ids(), isEmpty);
  });

  test(
    'corrupt and future records are isolated until explicitly removed',
    () async {
      await store.put('broken', {});
      final file = root.listSync().single as File;
      for (final text in ['{', '{"version":2}']) {
        file.writeAsStringSync(text);
        final failure = text.length == 1
            ? throwsFormatException
            : throwsUnsupportedError;
        await expectLater(store.put('broken', {}), failure);
        await expectLater(store.get('broken'), failure);
        await store.put('ok', {'n': text.length});
        expect(await store.ids(), ['broken', 'ok']);
        expect(await store.get('ok'), {'n': text.length});
        expect(file.readAsStringSync(), text);
      }
      await store.remove('broken');
      expect(await store.ids(), ['ok']);
    },
  );

  test('entry links are ignored and never followed or replaced', () async {
    final outside = File('${root.parent.path}/outside')
      ..writeAsStringSync('safe');
    final link = Link('${root.path}/record-61.json')..createSync(outside.path);
    expect(await store.ids(), isEmpty);
    await expectLater(store.get('a'), ioFailure);
    await expectLater(store.put('a', {}), ioFailure);
    await expectLater(store.remove('a'), ioFailure);
    expect(link.existsSync(), isTrue);
    expect(outside.readAsStringSync(), 'safe');
  });

  test('updating a record leaves other valid records untouched', () async {
    await store.put('one', {'x': 1});
    final file = root.listSync().single as File;
    file.setLastModifiedSync(DateTime.utc(2000));
    final stamp = file.lastModifiedSync();
    await store.put('two', {'x': 2});
    await store.put('two', {'x': 3});
    expect(file.lastModifiedSync(), stamp);
    expect(await store.get('one'), {'x': 1});
  });
}
