part of '../framework.dart';

enum Axis { horizontal, vertical }

class Flex extends _FlexGroup {
  const Flex({
    required this.direction,
    required super.children,
    super.spacing,
    super.mainAxisAlignment,
    super.crossAxisAlignment,
    super.mainAxisSize,
    super.key,
  });
  final Axis direction;
}

class VerticalDivider extends Widget {
  const VerticalDivider({this.width = 24, this.thickness = 2, super.key});
  final int width, thickness;
}

class KeyedSubtree extends StatelessWidget {
  const KeyedSubtree({required this.child, super.key});
  final Widget child;
  @override
  Widget build(BuildContext context) => child;
}

typedef StateSetter = void Function(void Function());

class StatefulBuilder extends StatefulWidget {
  const StatefulBuilder({required this.builder, super.key});
  final Widget Function(BuildContext, StateSetter) builder;
  @override
  State<StatefulBuilder> createState() => _StatefulBuilderState();
}

class _StatefulBuilderState extends State<StatefulBuilder> {
  @override
  Widget build(BuildContext context) => widget.builder(context, setState);
}

/// E-ink actions use a static grayscale surface and a single tap target.
abstract class _Action extends StatelessWidget {
  const _Action({required this.onPressed, required this.child, super.key});
  final void Function()? onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final filled = this is FilledButton;
    final foreground = onPressed == null
        ? 128
        : filled
        ? 255
        : null;
    final text = DefaultTextStyle.of(context);
    final icons = IconTheme.of(context);
    Widget content = child;
    if (foreground != null) {
      content = DefaultTextStyle(
        style: TextStyle(fontSize: text.fontSize, color: foreground),
        child: IconTheme(
          data: IconThemeData(size: icons.size, color: foreground),
          child: child,
        ),
      );
    }
    return GestureDetector(
      onTap: onPressed,
      child: IgnorePointer(
        child: Container(
          borderWidth: this is OutlinedButton ? 3 : 0,
          background: filled ? 0 : null,
          padding: EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: SizedBox(
            height: this is OutlinedButton ? 58 : TextButton._height - 32,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [Flexible(child: content)],
            ),
          ),
        ),
      ),
    );
  }
}

class TextButton extends _Action {
  static const _height = 64 + 2 * 16;
  const TextButton({required super.onPressed, required super.child, super.key});
}

class FilledButton extends _Action {
  const FilledButton({
    required super.onPressed,
    required super.child,
    super.key,
  });
}

class OutlinedButton extends _Action {
  const OutlinedButton({
    required super.onPressed,
    required super.child,
    super.key,
  });
}

class BackButton extends StatelessWidget {
  const BackButton({this.onPressed, super.key});
  final void Function()? onPressed;
  @override
  Widget build(BuildContext context) {
    final navigator = Navigator.maybeOf(context);
    return IconButton(
      icon: const Icon(Icons.arrowBack),
      onPressed:
          onPressed ??
          (navigator != null && navigator.canPop ? navigator.pop : null),
    );
  }
}

class CloseButton extends StatelessWidget {
  const CloseButton({this.onPressed, super.key});
  final void Function()? onPressed;
  @override
  Widget build(BuildContext context) {
    final navigator = Navigator.maybeOf(context);
    return IconButton(
      icon: const Icon(Icons.close),
      onPressed:
          onPressed ??
          (navigator != null && navigator.canPop
              ? navigator.pop
              : context.close),
    );
  }
}

class ToggleButtons extends StatelessWidget {
  const ToggleButtons({
    required this.children,
    required this.isSelected,
    this.onPressed,
    super.key,
  });
  final List<Widget> children;
  final List<bool> isSelected;
  final void Function(int)? onPressed;
  @override
  Widget build(BuildContext context) {
    if (children.length != isSelected.length)
      throw ArgumentError('Each toggle needs a selection value');
    return Row(
      spacing: 4,
      children: [
        for (final (index, child) in children.indexed)
          Expanded(
            child: _choice(
              child,
              isSelected[index],
              onPressed == null ? null : () => onPressed!(index),
            ),
          ),
      ],
    );
  }
}

Widget _choice(Widget child, bool selected, void Function()? tap) => selected
    ? FilledButton(onPressed: tap, child: child)
    : OutlinedButton(onPressed: tap, child: child);

class ButtonSegment<T> {
  const ButtonSegment({
    required this.value,
    required this.label,
    this.enabled = true,
  });
  final T value;
  final Widget label;
  final bool enabled;
}

class SegmentedButton<T> extends StatelessWidget {
  const SegmentedButton({
    required this.segments,
    required this.selected,
    this.onSelectionChanged,
    this.multiSelectionEnabled = false,
    this.emptySelectionAllowed = false,
    super.key,
  });
  final List<ButtonSegment<T>> segments;
  final Set<T> selected;
  final void Function(Set<T>)? onSelectionChanged;
  final bool multiSelectionEnabled, emptySelectionAllowed;

  void _select(T value) {
    final next = Set<T>.of(selected);
    if (next.contains(value)) {
      if (next.length == 1 && !emptySelectionAllowed) return;
      next.remove(value);
    } else {
      if (!multiSelectionEnabled) next.clear();
      next.add(value);
    }
    onSelectionChanged!(next);
  }

