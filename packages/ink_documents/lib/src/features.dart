part of '../ink_documents.dart';

const _unsupported = DocumentException(DocumentFailure.unsupported);
const _malformed = DocumentException(DocumentFailure.malformed);

/// Per-call ceilings. Backends must enforce these before allocating results.
final class DocumentLimits {
  const DocumentLimits._();
  final int label = 1024, items = 64, depth = 32, token = 4096;
  final int text = 65536, clusters = 16384, boxes = 32768;
  final int links = 256, linkBoxes = 1024;
}

const documentLimits = DocumentLimits._();

final class DocumentCapabilities {
  DocumentCapabilities._(DocumentBackend b)
    : metadata = b is MetadataBackend,
      cover = b is CoverBackend,
      outline = b is OutlineBackend,
      links = b is LinkBackend,
      text = b is TextBackend,
      geometry = b is GeometryBackend,
      ranges = b is ReflowBackend
          ? b is ReflowRangeBackend
          : b is FixedRangeBackend;
  final bool metadata, cover, outline, links, text, geometry, ranges;
  bool get search => text;
}

typedef BookDetails = ({
  String? language,
  String? publisher,
  List<String> identifiers,
  List<String> contributors,
});

abstract interface class MetadataBackend {
  Future<BookDetails> details(DocumentLimits limits);
}

typedef CoverImage = ({int width, int height, Uint8List bytes});

abstract interface class CoverBackend {
  /// Fit without distortion and transfer independent packed Gray8 storage.
  Future<CoverImage?> cover(int maxWidth, int maxHeight, int maxPixels);
}

bool _validString(String s, int limit) =>
    s.length <= limit && s.trim().isNotEmpty && _unicode(s);

final class DocumentMetadata {
  DocumentMetadata._(this.title, this.author, BookDetails details)
    : language = details.language,
      publisher = details.publisher,
      identifiers = List.unmodifiable(details.identifiers),
      contributors = List.unmodifiable(details.contributors);
  final String? title, author, language, publisher;
  final List<String> identifiers, contributors;
}

extension DocumentInformation on DocumentSession {
  /// Basic metadata remains available even without the extended interface.
  Future<DocumentMetadata> get metadata => _run(
    () => _engineCall(DocumentFailure.malformed, () async {
      final b = _backend;
      final BookDetails d = b is MetadataBackend
          ? await (b as MetadataBackend).details(documentLimits)
          : (
              language: null,
              publisher: null,
              identifiers: const [],
              contributors: const [],
            );
      if (d.identifiers.length > documentLimits.items ||
          d.contributors.length > documentLimits.items ||
          [
            title,
            author,
            d.language,
            d.publisher,
            ...d.identifiers,
            ...d.contributors,
          ].whereType<String>().any(
            (s) => !_validString(s, documentLimits.label),
          ))
        throw _malformed;
      return DocumentMetadata._(title, author, d);
    }),
  );

  Future<CoverImage?> cover({required int maxWidth, required int maxHeight}) =>
      _run(() async {
        if (!capabilities.cover) throw _unsupported;
        if (maxWidth <= 0 ||
            maxHeight <= 0 ||
            maxWidth > maxPixels ~/ maxHeight) {
          throw ArgumentError('Invalid cover budget');
        }
        final image = await _engineCall(
          DocumentFailure.rendering,
          () =>
              (_backend as CoverBackend).cover(maxWidth, maxHeight, maxPixels),
        );
        if (image != null &&
            (image.width <= 0 ||
                image.width > maxWidth ||
                image.height <= 0 ||
                image.height > maxHeight ||
                image.bytes.length != image.width * image.height))
          throw _malformed;
        return image;
      });
}

sealed class DocumentTarget {
  const DocumentTarget();
}

final class FixedTarget extends DocumentTarget {
  const FixedTarget(this.page, {this.point = const (x: 0.0, y: 0.0)});
  final int page;
  final PagePoint point;
}

final class PassageTarget extends DocumentTarget {
  const PassageTarget(this.anchor);
  final String anchor;
}

typedef OutlineItem = ({int depth, String label, DocumentTarget? target});
typedef OutlineData = ({List<OutlineItem> items, int? next});

abstract interface class OutlineBackend {
  Future<OutlineData> outline(int offset, int limit, DocumentLimits limits);
}

typedef OutlineEntry = ({
  int depth,
  String label,
  DocumentLocation? destination,
});
typedef OutlineBatch = ({List<OutlineEntry> entries, OutlineCursor? next});

