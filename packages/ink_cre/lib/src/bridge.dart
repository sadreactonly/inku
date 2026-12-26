part of '../ink_cre.dart';

typedef _Book = Pointer<Void>;
typedef _String = Pointer<Utf8>;

class _Bindings {
  _Bindings(DynamicLibrary lib)
    : open = lib
          .lookupFunction<
            Int32 Function(
              _String,
              _String,
              _String,
              _String,
              _String,
              Int32,
              Pointer<_Book>,
            ),
            int Function(
              _String,
              _String,
              _String,
              _String,
              _String,
              int,
              Pointer<_Book>,
            )
          >('cre_open_config'),
      query = lib
          .lookupFunction<
            Int32 Function(
              _Book,
              Int32,
              Int32,
              Int32,
              Int32,
              _String,
              Uint32,
              Pointer<Pointer<Uint8>>,
              Pointer<Uint32>,
            ),
            int Function(
              _Book,
              int,
              int,
              int,
              int,
              _String,
              int,
              Pointer<Pointer<Uint8>>,
              Pointer<Uint32>,
            )
          >('cre_query'),
      free = lib
          .lookupFunction<
            Void Function(Pointer<Void>),
            void Function(Pointer<Void>)
          >('cre_free'),
      close = lib.lookupFunction<Int32 Function(_Book), int Function(_Book)>(
        'cre_close',
      ),
      layout = lib
          .lookupFunction<
            Int32 Function(_Book, Int32, Int32, Int32, Pointer<Int32>),
            int Function(_Book, int, int, int, Pointer<Int32>)
          >('cre_layout'),
      text = lib
          .lookupFunction<
            Int32 Function(_Book, Int32, Int32, _String, Uint32),
            int Function(_Book, int, int, _String, int)
          >('cre_text'),
      locate = lib
          .lookupFunction<
            Int32 Function(_Book, _String, Pointer<Int32>),
            int Function(_Book, _String, Pointer<Int32>)
          >('cre_locate'),
      render = lib
          .lookupFunction<
            Int32 Function(
              _Book,
              Int32,
              Double,
              Double,
              Double,
              Double,
              Int32,
              Int32,
              Pointer<Uint8>,
              Uint32,
            ),
            int Function(
              _Book,
              int,
              double,
              double,
              double,
              double,
              int,
              int,
              Pointer<Uint8>,
              int,
            )
          >('cre_render');

  final int Function(
    _String,
    _String,
    _String,
    _String,
    _String,
    int,
    Pointer<_Book>,
  )
  open;
  final int Function(
    _Book,
    int,
    int,
    int,
    int,
    _String,
    int,
    Pointer<Pointer<Uint8>>,
    Pointer<Uint32>,
  )
  query;
  final void Function(Pointer<Void>) free;
  final int Function(_Book) close;
  final int Function(_Book, int, int, int, Pointer<Int32>) layout;
  final int Function(_Book, int, int, _String, int) text;
  final int Function(_Book, _String, Pointer<Int32>) locate;
  final int Function(
    _Book,
    int,
    double,
    double,
    double,
    double,
    int,
    int,
    Pointer<Uint8>,
    int,
  )
  render;

  static _Bindings load(String path) {
    try {
      final lib = DynamicLibrary.open(path);
      if (lib.lookupFunction<Uint32 Function(), int Function()>(
            'cre_version',
          )() ==
          2) {
        return _Bindings(lib);
      }
    } catch (_) {
      // Loader diagnostics can include private paths.
    }
    throw const DocumentException(DocumentFailure.unsupported);
  }
}

final class _NativeBook {
  _NativeBook(this._api, this._handle);
  final _Bindings _api;
  _Book _handle;

  static _NativeBook open(String path, _Configuration config) {
    final api = _Bindings.load(config.library);
    return using((arena) {
      final out = arena<_Book>();
      final status = api.open(
        path.toNativeUtf8(allocator: arena),
        config.font.toNativeUtf8(allocator: arena),
        config.face.toNativeUtf8(allocator: arena),
        config.fallbackPath.toNativeUtf8(allocator: arena),
        config.fallbackFace.toNativeUtf8(allocator: arena),
        config.lineSpacing,
        out,
      );
      if (status != 0 || out.value == nullptr) {
        throw DocumentException(switch (status) {
          2 => DocumentFailure.malformed,
          4 || 9 => DocumentFailure.unsupported,
          10 => DocumentFailure.locked,
          _ => DocumentFailure.unreadable,
        });
      }
      return _NativeBook(api, out.value);
    });
  }

  void close() {
    final book = _handle;
    _handle = nullptr;
    if (book != nullptr && _api.close(book) != 0) {
      throw const DocumentException(DocumentFailure.close);
    }
  }

