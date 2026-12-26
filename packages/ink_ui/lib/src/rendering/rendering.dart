part of '../framework.dart';

typedef Rect = ({int x, int y, int w, int h});

Rect? _intersection(Rect rect, int left, int top, int width, int height) {
  final x = max(left, rect.x), y = max(top, rect.y);
  final w = min(left + width, rect.x + rect.w) - x;
  final h = min(top + height, rect.y + rect.h) - y;
  return w > 0 && h > 0 ? (x: x, y: y, w: w, h: h) : null;
}

Rect? _union(Rect? a, Rect? b) {
  if (a == null) return b;
  if (b == null) return a;
  final x = min(a.x, b.x), y = min(a.y, b.y);
  return (
    x: x,
    y: y,
    w: max(a.x + a.w, b.x + b.w) - x,
    h: max(a.y + a.h, b.y + b.h) - y,
  );
}

enum _Mark { radio, toggle, check }

class _Box {
  _Box(
    this.w,
    this.h, {
    this.label,
    this.textColor,
    this.icon,
    this.painter,
    this.image,
    this.mask,
    this.button,
    this.onTap,
    this.onTapX,
    this.region,
    this.word,
    this.focus,
    this.checked,
    this.mark,
    this.enabled = true,
    this.ignore = false,
    this.absorb = false,
    this.decoration,
    this.viewport = false,
    this.rule = false,
    this.dark = false,
  });
  final int w, h;
  final String? label;
  final int? textColor;
  final IconData? icon;
  final CustomPainter? painter;
  final _Bitmap? image;
  final TextMask? mask;
  final Button? button;
  final void Function()? onTap;
  final void Function(int)? onTapX;
  final FocusNode? focus;
  final TapRegion? region;
  final _WordTarget? word;
  final bool? checked;
  final _Mark? mark;
  final bool enabled, ignore, absorb;
  final _DecoratedBox? decoration;
  final bool rule, dark, viewport;
  int x = 0, y = 0;
  final children = <_Box>[];

  void place(_Box child, {int? left, int? top}) {
    child.x = left ?? (w - child.w) ~/ 2;
    child.y = top ?? (h - child.h) ~/ 2;
    children.add(child);
  }

  void Function()? hit(int px, int py) {
    if (ignore || px < 0 || py < 0 || px >= w || py >= h) return null;
    if (absorb) return () {};
    if (focus != null) {
      final action = children.single.hit(px, py);
      return () {
        focus!.requestFocus();
        action?.call();
      };
    }
    for (final child in children.reversed) {
      final action = child.hit(px - child.x, py - child.y);
      if (action != null) return action;
    }
    final horizontal = onTapX;
    if (horizontal != null) return () => horizontal(px);
    return onTap ?? button?.onPressed;
  }

  Rect? changesSince(_Box old, int parentX, int parentY) {
    final left = parentX + x, top = parentY + y;
    // Include vacated pixels when a label shrinks or a child moves.
    if (runtimeType != old.runtimeType ||
        painter.runtimeType != old.painter.runtimeType ||
        (painter != null &&
            painter != old.painter &&
            painter!.shouldRepaint(old.painter!)) ||
        x != old.x ||
        y != old.y ||
        w != old.w ||
        h != old.h ||
        label != old.label ||
        textColor != old.textColor ||
        icon != old.icon ||
        image?.pixels != old.image?.pixels ||
        image?.sourceWidth != old.image?.sourceWidth ||
        image?.fit != old.image?.fit ||
        !identical(mask, old.mask) ||
        checked != old.checked ||
        enabled != old.enabled ||
        mark != old.mark ||
        decoration?.background != old.decoration?.background ||
        decoration?.borderWidth != old.decoration?.borderWidth ||
        viewport != old.viewport ||
        rule != old.rule ||
        dark != old.dark ||
        button?.filled != old.button?.filled ||
        (!viewport && children.length != old.children.length)) {
      return _union(
        (x: parentX + old.x, y: parentY + old.y, w: old.w, h: old.h),
        (x: left, y: top, w: w, h: h),
      );
    }
    Rect? changed;
    final common = min(children.length, old.children.length);
    final longer = children.length > old.children.length
        ? children
        : old.children;
    for (var i = common; i < longer.length; i++) {
      final box = longer[i];
      if (box is _BarrierBox) continue;
      changed = _union(changed, (
        x: left + box.x,
        y: top + box.y,
        w: box.w,
        h: box.h,
      ));
    }
    for (var i = 0; i < common; i++) {
      changed = _union(
        changed,
        children[i].changesSince(old.children[i], left, top),
      );
    }
    if (viewport && changed != null)
      return _intersection(changed, left, top, w, h);
    return changed;
  }

