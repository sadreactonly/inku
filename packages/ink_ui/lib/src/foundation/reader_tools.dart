part of '../framework.dart';

/// Read once on mount. The host chooses the backing store and write policy.
class RootRestorationScope extends StatefulWidget {
  const RootRestorationScope({
    required this.restorationId,
    required this.child,
    required this.load,
    required this.save,
    super.key,
  });
  final String restorationId;
  final Widget child;
  final Map<String, Object?> Function(String id) load;
  final void Function(String id, Map<String, Object?> snapshot) save;
  @override
  State<RootRestorationScope> createState() => _RootRestorationState();
}

class _RootRestorationState extends State<RootRestorationScope> {
  late Map<String, Object?> data;
  void _load() => data = Map.of(widget.load(widget.restorationId));
  @override
  void initState() => _load();
  @override
  void didUpdateWidget(RootRestorationScope oldWidget) {
    if (widget.restorationId != oldWidget.restorationId) _load();
  }

  @override
  Widget build(BuildContext context) => RestorationScope(
    restorationId: widget.restorationId,
    data: data,
    onWrite: () => widget.save(widget.restorationId, Map.unmodifiable(data)),
    child: widget.child,
  );
}

class PrimaryScrollController extends InheritedWidget {
  const PrimaryScrollController({
    required this.controller,
    required super.child,
    super.key,
  });
  final ScrollController controller;
  static ScrollController? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<PrimaryScrollController>()
      ?.controller;
  static ScrollController of(BuildContext context) =>
      maybeOf(context) ??
      (throw StateError('No PrimaryScrollController ancestor'));
}

abstract class Notification {
  const Notification();
  void dispatch(BuildContext context) {
    for (var e = (context as _Element).parent; e != null; e = e.parent) {
      if (e.widget case NotificationListener listener) {
        if (listener._handle(this)) break;
      }
    }
  }
}

class ScrollNotification extends Notification {
  const ScrollNotification(this.offset, this.maxScrollExtent);
  final int offset, maxScrollExtent;
}

class PageChangedNotification extends Notification {
  const PageChangedNotification(this.page);
  final int page;
}

class NotificationListener<T extends Notification> extends StatelessWidget {
  const NotificationListener({
    required this.onNotification,
    required this.child,
    super.key,
  });
  final bool Function(T) onNotification;
  final Widget child;
  bool _handle(Notification event) => event is T && onNotification(event);
  @override
  Widget build(BuildContext context) => child;
}

class AssetBundle {
  const AssetBundle(this.load);
  final Future<Uint8List> Function(String key) load;
  Future<String> loadString(String key) async => utf8.decode(await load(key));
}

class DefaultAssetBundle extends InheritedWidget {
  const DefaultAssetBundle({
    required this.bundle,
    required super.child,
    super.key,
  });
  final AssetBundle bundle;
  static AssetBundle of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<DefaultAssetBundle>()
          ?.bundle ??
      (throw StateError('Missing asset bundle'));
}

class BoxDecoration {
  const BoxDecoration({this.color, this.borderWidth = 0});
  final int? color;
  final int borderWidth;
}

class DecoratedBox extends StatelessWidget {
  const DecoratedBox({
    required this.decoration,
    required this.child,
    super.key,
  });
  final BoxDecoration decoration;
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    background: decoration.color,
    borderWidth: decoration.borderWidth,
    child: child,
  );
}

class PositionedDirectional extends Positioned {
  const PositionedDirectional({
    this.start,
    this.end,
    super.top,
    super.bottom,
    super.width,
    super.height,
    required super.child,
    super.key,
  });
  final int? start, end;
  Positioned resolve(TextDirection direction) => Positioned(
    left: direction == TextDirection.ltr ? start : end,
    right: direction == TextDirection.ltr ? end : start,
    top: top,
    bottom: bottom,
    width: width,
    height: height,
    child: child,
  );
}

