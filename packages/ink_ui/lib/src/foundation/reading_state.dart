part of '../framework.dart';

class PageStorageBucket {
  final _values = <Object, Object?>{};
  void writeState(Object key, Object? value) => _values[key] = value;
  T? readState<T>(Object key) => _values[key] as T?;
}

class PageStorage extends InheritedWidget {
  const PageStorage({required this.bucket, required super.child, super.key});
  final PageStorageBucket bucket;
  static PageStorageBucket of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PageStorage>()?.bucket ??
      (throw StateError('No PageStorage ancestor'));
}

/// The host owns persistence. Keep values JSON-compatible for disk storage.
class RestorationScope extends InheritedWidget {
  const RestorationScope({
    required this.restorationId,
    required this.data,
    this.onWrite,
    required super.child,
    super.key,
  });
  final void Function()? onWrite;
  final String restorationId;
  final Map<String, Object?> data;
  static RestorationScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RestorationScope>() ??
      (throw StateError('No RestorationScope ancestor'));
  void write(String key, Object? value) {
    final id = '$restorationId/$key';
    final existed = data.containsKey(id);
    final old = data[id];
    if (existed && old == value) return;
    data[id] = value;
    try {
      onWrite?.call();
    } catch (_) {
      if (existed) {
        data[id] = old;
      } else {
        data.remove(id);
      }
      rethrow;
    }
  }

  T? read<T>(String key) => data['$restorationId/$key'] as T?;
}

class PopScope extends StatelessWidget {
  const PopScope({
    required this.child,
    this.canPop = true,
    this.onPopInvokedWithResult,
    super.key,
  });
  final Widget child;
  final bool canPop;
  final void Function(bool, Object?)? onPopInvokedWithResult;
  @override
  Widget build(BuildContext context) => child;
}

abstract interface class _ScrollClient {
  void _jump(int value);
}

class Scrollbar extends Widget {
  const Scrollbar({
    required this.controller,
    required this.child,
    this.thickness = 8,
    super.key,
  });
  final ScrollController controller;
  final Widget child;
  final int thickness;
}

class SingleChildScrollView extends StatefulWidget {
  const SingleChildScrollView({
    required this.controller,
    required this.child,
    this.storageKey,
    super.key,
  });
  final ScrollController controller;
  final Widget child;
  final Object? storageKey;
  @override
  State<SingleChildScrollView> createState() => _SingleScrollState();
}

class _SingleScrollState extends State<SingleChildScrollView>
    implements _ScrollClient {
  PageStorageBucket? _bucket;
  Object? _key;
  @override
  void initState() => widget.controller._attach(this);
  @override
  void didUpdateWidget(SingleChildScrollView oldWidget) {
    if (oldWidget.controller != widget.controller) {
      widget.controller._attach(this);
      oldWidget.controller._client = null;
      _bucket = null;
    }
  }

  @override
  void _jump(int value) {
    setState(() => widget.controller._offset = value);
    if (_key != null) _bucket?.writeState(_key!, value);
    ScrollNotification(
      value,
      widget.controller.maxScrollExtent,
    ).dispatch(context);
  }

  @override
  Widget build(BuildContext context) {
    final bucket = context
        .dependOnInheritedWidgetOfExactType<PageStorage>()
        ?.bucket;
    if (_bucket != bucket || _key != widget.storageKey) {
      _bucket = bucket;
      _key = widget.storageKey;
      if (_key != null)
        widget.controller._offset = max(0, bucket?.readState<int>(_key!) ?? 0);
    }
    return _ScrollBody(widget.controller, widget.child);
  }

  @override
  void dispose() {
    if (widget.controller._client == this) widget.controller._client = null;
  }
}

class _ScrollBody extends Widget {
  const _ScrollBody(this.controller, this.child);
  final ScrollController controller;
  final Widget child;
}

class LicensePage extends StatefulWidget {
  const LicensePage({
    required this.licenses,
    this.applicationName = 'Licenses',
    super.key,
  });
  final Map<String, String> licenses;
  final String applicationName;
  @override
  State<LicensePage> createState() => _LicenseState();
}

class _LicenseState extends State<LicensePage> {
  final scroll = ScrollController();
  @override
  Widget build(BuildContext context) => Scaffold(
    title: widget.applicationName,
    body: LayoutBuilder(
      builder: (_, limits) {
        final step = max(32, limits.maxHeight - 176);
        return Column(
          children: [
            Expanded(
              child: Scrollbar(
                controller: scroll,
                child: SingleChildScrollView(
                  controller: scroll,
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: ListBody(
                      children: [
                        for (final entry in widget.licenses.entries) ...[
                          Text(entry.key),
                          Paragraph(
                            entry.value,
                            style: const TextStyle(fontSize: 32),
                          ),
                          const SizedBox(height: 32),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              mainAxisSize: MainAxisSize.max,
              children: [
                IconButton(
                  icon: const Icon(Icons.arrowBack),
                  onPressed: () => scroll.jumpTo(scroll.offset - step),
                ),
                IconButton(
                  icon: const Icon(Icons.arrowForward),
                  onPressed: () => scroll.jumpTo(scroll.offset + step),
                ),
              ],
            ),
          ],
        );
      },
    ),
  );
}
