import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:characters/characters.dart';
import 'package:image/image.dart' as codec;

import 'rendering/jpeg.dart';
import 'profile.dart';

part 'rendering/rendering.dart';
part 'rendering/geometry.dart';
part 'widgets/widgets.dart';
part 'layout/slivers.dart';
part 'widgets/controls.dart';
part 'widgets/actions.dart';
part 'layout/page_layout.dart';
part 'foundation/reading_state.dart';
part 'text/editing.dart';
part 'foundation/reader_tools.dart';
part 'text/selection_tools.dart';
part 'navigation/anchored_tools.dart';
part 'navigation/navigation.dart';
part 'widgets/icons.dart';
part 'text/text_input.dart';
part 'widgets/library_widgets.dart';
part 'widgets/library_controls.dart';
part 'widgets/composition.dart';
part 'foundation/animation.dart';

base class TextMask {
  const TextMask(this.width, this.height, this.alpha, {this.baseline});
  final int? baseline;
  final int width, height;
  final Uint8List alpha;
  Uint8List readAlpha() => alpha;
}

typedef BlitMask =
    void Function(TextMask mask, int offset, int source, int w, int h, int ink);

typedef RasterizeText =
    TextMask? Function(String text, int size, int width, int height);

abstract class Widget {
  const Widget({this.key});
  final Object? key;
}

abstract class StatelessWidget extends Widget {
  const StatelessWidget({super.key});
  Widget build(BuildContext context);
}

/// A safe, static fallback. Wrap a subtree with ErrorWidget.boundary to
/// isolate build failures. Layout and lifecycle errors still propagate.
class ErrorWidget extends StatelessWidget {
  const ErrorWidget({this.message = 'Content unavailable', super.key});
  final String message;
  static Widget boundary({
    required Widget child,
    required void Function(Object, StackTrace) onError,
    ErrorWidget fallback = const ErrorWidget(),
  }) => _Recovery(child: child, onError: onError, fallback: fallback);
  @override
  Widget build(BuildContext context) => Text(message, fontSize: 32);
}

class _Recovery extends InheritedWidget {
  const _Recovery({
    required super.child,
    required this.onError,
    required this.fallback,
  });
  final void Function(Object, StackTrace) onError;
  final ErrorWidget fallback;
}

abstract class StatefulWidget extends Widget {
  const StatefulWidget({super.key});
  State<StatefulWidget> createState();
}

abstract class State<T extends StatefulWidget> {
  _Element? _element;
  T get widget => _element!.widget as T;
  BuildContext get context => _element!;
  bool get mounted => _element != null;

  void initState() {}
  void didUpdateWidget(T oldWidget) {}
  void dispose() {}
  Widget build(BuildContext context);

  void setState(void Function() update) {
    final element = _element;
    if (element == null) throw StateError('State is no longer mounted');
    if (element.app._building || element._disposing || element.app.closed) {
      throw StateError('setState is unavailable during build or disposal');
    }
    update();
    element.app._dirty = true;
    element.app.wake();
  }
}

abstract interface class BuildContext {
  void close();
}

enum TextAlign { left, center, right }

class TextStyle {
  const TextStyle({int? fontSize, this.color})
    : _fontSize = fontSize,
      assert(fontSize == null || fontSize > 0),
      assert(color == null || (color >= 0 && color <= 255));

  final int? _fontSize;
  int get fontSize => _fontSize ?? 48;

  /// Absolute grayscale from black (0) to white (255). By default text
  /// follows the surrounding foreground, including inverted buttons.
  final int? color;
}

class Text extends Widget {
  const Text(
    this.data, {
    int? fontSize,
    this.style,
    this.textAlign = TextAlign.center,
    super.key,
  }) : _fontSize = fontSize,
       assert(fontSize == null || fontSize > 0);
  final String data;
  final TextStyle? style;
  final TextAlign textAlign;
  final int? _fontSize;
  int get fontSize => _fontSize ?? style?.fontSize ?? 48;
}

class Button extends Widget {
  const Button({
    required this.child,
    required this.onPressed,
    this.filled = false,
    super.key,
  });
  final Widget child;
  final void Function() onPressed;
  final bool filled;
}

class Checkbox extends Widget {
  const Checkbox({
    required this.label,
    required this.value,
    required this.onChanged,
    super.key,
  });

  final String label;
  final bool value;
  final void Function(bool) onChanged;
}

enum MainAxisSize { min, max }

enum MainAxisAlignment { start, center, end, spaceBetween }

enum CrossAxisAlignment { start, center, end, stretch }

