part of '../framework.dart';

class DefaultSelectionStyle extends InheritedWidget {
  const DefaultSelectionStyle({
    required this.selectionColor,
    required super.child,
    super.key,
  }) : assert(selectionColor >= 0 && selectionColor <= 255);
  final int selectionColor;
  static int colorOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<DefaultSelectionStyle>()
          ?.selectionColor ??
      TextSelectionTheme.maybeOf(context)?.selectionColor ??
      192;
}

class SelectionDetails {
  const SelectionDetails({
    required this.text,
    required this.start,
    required this.end,
    required this.bounds,
  });
  final String text;
  final int start, end;
  final Rect? bounds;
}

class SelectionListener extends InheritedWidget {
  const SelectionListener({
    required this.onSelectionChanged,
    required super.child,
    super.key,
  });
  final void Function(SelectionDetails) onSelectionChanged;
}

/// Groups selectable passages in tree order. Tap two endpoints to span passages.
class SelectionContainer extends StatefulWidget {
  const SelectionContainer({required this.child, super.key}) : enabled = true;
  const SelectionContainer.disabled({required this.child, super.key})
    : enabled = false;
  final Widget child;
  final bool enabled;
  @override
  SelectionContainerState createState() => SelectionContainerState();
}

class SelectionContainerState extends State<SelectionContainer> {
  _SelectableState? _anchor;
  int _index = 0;
  List<_SelectableState> _members() {
    final members = <_SelectableState>[];
    void visit(_Element element) {
      if (element.widget is SelectionContainer && element != _element) return;
      if (element.widget case Offstage(offstage: true)) return;
      if (element.state case _SelectableState state) members.add(state);
      if (element.widget case IndexedStack stack) {
        final i = stack.index;
        if (i != null && i >= 0 && i < element.children.length)
          visit(element.children.values.elementAt(i));
        return;
      }
      for (final child in element.children.values) {
        visit(child);
      }
    }

    visit(_element!);
    return members;
  }

  void clear() {
    _anchor = null;
    for (final member in _members()) {
      member._clear();
    }
    _emitSelection(context, '', 0, 0, null);
  }

