part of '../framework.dart';

/// Page changes are immediate on e-ink. Bind the methods to tap targets.
class PageController {
  PageController({int initialPage = 0})
    : _page = _nonNegative(initialPage, 'initialPage');
  int _page;
  int get page => _page;
  _PageViewState? _client;
  bool get hasClients => _client != null;
  bool _disposed = false;

  void _attach(_PageViewState state) {
    if (_disposed || hasClients) throw StateError('PageController unavailable');
    _client = state;
  }

  void jumpToPage(int page) {
    final client = _client;
    if (client == null) throw StateError('No PageView attached');
    final next = page.clamp(0, max(0, client.widget.itemCount - 1)).toInt();
    if (next == _page) return;
    client.setState(() => _page = next);
    PageChangedNotification(next).dispatch(client.context);
    client.widget.onPageChanged?.call(next);
  }

  void nextPage() => jumpToPage(page + 1);
  void previousPage() => jumpToPage(page - 1);
  void dispose() {
    _disposed = true;
    _client = null;
  }
}

class PageView extends StatefulWidget {
  PageView({
    required this.controller,
    required List<Widget> children,
    this.onPageChanged,
    super.key,
  }) : itemCount = children.length,
       itemBuilder = ((_, index) => children[index]);
  const PageView.builder({
    required this.controller,
    required this.itemCount,
    required this.itemBuilder,
    this.onPageChanged,
    super.key,
  });
  final PageController controller;
  final int itemCount;
  final Widget Function(BuildContext, int) itemBuilder;
  final void Function(int)? onPageChanged;
  @override
  State<PageView> createState() => _PageViewState();
}

class _PageViewState extends State<PageView> {
  @override
  void initState() => widget.controller._attach(this);
  @override
  void didUpdateWidget(PageView oldWidget) {
    if (oldWidget.controller != widget.controller) {
      widget.controller._attach(this);
      oldWidget.controller._client = null;
    }
  }

  @override
  void dispose() {
    if (widget.controller._client == this) widget.controller._client = null;
  }

  @override
  Widget build(BuildContext context) {
    final count = _nonNegative(widget.itemCount, 'itemCount');
    final controller = widget.controller;
    controller._page = min(controller.page, max(0, count - 1));
    return LayoutBuilder(
      builder: (ctx, limits) => SizedBox(
        width: limits.maxWidth,
        height: limits.maxHeight,
        child: count == 0
            ? null
            : KeyedSubtree(
                key: ValueKey(controller.page),
                child: widget.itemBuilder(ctx, controller.page),
              ),
      ),
    );
  }
}

class TabController extends ValueNotifier<int> {
  TabController({required this.length, int initialIndex = 0})
    : super(initialIndex) {
    if (length <= 0) throw RangeError.value(length, 'length');
    RangeError.checkValueInInterval(
      initialIndex,
      0,
      length - 1,
      'initialIndex',
    );
  }
  final int length;
  int get index => value;
  set index(int next) => value = next;
  @override
  set value(int next) => super.value = RangeError.checkValueInInterval(
    next,
    0,
    length - 1,
    'index',
  );
}

class DefaultTabController extends StatefulWidget {
  const DefaultTabController({
    required this.length,
    required this.child,
    this.initialIndex = 0,
    super.key,
  });
  final int length, initialIndex;
  final Widget child;

  static TabController of(BuildContext context) {
    for (var e = (context as _Element).parent; e != null; e = e.parent) {
      if (e.state case _DefaultTabState state) return state.controller;
    }
    throw StateError('No DefaultTabController above this context');
  }

  @override
  State<DefaultTabController> createState() => _DefaultTabState();
}

class _DefaultTabState extends State<DefaultTabController> {
  late TabController controller;
  @override
  void initState() {
    controller = TabController(
      length: widget.length,
      initialIndex: widget.initialIndex,
    );
  }

  @override
  void didUpdateWidget(DefaultTabController oldWidget) {
    if (oldWidget.length != widget.length) {
      final previous = controller;
      controller = TabController(
        length: widget.length,
        initialIndex: min(previous.index, widget.length - 1),
      );
      previous.dispose();
    }
  }

  @override
  void dispose() => controller.dispose();
  @override
  Widget build(BuildContext context) => widget.child;
}