enum FlexFit { tight, loose }

abstract class _FlexGroup extends Widget {
  const _FlexGroup({
    required this.children,
    this.spacing = 0,
    this.mainAxisSize = MainAxisSize.min,
    this.mainAxisAlignment = MainAxisAlignment.start,
    this.crossAxisAlignment = CrossAxisAlignment.center,
    super.key,
  }) : assert(spacing >= 0);

  final List<Widget> children;
  final int spacing;
  final MainAxisSize mainAxisSize;
  final MainAxisAlignment mainAxisAlignment;
  final CrossAxisAlignment crossAxisAlignment;
}

class Row extends _FlexGroup {
  const Row({
    required super.children,
    super.spacing,
    super.mainAxisSize,
    super.mainAxisAlignment,
    super.crossAxisAlignment,
    super.key,
  });
}

class Column extends _FlexGroup {
  const Column({
    required super.children,
    super.spacing,
    super.mainAxisSize,
    super.mainAxisAlignment,
    super.crossAxisAlignment,
    super.key,
  });
}

class Flexible extends Widget {
  const Flexible({
    required this.child,
    this.flex = 1,
    this.fit = FlexFit.loose,
    super.key,
  });
  final Widget child;
  final int flex;
  final FlexFit fit;
}

class Expanded extends Flexible {
  const Expanded({required super.child, super.flex, super.key})
    : super(fit: FlexFit.tight);
}

class Spacer extends Flexible {
  const Spacer({super.flex, super.key})
    : super(child: const SizedBox(), fit: FlexFit.tight);
}

class SizedBox extends Widget {
  const SizedBox({this.width, this.height, this.child, super.key});
  final int? width, height;
  final Widget? child;
}

/// A box with optional grayscale fill (0 black, 255 white) and an inset
/// foreground border. Width and height include the border and padding.
class Container extends StatelessWidget {
  const Container({
    this.width,
    this.height,
    this.padding,
    this.background,
    this.borderWidth = 0,
    this.child,
    super.key,
  });

  final int? width, height, background;
  final int borderWidth;
  final EdgeInsets? padding;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    if (background != null)
      RangeError.checkValueInInterval(background!, 0, 255, 'background');
    Widget content = child ?? const SizedBox();
    if (padding != null) content = Padding(padding: padding!, child: content);
    if (borderWidth != 0)
      content = Padding(padding: EdgeInsets.all(borderWidth), child: content);
    return _DecoratedBox(
      width: width,
      height: height,
      child: content,
      background: background,
      borderWidth: borderWidth,
    );
  }
}

class _DecoratedBox extends SizedBox {
  const _DecoratedBox({
    super.width,
    super.height,
    super.child,
    required this.background,
    required this.borderWidth,
  });
  final int? background;
  final int borderWidth;
}

class Padding extends Widget {
  const Padding({required this.padding, required this.child, super.key});
  final EdgeInsets padding;
  final Widget child;
}

class Align extends Widget {
  const Align({
    required this.child,
    this.alignment = Alignment.center,
    super.key,
  });
  final Widget child;
  final Alignment alignment;
}

class Center extends Align {
  const Center({required super.child, super.key});
}

class Scaffold extends Widget {
  const Scaffold({
    required this.body,
    this.title = 'Ink',
    this.appBar,
    this.bottomNavigationBar,
    this.dark = false,
    super.key,
  });
  final String title;
  final bool dark;
  final Widget? appBar, bottomNavigationBar;
  final Widget body;
}

class _Element implements BuildContext {
  _Element(this.widget, this.app, [this.parent]);
  _Element? parent;

  Widget widget;
  final InkTree app;
  State<StatefulWidget>? state;
  Map<(bool, Object), _Element> children = {};
  bool _disposing = false;
  bool _reconciled = false;

  void mount() {
    final initial = widget;
    if (initial.key case GlobalKey key) {
      if (key._element != null) throw StateError('Duplicate GlobalKey');
      key._element = this;
      app._global.add(this);
    }
    if (initial is StatefulWidget) {
      final mountedState = initial.createState();
      if (mountedState.mounted) throw StateError('State is already mounted');
      state = mountedState;
      mountedState._element = this;
      mountedState.initState();
    }
  }

  @override
  void close() => app.closed = true;

  void dispose() {
    if (_disposing) return;
    _disposing = true;
    final descendants = children.values.toList();
    children.clear();
    _disposeAll(
      descendants.map((child) => child.dispose).followedBy([
        () {
          try {
            state?.dispose();
          } finally {
            state?._element = null;
            if (widget.key case GlobalKey key
                when identical(key._element, this)) {
              key._element = null;
              app._global.remove(this);
            }
          }
        },
      ]),
    );
  }

