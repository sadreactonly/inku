part of '../framework.dart';

class Switch extends Widget {
  const Switch({required this.value, required this.onChanged, super.key});
  final bool value;
  final void Function(bool)? onChanged;
}

class Radio<T> extends Widget {
  const Radio({
    required this.value,
    this.groupValue,
    this.onChanged,
    super.key,
  });
  final T value;
  final T? groupValue;
  final void Function(T)? onChanged;

  Radio<T> _resolved(BuildContext context) {
    if (onChanged != null || groupValue != null) return this;
    final group = RadioGroup.maybeOf<T>(context);
    return group == null
        ? this
        : Radio<T>(
            value: value,
            groupValue: group.groupValue,
            onChanged: group.onChanged,
          );
  }

  bool get _enabled => onChanged != null;

  void _select() {
    if (value != groupValue) onChanged?.call(value);
  }
}

class SwitchListTile extends StatelessWidget {
  const SwitchListTile({
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
    super.key,
  });
  final Widget title;
  final Widget? subtitle;
  final bool value;
  final void Function(bool)? onChanged;

  @override
  Widget build(BuildContext context) => ListTile(
    title: title,
    subtitle: subtitle,
    trailing: Switch(value: value, onChanged: onChanged),
    onTap: onChanged == null ? null : () => onChanged!(!value),
  );
}

class RadioListTile<T> extends StatelessWidget {
  const RadioListTile({
    required this.title,
    this.subtitle,
    required this.value,
    this.groupValue,
    this.onChanged,
    super.key,
  });
  final Widget title;
  final Widget? subtitle;
  final T value;
  final T? groupValue;
  final void Function(T)? onChanged;

  @override
  Widget build(BuildContext context) {
    final radio = Radio<T>(
      value: value,
      groupValue: groupValue,
      onChanged: onChanged,
    )._resolved(context);
    return ListTile(
      title: title,
      subtitle: subtitle,
      leading: radio,
      onTap: !radio._enabled ? null : radio._select,
    );
  }
}

class CheckboxListTile extends StatelessWidget {
  const CheckboxListTile({
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
    super.key,
  });
  final Widget title;
  final Widget? subtitle;
  final bool value;
  final void Function(bool)? onChanged;

  @override
  Widget build(BuildContext context) => ListTile(
    title: title,
    subtitle: subtitle,
    trailing: _CheckMark(value, enabled: onChanged != null),
    onTap: onChanged == null ? null : () => onChanged!(!value),
  );
}

class _CheckMark extends Widget {
  const _CheckMark(this.value, {required this.enabled});
  final bool value, enabled;
}

class LinearProgressIndicator extends Widget {
  const LinearProgressIndicator({
    required this.value,
    this.minHeight = 24,
    super.key,
  });
  final double value;
  final int minHeight;
}

class Card extends StatelessWidget {
  const Card({required this.child, this.background, this.padding, super.key});
  final Widget child;
  final int? background;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) => Container(
    background: background,
    borderWidth: 2,
    padding: padding ?? EdgeInsets.all(24),
    child: child,
  );
}

class Visibility extends StatelessWidget {
  const Visibility({
    required this.child,
    this.visible = true,
    this.replacement = const SizedBox(),
    super.key,
  });
  final Widget child, replacement;
  final bool visible;
  @override
  Widget build(BuildContext context) => visible ? child : replacement;
}

class IgnorePointer extends Widget {
  const IgnorePointer({required this.child, this.ignoring = true, super.key});
  final Widget child;
  final bool ignoring;
}

class ConstrainedBox extends Widget {
  const ConstrainedBox({
    required this.constraints,
    required this.child,
    super.key,
  });
  final BoxConstraints constraints;
  final Widget child;
}

class AspectRatio extends StatelessWidget {
  const AspectRatio({
    required this.aspectRatio,
    required this.child,
    super.key,
  });
  final double aspectRatio;
  final Widget child;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, limits) {
      if (!aspectRatio.isFinite || aspectRatio <= 0)
        throw ArgumentError.value(aspectRatio, 'aspectRatio');
      final w = min(limits.maxWidth.toDouble(), limits.maxHeight * aspectRatio);
      final h = min(limits.maxHeight.toDouble(), limits.maxWidth / aspectRatio);
      return SizedBox(width: w.round(), height: h.round(), child: child);
    },
  );
}

/// Retains all children, displaying only the selected one in the available area.
class IndexedStack extends Widget {
  const IndexedStack({
    required this.children,
    this.index = 0,
    this.alignment = Alignment.topLeft,
    super.key,
  });
  final List<Widget> children;
  final int? index;
  final Alignment alignment;
}

/// Tap anywhere on the track to set a value. No continuous drag events.
class Slider extends Widget {
  const Slider({
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 1,
    this.divisions,
    super.key,
  });
  final double value, min, max;
  final int? divisions;
  final void Function(double)? onChanged;

