part of '../ink_mupdf.dart';

enum _Operation {
  bounds(DocumentFailure.layout),
  render(DocumentFailure.rendering),
  metadata(DocumentFailure.malformed, query: 1, maxJson: 1024 * 1024),
  cover(DocumentFailure.rendering, query: 2),
  outline(DocumentFailure.malformed, query: 3, maxJson: 1024 * 1024),
  links(DocumentFailure.malformed, query: 4, maxJson: 256 * 1024),
  text(DocumentFailure.malformed, query: 5, maxJson: 512 * 1024),
  clusters(DocumentFailure.malformed, query: 6, maxJson: 8 * 1024 * 1024),
  close(DocumentFailure.close);

  const _Operation(this.failure, {this.query, this.maxJson = 0});

  final DocumentFailure failure;
  final int? query;
  final int maxJson;
}

typedef _Start = ({SendPort events, String path, String library});
typedef _Ready = ({SendPort commands, int count, _BookInfo info});
typedef _Request = ({
  _Operation operation,
  int index,
  int arg,
  RenderRegion? region,
});
typedef _Success = ({Object? result});
typedef _Failure = ({DocumentFailure failure});
typedef _TransferCover = ({
  int width,
  int height,
  TransferableTypedData pixels,
});
typedef _BookInfo = ({
  String? title,
  String? author,
  BookDetails? details,
  bool copyAllowed,
});

final class _Worker {
  _Worker() {
    _events.listen(_receive);
  }

  final _events = ReceivePort();
  final _ready = Completer<_Worker>();
  late final SendPort _commands;
  late final int pageCount;
  late final _BookInfo info;
  Completer<Object?>? _reply;
  _Operation? _operation;
  bool _stopped = false;
  Future<void>? _closing;

  static Future<_Worker> start(String path, String library) {
    final worker = _Worker();
    final events = worker._events.sendPort;
    unawaited(
      Isolate.spawn(
        _runWorker,
        (events: events, path: path, library: library),
        onError: events,
        onExit: events,
        debugName: 'ink_mupdf',
      ).then<void>(
        (_) {},
        onError: (Object _) => worker._stop(DocumentFailure.unreadable),
      ),
    );
    return worker._ready.future;
  }

  void _receive(Object? message) {
    switch (message) {
      case _Ready(:final commands, :final count, :final info):
        _commands = commands;
        pageCount = count;
        this.info = info;
        _ready.complete(this);
      case _Success(:final result):
        _reply?.complete(result);
      case _Failure(:final failure):
        if (!_ready.isCompleted) {
          _stop(failure);
        } else {
          _reply?.completeError(DocumentException(failure));
        }
      default:
        // Exit or unhandled isolate error. Never share worker diagnostics.
        _stop(_operation?.failure ?? DocumentFailure.unreadable);
    }
  }

  void _stop([DocumentFailure? failure]) {
    if (_stopped) return;
    _stopped = true;
    _events.close();
    if (failure == null) return;
    final error = DocumentException(failure);
    final reply = _reply;
    if (!_ready.isCompleted) _ready.completeError(error);
    if (reply != null && !reply.isCompleted) reply.completeError(error);
  }

  void checkReady() {
    if (_closing != null || _stopped) throw StateError('PDF is closed');
    if (_reply != null) throw StateError('PDF is busy');
  }

  Future<T> call<T>(
    _Operation operation,
    int index, {
    int arg = 0,
    RenderRegion? region,
  }) async {
    checkReady();
    final result = await _send((
      operation: operation,
      index: index,
      arg: arg,
      region: region,
    ));
    return result as T;
  }

  Future<Object?> _send(_Request request) async {
    final reply = _reply = Completer<Object?>();
    _operation = request.operation;
    try {
      _commands.send(request);
      return await reply.future;
    } finally {
      _reply = null;
      _operation = null;
    }
  }

  Future<void> close() => _closing ??= _close();

  Future<void> _close() async {
    final pending = _reply;
    if (pending != null) {
      try {
        await pending.future;
      } catch (_) {
        // The active caller receives its own failure.
      }
    }
    if (_stopped) return;
    try {
      await _send((
        operation: _Operation.close,
        index: 0,
        arg: 0,
        region: null,
      ));
    } finally {
      _stop();
    }
  }
}

Future<void> _runWorker(_Start start) async {
  final port = ReceivePort();
  _Bindings? api;
  _NativeBook? book;
  DocumentFailure? failure;
  try {
    if (FileSystemEntity.typeSync(start.path) != FileSystemEntityType.file) {
      throw const DocumentException(DocumentFailure.unreadable);
    }
    try {
      api = _Bindings.load(start.library);
    } on StateError {
      throw const DocumentException(DocumentFailure.unsupported);
    }
    book = _NativeBook.open(api, start.path);
    late _BookInfo info;
    try {
      info = book.query(_Operation.metadata, 0, 0) as _BookInfo;
    } on DocumentException catch (error) {
      if (error.failure != DocumentFailure.malformed) rethrow;
      // Malformed optional metadata must not prevent reading. Query permissions
      // independently and report the metadata error when details are requested.
      final permissions = book.query(_Operation.metadata, 0, 1) as _BookInfo;
      info = (
        title: null,
        author: null,
        details: null,
        copyAllowed: permissions.copyAllowed,
      );
    }
    start.events.send((
      commands: port.sendPort,
      count: book.pageCount,
      info: info,
    ));
    await for (final _Request command in port) {
      final operation = command.operation;
      if (operation == _Operation.close) break;
      try {
        final result = switch (operation) {
          _Operation.bounds => book.bounds(command.index),
          _Operation.render => book.render(command.index, command.region!),
          _ => book.query(operation, command.index, command.arg),
        };
        start.events.send((result: result));
      } on DocumentException catch (error) {
        start.events.send((failure: error.failure));
      } catch (_) {
        start.events.send((failure: operation.failure));
      }
    }
  } on DocumentException catch (error) {
    failure = error.failure;
  } catch (_) {
    failure = DocumentFailure.unreadable;
  } finally {
    port.close();
    try {
      book?.close();
    } catch (_) {
      failure ??= DocumentFailure.close;
    } finally {
      try {
        api?.close();
      } catch (_) {
        failure ??= DocumentFailure.close;
      }
    }
  }
  final Object result = failure == null ? (result: null) : (failure: failure);
  Isolate.exit(start.events, result);
}