  Widget _build(BoxConstraints? constraints) {
    try {
      return switch (widget) {
        StatefulWidget() => state!.build(this),
        final StatelessWidget current => current.build(this),
        LayoutBuilder(:final builder) => builder(this, constraints!),
        _ => throw StateError('Expected a builder'),
      };
    } catch (error, trace) {
      final boundary = dependOnInheritedWidgetOfExactType<_Recovery>();
      if (boundary == null || widget is ErrorWidget) rethrow;
      boundary.onError(error, trace);
      return boundary.fallback;
    }
  }

  void reconcile([BoxConstraints? constraints]) {
    if (widget is LayoutBuilder && constraints == null) return;
    final declarations = switch (widget) {
      StatefulWidget() ||
      StatelessWidget() ||
      LayoutBuilder() => [_build(constraints)],
      _Portal(:final children) ||
      _Viewport(:final children) ||
      IndexedStack(:final children) ||
      Stack(:final children) ||
      OverflowBar(:final children) ||
      Wrap(:final children) ||
      _Pages(:final children) ||
      _FlexGroup(:final children) => children,
      _ToolbarAnchor(:final child) ||
      CompositedTransformTarget(:final child) ||
      CompositedTransformFollower(:final child) ||
      _FocusTarget(:final child) ||
      TapRegion(:final child) ||
      TapRegionSurface(:final child) ||
      ClipRect(:final child) ||
      Baseline(:final child) ||
      RotatedBox(:final child) ||
      FittedBox(:final child) ||
      _ScrollBody(:final child) ||
      Scrollbar(:final child) ||
      CustomPaint(child: final Widget child) ||
      AbsorbPointer(:final child) ||
      Offstage(:final child) ||
      Positioned(:final child) ||
      FractionallySizedBox(:final child) ||
      IgnorePointer(:final child) ||
      ConstrainedBox(:final child) ||
      GestureDetector(:final child) ||
      Flexible(:final child) ||
      Padding(:final child) ||
      Align(:final child) ||
      Button(:final child) => [child],
      SizedBox(child: final Widget child) => [child],
      Checkbox(:final label) => [Text(label)],
      Scaffold(
        :final title,
        :final body,
        :final appBar,
        :final bottomNavigationBar,
      ) =>
        [
          if (appBar != null)
            appBar
          else ...[
            Text(title),
            if (Navigator.maybeOf(this) case NavigatorState nav
                when nav._hasPushedPage)
              Button(onPressed: nav.pop, child: const Text('Back'))
            else
              Button(onPressed: close, child: const Text('Close')),
          ],
          if (bottomNavigationBar == null)
            body
          else
            Column(
              children: [
                Expanded(child: body),
                bottomNavigationBar,
              ],
            ),
        ],
      _ => const <Widget>[],
    };
    final ids = <(bool, Object)>[];
    final keys = <Object>{};
    for (final (index, next) in declarations.indexed) {
      final key = next.key;
      if (key != null && !keys.add(key))
        throw StateError('Duplicate key: $key');
      ids.add((key != null, key ?? index));
    }
    _reconciled = true;
    final previous = children;
    children = {};
    try {
      for (final (index, next) in declarations.indexed) {
        final id = ids[index];
        var element = previous.remove(id);
        if (next.key case GlobalKey key) {
          element = app._detached.remove(key);
          element?.parent = this;
        }
        if (element != null && element.widget.runtimeType != next.runtimeType) {
          element.dispose();
          element = null;
        }
        if (element == null) {
          element = children[id] = _Element(next, app, this);
          element.mount();
        } else {
          children[id] = element;
          final old = element.widget;
          element.widget = next;
          if (!identical(old, next) && old is StatefulWidget) {
            element.state?.didUpdateWidget(old);
          }
        }
        element.reconcile();
      }
    } finally {
      _disposeAll(previous.values.map((element) => element.dispose));
    }
  }

  _Box layout(BoxConstraints constraints) {
    if (widget is LayoutBuilder) {
      reconcile(constraints);
      return children.values.single.layout(constraints);
    }
    return _layout(
      widget,
      children.values.toList(),
      constraints,
      app.rasterizeText,
      this,
    );
  }
}