  void paint(_Canvas canvas, int left, int top, int ink) {
    final clip = canvas.clip;
    if (left >= clip.x + clip.w ||
        top >= clip.y + clip.h ||
        left + w <= clip.x ||
        top + h <= clip.y) {
      return;
    }
    if (viewport) {
      final area = _intersection(clip, left, top, w, h);
      if (area == null) return;
      canvas = _Canvas(
        canvas.pixels,
        canvas.width,
        canvas.font,
        area,
        canvas.blitMask,
        canvas.thumbnails,
        canvas.blitGray,
      );
    }
    painter?.paint(Canvas._(canvas, left, top), Size(w, h));
    final background = decoration?.background;
    if (background != null) canvas.fill(left, top, w, h, background);
    final b = decoration?.borderWidth ?? 0;
    if (b > 0) {
      if (2 * b >= min(w, h)) {
        canvas.fill(left, top, w, h, ink);
      } else {
        canvas.fill(left, top, w, b, ink);
        canvas.fill(left, top + h - b, w, b, ink);
        canvas.fill(left, top + b, b, h - 2 * b, ink);
        canvas.fill(left + w - b, top + b, b, h - 2 * b, ink);
      }
    }
    if (rule || button != null) canvas.fill(left, top, w, h, textColor ?? ink);
    if (button != null) {
      if (button!.filled) {
        ink = 255 - ink;
      } else {
        canvas.fill(left + 5, top + 5, w - 10, h - 10, 255 - ink);
      }
    }
    image?._paint(canvas, left, top, w, h);
    icon?._paint(canvas, left, top, w, textColor ?? ink);
    final glyphMask = mask;
    if (glyphMask != null) {
      canvas.drawMask(left, top, glyphMask, textColor ?? ink);
    } else if (label != null) {
      canvas.text(left, top, label!, h ~/ 8, textColor ?? ink);
    }
    if (mark != null) {
      final fg = enabled ? ink : 128;
      final bg = 255 - ink;
      switch (mark!) {
        case _Mark.radio:
          canvas.disk(left + 24, top + 24, 24, fg);
          canvas.disk(left + 24, top + 24, 20, bg);
          if (checked!) canvas.disk(left + 24, top + 24, 13, fg);
        case _Mark.toggle:
          canvas.fill(left, top, w, h, fg);
          canvas.fill(left + 4, top + 4, w - 8, h - 8, bg);
          canvas.fill(left + (checked! ? w - 40 : 8), top + 8, 32, 32, fg);
        case _Mark.check:
          canvas.fill(left, top, w, h, fg);
          canvas.fill(left + 4, top + 4, w - 8, h - 8, bg);
          if (checked!) canvas.text(left + 8, top + 8, 'X', 4, fg);
      }
    }
    for (final child in children) {
      child.paint(canvas, left + child.x, top + child.y, ink);
    }
  }
}