class Tab extends StatelessWidget {
  const Tab({this.text, this.icon, this.child, super.key})
    : assert(text == null || child == null),
      assert(text != null || icon != null || child != null);
  final String? text;
  final Widget? icon, child;
  @override
  Widget build(BuildContext context) => Row(
    spacing: 12,
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      if (icon != null) icon!,
      if (child != null || text != null) Flexible(child: child ?? Text(text!)),
    ],
  );
}

class TabBar extends StatelessWidget {
  const TabBar({required this.tabs, this.controller, this.onTap, super.key});
  final List<Widget> tabs;
  final TabController? controller;
  final void Function(int)? onTap;
  @override
  Widget build(BuildContext context) {
    final active = controller ?? DefaultTabController.of(context);
    if (tabs.length != active.length)
      throw ArgumentError('Tab count must match controller length');
    return ValueListenableBuilder<int>(
      valueListenable: active,
      builder: (_, index, _) => ToggleButtons(
        isSelected: List.generate(tabs.length, (i) => i == index),
        onPressed: (i) {
          active.index = i;
          onTap?.call(i);
        },
        children: tabs,
      ),
    );
  }
}

class TabBarView extends StatelessWidget {
  const TabBarView({required this.children, this.controller, super.key});
  final List<Widget> children;
  final TabController? controller;
  @override
  Widget build(BuildContext context) {
    final active = controller ?? DefaultTabController.of(context);
    if (children.length != active.length)
      throw ArgumentError('Tab pages must match controller length');
    return ValueListenableBuilder<int>(
      valueListenable: active,
      builder: (_, index, _) => IndexedStack(index: index, children: children),
    );
  }
}

class ListBody extends StatelessWidget {
  const ListBody({
    required this.children,
    this.mainAxis = Axis.vertical,
    this.reverse = false,
    super.key,
  });
  final Axis mainAxis;
  final bool reverse;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Flex(
    direction: mainAxis,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: reverse ? children.reversed.toList() : children,
  );
}

abstract class PopupMenuEntry<T> extends StatelessWidget {
  const PopupMenuEntry({super.key});
}

class PopupMenuDivider extends PopupMenuEntry<Never> {
  const PopupMenuDivider({super.key});
  @override
  Widget build(BuildContext context) => const Divider();
}

class PopupMenuItem<T> extends PopupMenuEntry<T> {
  const PopupMenuItem({
    required this.value,
    required this.child,
    this.enabled = true,
    super.key,
  });
  final T value;
  final Widget child;
  final bool enabled;
  @override
  Widget build(BuildContext context) => SimpleDialogOption(
    onPressed: enabled ? () => Navigator.of(context).pop(this) : null,
    child: child,
  );
}

class CheckedPopupMenuItem<T> extends PopupMenuItem<T> {
  const CheckedPopupMenuItem({
    required super.value,
    required super.child,
    this.checked = false,
    super.enabled,
    super.key,
  });
  final bool checked;
  @override
  Widget build(BuildContext context) => SimpleDialogOption(
    onPressed: enabled ? () => Navigator.of(context).pop(this) : null,
    child: Row(
      spacing: 16,
      children: [
        if (checked) const Icon(Icons.check) else const SizedBox(width: 48),
        Expanded(child: child),
      ],
    ),
  );
}

class PopupMenuButton<T> extends StatefulWidget {
  const PopupMenuButton({
    required this.itemBuilder,
    this.onSelected,
    this.onCanceled,
    this.enabled = true,
    this.icon = const Icon(Icons.menu),
    super.key,
  });
  final List<PopupMenuEntry<T>> Function(BuildContext) itemBuilder;
  final void Function(T)? onSelected;
  final void Function()? onCanceled;
  final bool enabled;
  final Widget icon;
  @override
  State<PopupMenuButton<T>> createState() => _PopupState<T>();
}