void _disposeAll(Iterable<void Function()> callbacks) {
  Object? error;
  StackTrace? trace;
  for (final cleanup in callbacks) {
    try {
      cleanup();
    } catch (failure, stack) {
      error ??= failure;
      trace ??= stack;
    }
  }
  if (error != null) Error.throwWithStackTrace(error, trace!);
}

class InkTree {
  InkTree(
    Widget root,
    this.width,
    this.height,
    this.font, {
    this.rasterizeText,
    this.measureText,
    this.blitMask,
    this.blitGray,
    this.clearRegion,
    this.scaleGray,
    this.thumbnailBytes = 1024 * 1024,
  }) {
    _root = _Element(root, this);
    _building = true;
    try {
      _root.mount();
    } catch (_) {
      dispose();
      rethrow;
    } finally {
      _building = false;
    }
  }

  final int width, height;
  final Uint8List font;
  final RasterizeText? rasterizeText;
  final int? Function(String, int)? measureText;
  final BlitMask? blitMask;
  final BlitGray? blitGray;
  final ScaleGray? scaleGray;
  final int thumbnailBytes;
  late final _ThumbnailCache _thumbnails = _ThumbnailCache(
    scaleGray,
    thumbnailBytes,
  );
  String get thumbnailStats =>
      'thumbnails hits=${_thumbnails.hits} misses=${_thumbnails.misses} evictions=${_thumbnails.evictions} bytes=${_thumbnails.used}';
  final void Function(Rect, int)? clearRegion;
  late final _Element _root;
  final _global = <_Element>{};
  final _detached = <GlobalKey, _Element>{};

  // Detach before traversal so either parent can be visited first.
  bool _hasLinks = false;
  _Box _rebuild(InkProfile? profile) {
    for (final element in _global) {
      if (element.parent == null) continue;
      final key = element.widget.key as GlobalKey;
      element.parent!._reconciled = false;
      element.parent!.children.remove((true, key));
      _detached[key] = element;
    }
    try {
      _root.reconcile();
      if (profile != null) profile.buildEnd = profile.now;
      _hasLinks = false;
      final root = _root.layout(BoxConstraints.loose(Size(width, height)));
      if (_hasLinks) _resolveLinks(root);
      return root;
    } finally {
      // An offstage LayoutBuilder skips layout and never redeclares its
      // descendants. Keep those children attached until the route returns.
      final removed = <_Element>[];
      for (final entry in _detached.entries) {
        final parent = entry.value.parent!;
        if (parent._reconciled || parent._disposing) {
          removed.add(entry.value);
        } else {
          parent.children[(true, entry.key)] = entry.value;
        }
      }
      _detached.clear();
      _disposeAll(removed.map((element) => element.dispose));
    }
  }

  _Box? _layoutRoot;
  bool _closed = false;
  bool get closed => _closed;
  set closed(bool value) {
    _closed = value;
    if (value) wake();
  }

  Completer<void>? _waiting;

  Future<void> waitForEvent() {
    if (_dirty || closed) return Future<void>.value();
    return (_waiting ??= Completer<void>()).future;
  }

  void wake() {
    final waiting = _waiting;
    _waiting = null;
    waiting?.complete();
  }

  bool _dirty = true;
  bool _building = false;

  void tap(int x, int y) {
    if (!closed) _layoutRoot?.hit(x, y)?.call();
  }

  Rect? draw(Uint8List display, {InkProfile? profile}) {
    if (!_dirty || closed) return null;
    _dirty = false;
    final previous = _layoutRoot;
    late final _Box next;
    _building = true;
    try {
      profile?.beginDraw();
      next = _rebuild(profile);
      if (profile != null) profile.layoutEnd = profile.now;
    } catch (_) {
      dispose();
      rethrow;
    } finally {
      _building = false;
    }
    if (closed) return null;
    _layoutRoot = next;
    final region = previous == null
        ? (x: 0, y: 0, w: width, h: height)
        : next.changesSince(previous, 0, 0);
    if (region == null || region.w == 0 || region.h == 0) return null;

    if (profile != null) profile.paintStart = profile.now;
    final canvas = _Canvas(
      display,
      width,
      font,
      region,
      blitMask,
      _thumbnails,
      blitGray,
    );
    final background = next.dark ? 0 : 255;
    final clear = clearRegion;
    if (clear != null) {
      clear(region, background);
    } else {
      canvas.fill(region.x, region.y, region.w, region.h, background);
    }
    next.paint(canvas, 0, 0, next.dark ? 255 : 0);
    return region;
  }

  void dispose() {
    closed = true;
    _layoutRoot = null;
    _thumbnails.clear();
    _root.dispose();
  }
}
