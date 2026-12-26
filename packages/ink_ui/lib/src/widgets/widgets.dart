part of '../framework.dart';

class DefaultTextStyle extends InheritedWidget {
  const DefaultTextStyle({
    required this.style,
    required super.child,
    super.key,
  });
  final TextStyle style;

  static TextStyle of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DefaultTextStyle>()?.style ??
      const TextStyle();
}

/// Child tap handlers take precedence over the surrounding target.
class GestureDetector extends Widget {
  const GestureDetector({required this.onTap, required this.child, super.key});
  final void Function()? onTap;
  final Widget child;
}

class Divider extends Widget {
  const Divider({this.thickness = 2, super.key});
  final int thickness;
}

class ListTile extends StatelessWidget {
  const ListTile({
    required this.title,
    this.leading,
    this.trailing,
    this.subtitle,
    this.onTap,
    super.key,
  });
  final Widget title;
  final Widget? leading, trailing, subtitle;
  final void Function()? onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Padding(
      padding: EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      child: Row(
        spacing: 20,
        children: [
          if (leading != null) leading!,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [title, if (subtitle != null) subtitle!],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    ),
  );
}

/// Identity key that preserves a mounted subtree when it moves between parents.
class GlobalKey<T extends State> {
  _Element? _element;
  BuildContext? get currentContext => _element;
  Widget? get currentWidget => _element?.widget;
  T? get currentState {
    final state = _element?.state;
    return state is T ? state : null;
  }
}

class Stack extends Widget {
  const Stack({
    required this.children,
    this.alignment = Alignment.topLeft,
    super.key,
  });
  final List<Widget> children;
  final Alignment alignment;
}

class Wrap extends Widget {
  const Wrap({
    required this.children,
    this.spacing = 0,
    this.runSpacing = 0,
    super.key,
  });
  final List<Widget> children;
  final int spacing, runSpacing;
}

class Navigator extends StatefulWidget {
  const Navigator({required this.home, super.key});
  final Widget home;

  static NavigatorState of(BuildContext context) =>
      maybeOf(context) ?? (throw StateError('No Navigator above this context'));

  static NavigatorState? maybeOf(BuildContext context) {
    for (var e = (context as _Element).parent; e != null; e = e.parent) {
      if (e.state case NavigatorState state) return state;
    }
    return null;
  }

  @override
  NavigatorState createState() => NavigatorState();
}

class NavigatorState extends State<Navigator> {
  final _pages = <Widget>[];
  bool get canPop => _pages.isNotEmpty;
  bool get _hasPushedPage => _pages.any((page) => page is! _DialogRoute);
  void push(Widget page) {
    // A pop and push before the next frame must not reuse the removed state.
    final route = Builder(key: Object(), builder: (_) => page);
    setState(() => _pages.add(route));
  }

  Future<T?> _show<T>(
    Widget Function(BuildContext) builder,
    bool dismissible, {
    Alignment alignment = Alignment.center,
  }) {
    final route = _DialogRoute<T>(builder, dismissible, alignment);
    setState(() => _pages.add(route));
    return route.result.future;
  }

  @override
  void dispose() {
    for (final page in _pages.whereType<_DialogRoute>()) {
      page.complete(null);
    }
  }

