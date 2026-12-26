part of '../framework.dart';

class Positioned extends Widget {
  const Positioned({
    this.left,
    this.top,
    this.right,
    this.bottom,
    this.width,
    this.height,
    required this.child,
    super.key,
  });

  const Positioned.fill({
    this.left = 0,
    this.top = 0,
    this.right = 0,
    this.bottom = 0,
    required this.child,
    super.key,
  }) : width = null,
       height = null;

  final int? left, top, right, bottom, width, height;
  final Widget child;
}

/// Size the child relative to the available space, preserving parent constraints.
class FractionallySizedBox extends Widget {
  const FractionallySizedBox({
    this.widthFactor,
    this.heightFactor,
    this.alignment = Alignment.center,
    required this.child,
    super.key,
  });
  final double? widthFactor, heightFactor;
  final Alignment alignment;
  final Widget child;
}

class Offstage extends Widget {
  const Offstage({this.offstage = true, required this.child, super.key});
  final bool offstage;
  final Widget child;
}

class AbsorbPointer extends Widget {
  const AbsorbPointer({this.absorbing = true, required this.child, super.key});
  final bool absorbing;
  final Widget child;
}

class ColoredBox extends StatelessWidget {
  const ColoredBox({required this.color, required this.child, super.key});
  final int color;
  final Widget child;
  @override
  Widget build(BuildContext context) =>
      Container(background: color, child: child);
}

class ExpansionTile extends StatefulWidget {
  const ExpansionTile({
    required this.title,
    this.subtitle,
    required this.children,
    this.initiallyExpanded = false,
    this.maintainState = false,
    this.onExpansionChanged,
    super.key,
  });
  final Widget title;
  final Widget? subtitle;
  final List<Widget> children;
  final bool initiallyExpanded, maintainState;
  final void Function(bool)? onExpansionChanged;

  @override
  State<ExpansionTile> createState() => _ExpansionTileState();
}

class _ExpansionTileState extends State<ExpansionTile> {
  late bool expanded;
  @override
  void initState() => expanded = widget.initiallyExpanded;

  void _toggle() {
    setState(() => expanded = !expanded);
    widget.onExpansionChanged?.call(expanded);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ListTile(
        title: widget.title,
        subtitle: widget.subtitle,
        trailing: Text(expanded ? '-' : '+'),
        onTap: _toggle,
      ),
      if (expanded || widget.maintainState)
        Offstage(
          offstage: !expanded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: widget.children,
          ),
        ),
    ],
  );
}

class Chip extends StatelessWidget {
  const Chip({required this.label, this.avatar, super.key});
  final Widget label;
  final Widget? avatar;

  @override
  Widget build(BuildContext context) => Container(
    borderWidth: 2,
    padding: EdgeInsets.symmetric(horizontal: 24, vertical: 16),
    child: Row(spacing: 16, children: [if (avatar != null) avatar!, label]),
  );
}

class ActionChip extends StatelessWidget {
  const ActionChip({required this.label, required this.onPressed, super.key});
  final Widget label;
  final void Function()? onPressed;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onPressed,
    child: Chip(label: label),
  );
}

class ChoiceChip extends StatelessWidget {
  const ChoiceChip({
    required this.label,
    required this.selected,
    required this.onSelected,
    super.key,
  });
  final Widget label;
  final bool selected;
  final void Function(bool)? onSelected;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onSelected == null ? null : () => onSelected!(!selected),
    child: Chip(
      avatar: IgnorePointer(
        child: Radio<bool>(
          value: true,
          groupValue: selected,
          onChanged: onSelected,
        ),
      ),
      label: label,
    ),
  );
}

class FilterChip extends StatelessWidget {
  const FilterChip({
    required this.label,
    required this.selected,
    required this.onSelected,
    super.key,
  });
  final Widget label;
  final bool selected;
  final void Function(bool)? onSelected;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onSelected == null ? null : () => onSelected!(!selected),
    child: Chip(
      avatar: _CheckMark(selected, enabled: onSelected != null),
      label: label,
    ),
  );
}

abstract interface class ValueListenable<T> {
  T get value;
  void addListener(void Function() listener);
  void removeListener(void Function() listener);
}

class ValueNotifier<T> implements ValueListenable<T> {
  ValueNotifier(this._value);
  T _value;
  bool _disposed = false;
  final _listeners = <void Function()>{};

  @override
  T get value => _value;
  set value(T next) {
    if (_disposed) throw StateError('ValueNotifier was disposed');
    if (next == _value) return;
    _value = next;
    _notifyListeners();
  }

  void _notifyListeners() {
    for (final listener in _listeners.toList()) {
      if (_listeners.contains(listener)) listener();
    }
  }

  @override
  void addListener(void Function() listener) {
    if (_disposed) throw StateError('ValueNotifier was disposed');
    _listeners.add(listener);
  }

  @override
  void removeListener(void Function() listener) => _listeners.remove(listener);

  void dispose() {
    _disposed = true;
    _listeners.clear();
  }
}

class ValueListenableBuilder<T> extends StatefulWidget {
  const ValueListenableBuilder({
    required this.valueListenable,
    required this.builder,
    this.child,
    super.key,
  });
  final ValueListenable<T> valueListenable;
  final Widget Function(BuildContext, T, Widget?) builder;
  final Widget? child;

  @override
  State<ValueListenableBuilder<T>> createState() => _ValueBuilderState<T>();
}

class _ValueBuilderState<T> extends State<ValueListenableBuilder<T>> {
  void _changed() => setState(() {});

  @override
  void initState() => widget.valueListenable.addListener(_changed);

  @override
  void didUpdateWidget(ValueListenableBuilder<T> oldWidget) {
    if (!identical(oldWidget.valueListenable, widget.valueListenable)) {
      oldWidget.valueListenable.removeListener(_changed);
      widget.valueListenable.addListener(_changed);
    }
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, widget.valueListenable.value, widget.child);

  @override
  void dispose() => widget.valueListenable.removeListener(_changed);
}
