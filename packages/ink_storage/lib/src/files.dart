import 'dart:async';
import 'dart:io';
import 'dart:math';

final class SerialQueue {
  Future<void> _tail = Future.value();

  Future<T> run<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    // Return the error to this caller without poisoning subsequent work.
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }
}

void requireAbsolute(FileSystemEntity entry) {
  if (!entry.isAbsolute) throw ArgumentError('Expected an absolute path');
}

Future<void> rejectLink(File file) async {
  if (await FileSystemEntity.isLink(file.path)) {
    throw FileSystemException('Refusing symbolic link', file.path);
  }
}

// Scoped fault injection for testing the boundary between flush and rename.
final beforeRename = Object();

Future<void> replaceFile(File file, List<int> bytes) async {
  await file.parent.create(recursive: true);
  final temp = File(
    '${file.path}.tmp-${pid}-${Random.secure().nextInt(1 << 32)}',
  );
  await temp.create(exclusive: true);
  try {
    await temp.writeAsBytes(bytes, flush: true);
    final hook = Zone.current[beforeRename] as void Function()?;
    hook?.call();
    await rejectLink(file);
    await temp.rename(file.path);
  } catch (_) {
    try {
      await temp.delete();
    } on FileSystemException {
      // Preserve the original failure.
    }
    rethrow;
  }
}
