part of '../ink_mupdf.dart';

typedef _Handle = Pointer<Void>;
typedef _QueryOut = Pointer<Pointer<Uint8>>;
typedef _NativeOpen =
    Int32 Function(Pointer<Utf8>, Pointer<_Handle>, Pointer<Int32>);
typedef _Open = int Function(Pointer<Utf8>, Pointer<_Handle>, Pointer<Int32>);
typedef _NativeRender =
    Int32 Function(
      _Handle,
      Int32,
      Pointer<Double>,
      Int32,
      Int32,
      Pointer<Uint8>,
      Uint32,
    );
typedef _Render =
    int Function(_Handle, int, Pointer<Double>, int, int, Pointer<Uint8>, int);
typedef _NativeQuery =
    Int32 Function(_Handle, Int32, Int32, Int32, _QueryOut, Pointer<Uint32>);
typedef _Query =
    int Function(_Handle, int, int, int, _QueryOut, Pointer<Uint32>);

final class _Bindings {
  _Bindings(this._library)
    : open = _library.lookupFunction<_NativeOpen, _Open>('ink_pdf_open'),
      closeBook = _library
          .lookupFunction<Void Function(_Handle), void Function(_Handle)>(
            'ink_pdf_close',
          ),
      size = _library
          .lookupFunction<
            Int32 Function(_Handle, Int32, Pointer<Double>),
            int Function(_Handle, int, Pointer<Double>)
          >('ink_pdf_size'),
      render = _library.lookupFunction<_NativeRender, _Render>(
        'ink_pdf_render',
      ),
      query = _library.lookupFunction<_NativeQuery, _Query>('ink_pdf_query'),
      free = _library
          .lookupFunction<
            Void Function(Pointer<Void>),
            void Function(Pointer<Void>)
          >('ink_pdf_free');

  final DynamicLibrary _library;
  final _Open open;
  final void Function(_Handle) closeBook;
  final int Function(_Handle, int, Pointer<Double>) size;
  final _Render render;
  final _Query query;
  final void Function(Pointer<Void>) free;

  void close() => _library.close();

  static _Bindings load(String path) {
    try {
      final library = DynamicLibrary.open(path);
      try {
        final abi = library.lookupFunction<Uint32 Function(), int Function()>(
          'ink_pdf_abi',
        );
        if (abi() != 2) {
          throw StateError(
            'Incompatible ink_mupdf ABI. Rebuild the PDF bridge.',
          );
        }
        return _Bindings(library);
      } catch (_) {
        library.close();
        rethrow;
      }
    } on ArgumentError {
      throw StateError(
        'PDF bridge unavailable. Run packages/ink_mupdf/tool/build.sh or set libraryPath.',
      );
    }
  }
}

final class _NativeBook {
  _NativeBook(this._api, this._handle, this.pageCount);

  final _Bindings _api;
  final _Handle _handle;
  final int pageCount;

  static _NativeBook open(_Bindings api, String path) => using((arena) {
    final out = arena<_Handle>();
    final count = arena<Int32>();
    final status = api.open(path.toNativeUtf8(allocator: arena), out, count);
    if (status != 0) {
      throw DocumentException(switch (status) {
        1 => DocumentFailure.unreadable,
        2 => DocumentFailure.unsupported,
        3 => DocumentFailure.malformed,
        4 => DocumentFailure.locked,
        _ => DocumentFailure.layout,
      });
    }
    if (out.value == nullptr) throw _malformed;
    if (count.value <= 0) {
      api.closeBook(out.value);
      throw _malformed;
    }
    return _NativeBook(api, out.value, count.value);
  });

  void close() => _api.closeBook(_handle);

  PageRect bounds(int index) => using((arena) {
    final size = arena<Double>(2);
    if (_api.size(_handle, index, size) != 0) {
      throw const DocumentException(DocumentFailure.layout);
    }
    return PageRect(0, 0, size[0], size[1]);
  });

  TransferableTypedData render(int index, RenderRegion region) => using((
    arena,
  ) {
    final rect = region.source;
    final source = arena<Double>(4)
      ..[0] = rect.left
      ..[1] = rect.top
      ..[2] = rect.right
      ..[3] = rect.bottom;
    final length = region.width * region.height;
    final pixels = arena<Uint8>(length);
    if (_api.render(
          _handle,
          index,
          source,
          region.width,
          region.height,
          pixels,
          length,
        ) !=
        0) {
      throw const DocumentException(DocumentFailure.rendering);
    }
    // Copy once while the native buffer is live. Sending transfers ownership.
    return TransferableTypedData.fromList([pixels.asTypedList(length)]);
  });

  Object? query(_Operation operation, int index, int arg) => using((arena) {
    final out = arena<Pointer<Uint8>>();
    final length = arena<Uint32>();
    final status = _api.query(
      _handle,
      operation.query!,
      index,
      arg,
      out,
      length,
    );
    final bytes = out.value;
    final count = length.value;
    try {
      if (status != 0) {
        throw DocumentException(switch (status) {
          1 => DocumentFailure.unreadable,
          2 => DocumentFailure.unsupported,
          3 => DocumentFailure.malformed,
          4 => DocumentFailure.locked,
          6 => DocumentFailure.rendering,
          _ => operation.failure,
        });
      }
      if (operation == _Operation.cover) {
        return _decodeCover(bytes, count, index, arg);
      }
      if (bytes == nullptr || count == 0 || count > operation.maxJson) {
        throw _malformed;
      }
      try {
        final value = jsonDecode(utf8.decode(bytes.asTypedList(count)));
        return _decode(operation, value, index, arg);
      } on FormatException {
        throw _malformed;
      }
    } finally {
      if (bytes != nullptr) _api.free(bytes.cast());
    }
  });

