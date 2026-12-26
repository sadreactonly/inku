part of '../framework.dart';

class OverlayPortalController extends ValueNotifier<bool> {
  OverlayPortalController({bool initiallyVisible = false})
    : super(initiallyVisible);
  bool get isShowing => value;
  void show() => value = true;
  void hide() => value = false;
  void toggle() => value = !value;
}

// Reconcile locally to preserve inherited values. The host lays out the
// extra children after the page, outside the anchor's clip.
class OverlayPortal extends StatelessWidget {
  const OverlayPortal({
    required this.controller,
    required this.overlayChildBuilder,
    required this.child,
    this.barrier,
    super.key,
  });
  final OverlayPortalController controller;
  final Widget Function(BuildContext) overlayChildBuilder;
  final Widget child;
  final ModalBarrier? barrier;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: controller,
    child: child,
    builder: (c, visible, base) => _Portal([
      base!,
      if (visible) ...[if (barrier != null) barrier!, overlayChildBuilder(c)],
    ]),
  );
}

class _Portal extends Widget {
  const _Portal(this.children);
  final List<Widget> children;
}

class _OverlayStack extends Stack {
  const _OverlayStack(this.owner, {required super.children});
  final OverlayState owner;
}

class ModalBarrier extends Widget {
  const ModalBarrier({this.dismissible = true, this.onDismiss, super.key});
  final bool dismissible;
  final void Function()? onDismiss;
}

class _BarrierBox extends _Box {
  _BarrierBox(int w, int h, ModalBarrier barrier)
    : super(
        w,
        h,
        onTap: barrier.dismissible ? barrier.onDismiss : null,
        absorb: !barrier.dismissible || barrier.onDismiss == null,
      );
}

class LayerLink {}

class CompositedTransformTarget extends Widget {
  const CompositedTransformTarget({
    required this.link,
    required this.child,
    super.key,
  });
  final LayerLink link;
  final Widget child;
}

class CompositedTransformFollower extends Widget {
  const CompositedTransformFollower({
    required this.link,
    required this.child,
    this.targetAnchor = Alignment.topLeft,
    this.followerAnchor = Alignment.topLeft,
    this.offset = const Offset(0, 0),
    this.showWhenUnlinked = true,
    this.fitToViewport = false,
    super.key,
  });
  final LayerLink link;
  final Widget child;
  final Alignment targetAnchor, followerAnchor;
  final Offset offset;
  final bool showWhenUnlinked, fitToViewport;
}

class _MenuFollower extends CompositedTransformFollower {
  const _MenuFollower({required super.link, required super.child})
    : super(
        targetAnchor: Alignment.bottomLeft,
        showWhenUnlinked: false,
        fitToViewport: true,
      );
}

class _LinkBox extends _Box {
  _LinkBox(this.source, _Box child) : super(child.w, child.h) {
    place(child);
  }
  final Widget source;
}

// Resolve after layout so nested padding, scrolling and the overlay origin
// are all in the same coordinate system. No retained layer or frame clock.
void _resolveLinks(_Box root) {
  final targets = <LayerLink, Rect>{};
  void visit(_Box box, int x, int y, Rect clip) {
    x += box.x;
    y += box.y;
    final visible = _intersection(clip, x, y, box.w, box.h);
    if (visible == null) return;
    if (box is _LinkBox && box.source is CompositedTransformTarget) {
      final link = (box.source as CompositedTransformTarget).link;
      if (targets.containsKey(link))
        throw StateError('Duplicate visible LayerLink target');
      targets[link] = (x: x, y: y, w: box.w, h: box.h);
    }
    for (var i = 0; i < box.children.length; i++) {
      final child = box.children[i];
      if (child is _LinkBox) {
        final source = child.source;
        if (source is CompositedTransformFollower) {
          final target = targets[source.link];
          if (target == null) {
            if (!source.showWhenUnlinked) {
              box.children[i] = _Box(0, 0);
              if (i > 0 &&
                  box.children[i - 1] is _BarrierBox &&
                  source is _MenuFollower)
                box.children[i - 1] = _Box(0, 0);
              continue;
            }
            visit(child, x, y, visible);
            continue;
          }
          final a = source.targetAnchor._position(target.w, target.h);
          final b = source.followerAnchor._position(child.w, child.h);
          child.x = target.x - x + a.dx - b.dx + source.offset.dx;
          child.y = target.y - y + a.dy - b.dy + source.offset.dy;
          if (source.fitToViewport) {
            if (child.y + child.h > box.h && target.y - y >= child.h)
              child.y = target.y - y - child.h;
            _fit(child, box);
          }
        } else if (source is AdaptiveTextSelectionToolbar) {
          final r = source.bounds;
          child.x = r.x - x + (r.w - child.w) ~/ 2;
          child.y = r.y - y - child.h - source.gap;
          if (child.y < 0) child.y = r.y - y + r.h + source.gap;
          _fit(child, box);
        }
      }
      visit(child, x, y, visible);
    }
  }

  visit(root, 0, 0, (x: 0, y: 0, w: root.w, h: root.h));
}

