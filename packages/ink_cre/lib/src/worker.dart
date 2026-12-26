part of '../ink_cre.dart';

typedef _Configuration = ({
  String library,
  String font,
  String face,
  String fallbackPath,
  String fallbackFace,
  int lineSpacing,
});
typedef _Start = ({SendPort events, String path, _Configuration config});
typedef _Ready = ({SendPort commands, String? title, String? author});
typedef _Request = ({_Operation operation, List<Object?> args});
typedef _Success = ({Object? result});
typedef _Failure = ({DocumentFailure failure});
typedef _Cover = ({int width, int height, TransferableTypedData pixels});

enum _Operation {
  layout(DocumentFailure.layout),
  pageStart(DocumentFailure.invalidLocation),
  locate(DocumentFailure.invalidLocation),
  render(DocumentFailure.rendering),
  details(DocumentFailure.malformed, query: 1),
  cover(DocumentFailure.rendering, query: 2),
  outline(DocumentFailure.malformed, query: 3),
  links(DocumentFailure.malformed, query: 4),
  text(DocumentFailure.malformed, query: 5),
  clusters(DocumentFailure.malformed, query: 6),
  textAnchor(DocumentFailure.invalidLocation, query: 7),
  textPosition(DocumentFailure.invalidLocation, query: 8),
  close(DocumentFailure.close);

  const _Operation(this.failure, {this.query});

  final DocumentFailure failure;
  final int? query;
}

final class _Worker {
  _Worker() {
    _events.listen(_receive);
  }

  final _events = ReceivePort();
  final _ready = Completer<_Worker>();
  late SendPort _commands;
  late final String? title, author;
  Completer<Object?>? _reply;
  _Operation? _operation;
  Future<void>? _closing;
  bool _stopped = false;

  static Future<_Worker> start(String path, _Configuration config) {
    final worker = _Worker();
    unawaited(
      Isolate.spawn(
        _runWorker,
        (events: worker._events.sendPort, path: path, config: config),
        onExit: worker._events.sendPort,
        onError: worker._events.sendPort,
        debugName: 'ink_cre',
      ).then<void>(
        (_) {},
        onError: (Object _) => worker._stop(DocumentFailure.unreadable),
      ),
    );
    return worker._ready.future;
  }

  void _receive(Object? message) {
    if (!_ready.isCompleted && message is _Ready) {
      _commands = message.commands;
      title = message.title;
      author = message.author;
      _ready.complete(this);
    } else if (message is _Success) {
      _reply?.complete(message.result);
    } else if (message is _Failure) {
      if (!_ready.isCompleted) {
        _stop(message.failure);
      } else {
        _reply?.completeError(DocumentException(message.failure));
      }
    } else {
      // Isolate exit or uncaught error. Diagnostics can contain private paths.
      _stop(_operation?.failure ?? DocumentFailure.unreadable);
    }
  }

  void _stop([DocumentFailure? failure]) {
    if (_stopped) return;
    _stopped = true;
    _events.close();
    if (failure != null) {
      final error = DocumentException(failure);
      final reply = _reply;
      if (!_ready.isCompleted) _ready.completeError(error);
      if (reply != null && !reply.isCompleted) reply.completeError(error);
    }
  }

  void checkReady() {
    if (_closing != null || _stopped) throw StateError('CRE is closed');
    if (_reply != null) throw StateError('CRE is busy');
  }

  Future<T> call<T>(
    _Operation operation, [
    List<Object?> args = const [],
  ]) async {
    checkReady();
    return (await _send(operation, args)) as T;
  }

  Future<Object?> _send(_Operation operation, List<Object?> args) async {
    final reply = _reply = Completer<Object?>();
    _operation = operation;
    try {
      _commands.send((operation: operation, args: args));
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
      await _send(_Operation.close, const []);
    } finally {
      _stop();
    }
  }
}

Future<void> _runWorker(_Start start) async {
  final port = ReceivePort();
  // Keep the native handle in this isolate from open through close.
  _NativeBook? book;
  _Operation? active;
  DocumentFailure? failure;
  try {
    book = _NativeBook.open(start.path, start.config);
    start.events.send((
      commands: port.sendPort,
      title: book.readString(0, 0),
      author: book.readString(1, 0),
    ));
    await for (final _Request command in port) {
      active = command.operation;
      if (active == _Operation.close) break;
      try {
        start.events.send((result: book.run(active, command.args)));
      } on DocumentException catch (error) {
        start.events.send((failure: error.failure));
      } catch (_) {
        start.events.send((failure: active.failure));
      }
    }
  } on DocumentException catch (error) {
    failure = error.failure;
  } catch (_) {
    failure =
        active?.failure ??
        (book == null ? DocumentFailure.unreadable : DocumentFailure.malformed);
  } finally {
    port.close();
    try {
      book?.close();
    } catch (_) {
      failure ??= DocumentFailure.close;
    }
  }
  final Object result = failure == null ? (result: null) : (failure: failure);
  Isolate.exit(start.events, result);
}