  bool pop([Object? result]) {
    if (!canPop) return false;
    final page = _pages.last;
    final guards = <PopScope>[];
    void visit(_Element element) {
      if (element.widget is Navigator) return;
      if (element.widget case Offstage(offstage: true)) return;
      if (element.widget case PopScope scope) guards.add(scope);
      if (element.widget case IndexedStack stack) {
        final index = stack.index;
        if (index != null && index < element.children.length)
          visit(element.children.values.elementAt(index));
        return;
      }
      for (final child in element.children.values) {
        visit(child);
      }
    }

    final routes = _element!.children.values.firstOrNull;
    if (routes != null) {
      for (final route in routes.children.values) {
        if (identical(route.widget, page)) visit(route);
      }
    }
    if (guards.any((scope) => !scope.canPop)) {
      for (final scope in guards) {
        scope.onPopInvokedWithResult?.call(false, result);
      }
      return false;
    }
    setState(() {
      if (page is _DialogRoute) page.complete(result);
      _pages.removeLast();
    });
    for (final scope in guards) {
      scope.onPopInvokedWithResult?.call(true, result);
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => _Pages([widget.home, ..._pages]);
}

Future<T?> showDialog<T>({
  required BuildContext context,
  required Widget Function(BuildContext) builder,
  bool barrierDismissible = true,
}) => Navigator.of(context)._show<T>(builder, barrierDismissible);

class _DialogRoute<T> extends StatelessWidget {
  _DialogRoute(this.builder, this.dismissible, this.alignment)
    : super(key: Object());
  final Widget Function(BuildContext) builder;
  final bool dismissible;
  final Alignment alignment;
  final result = Completer<T?>();
  void complete(Object? value) => result.complete(value as T?);

  @override
  Widget build(BuildContext context) =>
      GestureDetector(onTap: () {}, child: builder(context));
}

class _Pages extends Widget {
  const _Pages(this.children);
  final List<Widget> children;
}

/// Builds only the visible page. Page turns are explicit on e-ink.
class PagedList extends StatefulWidget {
  const PagedList({
    required this.itemCount,
    required this.itemsPerPage,
    required this.itemBuilder,
    this.empty = const Text('No items'),
    super.key,
  });
  final int itemCount, itemsPerPage;
  final Widget Function(BuildContext, int) itemBuilder;
  final Widget empty;

  @override
  State<PagedList> createState() => _PagedListState();
}

class _PagedListState extends State<PagedList> {
  int page = 0;
  @override
  Widget build(BuildContext context) {
    final count = _nonNegative(widget.itemCount, 'itemCount');
    final size = widget.itemsPerPage;
    if (size <= 0) throw RangeError.value(size, 'itemsPerPage');
    if (count == 0) {
      page = 0;
      return widget.empty;
    }
    final last = (count - 1) ~/ size;
    page = page.clamp(0, last);
    final start = page * size;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (int i = start; i < min(start + size, count); i++)
                SizedBox(
                  key: ValueKey(i),
                  child: widget.itemBuilder(context, i),
                ),
            ],
          ),
        ),
        if (last > 0)
          Row(
            children: [
              Expanded(
                child: page == 0
                    ? const SizedBox()
                    : Button(
                        onPressed: () => setState(() => page--),
                        child: const Text('Previous'),
                      ),
              ),
              Expanded(child: Text('${page + 1} / ${last + 1}')),
              Expanded(
                child: page == last
                    ? const SizedBox()
                    : Button(
                        onPressed: () => setState(() => page++),
                        child: const Text('Next'),
                      ),
              ),
            ],
          ),
      ],
    );
  }
}

/// Ancestors are resolved during each synchronous tree rebuild.
abstract class InheritedWidget extends StatelessWidget {
  const InheritedWidget({required this.child, super.key});
  final Widget child;
  @override
  Widget build(BuildContext context) => child;
}

extension AncestorLookup on BuildContext {
  T? dependOnInheritedWidgetOfExactType<T extends InheritedWidget>() {
    for (var e = (this as _Element).parent; e != null; e = e.parent) {
      if (e.widget.runtimeType == T) return e.widget as T;
    }
    return null;
  }
}

class Builder extends StatelessWidget {
  const Builder({required this.builder, super.key});
  final Widget Function(BuildContext) builder;
  @override
  Widget build(BuildContext context) => builder(context);
}

enum ConnectionState { none, waiting, active, done }

class AsyncSnapshot<T> {
  const AsyncSnapshot(
    this.connectionState, {
    this.data,
    this.error,
    this.stackTrace,
  });
  final ConnectionState connectionState;
  final T? data;
  final Object? error;
  final StackTrace? stackTrace;
  bool get hasData => data != null;
  bool get hasError => error != null;
}

typedef AsyncWidgetBuilder<T> = Widget Function(BuildContext, AsyncSnapshot<T>);