class OverflowBar extends Widget {
  const OverflowBar({
    required this.children,
    this.spacing = 12,
    this.overflowSpacing = 8,
    super.key,
  });
  final List<Widget> children;
  final int spacing, overflowSpacing;
  _Box _layoutBar(List<_Element> elements, BoxConstraints limits) {
    _nonNegative(spacing, 'spacing');
    _nonNegative(overflowSpacing, 'overflowSpacing');
    final boxes = [
      for (final e in elements)
        e.layout(BoxConstraints.loose(Size(limits.maxWidth, limits.maxHeight))),
    ];
    final total =
        boxes.fold<int>(0, (n, b) => n + b.w) +
        max(0, boxes.length - 1) * spacing;
    final vertical = total > limits.maxWidth;
    final height = vertical
        ? boxes.fold<int>(0, (n, b) => n + b.h) +
              max(0, boxes.length - 1) * overflowSpacing
        : boxes.fold<int>(0, (n, b) => max(n, b.h));
    if (height > limits.maxHeight)
      throw StateError('Actions exceed available height');
    final result = _Box(limits.maxWidth, max(limits.minHeight, height));
    int x = result.w - total, y = 0;
    for (final box in boxes) {
      result.place(
        box,
        left: vertical ? result.w - box.w : x,
        top: vertical ? y : null,
      );
      x += box.w + spacing;
      y += box.h + overflowSpacing;
    }
    return result;
  }
}

class InputDecorator extends StatelessWidget {
  const InputDecorator({
    required this.child,
    this.labelText,
    this.errorText,
    this.helperText,
    super.key,
  });
  final Widget child;
  final String? labelText, errorText, helperText;
  @override
  Widget build(BuildContext context) => Column(
    spacing: 8,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (labelText != null)
        Text(labelText!, fontSize: 32, textAlign: TextAlign.left),
      child,
      if (errorText != null || helperText != null)
        _InputLine(
          errorText ?? helperText!,
          color: errorText == null ? 112 : 0,
        ),
    ],
  );
}

class DropdownMenuFormField<T> extends FormField<T> {
  DropdownMenuFormField({
    required List<DropdownMenuEntry<T>> dropdownMenuEntries,
    String? labelText,
    String hintText = 'Select',
    void Function(T?)? onSelected,
    super.initialValue,
    super.enabled,
    super.validator,
    super.onSaved,
    super.key,
  }) : super(
         builder: (state) => InputDecorator(
           labelText: labelText,
           errorText: state.errorText,
           child: DropdownMenu<T>(
             initialSelection: state.value,
             enabled: state.widget.enabled,
             hintText: hintText,
             dropdownMenuEntries: dropdownMenuEntries,
             onSelected: (value) {
               state.didChange(value);
               onSelected?.call(value);
             },
           ),
         ),
       );
}

class RadioGroup<T> extends InheritedWidget {
  const RadioGroup({
    required this.groupValue,
    required this.onChanged,
    required super.child,
    super.key,
  });
  final T? groupValue;
  final void Function(T)? onChanged;
  static RadioGroup<T>? maybeOf<T>(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RadioGroup<T>>();
}

class PaginatedDataTable extends StatefulWidget {
  const PaginatedDataTable({
    required this.columns,
    required this.rowCount,
    required this.rowBuilder,
    this.rowsPerPage = 5,
    this.onPageChanged,
    this.sortColumnIndex,
    this.sortAscending = true,
    super.key,
  });
  final List<DataColumn> columns;
  final int rowCount, rowsPerPage;
  final DataRow Function(int index) rowBuilder;
  final void Function(int firstRow)? onPageChanged;
  final int? sortColumnIndex;
  final bool sortAscending;
  @override
  State<PaginatedDataTable> createState() => _PaginatedTableState();
}

class _PaginatedTableState extends State<PaginatedDataTable> {
  int page = 0;
  void _go(int next) {
    setState(() => page = next);
    widget.onPageChanged?.call(page * widget.rowsPerPage);
  }

  @override
  Widget build(BuildContext context) {
    final count = _nonNegative(widget.rowCount, 'rowCount');
    final size = widget.rowsPerPage;
    if (size < 1) throw RangeError.value(size, 'rowsPerPage');
    final last = max(0, count - 1) ~/ size;
    page = page.clamp(0, last);
    final start = page * size, end = min(start + size, count);
    return Column(
      children: [
        DataTable(
          columns: widget.columns,
          sortColumnIndex: widget.sortColumnIndex,
          sortAscending: widget.sortAscending,
          rows: [for (int i = start; i < end; i++) widget.rowBuilder(i)],
        ),
        Row(
          children: [
            IconButton(
              icon: const Icon(Icons.arrowBack),
              onPressed: page == 0 ? null : () => _go(page - 1),
            ),
            Expanded(
              child: Text(count == 0 ? '0 / 0' : '${start + 1}–$end / $count'),
            ),
            IconButton(
              icon: const Icon(Icons.arrowForward),
              onPressed: page == last ? null : () => _go(page + 1),
            ),
          ],
        ),
      ],
    );
  }
}
