import 'dart:io';
import 'dart:typed_data';

import 'entries.dart';
import 'files.dart';

/// Disposable disk cache. Reads refresh recency only for this session.
final class InkCache {
  InkCache._(this._root, this._maxBytes, this._maxEntries);

  final Directory _root;
  final int _maxBytes;
  final int _maxEntries;
  final _queue = SerialQueue();
  // Insertion order runs from least to most recently used.
  final _sizes = <String, int>{};
  int _bytes = 0;

  int _committedBytes = 0;
  int _committedCount = 0;
  int get sizeBytes => _committedBytes;
  int get entryCount => _committedCount;

  void _publish() {
    _committedBytes = _bytes;
    _committedCount = _sizes.length;
  }

  static Future<InkCache> open(
    Directory directory, {
    required int maxBytes,
    required int maxEntries,
  }) async {
    if (maxBytes <= 0 || maxEntries <= 0)
      throw ArgumentError('Limits must be positive');
    await prepare(directory);
    final cache = InkCache._(directory, maxBytes, maxEntries);
    await cache._scan();
    await cache._trim();
    cache._publish();
    return cache;
  }

  File _file(String key) => Entries.cache.file(_root, key);

  Future<void> _scan() async {
    final entries = <({String key, DateTime modified, int size})>[];
    await for (final (key, file) in Entries.cache.list(_root)) {
      try {
        entries.add((
          key: key,
          modified: await file.lastModified(),
          size: await file.length(),
        ));
      } on PathNotFoundException {
        continue;
      }
    }
    // Recovery must preserve hits that were never written to disk.
    final previous = _sizes.keys.toList().asMap().map(
      (i, key) => MapEntry(key, i),
    );
    entries.sort((a, b) {
      final rank = (previous[a.key] ?? previous.length).compareTo(
        previous[b.key] ?? previous.length,
      );
      if (rank != 0) return rank;
      final order = a.modified.compareTo(b.modified);
      return order == 0 ? a.key.compareTo(b.key) : order;
    });
    _sizes.clear();
    _bytes = 0;
    for (final entry in entries) {
      _touch(entry.key, entry.size);
    }
  }

  void _forget(String key) {
    _bytes -= _sizes.remove(key) ?? 0;
  }

  void _touch(String key, int size) {
    _forget(key);
    _sizes[key] = size;
    _bytes += size;
  }

  Future<void> _delete(String key) async {
    await deleteEntry(_file(key));
    _forget(key);
  }

  Future<void> _trim() async {
    while (_bytes > _maxBytes || _sizes.length > _maxEntries) {
      await _delete(_sizes.keys.first);
    }
  }

  Future<T> _run<T>(Future<T> Function() action) => _queue.run(() async {
    try {
      return await action();
    } on FileSystemException {
      // A partial clear or eviction may have changed several files.
      try {
        await _scan();
      } on FileSystemException {
        // Keep the original error if the directory itself is inaccessible.
      }
      rethrow;
    } finally {
      _publish();
    }
  });

  Future<Uint8List?> get(String key) => _run(() async {
    final file = _file(key);
    await rejectLink(file);
    if (!_sizes.containsKey(key)) return null;
    try {
      if (await file.length() > _maxBytes) {
        await _delete(key);
        return null;
      }
      final bytes = await file.readAsBytes();
      _touch(key, bytes.length);
      await _trim();
      return bytes;
    } on PathNotFoundException {
      _forget(key);
      return null;
    }
  });

  Future<void> put(String key, Uint8List bytes) async {
    final file = _file(key);
    if (bytes.length > _maxBytes)
      throw ArgumentError('Entry exceeds byte limit');
    final copy = Uint8List.fromList(bytes);
    return _run(() async {
      await rejectLink(file);
      await _trim();
      await replaceFile(file, copy);
      _touch(key, copy.length);
      await _trim();
    });
  }

  Future<void> remove(String key) => _run(() => _delete(key));

  /// Delete indexed cache files only, leaving the directory in place.
  Future<void> clear() => _run(() async {
    while (_sizes.isNotEmpty) {
      await _delete(_sizes.keys.first);
    }
  });
}
