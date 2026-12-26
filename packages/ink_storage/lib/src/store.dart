import 'dart:io';

import 'codec.dart';
import 'entries.dart';
import 'files.dart';

/// One directory of independently replaceable JSON records.
final class InkStore {
  InkStore._(this._root);
  final Directory _root;
  final _queue = SerialQueue();

  static Future<InkStore> open(Directory directory) async {
    await prepare(directory);
    return InkStore._(directory);
  }

  File _file(String id) => Entries.records.file(_root, id);

  Future<Map<String, Object?>?> get(String id) =>
      _queue.run(() => readValues(_file(id)));

  Future<void> put(String id, Map<String, Object?> record) async {
    final file = _file(id);
    final copy = copyValue(record) as Values;
    return _queue.run(() async {
      if (!sameValue(await readValues(file), copy))
        await writeValues(file, copy);
    });
  }

  /// Explicit deletion also works for damaged or unsupported records.
  Future<void> remove(String id) => _queue.run(() => deleteEntry(_file(id)));

  Future<List<String>> ids() => _queue.run(() async {
    final keys = [
      await for (final (key, _) in Entries.records.list(_root)) key,
    ];
    return keys..sort();
  });
}
