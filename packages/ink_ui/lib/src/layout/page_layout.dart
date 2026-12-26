part of '../framework.dart';

class MediaQueryData {
  const MediaQueryData({required this.size, this.padding});
  final Size size;
  final EdgeInsets? padding;
}

class MediaQuery extends InheritedWidget {
  const MediaQuery({required this.data, required super.child, super.key});
  final MediaQueryData data;
  static MediaQueryData of(BuildContext context) {
    final tree = (context as _Element).app;
    return context.dependOnInheritedWidgetOfExactType<MediaQuery>()?.data ??
        MediaQueryData(size: Size(tree.width, tree.height));
  }

  static Size sizeOf(BuildContext context) => of(context).size;
}

class SafeArea extends StatelessWidget {
  const SafeArea({required this.child, this.minimum, super.key});
  final Widget child;
  final EdgeInsets? minimum;
  @override
  Widget build(BuildContext context) {
    final data = MediaQuery.of(context);
    final p = data.padding ?? EdgeInsets.all(0);
    final m = minimum ?? EdgeInsets.all(0);
    return Padding(
      padding: EdgeInsets.only(
        left: max(p.left, m.left),
        right: max(p.right, m.right),
        top: max(p.top, m.top),
        bottom: max(p.bottom, m.bottom),
      ),
      child: MediaQuery(
        data: MediaQueryData(size: data.size),
        child: child,
      ),
    );
  }
}

enum TextDirection { ltr, rtl }

class Directionality extends InheritedWidget {
  const Directionality({
    required this.textDirection,
    required super.child,
    super.key,
  });
  final TextDirection textDirection;
  static TextDirection of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<Directionality>()
          ?.textDirection ??
      TextDirection.ltr;
}

class Localizations extends InheritedWidget {
  const Localizations({
    required this.locale,
    required this.strings,
    required super.child,
    super.key,
  });
  final String locale;
  final Map<String, String> strings;
  static Localizations of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<Localizations>() ??
      (throw StateError('No Localizations ancestor'));
  static String localeOf(BuildContext context) => of(context).locale;
  String operator [](String key) => strings[key] ?? key;
}

class ThemeData {
  const ThemeData({
    this.textStyle = const TextStyle(),
    this.iconTheme = const IconThemeData(),
  });
  final TextStyle textStyle;
  final IconThemeData iconTheme;
}

class Theme extends InheritedWidget {
  const Theme({required this.data, required super.child, super.key});
  final ThemeData data;
  static ThemeData of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<Theme>()?.data ??
      const ThemeData();
  @override
  Widget build(BuildContext context) => DefaultTextStyle(
    style: data.textStyle,
    child: IconTheme(data: data.iconTheme, child: child),
  );
}

class DefaultTextHeightBehavior extends InheritedWidget {
  const DefaultTextHeightBehavior({
    required this.lineSpacing,
    required super.child,
    super.key,
  }) : assert(lineSpacing >= 0);
  final int lineSpacing;
  static int of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<DefaultTextHeightBehavior>()
          ?.lineSpacing ??
      0;
}

class GridTile extends StatelessWidget {
  const GridTile({required this.child, this.header, this.footer, super.key});
  final Widget child;
  final Widget? header, footer;
  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(child: child),
      if (header != null) Positioned(left: 0, right: 0, top: 0, child: header!),
      if (footer != null)
        Positioned(left: 0, right: 0, bottom: 0, child: footer!),
    ],
  );
}

class GridTileBar extends StatelessWidget {
  const GridTileBar({
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.background = 255,
    super.key,
  });
  final Widget title;
  final Widget? subtitle, leading, trailing;
  final int background;
  @override
  Widget build(BuildContext context) => ColoredBox(
    color: background,
    child: ListTile(
      title: title,
      subtitle: subtitle,
      leading: leading,
      trailing: trailing,
    ),
  );
}