  _TransferCover? _decodeCover(
    Pointer<Uint8> bytes,
    int count,
    int maxWidth,
    int maxHeight,
  ) {
    if (bytes == nullptr && count == 0) return null;
    if (bytes == nullptr || count < 8 || count > maxWidth * maxHeight + 8) {
      throw _malformed;
    }
    final data = bytes.asTypedList(count);
    final header = ByteData.sublistView(data, 0, 8);
    final width = header.getUint32(0, Endian.little);
    final height = header.getUint32(4, Endian.little);
    if (width <= 0 ||
        height <= 0 ||
        width > maxWidth ||
        height > maxHeight ||
        width * height != count - 8) {
      throw _malformed;
    }
    return (
      width: width,
      height: height,
      pixels: TransferableTypedData.fromList([Uint8List.sublistView(data, 8)]),
    );
  }

  Object _decode(_Operation operation, Object? value, int index, int arg) {
    switch ((operation, value)) {
      case (
        _Operation.metadata,
        [
          String? title,
          String? author,
          String? language,
          String? publisher,
          List<Object?> identifiers,
          List<Object?> contributors,
          bool copyAllowed,
        ],
      ):
        final BookDetails details = (
          language: _label(language),
          publisher: _label(publisher),
          identifiers: _labels(identifiers),
          contributors: _labels(contributors),
        );
        return (
          title: _label(title),
          author: _label(author),
          details: details,
          copyAllowed: copyAllowed,
        );
      case (_Operation.outline, [List<Object?> rows, bool hasMore])
          when rows.length <= arg:
        return _outline(rows, hasMore, index);
      case (_Operation.links, List<Object?> rows)
          when rows.length <= documentLimits.links:
        return _links(rows);
      case (_Operation.text, [String text, String separator])
          when text.length <= documentLimits.text &&
              (separator == '' || separator == ' ' || separator == '\n'):
        if (!_unicode(text)) throw _malformed;
        return (text: text, separator: separator);
      case (_Operation.clusters, List<Object?> rows)
          when rows.length <= documentLimits.clusters:
        return _clusters(rows);
      default:
        throw _malformed;
    }
  }

  OutlineData _outline(List<Object?> rows, bool hasMore, int offset) {
    if (hasMore && (rows.isEmpty || rows.length > _maxInt32 - offset)) {
      throw _malformed;
    }
    return (
      items: [
        for (final row in rows)
          if (row case [
            int depth,
            String label,
            final target,
          ] when depth >= 0 && depth <= documentLimits.depth)
            (
              depth: depth,
              label: _label(label)!,
              target: target == null ? null : _target(target),
            )
          else
            throw _malformed,
      ],
      next: hasMore ? offset + rows.length : null,
    );
  }

  List<LinkData> _links(List<Object?> rows) {
    final links = <LinkData>[];
    var remaining = documentLimits.linkBoxes;
    for (final row in rows) {
      if (row case [
        final target,
        List<Object?> boxes,
      ] when boxes.isNotEmpty && boxes.length <= remaining) {
        links.add((target: _target(target), boxes: _rectangles(boxes)));
        remaining -= boxes.length;
      } else {
        throw _malformed;
      }
    }
    return links;
  }

  List<TextCluster> _clusters(List<Object?> rows) {
    final clusters = <TextCluster>[];
    var previousEnd = 0;
    var remaining = documentLimits.boxes;
    for (final row in rows) {
      if (row case [int start, int end, List<Object?> boxes]
          when start >= previousEnd &&
              start < end &&
              end <= documentLimits.text &&
              boxes.length <= remaining) {
        clusters.add((start: start, end: end, boxes: _rectangles(boxes)));
        previousEnd = end;
        remaining -= boxes.length;
      } else {
        throw _malformed;
      }
    }
    return clusters;
  }

  FixedTarget _target(Object? value) {
    if (value case [int page, num x, num y]
        when page >= 0 &&
            page < pageCount &&
            x >= 0 &&
            x <= 1 &&
            y >= 0 &&
            y <= 1) {
      return FixedTarget(page, point: (x: x.toDouble(), y: y.toDouble()));
    }
    throw _malformed;
  }
}

List<PageRect> _rectangles(List<Object?> values) => [
  for (final value in values)
    if (value case [num left, num top, num right, num bottom]
        when left >= 0 &&
            top >= 0 &&
            left < right &&
            top < bottom &&
            right.isFinite &&
            bottom.isFinite)
      PageRect(
        left.toDouble(),
        top.toDouble(),
        right.toDouble(),
        bottom.toDouble(),
      )
    else
      throw _malformed,
];

String? _label(String? value) {
  if (value != null &&
      (value.length > documentLimits.label ||
          value.trim().isEmpty ||
          !_unicode(value))) {
    throw _malformed;
  }
  return value;
}

List<String> _labels(List<Object?> values) {
  if (values.length > documentLimits.items) throw _malformed;
  return List.unmodifiable([
    for (final value in values)
      if (value is String) _label(value)! else throw _malformed,
  ]);
}

// JSON escapes can encode lone UTF-16 surrogates even in valid UTF-8.
bool _unicode(String value) {
  for (var i = 0; i < value.length; i++) {
    final unit = value.codeUnitAt(i);
    if (unit >= 0xd800 && unit <= 0xdbff) {
      if (++i == value.length) return false;
      final next = value.codeUnitAt(i);
      if (next < 0xdc00 || next > 0xdfff) return false;
    } else if (unit >= 0xdc00 && unit <= 0xdfff) {
      return false;
    }
  }
  return true;
}
