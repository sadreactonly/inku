part of '../framework.dart';

/// A vertical section with a known extent. Only intersecting rows are built.
sealed class Sliver extends Widget {
  const Sliver({super.key});
  int get _extent;
  void _layoutRows(_VisibleRows rows, int top, int left, int right, Object id);
}

class SliverList extends Sliver {
  const SliverList.builder({
    required this.itemCount,
    required this.itemExtent,
    required this.itemBuilder,
    this.itemSpacing = 0,
    super.key,
  });
  final int itemCount, itemExtent, itemSpacing;
  final Widget Function(BuildContext, int) itemBuilder;
  @override
  int get _extent {
    if (itemExtent <= 0) throw RangeError.value(itemExtent, 'itemExtent');
    _nonNegative(itemSpacing, 'itemSpacing');
    _nonNegative(itemCount, 'itemCount');
    return itemCount == 0
        ? 0
        : itemCount * (itemExtent + itemSpacing) - itemSpacing;
  }

  @override
  void _layoutRows(_VisibleRows rows, int top, int left, int right, Object id) {
    final stride = itemExtent + itemSpacing;
    final start = max(0, (-top + itemSpacing) ~/ stride);
    for (var i = start; i < itemCount && top + i * stride < rows.height; i++) {
      rows.add(
        (id, i),
        top + i * stride,
        left,
        right,
        itemExtent,
        itemBuilder,
        i,
      );
    }
  }
}

class SliverGrid extends Sliver {
  const SliverGrid.builder({
    required this.crossAxisCount,
    required this.mainAxisExtent,
    required this.itemCount,
    required this.itemBuilder,
    this.crossAxisSpacing = 0,
    this.mainAxisSpacing = 0,
    super.key,
  });
  final int crossAxisCount,
      mainAxisExtent,
      itemCount,
      crossAxisSpacing,
      mainAxisSpacing;
  final Widget Function(BuildContext, int) itemBuilder;
  SliverList get _rows {
    if (crossAxisCount <= 0)
      throw RangeError.value(crossAxisCount, 'crossAxisCount');
    _nonNegative(itemCount, 'itemCount');
    _nonNegative(crossAxisSpacing, 'crossAxisSpacing');
    return SliverList.builder(
      itemCount: (itemCount + crossAxisCount - 1) ~/ crossAxisCount,
      itemSpacing: mainAxisSpacing,
      itemExtent: mainAxisExtent,
      itemBuilder: (context, row) => _gridRow(
        row,
        crossAxisCount,
        crossAxisSpacing,
        itemCount,
        itemBuilder,
      ),
    );
  }

  @override
  int get _extent => _rows._extent;
  @override
  void _layoutRows(
    _VisibleRows rows,
    int top,
    int left,
    int right,
    Object id,
  ) => _rows._layoutRows(rows, top, left, right, id);
}

class SliverToBoxAdapter extends Sliver {
  const SliverToBoxAdapter({
    required this.extent,
    required this.child,
    super.key,
  });
  final int extent;
  final Widget child;
  @override
  int get _extent => _nonNegative(extent, 'extent');
  @override
  void _layoutRows(
    _VisibleRows rows,
    int top,
    int left,
    int right,
    Object id,
  ) => rows.add(id, top, left, right, extent, (_, _) => child, 0);
}

class SliverPadding extends Sliver {
  const SliverPadding({required this.padding, required this.sliver, super.key});
  final EdgeInsets padding;
  final Sliver sliver;
  @override
  int get _extent => padding.vertical + sliver._extent;
  @override
  void _layoutRows(
    _VisibleRows rows,
    int top,
    int left,
    int right,
    Object id,
  ) => sliver._layoutRows(
    rows,
    top + padding.top,
    left + padding.left,
    right + padding.right,
    (id, sliver.key),
  );
}

class _VisibleRows {
  _VisibleRows(this.width, this.height);
  final int width, height;
  final children = <Widget>[];
  void add(
    Object id,
    int top,
    int left,
    int right,
    int extent,
    Widget Function(BuildContext, int) build,
    int index,
  ) {
    if (extent == 0 ||
        top >= height ||
        top + extent <= 0 ||
        left + right >= width)
      return;
    children.add(
      Positioned(
        key: ValueKey(id),
        left: left,
        right: right,
        top: top,
        height: extent,
        child: Builder(builder: (context) => build(context, index)),
      ),
    );
  }
}

class CustomScrollView extends StatefulWidget {
  const CustomScrollView({required this.slivers, this.controller, super.key});
  final List<Sliver> slivers;
  final ScrollController? controller;
  @override
  State<CustomScrollView> createState() => _CustomScrollState();
}

class _CustomScrollState extends _ScrollViewState<CustomScrollView> {
  final _local = ScrollController();
  @override
  ScrollController get controller =>
      widget.controller ?? PrimaryScrollController.maybeOf(context) ?? _local;
  @override
  Widget buildViewport(BuildContext context, ScrollController c) =>
      LayoutBuilder(
        builder: (_, limits) {
          final rows = _VisibleRows(limits.maxWidth, limits.maxHeight);
          final sections = widget.slivers;
          final sizes = [for (final s in sections) s._extent];
          final total = sizes.fold<int>(0, (a, b) => a + b);
          c._max = max(0, total - rows.height);
          c._offset = min(c.offset, c._max);
          var top = -c.offset;
          final keys = <Object>{};
          for (final (i, s) in sections.indexed) {
            if (s.key != null && !keys.add(s.key!))
              throw StateError('Duplicate sliver key: ${s.key}');
            if (rows.height > 0 && top < rows.height && top + sizes[i] > 0) {
              s._layoutRows(rows, top, 0, 0, (s.key != null, s.key ?? i));
            }
            top += sizes[i];
          }
          return Stack(children: rows.children);
        },
      );
}
