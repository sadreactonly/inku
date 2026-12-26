part of '../ink_documents.dart';

/// Edge coordinates in page units, increasing right and down.
final class PageRect {
  PageRect(this.left, this.top, this.right, this.bottom) {
    if (!left.isFinite ||
        !top.isFinite ||
        !right.isFinite ||
        !bottom.isFinite ||
        left < 0 ||
        top < 0 ||
        right <= left ||
        bottom <= top) {
      throw ArgumentError(
        'Expected finite, nonnegative edges with positive area',
      );
    }
  }

  final double left, top, right, bottom;
  double get width => right - left;
  double get height => bottom - top;
}

typedef PagePoint = ({double x, double y});

/// The source edges map to the outer pixel edges (0,0) and (width,height).
final class RenderRegion {
  RenderRegion._(this.source, this.width, this.height);

  final PageRect source;
  final int width, height;

  PagePoint toPixels(PagePoint point) {
    _checkPoint(point, source.left, source.top, source.right, source.bottom);
    return (
      x: (point.x - source.left) / source.width * width,
      y: (point.y - source.top) / source.height * height,
    );
  }

  PagePoint toPage(PagePoint point) {
    _checkPoint(point, 0, 0, width.toDouble(), height.toDouble());
    return (
      x: point.x == width
          ? source.right
          : source.left + point.x / width * source.width,
      y: point.y == height
          ? source.bottom
          : source.top + point.y / height * source.height,
    );
  }
}

void _checkPoint(
  PagePoint point,
  double left,
  double top,
  double right,
  double bottom,
) {
  if (!point.x.isFinite ||
      !point.y.isFinite ||
      point.x < left ||
      point.y < top ||
      point.x > right ||
      point.y > bottom) {
    throw ArgumentError('Point outside region');
  }
}

/// Packed row-major Gray8 pixels, black 0 to white 255. Valid after close.
final class PageRaster {
  PageRaster._(this.region, this.bytes);
  final RenderRegion region;
  final Uint8List bytes;
  int get width => region.width;
  int get height => region.height;
}