class _PopupState<T> extends State<PopupMenuButton<T>> {
  Future<void> _open() async {
    final entries = widget.itemBuilder(context);
    if (entries.isEmpty) return;
    final result = await showDialog<PopupMenuItem<T>>(
      context: context,
      builder: (_) => LayoutBuilder(
        builder: (_, limits) {
          if (entries.length * 108 + 64 <= limits.maxHeight)
            return SimpleDialog(children: entries);
          return Dialog(
            child: PagedList(
              itemCount: entries.length,
              itemsPerPage: max(1, (limits.maxHeight - 208) ~/ 96),
              itemBuilder: (_, i) => entries[i],
            ),
          );
        },
      ),
    );
    if (!mounted || !widget.enabled) return;
    if (result == null) {
      widget.onCanceled?.call();
    } else {
      widget.onSelected?.call(result.value);
    }
  }

  @override
  Widget build(BuildContext context) =>
      IconButton(icon: widget.icon, onPressed: widget.enabled ? _open : null);
}

class Drawer extends StatelessWidget {
  const Drawer({required this.child, this.width = 640, super.key});
  final Widget child;
  final int width;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, limits) => Container(
      width: width,
      height: limits.maxHeight,
      background: 255,
      borderWidth: 3,
      padding: EdgeInsets.all(20),
      child: child,
    ),
  );
}

class DrawerButton extends StatelessWidget {
  const DrawerButton({required this.drawer, super.key});
  final Widget drawer;
  @override
  Widget build(BuildContext context) => IconButton(
    icon: const Icon(Icons.menu),
    onPressed: () {
      Navigator.of(
        context,
      )._show<void>((_) => drawer, true, alignment: Alignment.centerLeft);
    },
  );
}

class DrawerHeader extends StatelessWidget {
  const DrawerHeader({required this.child, super.key});
  final Widget child;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(padding: EdgeInsets.all(24), child: child),
      const Divider(),
    ],
  );
}

class NavigationDrawerDestination extends StatelessWidget {
  const NavigationDrawerDestination({
    required this.label,
    required this.icon,
    this.selectedIcon,
    this.enabled = true,
    super.key,
  });
  final Widget label, icon;
  final Widget? selectedIcon;
  final bool enabled;
  @override
  Widget build(BuildContext context) => _content(false);
  Widget _content(bool selected) => Row(
    spacing: 16,
    children: [
      selected ? selectedIcon ?? icon : icon,
      Expanded(child: label),
    ],
  );
}

class NavigationDrawer extends StatelessWidget {
  const NavigationDrawer({
    required this.children,
    this.selectedIndex = 0,
    this.onDestinationSelected,
    super.key,
  });
  final List<Widget> children;
  final int? selectedIndex;
  final void Function(int)? onDestinationSelected;
  @override
  Widget build(BuildContext context) {
    int index = 0;
    final rows = <Widget>[];
    for (final child in children) {
      if (child is! NavigationDrawerDestination) {
        rows.add(child);
        continue;
      }
      final current = index++;
      final selected = selectedIndex == current;
      rows.add(
        _choice(
          child._content(selected),
          selected,
          child.enabled && onDestinationSelected != null
              ? () => onDestinationSelected!(current)
              : null,
        ),
      );
    }
    return Drawer(
      child: Column(
        spacing: 12,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: rows,
      ),
    );
  }
}

class Step {
  const Step({required this.title, required this.content, this.enabled = true});
  final Widget title, content;
  final bool enabled;
}

class Stepper extends StatelessWidget {
  const Stepper({
    required this.steps,
    this.currentStep = 0,
    this.onStepTapped,
    this.onStepContinue,
    this.onStepCancel,
    super.key,
  });
  final List<Step> steps;
  final int currentStep;
  final void Function(int)? onStepTapped;
  final void Function()? onStepContinue, onStepCancel;
  @override
  Widget build(BuildContext context) {
    RangeError.checkValidIndex(currentStep, steps, 'currentStep');
    return Column(
      spacing: 16,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, step) in steps.indexed) ...[
          _choice(
            step.title,
            currentStep == index,
            step.enabled && onStepTapped != null
                ? () => onStepTapped!(index)
                : null,
          ),
          if (currentStep == index)
            KeyedSubtree(key: ValueKey(index), child: step.content),
        ],
        Row(
          spacing: 12,
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: onStepCancel,
                child: const Text('Cancel'),
              ),
            ),
            Expanded(
              child: FilledButton(
                onPressed: onStepContinue,
                child: const Text('Continue'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
