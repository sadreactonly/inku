import 'dart:io';
import 'dart:convert';
import 'package:ink_storage/ink_storage.dart';
import 'package:test/test.dart';
import 'helpers.dart';

void main() {
  late File file;
  late InkPreferences prefs;
  setUp(() async {
    file = File('${temporaryRoot().path}/settings/data.json');
    prefs = await InkPreferences.open(file);
  });

  test('lazy creation, detached snapshots, null, removal and clear', () async {
    await expectLater(
      InkPreferences.open(File('relative')),
      throwsArgumentError,
    );
    expect(file.parent.existsSync(), isFalse);
    final input = [
      {'name': 'Čaj 🌱'},
    ];
    final save = prefs.replaceAll({'a/b': input, 'n': null});
    input.clear();
    await save;
    (prefs.get('a/b') as List).clear();
    (prefs.snapshot()['a/b'] as List).clear();
    expect(prefs.get('a/b'), [
      {'name': 'Čaj 🌱'},
    ]);
    final loaded = await InkPreferences.open(file);
    expect(loaded.snapshot(), prefs.snapshot());
    expect(loaded.containsKey('n'), isTrue);
    expect(loaded.get('n'), isNull);
    await loaded.remove('n');
    expect((await InkPreferences.open(file)).containsKey('n'), isFalse);
    await loaded.replaceAll({});
    expect((await InkPreferences.open(file)).snapshot(), isEmpty);
  });

  test('queued edits preserve unrelated keys and types', () async {
    final list = [1];
    final first = prefs.set('x', list);
    list.clear();
    final second = prefs.set('y', true);
    final third = prefs.set('x', [2]);
    expect(prefs.snapshot(), isEmpty);
    await Future.wait([first, second, third]);
    expect(prefs.snapshot(), {
      'x': [2],
      'y': true,
    });
    await blockRename(
      () => prefs.replaceAll({
        'y': true,
        'x': [2],
      }),
    );
    await blockRename(() => prefs.remove('missing'));
    await prefs.set('x', [2.0]);
    expect(
      ((await InkPreferences.open(file)).get('x') as List).single,
      isA<double>(),
    );
    final other = await InkPreferences.open(File('${file.path}.other'));
    expect(other.snapshot(), isEmpty);
  });

  test('rejects invalid inputs before writing', () async {
    final cycle = <Object?>[];
    cycle.add(cycle);
    for (final v in [
      cycle,
      double.nan,
      double.infinity,
      {1: 'bad'},
      Object(),
    ]) {
      await expectLater(prefs.set('bad', v), throwsArgumentError);
    }
    expect(file.existsSync(), isFalse);
  });

  test('invalid files remain untouched', () async {
    await file.parent.create();
    await expectLater(InkPreferences.open(File(file.parent.path)), ioFailure);
    for (final bytes in [
      <int>[],
      [255],
      for (final text in [
        '{',
        '[]',
        '{}',
        '{"version":1,"values":[]}',
        '{"version":1,"values":{"x":1e999}}',
      ])
        utf8.encode(text),
    ]) {
      await file.writeAsBytes(bytes);
      await expectLater(InkPreferences.open(file), throwsFormatException);
      expect(await file.readAsBytes(), bytes);
    }
    await file.writeAsString('{"version":2}');
    await expectLater(InkPreferences.open(file), throwsUnsupportedError);
    expect(await file.readAsString(), '{"version":2}');
  });

  test('failed commit preserves disk and memory and releases queue', () async {
    await prefs.set('x', 1);
    final original = file.readAsBytesSync();
    await expectLater(blockRename(() => prefs.set('x', 2)), ioFailure);
    expect(file.readAsBytesSync(), original);
    expect(file.parent.listSync(), hasLength(1));
    expect(prefs.get('x'), 1);
    await prefs.set('x', 3);
    expect((await InkPreferences.open(file)).get('x'), 3);
  });
}