  @override
  Widget build(BuildContext context) {
    final values = segments.map((s) => s.value).toSet();
    if (values.length != segments.length ||
        !values.containsAll(selected) ||
        (!multiSelectionEnabled && selected.length > 1) ||
        (!emptySelectionAllowed && selected.isEmpty)) {
      throw ArgumentError('Invalid segment values or selection');
    }
    return Row(
      spacing: 4,
      children: [
        for (final segment in segments)
          Expanded(
            key: ValueKey(segment.value),
            child: _choice(
              segment.label,
              selected.contains(segment.value),
              segment.enabled && onSelectionChanged != null
                  ? () => _select(segment.value)
                  : null,
            ),
          ),
      ],
    );
  }
}

class NavigationDestination extends StatelessWidget {
  const NavigationDestination({
    required this.icon,
    required this.label,
    this.selectedIcon,
    this.enabled = true,
    super.key,
  });
  final Widget icon;
  final Widget? selectedIcon;
  final String label;
  final bool enabled;
  @override
  Widget build(BuildContext context) => _content(false);
  Widget _content(bool active) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    spacing: 12,
    children: [
      active ? selectedIcon ?? icon : icon,
      Flexible(child: Text(label, fontSize: 36)),
    ],
  );
}

class NavigationBar extends StatelessWidget {
  const NavigationBar({
    required this.destinations,
    this.selectedIndex = 0,
    this.onDestinationSelected,
    super.key,
  });
  final List<NavigationDestination> destinations;
  final int selectedIndex;
  final void Function(int)? onDestinationSelected;
  @override
  Widget build(BuildContext context) {
    RangeError.checkValidIndex(selectedIndex, destinations, 'selectedIndex');
    return Row(
      spacing: 6,
      children: [
        for (final (index, destination) in destinations.indexed)
          Expanded(
            child: _choice(
              destination._content(index == selectedIndex),
              index == selectedIndex,
              destination.enabled && onDestinationSelected != null
                  ? () => onDestinationSelected!(index)
                  : null,
            ),
          ),
      ],
    );
  }
}

class AppBar extends StatelessWidget {
  const AppBar({
    required this.title,
    this.leading,
    this.actions = const [],
    super.key,
  });
  final Widget title;
  final Widget? leading;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: EdgeInsets.all(16),
        child: Row(
          spacing: 16,
          children: [
            if (leading != null)
              leading!
            else if (Navigator.maybeOf(context)?._hasPushedPage ?? false)
              const BackButton(),
            Expanded(child: title),
            ...actions,
          ],
        ),
      ),
      const Divider(),
    ],
  );
}

class BottomAppBar extends StatelessWidget {
  const BottomAppBar({required this.child, super.key});
  final Widget child;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      const Divider(),
      Padding(padding: EdgeInsets.all(16), child: child),
    ],
  );
}

class Dialog extends StatelessWidget {
  const Dialog({required this.child, this.width = 880, super.key});
  final Widget child;
  final int width;
  @override
  Widget build(BuildContext context) => Container(
    width: width,
    background: 255,
    borderWidth: 4,
    padding: EdgeInsets.all(28),
    child: child,
  );
}

class SimpleDialog extends StatelessWidget {
  const SimpleDialog({this.title, required this.children, super.key});
  final Widget? title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Dialog(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        if (title != null) ...[title!, const Divider()],
        ...children,
      ],
    ),
  );
}

class SimpleDialogOption extends StatelessWidget {
  const SimpleDialogOption({required this.child, this.onPressed, super.key});
  final Widget child;
  final void Function()? onPressed;
  @override
  Widget build(BuildContext context) =>
      TextButton(onPressed: onPressed, child: child);
}

class SnackBarAction extends StatelessWidget {
  const SnackBarAction({
    required this.label,
    required this.onPressed,
    super.key,
  });
  final String label;
  final void Function() onPressed;
  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      onPressed();
    },
    child: Text(label),
  );
}

class SnackBar extends StatelessWidget {
  const SnackBar({
    required this.content,
    this.action,
    this.duration = const Duration(seconds: 4),
    super.key,
  });
  final Widget content;
  final SnackBarAction? action;
  final Duration duration;
  @override
  Widget build(BuildContext context) => Container(
    background: 255,
    borderWidth: 3,
    padding: EdgeInsets.all(16),
    child: Row(
      spacing: 12,
      children: [
        Expanded(child: content),
        if (action != null) action!,
        CloseButton(
          onPressed: () => ScaffoldMessenger.of(context).hideCurrentSnackBar(),
        ),
      ],
    ),
  );
}

class ScaffoldMessenger extends StatefulWidget {
  const ScaffoldMessenger({required this.child, super.key});
  final Widget child;
  static ScaffoldMessengerState of(BuildContext context) {
    for (var e = (context as _Element).parent; e != null; e = e.parent) {
      if (e.state case ScaffoldMessengerState state) return state;
    }
    throw StateError('No ScaffoldMessenger above this context');
  }

  @override
  ScaffoldMessengerState createState() => ScaffoldMessengerState();
}

class ScaffoldMessengerState extends State<ScaffoldMessenger> {
  Timer? _timer;
  SnackBar? _current;
  void showSnackBar(SnackBar bar) {
    _timer?.cancel();
    setState(() => _current = bar);
    _timer = Timer(bar.duration, hideCurrentSnackBar);
  }

  void hideCurrentSnackBar() {
    _timer?.cancel();
    if (mounted && _current != null) setState(() => _current = null);
  }

  @override
  void dispose() => _timer?.cancel();
  @override
  Widget build(BuildContext context) => Stack(
    children: [
      widget.child,
      if (_current != null)
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: GestureDetector(onTap: () {}, child: _current!),
        ),
    ],
  );
}
