import 'dart:io';

import 'codec.dart';
import 'files.dart';

/// Small settings snapshot. Reads see the last successful commit.
final class InkPreferences {
  InkPreferences._(this._file, this._values);

  final File _file;
  Values _values;
  final _queue = SerialQueue();

  static Future<InkPreferences> open(File file) async {
    requireAbsolute(file);
    return InkPreferences._(file, await readValues(file) ?? {});
  }

  Object? get(String key) => copyValue(_values[key]);
  bool containsKey(String key) => _values.containsKey(key);
  Map<String, Object?> snapshot() => copyValue(_values) as Values;

  Future<void> set(String key, Object? value) async {
    final copy = copyValue(value);
    return _queue.run(() => _commit({..._values, key: copy}));
  }

  Future<void> remove(String key) =>
      _queue.run(() => _commit({..._values}..remove(key)));

  /// Replace the complete snapshot, including deletion of omitted keys.
  Future<void> replaceAll(Map<String, Object?> values) async {
    final copy = copyValue(values) as Values;
    return _queue.run(() => _commit(copy));
  }

  Future<void> _commit(Values next) async {
    if (sameValue(_values, next)) return;
    await writeValues(_file, next);
    _values = next;
  }
}
