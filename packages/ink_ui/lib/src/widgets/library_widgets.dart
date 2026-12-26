part of '../framework.dart';

/// Fixed-height, vertically scrolling rows. Only visible rows build their cells.
class GridView extends StatelessWidget {
  const GridView.builder({
    required this.controller,
    required this.crossAxisCount,
    required this.mainAxisExtent,
    required this.itemCount,
    required this.itemBuilder,
    this.crossAxisSpacing = 0,
    this.mainAxisSpacing = 0,
    super.key,
  });
  final ScrollController controller;
  final int crossAxisCount,
      mainAxisExtent,
      itemCount,
      crossAxisSpacing,
      mainAxisSpacing;
  final Widget Function(BuildContext, int) itemBuilder;
  @override
  Widget build(BuildContext context) {
    final n = crossAxisCount;
    if (n <= 0) throw RangeError.value(n, 'crossAxisCount');
    _nonNegative(itemCount, 'itemCount');
    _nonNegative(crossAxisSpacing, 'crossAxisSpacing');
    return ListView.builder(
      controller: controller,
      itemExtent: mainAxisExtent,
      itemSpacing: mainAxisSpacing,
      itemCount: (itemCount + n - 1) ~/ n,
      itemBuilder: (context, row) =>
          _gridRow(row, n, crossAxisSpacing, itemCount, itemBuilder),
    );
  }
}

Row _gridRow(
  int row,
  int n,
  int crossAxisSpacing,
  int itemCount,
  Widget Function(BuildContext, int) itemBuilder,
) => Row(
  spacing: crossAxisSpacing,
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    for (int i = row * n; i < (row + 1) * n; i++)
      Expanded(
        key: ValueKey(i),
        child: i < itemCount
            ? Builder(builder: (c) => itemBuilder(c, i))
            : const SizedBox(),
      ),
  ],
);

enum BoxFit { contain, cover, fill }

/// Pass immutable byte buffers. Replacing the buffer invalidates the decoded image.
class Image extends StatefulWidget {
  const Image.memory(
    this.bytes, {
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.errorBuilder,
    super.key,
  }) : _source = null;
  const Image.grayscale(
    this.bytes, {
    required int sourceWidth,
    required int sourceHeight,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.errorBuilder,
    super.key,
  }) : _source = (sourceWidth, sourceHeight);
  final Uint8List bytes;
  final (int, int)? _source;
  final int? width, height;
  final BoxFit fit;
  final Widget Function(BuildContext, Object, StackTrace?)? errorBuilder;
  @override
  State<Image> createState() => _ImageState();
}

class _ImageState extends State<Image> {
  Uint8List? pixels;
  late int w, h;
  Object? error;
  StackTrace? trace;
  @override
  void initState() => _decode();
  @override
  void didUpdateWidget(Image oldWidget) {
    if (widget.bytes != oldWidget.bytes || widget._source != oldWidget._source)
      _decode();
  }

  void _decode() {
    pixels = null;
    error = null;
    trace = null;
    try {
      final bytes = widget.bytes;
      if (widget._source case (final width, final height)) {
        if (width <= 0 ||
            height <= 0 ||
            width > bytes.length ||
            bytes.length ~/ width != height ||
            bytes.length % width != 0)
          throw const FormatException('Invalid grayscale dimensions');
        w = width;
        h = height;
        pixels = bytes;
        return;
      }
      final codec.Decoder decoder;
      if (bytes.length >= 2 && bytes[0] == 255 && bytes[1] == 216) {
        final jpeg = decodeJpegGrayscale(bytes);
        w = jpeg.width;
        h = jpeg.height;
        pixels = jpeg.pixels;
        return;
      } else if (bytes.length >= 8 && bytes[0] == 137 && bytes[1] == 80) {
        decoder = codec.PngDecoder();
      } else {
        throw const FormatException('Expected PNG or JPEG');
      }
      final info = decoder.startDecode(bytes);
      if (info == null ||
          info.width <= 0 ||
          info.height <= 0 ||
          info.width > 8000000 ~/ info.height)
        throw const FormatException('Invalid image or over 8 megapixels');
      final frame = decoder.decodeFrame(0);
      if (frame == null) throw const FormatException('Invalid image data');
      w = frame.width;
      h = frame.height;
      final gray = Uint8List(w * h);
      int i = 0;
      for (final p in frame) {
        final luma =
            (p.rNormalized * 0.299 +
            p.gNormalized * 0.587 +
            p.bNormalized * 0.114);
        gray[i++] = (255 * (1 - (1 - luma) * p.aNormalized)).round().clamp(
          0,
          255,
        );
      }
      pixels = gray;
    } catch (e, st) {
      error = e;
      trace = st;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (error != null) {
      final fallback = widget.errorBuilder;
      if (fallback == null) Error.throwWithStackTrace(error!, trace!);
      return SizedBox(
        width: widget.width,
        height: widget.height,
        child: fallback(context, error!, trace),
      );
    }
    return _Bitmap(
      pixels!,
      w,
      h,
      widget.width,
      widget.height,
      widget.fit,
      widget.bytes,
    );
  }
}

typedef BlitGray =
    void Function(Uint8List pixels, int offset, int pitch, Rect area);

typedef ScaleGray =
    void Function(Uint8List src, Uint8List dst, int sw, int sh, int dw, int dh);

// Keep identity tokens rather than the full source buffers in the LRU.
class _ThumbnailCache {
  _ThumbnailCache(this.scale, this.budget);
  final ScaleGray? scale;
  final int budget;
  final _tokens = Expando<Object>();
  final _entries = <(Object, int, int, int, int), Uint8List>{};
  int used = 0, hits = 0, misses = 0, evictions = 0;
  void clear() {
    _entries.clear();
    used = 0;
  }