void _fit(_Box child, _Box parent) {
  child.x = child.x.clamp(0, max(0, parent.w - child.w));
  child.y = child.y.clamp(0, max(0, parent.h - child.h));
}

class MenuController extends OverlayPortalController {
  bool get isOpen => isShowing;
  void open() => show();
  void close() => hide();
}

class MenuAnchor extends StatefulWidget {
  const MenuAnchor({
    required this.builder,
    required this.menuChildren,
    this.controller,
    this.width = 440,
    super.key,
  });
  final Widget Function(BuildContext, MenuController) builder;
  final List<Widget> menuChildren;
  final MenuController? controller;
  final int width;
  @override
  State<MenuAnchor> createState() => _MenuState();
}

class _MenuState extends State<MenuAnchor> {
  final _local = MenuController();
  final _link = LayerLink();
  @override
  void dispose() => _local.dispose();
  @override
  Widget build(BuildContext context) {
    final menu = widget.controller ?? _local;
    return OverlayPortal(
      controller: menu,
      barrier: ModalBarrier(onDismiss: menu.close),
      overlayChildBuilder: (_) => _MenuFollower(
        link: _link,
        child: _MenuSurface(
          onClose: menu.close,
          child: Container(
            width: widget.width,
            background: 255,
            borderWidth: 2,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: widget.menuChildren,
            ),
          ),
        ),
      ),
      child: CompositedTransformTarget(
        link: _link,
        child: ValueListenableBuilder<bool>(
          valueListenable: menu,
          builder: (c, _, _) => widget.builder(c, menu),
        ),
      ),
    );
  }
}