_Box _layout(
  Widget widget,
  List<_Element> children,
  BoxConstraints constraints,
  RasterizeText? rasterizeText,
  _Element element,
) {
  final w = constraints.maxWidth, h = constraints.maxHeight;
  _Box sized(int width, int height, {Button? button}) {
    final size = constraints.constrain(Size(width, height));
    return _Box(
      size.width,
      size.height,
      button: button,
      decoration: widget is _DecoratedBox ? widget : null,
    );
  }

  _Box control(
    _Mark mark,
    bool selected,
    bool enabled,
    void Function()? action,
  ) {
    final width = mark == _Mark.toggle ? 96 : 48;
    if (w < width || h < 48) throw StateError('Insufficient space for control');
    final size = constraints.constrain(Size(width + 32, 80));
    return _Box(size.width, size.height, onTap: enabled ? action : null)
      ..place(_Box(width, 48, mark: mark, checked: selected, enabled: enabled));
  }

  switch (widget) {
    case StatelessWidget() || StatefulWidget():
      return children.single.layout(constraints);
    case _FocusTarget():
      final child = children.single.layout(constraints);
      return _Box(child.w, child.h, focus: widget.node)..place(child);
    case CustomPaint():
      final child = children.isEmpty
          ? null
          : children.single.layout(constraints);
      final size = constraints.constrain(
        child == null ? widget.size ?? Size(0, 0) : Size(child.w, child.h),
      );
      final result = _Box(
        size.width,
        size.height,
        painter: widget.painter,
        viewport: true,
      );
      if (child != null) result.place(child);
      return result;
    case ClipRect():
      final child = children.single.layout(constraints);
      return _Box(child.w, child.h, viewport: true)..place(child);
    case Baseline():
      final child = children.single.layout(BoxConstraints.loose(Size(w, h)));
      final baseline =
          child.mask?.baseline ??
          (child.label == null ? child.h : (child.h * 0.8).round());
      final shift = max(0, widget.baseline - baseline);
      final size = constraints.constrain(Size(child.w, child.h + shift));
      return _Box(size.width, size.height, viewport: true)
        ..place(child, left: 0, top: shift);
    case RotatedBox():
      final turns = widget.quarterTurns % 4;
      final child = children.single.layout(
        turns.isOdd
            ? BoxConstraints(
                minWidth: constraints.minHeight,
                maxWidth: h,
                minHeight: constraints.minWidth,
                maxHeight: w,
              )
            : constraints,
      );
      return turns == 0
          ? child
          : _TransformBox(
              turns.isOdd ? child.h : child.w,
              turns.isOdd ? child.w : child.h,
              child,
              turns,
              BoxFit.fill,
            );
    case FittedBox():
      final child = children.single.layout(
        BoxConstraints.loose(Size(element.app.width, element.app.height)),
      );
      return _TransformBox(w, h, child, 0, widget.fit);
    case _ScrollBody():
      final child = children.single.layout(
        BoxConstraints(minWidth: w, maxWidth: w, maxHeight: 1 << 24),
      );
      final controller = widget.controller;
      controller._max = max(0, child.h - h);
      controller._offset = min(controller._offset, controller._max);
      return _Box(w, h, viewport: true)
        ..place(child, left: 0, top: -controller.offset);
    case Scrollbar():
      final child = children.single.layout(constraints);
      final c = widget.controller;
      final result = _Box(child.w, child.h)..place(child);
      if (c.maxScrollExtent > 0 && child.h > 0) {
        final height = max(
          1,
          child.h * child.h ~/ (child.h + c.maxScrollExtent),
        );
        final width = min(child.w, _nonNegative(widget.thickness, 'thickness'));
        result.place(
          _Box(width, height, rule: true),
          left: child.w - width,
          top: (child.h - height) * c.offset ~/ c.maxScrollExtent,
        );
      }
      return result;
    case Offstage():
      if (widget.offstage) return sized(0, 0);
      return children.single.layout(constraints);
    case AbsorbPointer():
      final child = children.single.layout(constraints);
      return _Box(child.w, child.h, absorb: widget.absorbing)..place(child);
    case FractionallySizedBox():
      int? scale(int extent, double? factor) {
        if (factor == null) return null;
        if (!factor.isFinite || factor < 0)
          throw ArgumentError.value(factor, 'factor');
        return (extent * factor).round();
      }
      final width = scale(w, widget.widthFactor);
      final height = scale(h, widget.heightFactor);
      final child = children.single.layout(
        BoxConstraints(
          minWidth: width ?? constraints.minWidth,
          maxWidth: width ?? w,
          minHeight: height ?? constraints.minHeight,
          maxHeight: height ?? h,
        ),
      );
      final size = constraints.constrain(Size(child.w, child.h));
      final pos = widget.alignment._position(
        size.width - child.w,
        size.height - child.h,
      );
      return _Box(size.width, size.height, viewport: true)
        ..place(child, left: pos.dx, top: pos.dy);
    case Positioned():
      throw StateError('Positioned must be a direct child of Stack');
    case IgnorePointer():
      final child = children.single.layout(constraints);
      return _Box(child.w, child.h, ignore: widget.ignoring)..place(child);
    case ConstrainedBox():
      final c = widget.constraints;
      return children.single.layout(
        BoxConstraints(
          minWidth: c.minWidth.clamp(constraints.minWidth, w),
          maxWidth: c.maxWidth.clamp(constraints.minWidth, w),
          minHeight: c.minHeight.clamp(constraints.minHeight, h),
          maxHeight: c.maxHeight.clamp(constraints.minHeight, h),
        ),
      );
    case IndexedStack():
      final box = _Box(w, h);
      final index = widget.index;
      if (index == null || children.isEmpty) return box;
      final child = children[index].layout(BoxConstraints.loose(Size(w, h)));
      final offset = widget.alignment._position(w - child.w, h - child.h);
      return box..place(child, left: offset.dx, top: offset.dy);
    case Switch():
      return control(
        _Mark.toggle,
        widget.value,
        widget.onChanged != null,
        () => widget.onChanged?.call(!widget.value),
      );
    case Radio():
      final radio = widget._resolved(element);
      return control(
        _Mark.radio,
        radio.value == radio.groupValue,
        radio._enabled,
        radio._select,
      );
    case _CheckMark():
      return control(_Mark.check, widget.value, widget.enabled, null);
    case Slider():
      return widget._layoutSlider(constraints);
    case LinearProgressIndicator():
      if (!widget.value.isFinite)
        throw ArgumentError.value(widget.value, 'value');
      final box = sized(w, _nonNegative(widget.minHeight, 'minHeight'));
      final fill = (w * widget.value.clamp(0, 1)).round();
      return box
        ..place(_Box(w, min(2, box.h), rule: true), top: box.h - min(2, box.h))
        ..place(_Box(fill, box.h, rule: true), left: 0);
    case _Viewport():
      final box = _Box(w, h, viewport: true);
      final limits = BoxConstraints.tight(Size(w, widget.extent));
      for (final (i, child) in children.indexed) {
        box.place(
          child.layout(limits),
          top: i * widget.stride - widget.skip,
          left: 0,
        );
      }
      return box;
    case _Pages():
      var base = children.length - 1;
      while (base > 0 && children[base].widget is _DialogRoute) {
        base--;
      }
      if (base == children.length - 1) return children.last.layout(constraints);
      final nav = Navigator.of(element);
      final layers = _Box(w, h)
        ..place(children[base].layout(constraints), left: 0, top: 0);
      for (final entry in children.skip(base + 1)) {
        final route = entry.widget as _DialogRoute;
        final overlay = _Box(
          w,
          h,
          onTap: () {
            if (route.dismissible && nav._pages.lastOrNull == route) nav.pop();
          },
        );
        final inset = route.alignment == Alignment.center ? 48 : 0;
        final panel = entry.layout(
          BoxConstraints.loose(Size(max(0, w - inset), max(0, h - inset))),
        );
        final position = route.alignment._position(w - panel.w, h - panel.h);
        overlay.place(panel, left: position.dx, top: position.dy);
        layers.place(overlay);
      }
      return layers;
    case ModalBarrier():
      return _BarrierBox(w, h, widget);
    case _Portal():
      final base = children.first.layout(constraints);
      if (children.length > 1)
        Overlay.of(element)._pending.addAll(children.skip(1));
      return base;
    case CompositedTransformTarget():
    case CompositedTransformFollower():
    case _ToolbarAnchor():
      if (widget is! CompositedTransformTarget) element.app._hasLinks = true;
      return _LinkBox(
        widget is _ToolbarAnchor ? widget.toolbar : widget,
        children.single.layout(constraints),
      );
    case Stack():
      final pending = widget is _OverlayStack ? widget.owner._pending : null;
      pending?.clear();
      final result = _Box(w, h, viewport: true);
      for (var i = 0; i < children.length + (pending?.length ?? 0); i++) {
        final child = i < children.length
            ? children[i]
            : pending![i - children.length];
        if (child.widget case Positioned original) {
          final p = original is PositionedDirectional
              ? original.resolve(Directionality.of(element))
              : original;
          int? extent(int maxSize, int? start, int? end, int? size) {
            if (start != null && end != null) {
              if (size != null)
                throw ArgumentError('Cannot specify size with both edges');
              return max(0, maxSize - start - end);
            }
            return size == null ? null : _nonNegative(size, 'size');
          }

          final width = extent(w, p.left, p.right, p.width);
          final height = extent(h, p.top, p.bottom, p.height);
          final box = child.children.values.single.layout(
            BoxConstraints(
              minWidth: width ?? 0,
              maxWidth: width ?? w,
              minHeight: height ?? 0,
              maxHeight: height ?? h,
            ),
          );
          final offset = widget.alignment._position(w - box.w, h - box.h);
          result.place(
            box,
            left:
                p.left ?? (p.right == null ? offset.dx : w - p.right! - box.w),
            top:
                p.top ?? (p.bottom == null ? offset.dy : h - p.bottom! - box.h),
          );
          continue;
        }
        final box = child.layout(BoxConstraints.loose(Size(w, h)));
        final offset = widget.alignment._position(w - box.w, h - box.h);
        result.place(box, left: offset.dx, top: offset.dy);
      }
      pending?.clear();
      return result;
    case Wrap():
      final spacing = _nonNegative(widget.spacing, 'spacing');
      final gap = _nonNegative(widget.runSpacing, 'runSpacing');
      int x = 0, y = 0, height = 0, used = 0;
      final boxes = <_Box>[];
      for (final child in children) {
        final box = child.layout(BoxConstraints.loose(Size(w, h)));
        if (x > 0 && x + box.w > w) {
          y += height + gap;
          height = x = 0;
        }
        if (y + box.h > h) throw StateError('Wrap exceeds available height');
        box.x = x;
        box.y = y;
        boxes.add(box);
        height = max(height, box.h);
        used = max(used, x + box.w);
        x += box.w + spacing;
      }
      return sized(used, y + height)..children.addAll(boxes);
    case OverflowBar():
      return widget._layoutBar(children, constraints);
    case TapRegionSurface():
      return _TapSurfaceBox(children.single.layout(constraints));
    case TapRegion():
      final child = children.single.layout(constraints);
      return _Box(child.w, child.h, region: widget)..place(child);
    case GestureDetector():
      final child = children.single.layout(constraints);
      return _Box(
        child.w,
        child.h,
        onTap: widget.onTap,
        word: widget is _WordTarget ? widget : null,
      )..place(child);
    case _Bitmap():
      return widget._layoutBitmap(constraints);
    case Icon():
      final theme = IconTheme.of(element);
      final side = min(widget.size ?? theme.size, min(w, h));
      return sized(side, side)..place(
        _Box(
          side,
          side,
          icon: widget.icon,
          textColor: widget.color ?? theme.color,
        ),
      );
    case VerticalDivider():
      final box = sized(_nonNegative(widget.width, 'width'), h);
      return box..place(
        _Box(
          min(box.w, _nonNegative(widget.thickness, 'thickness')),
          h,
          rule: true,
        ),
      );
    case Divider():
      final box = sized(w, _nonNegative(widget.thickness, 'thickness'));
      return box..place(_Box(w, min(box.h, widget.thickness), rule: true));
    case Text(:final data):
      if (data.isEmpty) return sized(0, 0);
      final style = widget.style ?? DefaultTextStyle.of(element);
      final fontSize = widget._fontSize ?? style.fontSize;
      final color = style.color;
      if (color != null)
        RangeError.checkValueInInterval(color, 0, 255, 'color');
      if (fontSize <= 0) throw RangeError.value(fontSize, 'fontSize');
      final mask = rasterizeText?.call(data, fontSize, w, h);
      final _Box glyphs;
      if (mask != null) {
        glyphs = _Box(
          mask.width,
          mask.height,
          label: data,
          textColor: color,
          mask: mask,
        );
      } else {
        final scale = min(fontSize ~/ 8, min(h ~/ 8, w ~/ (8 * data.length)));
        if (scale < 1) throw StateError('Text cannot fit in ${w}x$h');
        glyphs = _Box(
          data.length * 8 * scale,
          8 * scale,
          label: data,
          textColor: color,
        );
      }
      final box = sized(glyphs.w, glyphs.h);
      if (box.w == glyphs.w && box.h == glyphs.h) return glyphs;
      return box..place(
        glyphs,
        left: switch (widget.textAlign) {
          TextAlign.left => 0,
          TextAlign.center => (box.w - glyphs.w) ~/ 2,
          TextAlign.right => box.w - glyphs.w,
        },
      );
    case Button():
      if (w < 112 || h < 96) throw StateError('Insufficient space for button');
      final content = children.single.layout(
        BoxConstraints(maxWidth: w - 96, maxHeight: h - 80),
      );
      return sized(
        max(320, content.w + 96),
        max(144, content.h + 80),
        button: widget,
      )..place(content);
    case Checkbox():
      const markSize = 48;
      const gap = 24;
      const markOffset = markSize + gap;
      if (w <= markOffset || h < markSize) {
        throw StateError('Insufficient space for checkbox');
      }
      final label = children.single.layout(
        BoxConstraints(maxWidth: w - markOffset, maxHeight: h),
      );
      final size = constraints.constrain(
        Size(markOffset + label.w, min(h, max(96, label.h))),
      );
      return _Box(
          size.width,
          size.height,
          onTap: () => widget.onChanged(!widget.value),
        )
        ..place(
          _Box(markSize, markSize, mark: _Mark.check, checked: widget.value),
          left: 0,
        )
        ..place(label, left: markOffset);
    case Align():
      final content = children.single.layout(
        BoxConstraints(maxWidth: w, maxHeight: h),
      );
      final position = widget.alignment._position(w - content.w, h - content.h);
      return _Box(w, h)..place(content, left: position.dx, top: position.dy);
    case SizedBox():
      final width = widget.width;
      final height = widget.height;
      final fixedWidth = width == null
          ? null
          : _nonNegative(width, 'width').clamp(constraints.minWidth, w);
      final fixedHeight = height == null
          ? null
          : _nonNegative(height, 'height').clamp(constraints.minHeight, h);
      final content = children.isEmpty
          ? null
          : children.single.layout(
              BoxConstraints(
                minWidth: fixedWidth ?? constraints.minWidth,
                maxWidth: fixedWidth ?? w,
                minHeight: fixedHeight ?? constraints.minHeight,
                maxHeight: fixedHeight ?? h,
              ),
            );
      final box = sized(
        fixedWidth ?? content?.w ?? 0,
        fixedHeight ?? content?.h ?? 0,
      );
      if (content != null) box.place(content);
      return box;
    case Padding(:final padding):
      final content = children.single.layout(constraints.deflate(padding));
      return sized(content.w + padding.horizontal, content.h + padding.vertical)
        ..place(content, left: min(padding.left, w), top: min(padding.top, h));
    case Scaffold() when widget.appBar != null:
      final bar = children.first.layout(
        BoxConstraints(minWidth: w, maxWidth: w, maxHeight: h),
      );
      final body = children.last.layout(
        BoxConstraints(maxWidth: w, maxHeight: h - bar.h),
      );
      return _Box(w, h, dark: widget.dark)
        ..place(bar, left: 0, top: 0)
        ..place(body, left: 0, top: bar.h);
    case Scaffold():
      const header = 232;
      if (h <= header || w < 600)
        throw StateError('Scaffold requires a larger screen');
      final title = children[0].layout(
        BoxConstraints(maxWidth: w - 480, maxHeight: 144),
      );
      final exit = children[1].layout(
        BoxConstraints(maxWidth: 320, maxHeight: 144),
      );
      final body = children[2].layout(
        BoxConstraints(maxWidth: w, maxHeight: h - header),
      );
      return _Box(w, h, dark: widget.dark)
        ..place(title, left: 64, top: (header - title.h) ~/ 2)
        ..place(exit, left: w - 64 - exit.w, top: (header - exit.h) ~/ 2)
        ..place(_Box(w - 128, 4, rule: true), top: header - 4)
        ..place(body, left: 0, top: header);
    case _FlexGroup():
      final result = _layoutFlex(widget, children, constraints);
      if (Directionality.of(element) == TextDirection.rtl) {
        for (final child in result.children) {
          child.x = result.w - child.x - child.w;
        }
      }
      return result;
    case Flexible():
      throw StateError(
        '${widget.runtimeType} must be a direct child of Row or Column',
      );
    default:
      throw UnsupportedError('Unknown widget ${widget.runtimeType}');
  }
}