  Uint8List? get(_Bitmap image, int w, int h) {
    final sw = image.sourceWidth, sh = image.sourceHeight;
    if ((sw == w && sh == h) || budget <= 0 || w > budget ~/ h) return null;
    final key = (_tokens[image.identity] ??= Object(), sw, sh, w, h);
    final cached = _entries.remove(key);
    if (cached != null) {
      hits++;
      return _entries[key] = cached;
    }
    misses++;
    // A scaled buffer is only borrowed during synchronous painting. Once
    // evicted it can be overwritten without retaining a separate free list.
    Uint8List? recycled;
    while (used + w * h > budget || _entries.length >= 128) {
      final old = _entries.remove(_entries.keys.first)!;
      used -= old.length;
      if (old.length == w * h) recycled = old;
      evictions++;
    }
    final output = recycled ?? Uint8List(w * h);
    final native = scale;
    if (native != null) {
      native(image.pixels, output, sw, sh, w, h);
    } else {
      for (int y = 0; y < h; y++) {
        final start = (y * sh ~/ h) * sw;
        for (int x = 0; x < w; x++) {
          output[y * w + x] = image.pixels[start + x * sw ~/ w];
        }
      }
    }
    used += output.length;
    return _entries[key] = output;
  }
}

class _Bitmap extends Widget {
  const _Bitmap(
    this.pixels,
    this.sourceWidth,
    this.sourceHeight,
    this.width,
    this.height,
    this.fit,
    this.identity,
  );
  final Uint8List identity;
  final Uint8List pixels;
  final int sourceWidth, sourceHeight;
  final int? width, height;
  final BoxFit fit;
  _Box _layoutBitmap(BoxConstraints limits) {
    final ratio = sourceWidth / sourceHeight;
    final w =
        width ?? (height == null ? sourceWidth : (height! * ratio).round());
    final h = height ?? (w / ratio).round();
    final size = limits.constrain(Size(w, h));
    return _Box(size.width, size.height, image: this);
  }

  void _paint(_Canvas canvas, int x, int y, int w, int h) {
    if (w == 0 || h == 0) return;
    final sx = w / sourceWidth, sy = h / sourceHeight;
    final scale = fit == BoxFit.cover ? max(sx, sy) : min(sx, sy);
    final dw = fit == BoxFit.fill ? w : max(1, (sourceWidth * scale).round());
    final dh = fit == BoxFit.fill ? h : max(1, (sourceHeight * scale).round());
    final left = x + (w - dw) ~/ 2, top = y + (h - dh) ~/ 2;
    final clip = _intersection(canvas.clip, x, y, w, h);
    if (clip == null) return;
    final area = _intersection(clip, left, top, dw, dh);
    if (area == null) return;
    final scaled = canvas.thumbnails.get(this, dw, dh);
    if (scaled != null) {
      final blit = canvas.blitGray;
      if (blit != null) {
        blit(scaled, (area.y - top) * dw + area.x - left, dw, area);
        return;
      }
      for (int row = area.y; row < area.y + area.h; row++) {
        final dst = row * canvas.width + area.x;
        canvas.pixels.setRange(
          dst,
          dst + area.w,
          scaled,
          (row - top) * dw + area.x - left,
        );
      }
      return;
    }
    for (int row = area.y; row < area.y + area.h; row++) {
      final src = ((row - top) * sourceHeight ~/ dh) * sourceWidth;
      int dst = row * canvas.width + area.x;
      if (sourceWidth == dw) {
        canvas.pixels.setRange(dst, dst + area.w, pixels, src + area.x - left);
      } else {
        for (int col = area.x; col < area.x + area.w; col++) {
          canvas.pixels[dst++] = pixels[src + (col - left) * sourceWidth ~/ dw];
        }
      }
    }
  }
}

/// A styled run followed by its descendants, in reading order.
class TextSpan {
  const TextSpan({this.text, this.style, this.children = const []});
  final String? text;
  final TextStyle? style;
  final List<TextSpan> children;

