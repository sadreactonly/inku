import 'dart:convert';
import 'dart:io';

import 'files.dart';

typedef Values = Map<String, Object?>;

Object? copyValue(Object? value, [Set<Object>? ancestors]) {
  if (value == null ||
      value is String ||
      value is bool ||
      value is int ||
      value is double && value.isFinite)
    return value;
  final path = ancestors ?? Set<Object>.identity();
  if (!path.add(value)) throw ArgumentError('Cyclic JSON value');
  try {
    if (value is List) return [for (final item in value) copyValue(item, path)];
    if (value is Map) {
      final result = <String, Object?>{};
      for (final entry in value.entries) {
        final key = entry.key;
        if (key is! String) throw ArgumentError('Expected string keys');
        result[key] = copyValue(entry.value, path);
      }
      return result;
    }
    throw ArgumentError('Expected a finite JSON value');
  } finally {
    path.remove(value);
  }
}

bool sameValue(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!sameValue(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Values && b is Values) {
    return a.length == b.length &&
        a.keys.every((k) => b.containsKey(k) && sameValue(a[k], b[k]));
  }
  return a.runtimeType == b.runtimeType && a == b;
}

Future<Values?> readValues(File file) async {
  await rejectLink(file);
  final String text;
  try {
    text = utf8.decode(await file.readAsBytes());
  } on PathNotFoundException {
    return null;
  }
  final data = jsonDecode(text);
  if (data is! Values || data['version'] is! int) {
    throw const FormatException('Invalid storage envelope');
  }
  if (data['version'] != 1) throw UnsupportedError('Unknown storage version');
  final values = data['values'];
  if (values is! Values) throw const FormatException('Expected a values map');
  try {
    return copyValue(values) as Values;
  } on ArgumentError {
    throw const FormatException('Invalid stored value');
  }
}

Future<void> writeValues(File file, Values values) => replaceFile(
  file,
  utf8.encode(jsonEncode({'version': 1, 'values': values})),
);