  String? readString(int field, int index) => using((arena) {
    const capacity = 4097;
    final buffer = arena<Uint8>(capacity);
    if (_api.text(_handle, field, index, buffer.cast(), capacity) != 0) {
      if (field != 2) throw _malformed;
      return null;
    }
    final bytes = buffer.asTypedList(capacity);
    final end = bytes.indexOf(0);
    if (end < 0) throw _malformed;
    return end == 0 ? null : utf8.decode(Uint8List.sublistView(bytes, 0, end));
  });

  int layout(int width, int height, int font) => using((arena) {
    final count = arena<Int32>();
    if (_api.layout(_handle, width, height, font, count) != 0) {
      throw const DocumentException(DocumentFailure.layout);
    }
    return count.value;
  });

  int? locate(String anchor) => using((arena) {
    if (utf8.encode(anchor).length > documentLimits.token) return null;
    final index = arena<Int32>();
    final status = _api.locate(
      _handle,
      anchor.toNativeUtf8(allocator: arena),
      index,
    );
    return status == 0 ? index.value : null;
  });

  TransferableTypedData render(
    int page,
    double left,
    double top,
    double right,
    double bottom,
    int width,
    int height,
  ) {
    if (width < 1 || height < 1 || width > _maxPixels ~/ height) {
      throw const DocumentException(DocumentFailure.rendering);
    }
    final size = width * height;
    final data = malloc<Uint8>(size);
    try {
      final status = _api.render(
        _handle,
        page,
        left,
        top,
        right,
        bottom,
        width,
        height,
        data,
        size,
      );
      if (status != 0) {
        throw const DocumentException(DocumentFailure.rendering);
      }
      // Stage one independent copy. SendPort transfers the backing storage.
      return TransferableTypedData.fromList([data.asTypedList(size)]);
    } finally {
      malloc.free(data);
    }
  }

  Object? run(_Operation operation, List<Object?> args) => switch (operation) {
    _Operation.layout => layout(args[0] as int, args[1] as int, args[2] as int),
    _Operation.pageStart =>
      readString(2, _int32(args[0])) ?? (throw _invalidLocation),
    _Operation.locate => locate(args[0] as String),
    _Operation.render => render(
      _int32(args[0]),
      args[1] as double,
      args[2] as double,
      args[3] as double,
      args[4] as double,
      args[5] as int,
      args[6] as int,
    ),
    _Operation.details => _query(operation, 0, 0),
    _Operation.cover ||
    _Operation.outline => _query(operation, _int32(args[0]), _int32(args[1])),
    _Operation.links ||
    _Operation.text ||
    _Operation.clusters => _query(operation, _int32(args[0]), 0),
    _Operation.textAnchor => _query(
      operation,
      _int32(args[0]),
      _int32(args[1]),
      exclusiveEnd: args[2] as bool,
    ),
    _Operation.textPosition => _query(
      operation,
      0,
      0,
      token: args[0] as String,
      exclusiveEnd: args[1] as bool,
    ),
    _Operation.close => throw StateError('Unexpected close request'),
  };

  int _int32(Object? value) {
    if (value is! int || value < 0 || value > 0x7fffffff) throw _malformed;
    return value;
  }

  Object? _query(
    _Operation operation,
    int page,
    int arg, {
    bool exclusiveEnd = false,
    String token = '',
  }) => using((arena) {
    final tokenLength = utf8.encode(token).length;
    if (tokenLength > documentLimits.token) return null;
    final out = arena<Pointer<Uint8>>();
    final length = arena<Uint32>();
    final status = _api.query(
      _handle,
      operation.query!,
      page,
      arg,
      exclusiveEnd ? 1 : 0,
      token.toNativeUtf8(allocator: arena),
      tokenLength,
      out,
      length,
    );
    final bytes = out.value;
    try {
      if (status != 0) {
        if (operation == _Operation.textPosition && status == 7) return null;
        throw DocumentException(switch (status) {
          1 => DocumentFailure.unreadable,
          2 => DocumentFailure.malformed,
          4 || 9 => DocumentFailure.unsupported,
          5 => DocumentFailure.layout,
          6 => DocumentFailure.rendering,
          7 => DocumentFailure.invalidLocation,
          10 => DocumentFailure.locked,
          _ => operation.failure,
        });
      }
      final count = length.value;
      if (operation == _Operation.cover) {
        if (count == 0) return null;
        if (bytes == nullptr || count < 8 || count > page * arg + 8) {
          throw _malformed;
        }
        final data = bytes.asTypedList(count);
        final header = ByteData.sublistView(data, 0, 8);
        final width = header.getUint32(0, Endian.little);
        final height = header.getUint32(4, Endian.little);
        if (width < 1 ||
            height < 1 ||
            width > page ||
            height > arg ||
            width * height != count - 8) {
          throw _malformed;
        }
        return (
          width: width,
          height: height,
          pixels: TransferableTypedData.fromList([
            Uint8List.sublistView(data, 8),
          ]),
        );
      }
      if (bytes == nullptr || count == 0 || count > _maxJson(operation)) {
        throw _malformed;
      }
      final Object? value;
      try {
        value = jsonDecode(utf8.decode(bytes.asTypedList(count)));
      } on FormatException {
        throw _malformed;
      }
      return _decode(operation, value, offset: page, limit: arg);
    } finally {
      if (bytes != nullptr) _api.free(bytes.cast());
    }
  });