  _Box _layoutSlider(BoxConstraints constraints) {
    final span = max - min;
    if (!min.isFinite ||
        !max.isFinite ||
        !span.isFinite ||
        span < 0 ||
        !value.isFinite ||
        value < min ||
        value > max) {
      throw ArgumentError('Slider requires a finite value in [min, max]');
    }
    final steps = divisions;
    if (steps != null && steps <= 0) throw RangeError.value(steps, 'divisions');
    final size = constraints.constrain(Size(constraints.maxWidth, 96));
    final width = size.width, height = size.height;
    final enabled = onChanged != null && span > 0 && width > 1 && height > 0;
    final thumb = (width ~/ 2).clamp(0, 32);
    final travel = width - thumb;
    double snap(double fraction) =>
        steps == null ? fraction : (fraction * steps).round() / steps;
    final position = span == 0
        ? 0
        : (snap((value - min) / span) * travel).round();
    void select(int x) {
      final fraction = snap(((x - thumb ~/ 2) / travel).clamp(0.0, 1.0));
      final next = fraction == 1 ? max : min + span * fraction;
      if (next != value) onChanged!(next);
    }

    _Box bar(int w, int h) => _Box(
      w,
      h.clamp(0, height),
      rule: true,
      textColor: enabled ? null : 128,
    );
    return _Box(width, height, onTapX: enabled ? select : null)
      ..place(bar(width, 4))
      ..place(bar(position, 12), left: 0)
      ..place(bar(thumb, 56), left: position);
  }
}

/// A compact confirmation surface for [showDialog].
class AlertDialog extends StatelessWidget {
  const AlertDialog({
    this.title,
    this.content,
    this.actions = const [],
    super.key,
  });
  final Widget? title, content;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, limits) => Container(
      width: min(960, limits.maxWidth),
      background: 255,
      borderWidth: 4,
      padding: EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 24,
        children: [
          if (title != null) title!,
          if (content != null) Flexible(child: content!),
          if (actions.isNotEmpty)
            Wrap(spacing: 16, runSpacing: 16, children: actions),
        ],
      ),
    ),
  );
}

class DropdownMenuEntry<T> {
  const DropdownMenuEntry({
    required this.value,
    required this.label,
    this.enabled = true,
  });
  final T value;
  final String label;
  final bool enabled;
}

/// Opens a paged selection dialog in the nearest [Navigator].
class DropdownMenu<T> extends StatefulWidget {
  const DropdownMenu({
    required this.dropdownMenuEntries,
    this.initialSelection,
    this.onSelected,
    this.enabled = true,
    this.hintText = 'Select',
    super.key,
  });
  final List<DropdownMenuEntry<T>> dropdownMenuEntries;
  final T? initialSelection;
  final void Function(T?)? onSelected;
  final bool enabled;
  final String hintText;
  @override
  State<DropdownMenu<T>> createState() => _DropdownMenuState<T>();
}

class _DropdownMenuState<T> extends State<DropdownMenu<T>> {
  T? selected;
  @override
  void initState() {
    selected = widget.initialSelection;
  }

  @override
  void didUpdateWidget(DropdownMenu<T> oldWidget) {
    if (widget.initialSelection != oldWidget.initialSelection)
      selected = widget.initialSelection;
  }

  Future<void> _open() async {
    // The owning field may unmount while its dialog is still on screen.
    final entries = List<DropdownMenuEntry<T>>.of(widget.dropdownMenuEntries);
    final result = await showDialog<DropdownMenuEntry<T>>(
      context: context,
      builder: (ctx) {
        final nav = Navigator.of(ctx);

        return LayoutBuilder(
          builder: (_, limits) {
            final available = limits.maxHeight - 40;
            final paged = entries.length * 96 > available;
            final count = paged
                ? max(1, (available - 144) ~/ 96)
                : entries.length;
            Widget item(BuildContext _, int i) {
              final entry = entries[i];
              return GestureDetector(
                onTap: entry.enabled ? () => nav.pop(entry) : null,
                child: SizedBox(
                  height: 96,
                  child: Row(
                    spacing: 16,
                    children: [
                      IgnorePointer(
                        child: Radio<T>(
                          value: entry.value,
                          groupValue: selected,
                          onChanged: entry.enabled
                              ? (_) => nav.pop(entry)
                              : null,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          entry.label,
                          style: entry.enabled
                              ? null
                              : const TextStyle(color: 128),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }

            return Container(
              width: min(880, limits.maxWidth),
              height: 40 + 96 * count + (paged ? 144 : 0),
              background: 255,
              borderWidth: 4,
              padding: EdgeInsets.all(16),
              child: PagedList(
                itemCount: entries.length,
                itemsPerPage: count,
                itemBuilder: item,
              ),
            );
          },
        );
      },
    );
    if (!mounted || result == null || !widget.enabled) return;
    if (!widget.dropdownMenuEntries.any(
      (e) => e.enabled && e.value == result.value,
    ))
      return;
    setState(() => selected = result.value);
    widget.onSelected?.call(selected);
  }

  @override
  Widget build(BuildContext context) {
    final entries = widget.dropdownMenuEntries;
    if (entries.map((e) => e.value).toSet().length != entries.length)
      throw ArgumentError('Dropdown values must be unique');
    final current = entries.where((e) => e.value == selected).firstOrNull;
    final enabled = widget.enabled && entries.any((e) => e.enabled);
    return GestureDetector(
      onTap: enabled ? _open : null,
      child: Container(
        borderWidth: 2,
        padding: EdgeInsets.symmetric(horizontal: 20, vertical: 22),
        child: Row(
          spacing: 12,
          children: [
            Expanded(
              child: Text(
                current?.label ?? widget.hintText,
                style: enabled ? null : const TextStyle(color: 128),
              ),
            ),
            Icon(Icons.menu, color: enabled ? null : 128),
          ],
        ),
      ),
    );
  }
}
