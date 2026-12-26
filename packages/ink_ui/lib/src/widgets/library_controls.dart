part of '../framework.dart';

/// Provides navigation and transient messages for a single Kindle application.
class MaterialApp extends StatelessWidget {
  const MaterialApp({
    required this.home,
    this.navigatorKey,
    this.scaffoldMessengerKey,
    super.key,
  });
  final Widget home;
  final GlobalKey<NavigatorState>? navigatorKey;
  final GlobalKey<ScaffoldMessengerState>? scaffoldMessengerKey;

  @override
  Widget build(BuildContext context) => ScaffoldMessenger(
    key: scaffoldMessengerKey,
    child: Navigator(key: navigatorKey, home: home),
  );
}

enum Orientation { portrait, landscape }

class OrientationBuilder extends StatelessWidget {
  const OrientationBuilder({required this.builder, super.key});
  final Widget Function(BuildContext, Orientation) builder;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, limits) => builder(
      context,
      limits.maxWidth > limits.maxHeight
          ? Orientation.landscape
          : Orientation.portrait,
    ),
  );
}

class ListenableBuilder extends StatelessWidget {
  const ListenableBuilder({
    required this.listenable,
    required this.builder,
    this.child,
    super.key,
  });
  final ValueListenable<Object?> listenable;
  final Widget Function(BuildContext, Widget?) builder;
  final Widget? child;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Object?>(
    valueListenable: listenable,
    child: child,
    builder: (context, _, child) => builder(context, child),
  );
}

class SearchBar extends StatefulWidget {
  const SearchBar({
    this.controller,
    this.hintText = 'Search',
    this.enabled = true,
    this.onChanged,
    this.onSubmitted,
    super.key,
  });
  final TextEditingController? controller;
  final String hintText;
  final bool enabled;
  final void Function(String)? onChanged, onSubmitted;
  @override
  State<SearchBar> createState() => _SearchBarState();
}

class _SearchBarState extends State<SearchBar> {
  final _local = TextEditingController();
  @override
  void dispose() => _local.dispose();

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller ?? _local;
    return Row(
      spacing: 16,
      children: [
        const Icon(Icons.search),
        Expanded(
          child: TextField(
            controller: controller,
            hintText: widget.hintText,
            enabled: widget.enabled,
            onChanged: widget.onChanged,
            onSubmitted: widget.onSubmitted,
          ),
        ),
        ValueListenableBuilder<String>(
          valueListenable: controller,
          builder: (_, query, _) => IconButton(
            icon: const Icon(Icons.close),
            onPressed: !widget.enabled || query.isEmpty
                ? null
                : () {
                    controller.clear();
                    widget.onChanged?.call('');
                  },
          ),
        ),
      ],
    );
  }
}

class InputChip extends StatelessWidget {
  const InputChip({
    required this.label,
    this.selected = false,
    this.isEnabled = true,
    this.onSelected,
    this.onDeleted,
    super.key,
  });
  final Widget label;
  final bool selected, isEnabled;
  final void Function(bool)? onSelected;
  final void Function()? onDeleted;
  @override
  Widget build(BuildContext context) => Container(
    borderWidth: 2,
    child: Row(
      children: [
        GestureDetector(
          onTap: isEnabled && onSelected != null
              ? () => onSelected!(!selected)
              : null,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: Row(
              spacing: 12,
              children: [
                if (onSelected != null || selected)
                  _CheckMark(
                    selected,
                    enabled: isEnabled && onSelected != null,
                  ),
                label,
              ],
            ),
          ),
        ),
        if (onDeleted != null)
          IconButton(
            icon: const Icon(Icons.close),
            onPressed: isEnabled ? onDeleted : null,
          ),
      ],
    ),
  );
}

class MaterialBanner extends StatelessWidget {
  const MaterialBanner({
    required this.content,
    required this.actions,
    this.leading,
    super.key,
  });
  final Widget content;
  final Widget? leading;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) => Card(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        Row(
          spacing: 16,
          children: [
            if (leading != null) leading!,
            Expanded(child: content),
          ],
        ),
        if (actions.isNotEmpty)
          Wrap(spacing: 12, runSpacing: 12, children: actions),
      ],
    ),
  );
}

class AboutDialog extends StatelessWidget {
  const AboutDialog({
    required this.applicationName,
    this.applicationVersion,
    this.applicationLegalese,
    this.children = const [],
    super.key,
  });
  final String applicationName;
  final String? applicationVersion, applicationLegalese;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => SimpleDialog(
    title: Text(applicationName),
    children: [
      if (applicationVersion != null) Text(applicationVersion!, fontSize: 36),
      if (applicationLegalese != null)
        Paragraph(applicationLegalese!, style: const TextStyle(fontSize: 32)),
      ...children,
      SimpleDialogOption(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Close'),
      ),
    ],
  );
}

class AboutListTile extends StatelessWidget {
  const AboutListTile({
    required this.applicationName,
    this.applicationVersion,
    this.applicationLegalese,
    this.aboutBoxChildren = const [],
    super.key,
  });
  final String applicationName;
  final String? applicationVersion, applicationLegalese;
  final List<Widget> aboutBoxChildren;
  @override
  Widget build(BuildContext context) => ListTile(
    title: Text('About $applicationName'),
    onTap: () => showDialog<void>(
      context: context,
      builder: (_) => AboutDialog(
        applicationName: applicationName,
        applicationVersion: applicationVersion,
        applicationLegalese: applicationLegalese,
        children: aboutBoxChildren,
      ),
    ),
  );
}