class TextSelectionTheme extends InheritedWidget {
  const TextSelectionTheme({
    required super.child,
    this.selectionColor = 192,
    this.toolbarColor = 255,
    this.toolbarGap = 12,
    super.key,
  }) : assert(selectionColor >= 0 && selectionColor <= 255),
       assert(toolbarGap >= 0);
  final int selectionColor, toolbarColor, toolbarGap;
  static TextSelectionTheme? maybeOf(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<TextSelectionTheme>();
}

class AdaptiveTextSelectionToolbar extends StatelessWidget {
  const AdaptiveTextSelectionToolbar({
    required this.bounds,
    required this.children,
    this.gap = 12,
    super.key,
  });
  final Rect bounds;
  final List<Widget> children;
  final int gap;
  @override
  Widget build(BuildContext context) => _ToolbarAnchor(
    this,
    Container(
      background: TextSelectionTheme.maybeOf(context)?.toolbarColor ?? 255,
      borderWidth: 2,
      child: TextSelectionToolbar(children: children),
    ),
  );
}

class _ToolbarAnchor extends Widget {
  const _ToolbarAnchor(this.toolbar, this.child);
  final AdaptiveTextSelectionToolbar toolbar;
  final Widget child;
}

class SelectableRegion extends StatefulWidget {
  const SelectableRegion({
    required this.child,
    this.onSelectionChanged,
    this.toolbarBuilder,
    super.key,
  });
  final Widget child;
  final void Function(SelectionDetails)? onSelectionChanged;
  final List<Widget> Function(BuildContext, SelectionDetails, void Function())?
  toolbarBuilder;
  @override
  State<SelectableRegion> createState() => _RegionState();
}

class _RegionState extends State<SelectableRegion> {
  final _portal = OverlayPortalController();
  final _key = GlobalKey<SelectionContainerState>();
  SelectionDetails? _selection;
  @override
  void dispose() => _portal.dispose();
  @override
  Widget build(BuildContext context) {
    final content = SelectionListener(
      onSelectionChanged: (d) {
        _selection = d;
        _portal.value = d.bounds != null && widget.toolbarBuilder != null;
        if (_portal.isShowing) setState(() {});
        widget.onSelectionChanged?.call(d);
      },
      child: SelectionContainer(key: _key, child: widget.child),
    );
    if (widget.toolbarBuilder == null) return content;
    return OverlayPortal(
      controller: _portal,
      child: content,
      overlayChildBuilder: (c) => AdaptiveTextSelectionToolbar(
        bounds: _selection!.bounds!,
        gap: TextSelectionTheme.maybeOf(c)?.toolbarGap ?? 12,
        children: widget.toolbarBuilder!(
          c,
          _selection!,
          () => _key.currentState?.clear(),
        ),
      ),
    );
  }
}

class SearchAnchor extends StatefulWidget {
  const SearchAnchor({
    required this.suggestionsBuilder,
    required this.onSelected,
    this.hintText = 'Search',
    this.maxSuggestions = 5,
    this.showRecent = true,
    this.controller,
    super.key,
  }) : assert(maxSuggestions > 0);
  final Iterable<String> Function(String) suggestionsBuilder;
  final void Function(String) onSelected;
  final String hintText;
  final int maxSuggestions;
  final bool showRecent;
  final TextEditingController? controller;
  @override
  State<SearchAnchor> createState() => _SearchState();
}

class _SearchState extends State<SearchAnchor> {
  final _portal = OverlayPortalController();
  final _local = TextEditingController();
  final _recent = <String>[];
  @override
  void dispose() {
    _portal.dispose();
    _local.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final field = widget.controller ?? _local;
    return OverlayPortal(
      controller: _portal,
      barrier: ModalBarrier(onDismiss: _portal.hide),
      child: OutlinedButton(
        onPressed: _portal.show,
        child: Text(widget.hintText),
      ),
      overlayChildBuilder: (_) => Container(
        background: 255,
        borderWidth: 2,
        padding: EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SearchBar(controller: field, hintText: widget.hintText),
            Flexible(
              child: LayoutBuilder(
                builder: (_, limits) {
                  // Reserve space for the field and Close before building results.
                  final count = min(
                    widget.maxSuggestions,
                    limits.maxHeight ~/ TextButton._height,
                  );
                  if (count == 0) return const SizedBox();
                  return ValueListenableBuilder<String>(
                    valueListenable: field,
                    builder: (_, text, _) {
                      final query = text.trim();
                      final results =
                          (widget.showRecent &&
                                      query.isEmpty &&
                                      _recent.isNotEmpty
                                  ? _recent
                                  : widget.suggestionsBuilder(query))
                              .take(count)
                              .toList();
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (results.isEmpty) const Text('No matches'),
                          for (final item in results)
                            TextButton(
                              onPressed: () {
                                if (widget.showRecent) {
                                  _recent.remove(item);
                                  _recent.insert(0, item);
                                  if (_recent.length > widget.maxSuggestions)
                                    _recent.length = widget.maxSuggestions;
                                }
                                _portal.hide();
                                field.clear();
                                widget.onSelected(item);
                              },
                              child: Paragraph(
                                item.replaceAll('\n', ' '),
                                maxLines: 1,
                                style: const TextStyle(fontSize: 36),
                              ),
                            ),
                        ],
                      );
                    },
                  );
                },
              ),
            ),
            TextButton(onPressed: _portal.hide, child: const Text('Close')),
          ],
        ),
      ),
    );
  }
}
