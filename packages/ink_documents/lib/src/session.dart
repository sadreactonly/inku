part of '../ink_documents.dart';

/// Adapter diagnostics can contain paths or book data. Keep only safe categories.
Future<T> _engineCall<T>(
  DocumentFailure fallback,
  Future<T> Function() call,
) async {
  try {
    return await call();
  } on DocumentException catch (error) {
    throw DocumentException(error.failure);
  } catch (_) {
    throw DocumentException(fallback);
  }
}

final class DocumentSession {
  DocumentSession._(this._backend, this._namespace, this._key)
    : capabilities = DocumentCapabilities._(_backend),
      title = _backend.title,
      author = _backend.author,
      maxPixels = _backend.maxPixels,
      kind = _backend is ReflowBackend
          ? LayoutKind.reflowable
          : LayoutKind.fixed {
    if (maxPixels <= 0)
      throw const DocumentException(DocumentFailure.unsupported);
  }

  final DocumentBackend _backend;
  final DocumentCapabilities capabilities;
  final String _namespace, _key;
  final String? title, author;
  final int maxPixels;
  final LayoutKind kind;
  DocumentLayout? _current;
  Completer<void>? _pending;
  Completer<void>? _closing;

  static Future<DocumentSession> open(
    DocumentEngine engine,
    String path, {
    required String documentKey,
  }) async {
    if (path.trim().isEmpty ||
        path.contains('\x00') ||
        documentKey.trim().isEmpty) {
      throw ArgumentError('Expected a local path and document key');
    }
    return _engineCall(DocumentFailure.unreadable, () async {
      final namespace = engine.namespace;
      if (namespace.trim().isEmpty)
        throw const DocumentException(DocumentFailure.unsupported);
      final backend = await engine.open(path);
      try {
        return DocumentSession._(backend, namespace, documentKey);
      } catch (_) {
        try {
          await backend.close();
        } catch (_) {
          // Preserve the open failure even if partial cleanup also fails.
        }
        rethrow;
      }
    });
  }

  Future<T> _run<T>(Future<T> Function() action) async {
    if (_closing != null) throw StateError('Session closing or closed');
    if (_pending != null) throw StateError('Session busy');
    final done = _pending = Completer<void>();
    try {
      return await action();
    } finally {
      _pending = null;
      done.complete();
    }
  }

  /// Wait for the active operation, including failed work, before releasing.
  Future<void> close() {
    final closing = _closing;
    if (closing != null) return closing.future;
    final done = _closing = Completer<void>();
    final pending = _pending;
    done.complete(
      _engineCall(DocumentFailure.close, () async {
        if (pending != null) await pending.future;
        await _backend.close();
      }),
    );
    return done.future;
  }

  Future<DocumentLayout> layout(LayoutOptions options) => _run(() async {
    if (kind != options.kind) throw ArgumentError('Layout kind mismatch');
    final count = await _engineCall(
      DocumentFailure.layout,
      () => _backend.layout(options),
    );
    if (count <= 0) throw const DocumentException(DocumentFailure.layout);
    return _current = DocumentLayout._(this, count);
  });

  void _validate(DocumentLayout layout) {
    if (layout != _current) throw StateError('Stale or foreign layout');
  }

  Future<DocumentLocation> capture(DocumentPage page, {PagePoint? point}) =>
      _run(() async {
        _validate(page._layout);
        final backend = _backend;
        if (backend is ReflowBackend) {
          if (point != null)
            throw ArgumentError('Only fixed pages accept a viewport point');
          final anchor = await _engineCall(
            DocumentFailure.invalidLocation,
            () => backend.pageStart(page.index),
          );
          if (anchor.trim().isEmpty) throw _invalid;
          return DocumentLocation._(_namespace, _key, anchor, null, null);
        }
        final position = point ?? (x: 0.0, y: 0.0);
        _checkPoint(position, 0, 0, 1, 1);
        return DocumentLocation._(_namespace, _key, null, page.index, position);
      });

  Future<PageRaster> render(
    DocumentPage page, {
    required int width,
    required int height,
    PageRect? source,
  }) => _run(() async {
    _validate(page._layout);
    final rect = source ?? page.bounds;
    if (rect.right > page.bounds.right ||
        rect.bottom > page.bounds.bottom ||
        width <= 0 ||
        height <= 0 ||
        width > maxPixels ~/ height) {
      throw ArgumentError('Invalid source or destination exceeds pixel budget');
    }
    final region = RenderRegion._(rect, width, height);
    final bytes = await _engineCall(
      DocumentFailure.rendering,
      () => _backend.render(page.index, region),
    );
    if (bytes.length != width * height)
      throw const DocumentException(DocumentFailure.rendering);
    return PageRaster._(region, bytes);
  });
}

/// Page bounds are fetched on demand, avoiding a table for the whole book.
final class DocumentLayout {
  DocumentLayout._(this._session, this.pageCount);
  final DocumentSession _session;
  final int pageCount;

  Future<DocumentPage> page(int index) => _session._run(() async {
    _session._validate(this);
    RangeError.checkValidIndex(index, this, 'index', pageCount);
    return _page(index);
  });

  Future<DocumentPage> _page(int index) async {
    final bounds = await _engineCall(
      DocumentFailure.layout,
      () => _session._backend.bounds(index),
    );
    if (bounds.left != 0 || bounds.top != 0)
      throw const DocumentException(DocumentFailure.layout);
    return DocumentPage._(this, index, bounds);
  }

  Future<DocumentPage> resolve(DocumentLocation location) =>
      _session._run(() async {
        _session._validate(this);
        if (location.namespace != _session._namespace ||
            location.documentKey != _session._key)
          throw _invalid;
        final backend = _session._backend;
        int? index;
        if (backend is ReflowBackend) {
          final anchor = location._anchor;
          if (anchor == null) throw _invalid;
          index = await _engineCall(
            DocumentFailure.invalidLocation,
            () => backend.locate(anchor),
          );
        } else {
          index = location._page;
        }
        if (index == null || index < 0 || index >= pageCount) throw _invalid;
        return _page(index);
      });
}

final class DocumentPage {
  DocumentPage._(this._layout, this.index, this.bounds);
  final DocumentLayout _layout;
  final int index;
  final PageRect bounds;
}