  Iterable<(String, TextStyle)> _runs(TextStyle parent) sync* {
    final effective = style == null
        ? parent
        : TextStyle(
            fontSize: style!._fontSize ?? parent.fontSize,
            color: style!.color ?? parent.color,
          );
    if (text != null) yield (text!, effective);
    for (final child in children) {
      yield* child._runs(effective);
    }
  }
}

typedef _Run = ({String text, TextStyle style, int width});

/// Greedy wrapping, explicit newlines and bottom-aligned mixed-size runs.
/// Like Paragraph, collapses horizontal whitespace and clips excess lines.
class RichText extends StatelessWidget {
  const RichText({
    required this.text,
    this.textAlign = TextAlign.left,
    this.maxLines,
    int? lineSpacing,
    super.key,
  }) : _lineSpacing = lineSpacing;
  final TextSpan text;
  final TextAlign textAlign;
  final int? maxLines;
  final int? _lineSpacing;
  int get lineSpacing => _lineSpacing ?? 0;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (ctx, limits) {
      final lineSpacing = _lineSpacing ?? DefaultTextHeightBehavior.of(context);
      _nonNegative(lineSpacing, 'lineSpacing');
      final limit = _nonNegative(maxLines ?? limits.maxHeight, 'maxLines');
      final width = limits.maxWidth;
      if (limit == 0 || width == 0) return const SizedBox();
      final measure = (ctx as _Element).app.measureText;
      final lines = <Widget>[];
      final line = <_Run>[], word = <_Run>[];
      int used = 0, remaining = limits.maxHeight;
      TextStyle? space;
      _Run run(String data, TextStyle style) {
        final size = style.fontSize;
        if (size < 1) throw RangeError.value(size, 'fontSize');
        final extent =
            measure?.call(data, size) ?? data.length * max(8, size ~/ 8 * 8);
        return (text: data, style: style, width: extent);
      }

      // Rasterize adjoining words of the same style together.
      Iterable<_Run> coalesce() sync* {
        for (int i = 0; i < line.length;) {
          final style = line[i].style;
          final text = StringBuffer();
          var extent = 0;
          do {
            final part = line[i++];
            text.write(part.text.isEmpty ? ' ' : part.text);
            extent += part.width;
          } while (i < line.length && identical(line[i].style, style));
          yield (text: text.toString(), style: style, width: extent);
        }
      }

      bool flush(int emptyHeight) {
        final height = line.isEmpty
            ? emptyHeight
            : line.fold<int>(0, (v, r) => max(v, r.style.fontSize));
        if (height > remaining || lines.length >= limit) return false;
        lines.add(
          SizedBox(
            height: height,
            child: Row(
              mainAxisSize: MainAxisSize.max,
              mainAxisAlignment: switch (textAlign) {
                TextAlign.left => MainAxisAlignment.start,
                TextAlign.center => MainAxisAlignment.center,
                TextAlign.right => MainAxisAlignment.end,
              },
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final r in coalesce())
                  SizedBox(
                    width: r.width,
                    height: r.style.fontSize,
                    child: Text(
                      r.text,
                      style: r.style,
                      textAlign: TextAlign.left,
                    ),
                  ),
              ],
            ),
          ),
        );
        remaining -= height + lineSpacing;
        used = 0;
        line.clear();
        return lines.length < limit && remaining > 0;
      }

      bool commit() {
        if (word.isEmpty) return true;
        final length = word.fold<int>(0, (v, r) => v + r.width);
        final gap = space == null ? 0 : run(' ', space!).width;
        if (line.isNotEmpty && used + gap + length > width && !flush(0))
          return false;
        if (line.isNotEmpty && gap > 0) {
          line.add((text: '', style: space!, width: gap));
          used += gap;
        }
        for (final r in word) {
          if (r.width > width - used && line.isNotEmpty && !flush(0))
            return false;
          final extent = min(r.width, width);
          if (extent > 0)
            line.add((text: r.text, style: r.style, width: extent));
          used += extent;
        }
        space = null;
        word.clear();
        return true;
      }

      final tokens = RegExp(r'\n|[^\S\n]+|\S+');
      bool done = false;
      outer:
      for (final (data, style) in text._runs(DefaultTextStyle.of(ctx))) {
        for (final match in tokens.allMatches(data)) {
          final token = match[0]!;
          if (token.trim().isNotEmpty) {
            word.add(run(token, style));
            continue;
          }
          if (!commit()) {
            done = true;
            break outer;
          }
          if (token == '\n') {
            space = null;
            if (!flush(style.fontSize)) {
              done = true;
              break outer;
            }
          } else {
            space = style;
          }
        }
      }
      if (!done && commit() && line.isNotEmpty) flush(0);
      return Column(
        spacing: lineSpacing,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: lines,
      );
    },
  );
}
