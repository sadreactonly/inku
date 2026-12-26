/// Local, unencrypted EPUBs through CREngine.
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

const _maxPixels = 4096 * 4096;
const _invalidLocation = DocumentException(DocumentFailure.invalidLocation);
const _malformed = DocumentException(DocumentFailure.malformed);

/// Opens one book per loaded bridge. Blocking CRE calls run on a worker isolate.
final class CreEngine implements DocumentEngine {
  /// Register [fontPath] as [fontFace] and optionally register a fallback
  /// face and file. [lineSpacing] is a percentage of the default line height.
  CreEngine({
    required String libraryPath,
    required String fontPath,
    String fontFace = 'Roboto',
    String? fallbackPath,
    String? fallbackFace,
    int lineSpacing = 100,
  }) : _config = (
         library: File(libraryPath).absolute.path,
         font: File(fontPath).absolute.path,
         face: fontFace,
         fallbackPath: fallbackPath == null
             ? ''
             : File(fallbackPath).absolute.path,
         fallbackFace: fallbackFace ?? '',
         lineSpacing: lineSpacing,
       ) {
    if ((fallbackPath == null) != (fallbackFace == null) ||
        fontFace.trim().isEmpty ||
        (fallbackFace != null && fallbackFace.trim().isEmpty) ||
        lineSpacing < 50 ||
        lineSpacing > 300) {
      throw ArgumentError('Invalid CRE font or line spacing configuration');
    }
  }

  final _Configuration _config;

  @override
  String get namespace => 'ink_cre.xpointer.v1';

  @override
  Future<ReflowBackend> open(String path) async {
    if ([
      path,
      _config.library,
      _config.font,
      _config.face,
      _config.fallbackPath,
      _config.fallbackFace,
    ].any((value) => value.contains('\x00'))) {
      throw const DocumentException(DocumentFailure.unreadable);
    }
    if (!path.toLowerCase().endsWith('.epub')) {
      throw const DocumentException(DocumentFailure.unsupported);
    }
    final worker = await _Worker.start(path, _config);
    return _CreBackend(worker);
  }
}

final class _CreBackend
    implements
        ReflowRangeBackend,
        GeometryBackend,
        MetadataBackend,
        CoverBackend,
        OutlineBackend,
        LinkBackend {
  _CreBackend(this._worker);
  final _Worker _worker;
  PageRect? _bounds;
  int _pageCount = 0;

  @override
  String? get title => _worker.title;
  @override
  String? get author => _worker.author;
  @override
  int get maxPixels => _maxPixels;

  @override
  Future<int> layout(LayoutOptions options) async {
    if (options is! ReflowLayout ||
        options.width < 80 ||
        options.height < 80 ||
        options.width > 4096 ||
        options.height > 4096 ||
        options.fontSize < 6 ||
        options.fontSize > 128) {
      throw const DocumentException(DocumentFailure.layout);
    }
    final pageCount = await _worker.call<int>(_Operation.layout, [
      options.width,
      options.height,
      options.fontSize.round(),
    ]);
    if (pageCount <= 0) throw const DocumentException(DocumentFailure.layout);
    _bounds = PageRect(
      0,
      0,
      options.width.toDouble(),
      options.height.toDouble(),
    );
    return _pageCount = pageCount;
  }

  @override
  Future<PageRect> bounds(int index) async {
    _worker.checkReady();
    RangeError.checkValueInInterval(index, 0, _pageCount - 1);
    return _bounds!;
  }

  @override
  Future<String> pageStart(int index) =>
      _worker.call<String>(_Operation.pageStart, [index]);

  @override
  Future<int?> locate(String anchor) async {
    _worker.checkReady();
    if (anchor.length > documentLimits.token ||
        anchor.contains('\x00') ||
        RegExp(r'[0-9]{10}').hasMatch(anchor)) {
      return null;
    }
    return _worker.call<int?>(_Operation.locate, [anchor]);
  }

  @override
  Future<Uint8List> render(int index, RenderRegion region) async {
    final src = region.source;
    final data = await _worker.call<TransferableTypedData>(_Operation.render, [
      index,
      src.left,
      src.top,
      src.right,
      src.bottom,
      region.width,
      region.height,
    ]);
    return data.materialize().asUint8List();
  }

  @override
  Future<BookDetails> details(DocumentLimits limits) =>
      _worker.call<BookDetails>(_Operation.details);

  @override
  Future<CoverImage?> cover(int maxWidth, int maxHeight, int maxPixels) async {
    if (maxWidth <= 0 ||
        maxHeight <= 0 ||
        maxWidth > maxPixels ~/ maxHeight ||
        maxWidth > _maxPixels ~/ maxHeight) {
      throw ArgumentError('Invalid cover dimensions');
    }
    final data = await _worker.call<_Cover?>(_Operation.cover, [
      maxWidth,
      maxHeight,
    ]);
    return data == null
        ? null
        : (
            width: data.width,
            height: data.height,
            bytes: data.pixels.materialize().asUint8List(),
          );
  }

  @override
  Future<OutlineData> outline(int offset, int limit, DocumentLimits limits) =>
      _worker.call<OutlineData>(_Operation.outline, [offset, limit]);

  @override
  Future<List<LinkData>> links(int page, DocumentLimits limits) =>
      _worker.call<List<LinkData>>(_Operation.links, [page]);

  @override
  Future<TextData> text(int page, DocumentLimits limits) =>
      _worker.call<TextData>(_Operation.text, [page]);

  @override
  Future<List<TextCluster>> clusters(int page, DocumentLimits limits) =>
      _worker.call<List<TextCluster>>(_Operation.clusters, [page]);

  @override
  Future<String> textAnchor(
    TextPosition position, {
    required bool exclusiveEnd,
    required DocumentLimits limits,
  }) => _worker.call<String>(_Operation.textAnchor, [
    position.page,
    position.offset,
    exclusiveEnd,
  ]);

  @override
  Future<TextPosition?> textPosition(
    String anchor, {
    required bool exclusiveEnd,
    required DocumentLimits limits,
  }) async {
    _worker.checkReady();
    if (anchor.isEmpty ||
        anchor.length > limits.token ||
        anchor.contains('\x00')) {
      return null;
    }
    return _worker.call<TextPosition?>(_Operation.textPosition, [
      anchor,
      exclusiveEnd,
    ]);
  }

  @override
  Future<void> close() => _worker.close();
}
