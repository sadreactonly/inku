part of '../ink_documents.dart';

/// Logical UTF-16 text. Use an empty separator for a continuous passage.
typedef TextData = ({String text, String separator});
typedef TextCluster = ({int start, int end, List<PageRect> boxes});
typedef TextPosition = ({int page, int offset});

abstract interface class TextBackend {
  Future<TextData> text(int page, DocumentLimits limits);
}

abstract interface class GeometryBackend implements TextBackend {
  Future<List<TextCluster>> clusters(int page, DocumentLimits limits);
}

bool _high(int unit) => unit >= 0xd800 && unit <= 0xdbff;
bool _low(int unit) => unit >= 0xdc00 && unit <= 0xdfff;
bool _unicode(String s) {
  for (var i = 0; i < s.length; i++) {
    final unit = s.codeUnitAt(i);
    if (_high(unit)) {
      if (++i >= s.length || !_low(s.codeUnitAt(i))) return false;
    } else if (_low(unit))
      return false;
  }
  return true;
}

bool _boundary(String s, int i) =>
    i >= 0 && i <= s.length && (i == s.length || !_low(s.codeUnitAt(i)));
bool _before(TextPosition a, TextPosition b) =>
    a.page < b.page || a.page == b.page && a.offset < b.offset;

final class PageText {
  PageText._(this.page, this._text, this._separator, this._clusters);
  final DocumentPage page;
  final String _text, _separator;
  String get text {
    page._layout._checkLive();
    return _text;
  }

  String get separator {
    page._layout._checkLive();
    return _separator;
  }

  final List<TextCluster>? _clusters;
  List<TextCluster> get clusters {
    page._layout._checkLive();
    return _clusters ?? (throw _unsupported);
  }

  TextCluster? hitTest(PagePoint point) {
    final spans = clusters;
    _checkPoint(point, 0, 0, page.bounds.right, page.bounds.bottom);
    for (final span in spans) {
      if (span.boxes.any((box) => _inside(box, point))) return span;
    }
    return null;
  }

  /// Drag between two ink clusters, including both endpoint clusters.
  TextSelection? drag(PagePoint from, PageText other, PagePoint to) {
    if (page._layout != other.page._layout)
      throw StateError('Foreign text snapshot');
    final a = hitTest(from), b = other.hitTest(to);
    if (a == null || b == null) return null;
    final reverse =
        page.index > other.page.index ||
        page.index == other.page.index && a.start > b.start;
    return reverse
        ? other.select(b.start, this, a.end)
        : select(a.start, other, b.end);
  }

  /// Normalize direction and expand partial clusters outwards.
  TextSelection? select(int offset, PageText other, int otherOffset) {
    page._layout._checkLive();
    if (page._layout != other.page._layout)
      throw StateError('Foreign text snapshot');
    if (!_boundary(text, offset) || !_boundary(other.text, otherOffset))
      throw ArgumentError('Invalid text boundary');
    final a = (page: page.index, offset: offset),
        b = (page: other.page.index, offset: otherOffset);
    if (_clusters == null) throw _unsupported;
    if (a == b) return null;
    if (_before(b, a)) return other.select(otherOffset, this, offset);
    if (offset == text.length && otherOffset == 0 && separator.isEmpty) {
      if (b.page == a.page + 1) return null;
      throw ArgumentError('Use endpoints on selected text');
    }
    for (final c in clusters) {
      if (c.start < offset && offset < c.end) offset = c.start;
    }
    for (final c in other.clusters) {
      if (c.start < otherOffset && otherOffset < c.end) otherOffset = c.end;
    }
    return TextSelection._(
      page._layout,
      (page: a.page, offset: offset),
      (page: b.page, offset: otherOffset),
    );
  }
}

final class TextFragment {
  TextFragment._(this.text, this.boxes);
  final String text;
  final List<PageRect> boxes;

  /// Clip in page units first. Only visible rectangles reach the pixel mapper.
  List<PageRect> visibleBoxes(RenderRegion region) {
    final result = <PageRect>[];
    final s = region.source;
    for (final b in boxes) {
      final l = b.left.clamp(s.left, s.right),
          r = b.right.clamp(s.left, s.right);
      final t = b.top.clamp(s.top, s.bottom),
          bottom = b.bottom.clamp(s.top, s.bottom);
      if (l >= r || t >= bottom) continue;
      final a = region.toPixels((x: l, y: t)),
          z = region.toPixels((x: r, y: bottom));
      result.add(PageRect(a.x, a.y, z.x, z.y));
    }
    return List.unmodifiable(result);
  }
}

/// Half-open range in a single layout. Fetch only the visible fragment.
final class TextSelection {
  TextSelection._(this._layout, this.start, this.end);
  final DocumentLayout _layout;
  final TextPosition start, end;

  Future<TextFragment> fragment(int index) => _layout._session._run(() async {
    _layout._session._validate(_layout);
    RangeError.checkValueInInterval(index, start.page, end.page);
    final snapshot = await _layout._text(await _layout._page(index));
    final from = index == start.page ? start.offset : 0;
    final to = index == end.page ? end.offset : snapshot._text.length;
    if (!_boundary(snapshot._text, from) || !_boundary(snapshot._text, to))
      throw _invalid;
    final boxes = <PageRect>[];
    if (from < to && snapshot._clusters != null) {
      for (final c in snapshot._clusters) {
        if (c.start < to && c.end > from) boxes.addAll(c.boxes);
      }
    }
    return TextFragment._(
      snapshot._text.substring(from, to) +
          (index < end.page ? snapshot._separator : ''),
      List.unmodifiable(boxes),
    );
  });
}

extension DocumentText on DocumentLayout {
  Future<PageText> text(DocumentPage page) => _session._run(() async {
    _checkPage(page);
    return _text(page);
  });

  Future<TextData> _read(int index) async {
    if (!_session.capabilities.text) throw _unsupported;
    final data = await _engineCall(
      DocumentFailure.malformed,
      () => (_session._backend as TextBackend).text(index, documentLimits),
    );
    if (data.text.length > documentLimits.text ||
        data.separator.length > 1 ||
        !_unicode(data.text) ||
        !const {'', ' ', '\n'}.contains(data.separator))
      throw _malformed;
    return data;
  }

  Future<PageText> _text(DocumentPage page) async {
    final data = await _read(page.index);
    final separator = page.index == pageCount - 1 ? '' : data.separator;
    if (!_session.capabilities.geometry)
      return PageText._(page, data.text, separator, null);
    return _engineCall(DocumentFailure.malformed, () async {
      final spans = await (_session._backend as GeometryBackend).clusters(
        page.index,
        documentLimits,
      );
      if (spans.length > documentLimits.clusters) throw _malformed;
      var end = 0, count = 0;
      final copy = <TextCluster>[];
      for (final c in spans) {
        count += c.boxes.length;
        if (c.start < end ||
            c.end <= c.start ||
            !_boundary(data.text, c.start) ||
            !_boundary(data.text, c.end) ||
            count > documentLimits.boxes ||
            c.boxes.any((r) => !_fits(r, page)))
          throw _malformed;
        copy.add((
          start: c.start,
          end: c.end,
          boxes: List<PageRect>.unmodifiable(c.boxes),
        ));
        end = c.end;
      }
      return PageText._(page, data.text, separator, List.unmodifiable(copy));
    });
  }
}