  // Maximum JSON sizes include UTF-8, escaping and decimal geometry overhead.
  int _maxJson(_Operation operation) => switch (operation) {
    _Operation.details => 1024 * 1024,
    _Operation.outline => 2 * 1024 * 1024,
    _Operation.links => 8 * 1024 * 1024,
    _Operation.clusters => 4 * 1024 * 1024,
    _Operation.text => 512 * 1024,
    _Operation.textAnchor => 32 * 1024,
    _Operation.textPosition => 128,
    _ => throw StateError('Unexpected query'),
  };

  Object? _decode(
    _Operation operation,
    Object? value, {
    required int offset,
    required int limit,
  }) {
    switch ((operation, value)) {
      case (
        _Operation.details,
        [
          String? language,
          String? publisher,
          List<Object?> identifiers,
          List<Object?> contributors,
        ],
      ):
        return (
          language: _label(language),
          publisher: _label(publisher),
          identifiers: _labels(identifiers),
          contributors: _labels(contributors),
        );
      case (_Operation.outline, List<Object?> rows) when rows.length <= limit:
        return (
          items: [
            for (final row in rows)
              if (row case [int depth, String label, String? anchor])
                (
                  depth: depth,
                  label: _label(label)!,
                  target: anchor == null ? null : PassageTarget(_token(anchor)),
                )
              else
                throw _malformed,
          ],
          next: rows.length == limit ? offset + rows.length : null,
        );
      case (_Operation.links, List<Object?> rows)
          when rows.length <= documentLimits.links:
        final links = <LinkData>[];
        var remaining = documentLimits.linkBoxes;
        for (final row in rows) {
          if (row case [
            String anchor,
            List<Object?> boxes,
          ] when boxes.isNotEmpty && boxes.length <= remaining) {
            links.add((
              boxes: _rectangles(boxes),
              target: PassageTarget(_token(anchor)),
            ));
            remaining -= boxes.length;
          } else {
            throw _malformed;
          }
        }
        return links;
      case (_Operation.text, [String text, String separator])
          when text.length <= documentLimits.text &&
              (separator.isEmpty || separator == ' ' || separator == '\n'):
        return (text: text, separator: separator);
      case (_Operation.clusters, List<Object?> rows)
          when rows.length <= documentLimits.clusters:
        final clusters = <TextCluster>[];
        var remaining = documentLimits.boxes;
        for (final row in rows) {
          if (row case [int start, int end, List<Object?> boxes]
              when start >= 0 &&
                  start < end &&
                  end <= documentLimits.text &&
                  boxes.length <= remaining) {
            clusters.add((start: start, end: end, boxes: _rectangles(boxes)));
            remaining -= boxes.length;
          } else {
            throw _malformed;
          }
        }
        return clusters;
      case (_Operation.textAnchor, String anchor):
        return _token(anchor);
      case (_Operation.textPosition, [int page, int offset])
          when page >= 0 && offset >= 0 && offset <= documentLimits.text:
        return (page: page, offset: offset);
      default:
        throw _malformed;
    }
  }

  List<PageRect> _rectangles(List<Object?> values) => [
    for (final value in values)
      if (value case [num left, num top, num right, num bottom]
          when left.isFinite &&
              top.isFinite &&
              right.isFinite &&
              bottom.isFinite &&
              left >= 0 &&
              top >= 0 &&
              left < right &&
              top < bottom)
        PageRect(
          left.toDouble(),
          top.toDouble(),
          right.toDouble(),
          bottom.toDouble(),
        )
      else
        throw _malformed,
  ];

  String _token(String value) {
    if (value.isEmpty ||
        value.length > documentLimits.token ||
        value.contains('\x00')) {
      throw _invalidLocation;
    }
    return value;
  }

  String? _label(String? value) {
    if (value != null &&
        (value.length > documentLimits.label || value.trim().isEmpty)) {
      throw _malformed;
    }
    return value;
  }

  List<String> _labels(List<Object?> values) {
    if (values.length > documentLimits.items) throw _malformed;
    return [
      for (final value in values)
        if (value is String) _label(value)! else throw _malformed,
    ];
  }
}
