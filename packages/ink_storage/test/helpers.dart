import 'dart:async';
import 'dart:io';
import 'package:ink_storage/src/files.dart';
import 'package:test/test.dart';

Directory temporaryRoot() {
  final root = Directory.systemTemp.createTempSync('ink-storage-');
  addTearDown(() => root.delete(recursive: true));
  return root;
}

Future<void> blockRename(Future<void> Function() action) => runZoned(
  action,
  zoneValues: {
    beforeRename: () =>
        throw const FileSystemException('Injected rename failure'),
  },
);

final ioFailure = throwsA(isA<FileSystemException>());

final validKeys = ['a', 'A', '../outside', '/', '\uFEFF', '😀' * 25];
final invalidKeys = ['', 'x' * 101, '😀' * 26, '\ud800'];
