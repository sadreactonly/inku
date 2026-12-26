/// PDF support for ink_documents. No native code is loaded on import.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:ink_documents/ink_documents.dart';

part 'src/bridge.dart';
part 'src/worker.dart';

const _maxPixels = 8 * 1024 * 1024;
const _maxInt32 = 0x7fffffff;
const _malformed = DocumentException(DocumentFailure.malformed);

/// Construct once, then pass this engine to DocumentSession.open.
final class MuPdfEngine implements DocumentEngine {
  factory MuPdfEngine({String? libraryPath}) {
    final path = _resolveLibrary(libraryPath);
    _Bindings.load(path).close();
    return MuPdfEngine._(path);
  }

  MuPdfEngine._(this._library);

  final String _library;

  @override
  String get namespace => 'ink_mupdf';

  @override
  Future<DocumentBackend> open(String path) async {
    if (path.isEmpty || path.contains('\x00')) {
      throw const DocumentException(DocumentFailure.unreadable);
    }
    final worker = await _Worker.start(File(path).absolute.path, _library);
    return worker.info.copyAllowed ? _ReadablePdf(worker) : _Pdf(worker);
  }
}

String _resolveLibrary(String? path) {
  if (path == null && !Platform.isMacOS) return 'libink_mupdf.so';
  const outputDirectory = 'build/ink_mupdf/';
  final relative = path ?? '${outputDirectory}mac/libink_mupdf.dylib';
  final file = File(relative);
  if (relative.startsWith(outputDirectory) && !file.existsSync()) {
    // Look for the workspace output when invoked from a member package.
    var directory = Directory.current.absolute;
    while (directory.parent.path != directory.path) {
      directory = directory.parent;
      final candidate = File('${directory.path}/$relative');
      if (candidate.existsSync()) return candidate.path;
    }
  }
  // Preserve loader search for an explicitly supplied soname.
  return relative.contains('/') || file.existsSync()
      ? file.absolute.path
      : relative;
}

class _Pdf
    implements
        DocumentBackend,
        MetadataBackend,
        CoverBackend,
        OutlineBackend,
        LinkBackend {
  _Pdf(this._worker);

  final _Worker _worker;

  @override
  String? get title => _worker.info.title;
  @override
  String? get author => _worker.info.author;
  @override
  int get maxPixels => _maxPixels;

  @override
  Future<int> layout(LayoutOptions options) async {
    _worker.checkReady();
    if (options is! FixedLayout) throw ArgumentError('Expected fixed layout');
    return _worker.pageCount;
  }

  void _checkPage(int page) {
    _worker.checkReady();
    RangeError.checkValidIndex(page, this, 'index', _worker.pageCount);
  }

  @override
  Future<PageRect> bounds(int index) async {
    _checkPage(index);
    return _worker.call<PageRect>(_Operation.bounds, index);
  }

  @override
  Future<Uint8List> render(int index, RenderRegion region) async {
    _checkPage(index);
    if (region.height <= 0 ||
        region.width <= 0 ||
        region.width > maxPixels ~/ region.height) {
      throw ArgumentError('Invalid raster size');
    }
    final pixels = await _worker.call<TransferableTypedData>(
      _Operation.render,
      index,
      region: region,
    );
    return pixels.materialize().asUint8List();
  }

  @override
  Future<BookDetails> details(DocumentLimits limits) async {
    _worker.checkReady();
    return _worker.info.details ?? (throw _malformed);
  }

  @override
  Future<CoverImage?> cover(int maxWidth, int maxHeight, int maxPixels) async {
    _worker.checkReady();
    if (maxWidth <= 0 ||
        maxHeight <= 0 ||
        maxWidth > maxPixels ~/ maxHeight ||
        maxWidth > _maxPixels ~/ maxHeight) {
      throw ArgumentError('Invalid cover budget');
    }
    final image = await _worker.call<_TransferCover?>(
      _Operation.cover,
      maxWidth,
      arg: maxHeight,
    );
    if (image == null) return null;
    return (
      width: image.width,
      height: image.height,
      bytes: image.pixels.materialize().asUint8List(),
    );
  }

  @override
  Future<OutlineData> outline(
    int offset,
    int limit,
    DocumentLimits limits,
  ) async {
    _worker.checkReady();
    if (offset < 0 || offset > _maxInt32 || limit < 1 || limit > limits.items) {
      throw ArgumentError('Invalid outline budget');
    }
    return _worker.call<OutlineData>(_Operation.outline, offset, arg: limit);
  }

  @override
  Future<List<LinkData>> links(int page, DocumentLimits limits) async {
    _checkPage(page);
    return _worker.call<List<LinkData>>(_Operation.links, page);
  }

  @override
  Future<void> close() => _worker.close();
}

final class _ReadablePdf extends _Pdf
    implements GeometryBackend, FixedRangeBackend {
  _ReadablePdf(super.worker);

  @override
  Future<TextData> text(int page, DocumentLimits limits) async {
    _checkPage(page);
    return _worker.call<TextData>(_Operation.text, page);
  }

  @override
  Future<List<TextCluster>> clusters(int page, DocumentLimits limits) async {
    _checkPage(page);
    return _worker.call<List<TextCluster>>(_Operation.clusters, page);
  }
}