_Box _layoutFlex(
  _FlexGroup group,
  List<_Element> children,
  BoxConstraints limits,
) {
  final horizontal =
      group is Row || (group is Flex && group.direction == Axis.horizontal);
  final maxMain = horizontal ? limits.maxWidth : limits.maxHeight;
  final minMain = horizontal ? limits.minWidth : limits.minHeight;
  final maxCross = horizontal ? limits.maxHeight : limits.maxWidth;
  final minCross = horizontal ? limits.minHeight : limits.minWidth;
  final childMinCross = group.crossAxisAlignment == CrossAxisAlignment.stretch
      ? maxCross
      : 0;
  if (group.spacing < 0) throw ArgumentError.value(group.spacing, 'spacing');
  final gaps = max(0, children.length - 1);

  _Box measure(_Element child, int allocation, {bool tight = false}) {
    final mainMin = tight ? allocation : 0;
    return child.layout(
      horizontal
          ? BoxConstraints(
              minWidth: mainMin,
              maxWidth: allocation,
              minHeight: childMinCross,
              maxHeight: maxCross,
            )
          : BoxConstraints(
              minHeight: mainMin,
              maxHeight: allocation,
              minWidth: childMinCross,
              maxWidth: maxCross,
            ),
    );
  }

  final boxes = List<_Box?>.filled(children.length, null);
  var used = group.spacing * gaps;
  var flexTotal = 0;
  for (final (index, child) in children.indexed) {
    final widget = child.widget;
    if (widget is Flexible) {
      if (widget.flex <= 0)
        throw ArgumentError.value(widget.flex, 'flex', 'Must be positive');
      flexTotal += widget.flex;
    } else {
      final box = boxes[index] = measure(child, maxMain);
      used += horizontal ? box.w : box.h;
    }
  }
  if (used > maxMain) {
    throw StateError(
      '${group.runtimeType} overflow by ${used - maxMain} pixels',
    );
  }

  final remaining = maxMain - used;
  var assigned = 0, cumulative = 0;
  for (final (index, child) in children.indexed) {
    final widget = child.widget;
    if (widget is! Flexible) continue;
    cumulative += widget.flex;
    final end = remaining * cumulative ~/ flexTotal;
    final box = boxes[index] = measure(
      child.children.values.single,
      end - assigned,
      tight: widget.fit == FlexFit.tight,
    );
    assigned = end;
    used += horizontal ? box.w : box.h;
  }

  final measured = boxes.cast<_Box>();
  final cross = measured.fold(
    minCross,
    (int size, box) => max(size, horizontal ? box.h : box.w),
  );
  final main = group.mainAxisSize == MainAxisSize.max
      ? maxMain
      : max(minMain, used);
  final free = main - used;
  final result = horizontal ? _Box(main, cross) : _Box(cross, main);
  var offset = switch (group.mainAxisAlignment) {
    MainAxisAlignment.center => free ~/ 2,
    MainAxisAlignment.end => free,
    _ => 0,
  };
  for (final (index, box) in measured.indexed) {
    final gapOffset =
        group.mainAxisAlignment == MainAxisAlignment.spaceBetween && gaps > 0
        ? free * index ~/ gaps
        : 0;
    final crossFree = cross - (horizontal ? box.h : box.w);
    final crossOffset = switch (group.crossAxisAlignment) {
      CrossAxisAlignment.center => crossFree ~/ 2,
      CrossAxisAlignment.end => crossFree,
      _ => 0,
    };
    result.place(
      box,
      left: horizontal ? offset + gapOffset : crossOffset,
      top: horizontal ? crossOffset : offset + gapOffset,
    );
    offset += (horizontal ? box.w : box.h) + group.spacing;
  }
  return result;
}