class BottomSheet extends StatelessWidget {
  const BottomSheet({
    required this.builder,
    required this.onClosing,
    super.key,
  });
  final Widget Function(BuildContext) builder;
  final void Function() onClosing;
  @override
  Widget build(BuildContext context) => Container(
    background: 255,
    borderWidth: 3,
    padding: EdgeInsets.all(20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [CloseButton(onPressed: onClosing)],
        ),
        Flexible(child: builder(context)),
      ],
    ),
  );
}

Future<T?> showModalBottomSheet<T>({
  required BuildContext context,
  required Widget Function(BuildContext) builder,
  bool isDismissible = true,
}) {
  final nav = Navigator.of(context);
  return nav._show<T>(
    (_) => BottomSheet(builder: builder, onClosing: () => nav.pop()),
    isDismissible,
    alignment: Alignment.bottomCenter,
  );
}

class MenuBar extends StatelessWidget {
  const MenuBar({required this.children, super.key});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(spacing: 8, runSpacing: 8, children: children),
      const Divider(),
    ],
  );
}

class _MenuSurface extends InheritedWidget {
  const _MenuSurface({required super.child, this.onClose});
  final void Function()? onClose;
  static void close(BuildContext context) {
    final surface = context.dependOnInheritedWidgetOfExactType<_MenuSurface>();
    if (surface?.onClose case final close?) {
      close();
    } else if (surface != null) {
      Navigator.of(context).pop();
    }
  }
}

class SubmenuButton extends StatelessWidget {
  const SubmenuButton({
    required this.child,
    required this.menuChildren,
    super.key,
  });
  final Widget child;
  final List<Widget> menuChildren;
  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: menuChildren.isEmpty
        ? null
        : () => showDialog<void>(
            context: context,
            builder: (_) =>
                _MenuSurface(child: SimpleDialog(children: menuChildren)),
          ),
    child: Row(spacing: 12, children: [child, const Icon(Icons.chevronRight)]),
  );
}

class MenuItemButton extends StatelessWidget {
  const MenuItemButton({
    required this.child,
    required this.onPressed,
    this.leadingIcon,
    this.trailingIcon,
    super.key,
  });
  final Widget child;
  final Widget? leadingIcon, trailingIcon;
  final void Function()? onPressed;
  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed == null
        ? null
        : () {
            _MenuSurface.close(context);
            onPressed!();
          },
    child: Row(
      spacing: 12,
      children: [
        if (leadingIcon != null) leadingIcon!,
        Flexible(child: child),
        if (trailingIcon != null) trailingIcon!,
      ],
    ),
  );
}

class CheckboxMenuButton extends StatelessWidget {
  const CheckboxMenuButton({
    required this.value,
    required this.onChanged,
    required this.child,
    super.key,
  });
  final bool value;
  final void Function(bool)? onChanged;
  final Widget child;
  @override
  Widget build(BuildContext context) => CheckboxListTile(
    title: child,
    value: value,
    onChanged: onChanged == null
        ? null
        : (next) {
            _MenuSurface.close(context);
            onChanged!(next);
          },
  );
}

class RadioMenuButton<T> extends StatelessWidget {
  const RadioMenuButton({
    required this.value,
    required this.groupValue,
    required this.onChanged,
    required this.child,
    super.key,
  });
  final T value;
  final T? groupValue;
  final void Function(T)? onChanged;
  final Widget child;
  @override
  Widget build(BuildContext context) => RadioListTile<T>(
    title: child,
    value: value,
    groupValue: groupValue,
    onChanged: onChanged == null
        ? null
        : (next) {
            _MenuSurface.close(context);
            onChanged!(next);
          },
  );
}

class TabPageSelectorIndicator extends StatelessWidget {
  const TabPageSelectorIndicator({
    required this.selected,
    this.diameter = 24,
    super.key,
  });
  final bool selected;
  final int diameter;
  @override
  Widget build(BuildContext context) => Container(
    width: diameter,
    height: diameter,
    borderWidth: 2,
    background: selected ? 0 : null,
  );
}

class TabPageSelector extends StatelessWidget {
  const TabPageSelector({this.controller, this.indicatorSize = 24, super.key});
  final TabController? controller;
  final int indicatorSize;
  @override
  Widget build(BuildContext context) {
    final tabs = controller ?? DefaultTabController.of(context);
    return ValueListenableBuilder<int>(
      valueListenable: tabs,
      builder: (_, index, _) => Row(
        spacing: 12,
        children: [
          for (int i = 0; i < tabs.length; i++)
            TabPageSelectorIndicator(
              selected: i == index,
              diameter: indicatorSize,
            ),
        ],
      ),
    );
  }
}

class NavigationRailDestination {
  const NavigationRailDestination({
    required this.icon,
    required this.label,
    this.selectedIcon,
    this.disabled = false,
  });
  final Widget icon, label;
  final Widget? selectedIcon;
  final bool disabled;
}

class NavigationRail extends StatelessWidget {
  const NavigationRail({
    required this.destinations,
    required this.selectedIndex,
    this.onDestinationSelected,
    this.extended = false,
    this.leading,
    this.trailing,
    super.key,
  });
  final List<NavigationRailDestination> destinations;
  final int? selectedIndex;
  final void Function(int)? onDestinationSelected;
  final bool extended;
  final Widget? leading, trailing;
  @override
  Widget build(BuildContext context) {
    if (selectedIndex != null)
      RangeError.checkValidIndex(selectedIndex!, destinations);
    return SizedBox(
      width: extended ? 360 : 112,
      child: Column(
        spacing: 12,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (leading != null) leading!,
          for (final (index, destination) in destinations.indexed)
            _choice(
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 12,
                children: [
                  index == selectedIndex
                      ? destination.selectedIcon ?? destination.icon
                      : destination.icon,
                  if (extended) Expanded(child: destination.label),
                ],
              ),
              index == selectedIndex,
              destination.disabled || onDestinationSelected == null
                  ? null
                  : () => onDestinationSelected!(index),
            ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}