final class OutlineCursor {
  OutlineCursor._(this._layout, this._offset, this._depth);
  final DocumentLayout _layout;
  final int _offset, _depth;
}

typedef LinkData = ({List<PageRect> boxes, DocumentTarget target});

abstract interface class LinkBackend {
  /// Return internal actions only, in hit priority order.
  Future<List<LinkData>> links(int page, DocumentLimits limits);
}

typedef DocumentLink = ({List<PageRect> boxes, DocumentLocation destination});

bool _inside(PageRect box, PagePoint p) =>
    p.x >= box.left && p.x < box.right && p.y >= box.top && p.y < box.bottom;
bool _fits(PageRect box, DocumentPage page) =>
    box.right <= page.bounds.right && box.bottom <= page.bounds.bottom;

final class PageLinks {
  PageLinks._(this._page, this.links);
  final DocumentPage _page;
  final List<DocumentLink> links;

  DocumentLocation? hitTest(PagePoint point) {
    _page._layout._checkLive();
    _checkPoint(point, 0, 0, _page.bounds.right, _page.bounds.bottom);
    for (final link in links) {
      if (link.boxes.any((r) => _inside(r, point))) return link.destination;
    }
    return null;
  }
}

extension DocumentNavigation on DocumentLayout {
  void _checkLive() {
    if (_session._closing != null)
      throw StateError('Session closing or closed');
    _session._validate(this);
  }

  void _checkPage(DocumentPage page) {
    _session._validate(this);
    if (page._layout != this) throw StateError('Stale or foreign page');
  }

  DocumentLocation _destination(DocumentTarget target) {
    if (target is FixedTarget &&
        _session.kind == LayoutKind.fixed &&
        target.page >= 0 &&
        target.page < pageCount) {
      final p = target.point;
      if (p.x >= 0 && p.x <= 1 && p.y >= 0 && p.y <= 1) {
        return DocumentLocation._(
          _session._namespace,
          _session._key,
          null,
          target.page,
          p,
        );
      }
    } else if (target is PassageTarget &&
        _session.kind == LayoutKind.reflowable &&
        _validString(target.anchor, documentLimits.token)) {
      return DocumentLocation._(
        _session._namespace,
        _session._key,
        target.anchor,
        null,
        null,
      );
    }
    throw _invalid;
  }

  Future<OutlineBatch> outline({int limit = 32, OutlineCursor? cursor}) =>
      _session._run(() async {
        _session._validate(this);
        if (!_session.capabilities.outline) throw _unsupported;
        if (limit < 1 || limit > documentLimits.items)
          throw ArgumentError('Invalid outline limit');
        if (cursor != null && cursor._layout != this)
          throw StateError('Invalid outline cursor');
        final offset = cursor?._offset ?? 0;
        var depth = cursor?._depth ?? -1;
        return _engineCall(DocumentFailure.malformed, () async {
          final data = await (_session._backend as OutlineBackend).outline(
            offset,
            limit,
            documentLimits,
          );
          final next = data.next;
          if (data.items.length > limit ||
              next != null &&
                  (next <= offset || next != offset + data.items.length))
            throw _malformed;
          final entries = <OutlineEntry>[];
          for (final item in data.items) {
            if (item.depth < 0 ||
                item.depth > depth + 1 ||
                item.depth > documentLimits.depth ||
                !_validString(item.label, documentLimits.label))
              throw _malformed;
            depth = item.depth;
            entries.add((
              depth: depth,
              label: item.label,
              destination: item.target == null
                  ? null
                  : _destination(item.target!),
            ));
          }
          return (
            entries: List<OutlineEntry>.unmodifiable(entries),
            next: next == null ? null : OutlineCursor._(this, next, depth),
          );
        });
      });

  Future<PageLinks> links(DocumentPage page) => _session._run(() async {
    _checkPage(page);
    if (!_session.capabilities.links) throw _unsupported;
    return _engineCall(DocumentFailure.malformed, () async {
      final data = await (_session._backend as LinkBackend).links(
        page.index,
        documentLimits,
      );
      if (data.length > documentLimits.links) throw _malformed;
      final links = <DocumentLink>[];
      var count = 0;
      for (final item in data) {
        count += item.boxes.length;
        if (item.boxes.isEmpty ||
            count > documentLimits.linkBoxes ||
            item.boxes.any((r) => !_fits(r, page)))
          throw _malformed;
        links.add((
          boxes: List<PageRect>.unmodifiable(item.boxes),
          destination: _destination(item.target),
        ));
      }
      return PageLinks._(page, List.unmodifiable(links));
    });
  });
}