class _Canvas {
  _Canvas(
    this.pixels,
    this.width,
    this.font,
    this.clip,
    this.blitMask,
    this.thumbnails, [
    this.blitGray,
  ]);
  final BlitGray? blitGray;
  final _ThumbnailCache thumbnails;
  final BlitMask? blitMask;
  final Rect clip;
  final Uint8List pixels, font;
  final int width;

  void disk(int cx, int cy, int radius, int gray) {
    for (var row = 0; row < radius; row++) {
      final half = sqrt(radius * radius - pow(row + 0.5, 2)).round();
      fill(cx - half, cy - row - 1, 2 * half, 1, gray);
      fill(cx - half, cy + row, 2 * half, 1, gray);
    }
  }

  void fill(int x, int y, int w, int h, int gray) {
    final left = max(x, clip.x), right = min(x + w, clip.x + clip.w);
    if (right <= left) return;
    final bottom = min(y + h, clip.y + clip.h);
    for (var row = max(y, clip.y); row < bottom; row++) {
      pixels.fillRange(row * width + left, row * width + right, gray);
    }
  }

  void drawMask(int left, int top, TextMask mask, int ink) {
    final right = min(left + mask.width, clip.x + clip.w);
    final bottom = min(top + mask.height, clip.y + clip.h);
    final blit = blitMask;
    if (blit != null) {
      final x = max(left, clip.x), y = max(top, clip.y);
      if (x < right && y < bottom) {
        blit(
          mask,
          y * width + x,
          (y - top) * mask.width + x - left,
          right - x,
          bottom - y,
          ink,
        );
      }
      return;
    }
    final pixelsAlpha = mask.readAlpha();
    for (var y = max(top, clip.y); y < bottom; y++) {
      final maskRow = (y - top) * mask.width;
      final row = y * width;
      for (var x = max(left, clip.x); x < right; x++) {
        final alpha = pixelsAlpha[maskRow + x - left];
        if (alpha == 0) continue;
        final index = row + x;
        pixels[index] = (ink * alpha + pixels[index] * (255 - alpha)) ~/ 255;
      }
    }
  }

  void text(int x, int y, String data, int scale, int gray) {
    for (final code in data.codeUnits) {
      final glyph = code >= 32 && code < 127 ? code : 63;
      for (var row = 0; row < 8; row++) {
        final bits = font[glyph * 8 + row];
        for (var col = 0; col < 8; col++) {
          if ((bits & (1 << col)) != 0) {
            fill(x + col * scale, y + row * scale, scale, scale, gray);
          }
        }
      }
      x += 8 * scale;
    }
  }
}