class Badge extends StatelessWidget {
  const Badge({
    required this.child,
    this.label,
    this.isLabelVisible = true,
    super.key,
  });
  final Widget child;
  final Widget? label;
  final bool isLabelVisible;
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      child,
      if (isLabelVisible)
        Container(
          background: 0,
          padding: EdgeInsets.all(6),
          child: DefaultTextStyle(
            style: const TextStyle(fontSize: 24, color: 255),
            child: label ?? const SizedBox(width: 4, height: 4),
          ),
        ),
    ],
  );
}

class TableRow {
  const TableRow({required this.children, this.key});
  final List<Widget> children;
  final Object? key;
}

class TableCell extends StatelessWidget {
  const TableCell({required this.child, this.padding, super.key});
  final Widget child;
  final EdgeInsets? padding;
  @override
  Widget build(BuildContext context) =>
      Padding(padding: padding ?? EdgeInsets.all(12), child: child);
}

/// Equal-width columns with optional relative weights and horizontal rules.
class Table extends StatelessWidget {
  const Table({
    required this.children,
    this.columnWeights,
    this.dividerThickness = 1,
    super.key,
  });
  final List<TableRow> children;
  final List<int>? columnWeights;
  final int dividerThickness;
  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox();
    final count = children.first.children.length;
    if (count == 0 ||
        children.any((r) => r.children.length != count) ||
        (columnWeights != null && columnWeights!.length != count))
      throw ArgumentError(
        'Table rows and weights must have the same column count',
      );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, row) in children.indexed) ...[
          if (index > 0 && dividerThickness != 0)
            Divider(thickness: dividerThickness),
          Row(
            key: row.key,
            children: [
              for (int i = 0; i < count; i++)
                Expanded(flex: columnWeights?[i] ?? 1, child: row.children[i]),
            ],
          ),
        ],
      ],
    );
  }
}

class DataColumn {
  const DataColumn({required this.label, this.onSort});
  final Widget label;
  final void Function(int, bool)? onSort;
}

class DataCell {
  const DataCell(this.child, {this.onTap});
  final Widget child;
  final void Function()? onTap;
}

class DataRow {
  const DataRow({required this.cells, this.key});
  final List<DataCell> cells;
  final Object? key;
}