  void _select(_SelectableState owner, int index) {
    if (!widget.enabled) return;
    final members = _members();
    final current = members.indexOf(owner);
    if (current < 0) return;
    final anchor = _anchor;
    int first = anchor == null ? -1 : members.indexOf(anchor);
    if (first == current && _index == index) {
      clear();
      return;
    }
    int last = current, startWord = _index, endWord = index;
    if (first < 0 || _index >= members[first]._words.length) {
      first = current;
      startWord = index;
      _anchor = owner;
      _index = index;
    } else {
      _anchor = null;
      if (first > last || (first == last && startWord > endWord)) {
        (first, last) = (last, first);
        (startWord, endWord) = (endWord, startWord);
      }
    }
    final parts = <String>[];
    int offset = 0, begin = 0, finish = 0;
    Rect? bounds;
    for (final (i, member) in members.indexed) {
      final words = member._words;
      if (i < first || i > last || words.isEmpty) {
        member._clear();
      } else {
        final a = i == first ? startWord : 0;
        final b = i == last ? endWord : words.length - 1;
        member.setState(() {
          member.start = a;
          member.end = b;
        });
        final text = member.widget.data.substring(words[a].start, words[b].end);
        if (i == first) begin = offset + words[a].start;
        if (i == last) finish = offset + words[b].end;
        parts.add(text);
        bounds = _union(bounds, member._bounds(a, b));
        member.widget.onSelectionChanged?.call(text);
      }
      offset += member.widget.data.length + 1;
    }
    _emitSelection(owner.context, parts.join('\n'), begin, finish, bounds);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

void _emitSelection(
  BuildContext context,
  String text,
  int start,
  int end,
  Rect? bounds,
) {
  context
      .dependOnInheritedWidgetOfExactType<SelectionListener>()
      ?.onSelectionChanged(
        SelectionDetails(text: text, start: start, end: end, bounds: bounds),
      );
  for (var e = (context as _Element).parent; e != null; e = e.parent) {
    if (e.state case _SelectionState area) {
      area.widget.onSelectionChanged?.call(text);
      break;
    }
  }
}

class _WordTarget extends GestureDetector {
  const _WordTarget(
    this.owner,
    this.index, {
    required super.child,
    required super.onTap,
  });
  final _SelectableState owner;
  final int index;
}

class TapRegion extends Widget {
  const TapRegion({
    required this.child,
    this.groupId,
    this.onTapInside,
    this.onTapOutside,
    this.enabled = true,
    super.key,
  });
  final Widget child;
  final Object? groupId;
  final void Function()? onTapInside, onTapOutside;
  final bool enabled;
}

class TextFieldTapRegion extends TapRegion {
  const TextFieldTapRegion({
    required super.child,
    super.groupId = TextField,
    super.onTapInside,
    super.onTapOutside,
    super.enabled,
    super.key,
  });
}

class TapRegionSurface extends Widget {
  const TapRegionSurface({required this.child, super.key});
  final Widget child;
}

class _TapSurfaceBox extends _Box {
  _TapSurfaceBox(_Box child) : super(child.w, child.h, dark: child.dark) {
    place(child);
  }
  @override
  void Function()? hit(int px, int py) {
    if (px < 0 || py < 0 || px >= w || py >= h) return null;
    final regions = <(TapRegion, Object)>[];
    final inside = <Object>{};
    void visit(_Box box, int x, int y, bool visible) {
      if (box.ignore || box.absorb || box is _TapSurfaceBox) return;
      final contains = visible && x >= 0 && y >= 0 && x < box.w && y < box.h;
      if (box.region case final region? when region.enabled) {
        final id = region.groupId ?? box;
        regions.add((region, id));
        if (contains) inside.add(id);
      }
      // Modal content also blocks region callbacks on the covered page.
      final first = contains
          ? box.children.lastIndexWhere((b) => b is _BarrierBox) + 1
          : 0;
      for (var i = first; i < box.children.length; i++) {
        final child = box.children[i];
        visit(child, x - child.x, y - child.y, contains);
      }
    }

    visit(children.single, px, py, true);
    final action = super.hit(px, py);
    if (regions.isEmpty) return action;
    return () {
      for (final (region, id) in regions) {
        (inside.contains(id) ? region.onTapInside : region.onTapOutside)
            ?.call();
      }
      action?.call();
    };
  }
}

class OverlayEntry {
  OverlayEntry({required this.builder});
  final Widget Function(BuildContext) builder;
  OverlayState? _owner;
  bool get mounted => _owner != null;
  void remove() => _owner?._remove(this);
  void markNeedsBuild() => _owner?._refresh();
}

class Overlay extends StatefulWidget {
  const Overlay({
    required this.child,
    this.initialEntries = const [],
    super.key,
  });
  final Widget child;
  final List<OverlayEntry> initialEntries;
  static OverlayState of(BuildContext context) {
    for (_Element? e = context as _Element; e != null; e = e.parent) {
      if (e.state case OverlayState state) return state;
    }
    throw StateError('No Overlay ancestor');
  }

  @override
  OverlayState createState() => OverlayState();
}

class OverlayState extends State<Overlay> {
  final _entries = <OverlayEntry>[];
  final _pending = <_Element>[];
  @override
  void initState() {
    for (final entry in widget.initialEntries) {
      _attach(entry);
    }
  }

  void _attach(OverlayEntry entry) {
    if (entry.mounted) throw StateError('OverlayEntry already inserted');
    _entries.add(entry);
    entry._owner = this;
  }

  void insert(OverlayEntry entry) => setState(() => _attach(entry));
  void _remove(OverlayEntry entry) => setState(() {
    _entries.remove(entry);
    entry._owner = null;
  });
  void _refresh() => setState(() {});
  @override
  void dispose() {
    for (final entry in _entries) {
      entry._owner = null;
    }
  }

  @override
  Widget build(BuildContext context) => _OverlayStack(
    this,
    children: [
      widget.child,
      for (final entry in _entries) _layer(entry, entry.builder(context)),
    ],
  );
  Widget _layer(OverlayEntry entry, Widget content) {
    if (content is Positioned) {
      final p = content is PositionedDirectional
          ? content.resolve(Directionality.of(context))
          : content;
      return Positioned(
        key: entry,
        top: p.top,
        left: p.left,
        bottom: p.bottom,
        right: p.right,
        width: p.width,
        height: p.height,
        child: p.child,
      );
    }
    return KeyedSubtree(key: entry, child: content);
  }
}