class FutureBuilder<T> extends StatefulWidget {
  const FutureBuilder({
    required this.future,
    required this.builder,
    this.initialData,
    super.key,
  });
  final Future<T>? future;
  final T? initialData;
  final AsyncWidgetBuilder<T> builder;
  @override
  State<FutureBuilder<T>> createState() => _FutureState<T>();
}

class _FutureState<T> extends State<FutureBuilder<T>> {
  late AsyncSnapshot<T> snapshot;
  int generation = 0;

  @override
  void initState() => _subscribe();

  @override
  void didUpdateWidget(FutureBuilder<T> oldWidget) {
    if (widget.future != oldWidget.future) _subscribe();
  }

  void _subscribe() {
    final token = ++generation;
    final future = widget.future;
    snapshot = AsyncSnapshot(
      future == null ? ConnectionState.none : ConnectionState.waiting,
      data: widget.initialData,
    );
    void finish(AsyncSnapshot<T> result) {
      if (mounted && generation == token) setState(() => snapshot = result);
    }

    future?.then<void>(
      (data) => finish(AsyncSnapshot(ConnectionState.done, data: data)),
      onError: (Object error, StackTrace trace) => finish(
        AsyncSnapshot(ConnectionState.done, error: error, stackTrace: trace),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, snapshot);
}

class StreamBuilder<T> extends StatefulWidget {
  const StreamBuilder({
    required this.stream,
    required this.builder,
    this.initialData,
    super.key,
  });
  final Stream<T>? stream;
  final T? initialData;
  final AsyncWidgetBuilder<T> builder;
  @override
  State<StreamBuilder<T>> createState() => _StreamState<T>();
}

class _StreamState<T> extends State<StreamBuilder<T>> {
  late AsyncSnapshot<T> snapshot;
  StreamSubscription<T>? subscription;

  @override
  void initState() => _subscribe();

  @override
  void didUpdateWidget(StreamBuilder<T> oldWidget) {
    if (widget.stream != oldWidget.stream) {
      subscription?.cancel();
      _subscribe();
    }
  }

  void _subscribe() {
    final stream = widget.stream;
    snapshot = AsyncSnapshot(
      stream == null ? ConnectionState.none : ConnectionState.waiting,
      data: widget.initialData,
    );
    subscription = stream?.listen(
      (data) => setState(
        () => snapshot = AsyncSnapshot(ConnectionState.active, data: data),
      ),
      onError: (Object error, StackTrace trace) => setState(
        () => snapshot = AsyncSnapshot(
          ConnectionState.active,
          error: error,
          stackTrace: trace,
        ),
      ),
      onDone: () => setState(
        () => snapshot = AsyncSnapshot(
          ConnectionState.done,
          data: snapshot.data,
          error: snapshot.error,
          stackTrace: snapshot.stackTrace,
        ),
      ),
    );
  }

  @override
  void dispose() => subscription?.cancel();

  @override
  Widget build(BuildContext context) => widget.builder(context, snapshot);
}

class LayoutBuilder extends Widget {
  const LayoutBuilder({required this.builder, super.key});
  final Widget Function(BuildContext, BoxConstraints) builder;
}

/// Pixel-based scrolling. Bind jumpTo to page buttons or other tap targets.
class ScrollController {
  _ScrollClient? _client;
  int _offset = 0;
  int _max = 0;
  int get offset => _offset;
  int get maxScrollExtent => _max;
  bool get hasClients => _client != null;

  void jumpTo(int value) {
    final client = _client;
    if (client == null) throw StateError('No ListView attached');
    final next = value.clamp(0, _max);
    if (next != _offset) client._jump(next);
  }

  void _attach(_ScrollClient client) {
    if (hasClients) throw StateError('ScrollController already attached');
    _client = client;
  }
}

class ListView extends StatefulWidget {
  const ListView.builder({
    required this.controller,
    required this.itemExtent,
    this.itemSpacing = 0,
    required this.itemCount,
    required this.itemBuilder,
    super.key,
  });
  final ScrollController controller;
  final int itemExtent, itemCount, itemSpacing;
  final Widget Function(BuildContext, int) itemBuilder;

  @override
  State<ListView> createState() => _ListState();
}

abstract class _ScrollViewState<T extends StatefulWidget> extends State<T>
    implements _ScrollClient {
  ScrollController get controller;
  ScrollController? _attached;
  @override
  void _jump(int value) {
    final c = _attached!;
    setState(() => c._offset = value);
    ScrollNotification(value, c.maxScrollExtent).dispatch(context);
  }

  @override
  Widget build(BuildContext context) {
    // An inherited primary controller can change even for a const view.
    final next = controller;
    if (_attached != next) {
      next._attach(this);
      _attached?._client = null;
      _attached = next;
    }
    return buildViewport(context, next);
  }

  Widget buildViewport(BuildContext context, ScrollController controller);
  @override
  void dispose() {
    _attached?._client = null;
  }
}

class _ListState extends _ScrollViewState<ListView> {
  @override
  ScrollController get controller => widget.controller;
  @override
  Widget buildViewport(BuildContext context, ScrollController c) =>
      LayoutBuilder(
        builder: (context, limits) {
          final extent = widget.itemExtent;
          if (extent <= 0) throw RangeError.value(extent, 'itemExtent');
          final count = _nonNegative(widget.itemCount, 'itemCount');
          final gap = _nonNegative(widget.itemSpacing, 'itemSpacing');
          final stride = extent + gap;
          c._max = max(0, count * stride - gap - limits.maxHeight);
          c._offset = min(c.offset, c._max);
          final start = (c.offset + gap) ~/ stride;
          final end = min(
            count,
            (c.offset + limits.maxHeight + stride - 1) ~/ stride,
          );
          return _Viewport(extent, stride, c.offset - start * stride, [
            if (limits.maxHeight > 0)
              for (var i = start; i < end; i++)
                SizedBox(
                  key: ValueKey(i),
                  child: widget.itemBuilder(context, i),
                ),
          ]);
        },
      );
}

class _Viewport extends Widget {
  const _Viewport(this.extent, this.stride, this.skip, this.children);
  final int extent, stride, skip;
  final List<Widget> children;
}

/// Greedy word wrapping with explicit line breaks. Lines beyond the available
/// height or maxLines are clipped. A single long word scales to fit like Text.
class Paragraph extends StatelessWidget {
  const Paragraph(
    this.data, {
    this.style,
    this.textAlign = TextAlign.left,
    int? lineSpacing,
    this.maxLines,
    super.key,
  }) : _lineSpacing = lineSpacing;
  final String data;
  final TextStyle? style;
  final TextAlign textAlign;
  final int? _lineSpacing;
  int get lineSpacing => _lineSpacing ?? 0;
  final int? maxLines;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, limits) {
      final effective = style ?? DefaultTextStyle.of(context);
      final height = effective.fontSize;
      if (height < 1) throw RangeError.value(height, 'fontSize');
      final lineSpacing = _lineSpacing ?? DefaultTextHeightBehavior.of(context);
      _nonNegative(lineSpacing, 'lineSpacing');
      final capacity =
          (limits.maxHeight + lineSpacing) ~/ (height + lineSpacing);
      final count = min(
        capacity,
        _nonNegative(maxLines ?? capacity, 'maxLines'),
      );
      if (count == 0 || limits.maxWidth == 0 || data.isEmpty)
        return const SizedBox();
      final measure = (context as _Element).app.measureText;
      final lines = <String>[];
      for (final paragraph in data.split('\n')) {
        var line = '';
        for (final match in RegExp(r'\S+').allMatches(paragraph)) {
          final word = match[0]!;
          if (line.isEmpty) {
            line = word;
            continue;
          }
          final candidate = '$line $word';
          final width =
              measure?.call(candidate, height) ??
              candidate.length * max(8, height ~/ 8 * 8);
          if (width > limits.maxWidth) {
            lines.add(line);
            if (lines.length == count) break;
            line = word;
          } else {
            line = candidate;
          }
        }
        if (lines.length == count) break;
        lines.add(line);
        if (lines.length == count) break;
      }
      return Column(
        spacing: lineSpacing,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final line in lines)
            SizedBox(
              height: height,
              child: Text(line, style: effective, textAlign: textAlign),
            ),
        ],
      );
    },
  );
}