class DataTable extends StatelessWidget {
  const DataTable({
    required this.columns,
    required this.rows,
    this.sortColumnIndex,
    this.sortAscending = true,
    super.key,
  });
  final List<DataColumn> columns;
  final List<DataRow> rows;
  final int? sortColumnIndex;
  final bool sortAscending;
  @override
  Widget build(BuildContext context) => Table(
    children: [
      TableRow(
        children: [
          for (final (i, column) in columns.indexed)
            GestureDetector(
              onTap: column.onSort == null
                  ? null
                  : () => column.onSort!(
                      i,
                      i != sortColumnIndex || !sortAscending,
                    ),
              child: TableCell(
                child: Row(
                  children: [
                    Expanded(child: column.label),
                    if (sortColumnIndex == i)
                      RotatedBox(
                        quarterTurns: sortAscending ? 3 : 1,
                        child: const Icon(Icons.arrowForward, size: 32),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
      for (final row in rows)
        TableRow(
          key: row.key,
          children: [
            for (final cell in row.cells)
              GestureDetector(
                onTap: cell.onTap,
                child: TableCell(child: cell.child),
              ),
          ],
        ),
    ],
  );
}

class ClipRect extends Widget {
  const ClipRect({required this.child, super.key});
  final Widget child;
}

class Baseline extends Widget {
  const Baseline({required this.baseline, required this.child, super.key});
  final int baseline;
  final Widget child;
}

class RotatedBox extends Widget {
  const RotatedBox({
    required this.quarterTurns,
    required this.child,
    super.key,
  });
  final int quarterTurns;
  final Widget child;
}

class FittedBox extends Widget {
  const FittedBox({required this.child, this.fit = BoxFit.contain, super.key});
  final Widget child;
  final BoxFit fit;
}

abstract class CustomPainter {
  const CustomPainter();
  void paint(Canvas canvas, Size size);
  bool shouldRepaint(covariant CustomPainter oldDelegate);
}

class Canvas {
  Canvas._(this._canvas, this._x, this._y);
  final _Canvas _canvas;
  final int _x, _y;
  void drawRect(Rect rect, int gray) => _canvas.fill(
    _x + rect.x,
    _y + rect.y,
    rect.w,
    rect.h,
    RangeError.checkValueInInterval(gray, 0, 255),
  );
  void drawCircle(Offset center, int radius, int gray) => _canvas.disk(
    _x + center.dx,
    _y + center.dy,
    _nonNegative(radius, 'radius'),
    RangeError.checkValueInInterval(gray, 0, 255),
  );
  void drawLine(Offset from, Offset to, int gray) {
    RangeError.checkValueInInterval(gray, 0, 255);
    final dx = to.dx - from.dx, dy = to.dy - from.dy;
    final steps = max(1, max(dx.abs(), dy.abs()));
    for (int i = 0; i <= steps; i++) {
      _canvas.fill(
        _x + from.dx + (dx * i / steps).round(),
        _y + from.dy + (dy * i / steps).round(),
        1,
        1,
        gray,
      );
    }
  }
}

class CustomPaint extends Widget {
  const CustomPaint({required this.painter, this.size, this.child, super.key});
  final CustomPainter painter;
  final Size? size;
  final Widget? child;
}

class _TransformBox extends _Box {
  _TransformBox(int width, int height, this.source, this.turns, this.fit)
    : super(width, height);
  final _Box source;
  final int turns;
  final BoxFit fit;
  int get _width => turns.isOdd ? source.h : source.w;
  int get _height => turns.isOdd ? source.w : source.h;
  late final double _scale = fit == BoxFit.cover
      ? max(w / _width, h / _height)
      : min(w / _width, h / _height);
  late final int _dw = fit == BoxFit.fill
      ? w
      : max(1, (_width * _scale).round());
  late final int _dh = fit == BoxFit.fill
      ? h
      : max(1, (_height * _scale).round());
  int _index(int x, int y) {
    if (_width == 0 || _height == 0 || w == 0 || h == 0) return -1;
    x -= (w - _dw) ~/ 2;
    y -= (h - _dh) ~/ 2;
    if (x < 0 || y < 0 || x >= _dw || y >= _dh) return -1;
    final u = x * _width ~/ _dw, v = y * _height ~/ _dh;
    return switch (turns) {
      1 => (source.h - 1 - u) * source.w + v,
      2 => (source.h - 1 - v) * source.w + source.w - 1 - u,
      3 => u * source.w + source.w - 1 - v,
      _ => v * source.w + u,
    };
  }

  @override
  void Function()? hit(int px, int py) {
    if (px < 0 || py < 0 || px >= w || py >= h) return null;
    final index = _index(px, py);
    return index < 0 ? null : source.hit(index % source.w, index ~/ source.w);
  }

  @override
  Rect? changesSince(_Box old, int parentX, int parentY) {
    final bounds = super.changesSince(old, parentX, parentY);
    if (bounds != null) return bounds;
    if (old is _TransformBox &&
        old.turns == turns &&
        old.fit == fit &&
        source.changesSince(old.source, 0, 0) == null)
      return null;
    return (x: parentX + x, y: parentY + y, w: w, h: h);
  }

  @override
  void paint(_Canvas canvas, int left, int top, int ink) {
    final area = _intersection(canvas.clip, left, top, w, h);
    if (area == null || source.w == 0 || source.h == 0) return;
    final buffer = Uint8List(source.w * source.h)
      ..fillRange(0, source.w * source.h, 255 - ink);
    final local = _Canvas(
      buffer,
      source.w,
      canvas.font,
      (x: 0, y: 0, w: source.w, h: source.h),
      null,
      canvas.thumbnails,
    );
    source.paint(local, 0, 0, ink);
    for (int row = area.y; row < area.y + area.h; row++) {
      for (int col = area.x; col < area.x + area.w; col++) {
        final index = _index(col - left, row - top);
        if (index >= 0) canvas.pixels[row * canvas.width + col] = buffer[index];
      }
    }
  }
}
