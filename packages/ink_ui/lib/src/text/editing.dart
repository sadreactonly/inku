part of '../framework.dart';

abstract interface class _FormMember {
  bool get mounted;
  bool _validate();
  void _save();
  void _reset();
}

class FormField<T> extends StatefulWidget {
  const FormField({
    required this.builder,
    this.initialValue,
    this.validator,
    this.onSaved,
    this.enabled = true,
    super.key,
  });
  final Widget Function(FormFieldState<T>) builder;
  final T? initialValue;
  final String? Function(T?)? validator;
  final void Function(T?)? onSaved;
  final bool enabled;
  @override
  FormFieldState<T> createState() => FormFieldState<T>();
}

class FormFieldState<T> extends State<FormField<T>> implements _FormMember {
  FormState? _form;
  T? _value;
  String? _error;
  T? get value => _value;
  String? get errorText => _error;
  bool get hasError => _error != null;
  @override
  void initState() => _value = widget.initialValue;
  void didChange(T? value) {
    if (widget.enabled)
      setState(() {
        _value = value;
        _error = null;
      });
  }

  bool validate() => _validate();
  void save() => _save();
  void reset() => _reset();
  @override
  bool _validate() {
    final error = widget.enabled ? widget.validator?.call(value) : null;
    if (error != _error) setState(() => _error = error);
    return !hasError;
  }

  @override
  void _save() => widget.onSaved?.call(value);
  @override
  void _reset() => setState(() {
    _value = widget.initialValue;
    _error = null;
  });
  @override
  Widget build(BuildContext context) {
    final form = Form.maybeOf(context);
    if (form != _form) {
      _form?._fields.remove(this);
      _form = form;
      form?._fields.add(this);
    }
    return widget.builder(this);
  }

  @override
  void dispose() => _form?._fields.remove(this);
}

/// Blocks focus requests without disabling taps on descendant controls.
class ExcludeFocus extends InheritedWidget {
  const ExcludeFocus({required super.child, this.excluding = true, super.key});
  final bool excluding;
  static bool _blocked(BuildContext context) {
    for (var e = (context as _Element).parent; e != null; e = e.parent) {
      if (e.widget case ExcludeFocus(excluding: true)) return true;
    }
    return false;
  }
}

class FocusNode extends ValueNotifier<bool> {
  FocusNode() : super(false);
  FocusScopeState? _scope;
  _FocusState? _owner;
  bool get hasFocus => value;
  void requestFocus() {
    if (_owner?._excluded == true) return;
    final scope = _scope;
    if (scope == null) {
      value = true;
    } else {
      scope._request(this);
    }
  }

  void unfocus() {
    if (_scope?._active == this) _scope!._active = null;
    value = false;
  }
}

class FocusScope extends StatefulWidget {
  const FocusScope({required this.child, super.key});
  final Widget child;
  static FocusScopeState? maybeOf(BuildContext context) {
    for (var e = (context as _Element).parent; e != null; e = e.parent) {
      if (e.state case FocusScopeState scope) return scope;
    }
    return null;
  }

  static FocusScopeState of(BuildContext context) =>
      maybeOf(context) ?? (throw StateError('Missing FocusScope'));
  @override
  FocusScopeState createState() => FocusScopeState();
}

class FocusScopeState extends State<FocusScope> {
  FocusNode? _active;
  FocusNode? get focusedChild => _active;
  void unfocus() => _active?.unfocus();
  void _request(FocusNode node) {
    if (_active == node) return;
    unfocus();
    _active = node;
    node.value = true;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class Focus extends StatefulWidget {
  const Focus({
    required this.child,
    required this.focusNode,
    this.onFocusChange,
    super.key,
  });
  final Widget child;
  final FocusNode focusNode;
  final void Function(bool)? onFocusChange;
  @override
  State<Focus> createState() => _FocusState();
}

class _FocusState extends State<Focus> {
  bool _excluded = false;
  FocusNode? _node;
  void _changed() => widget.onFocusChange?.call(_node!.hasFocus);
  void _detach() {
    final node = _node;
    if (node == null) return;
    node.removeListener(_changed);
    if (node._scope?._active == node) node._scope!._active = null;
    node._scope = null;
    node._owner = null;
    // Detaching during tree reconciliation cannot schedule a listener rebuild.
    node._value = false;
    _node = null;
  }

  @override
  Widget build(BuildContext context) {
    final node = widget.focusNode;
    final scope = FocusScope.maybeOf(context);
    if (_node != node || node._scope != scope) {
      _detach();
      if (node._owner != null) throw StateError('FocusNode already attached');
      node._owner = this;
      _node = node;
      node._scope = scope;
      if (node.hasFocus && scope != null) {
        if (scope._active == null) {
          scope._active = node;
        } else {
          node._value = false;
        }
      }
      node.addListener(_changed);
    }
    _excluded = ExcludeFocus._blocked(context);
    if (_excluded && node.hasFocus) {
      if (scope?._active == node) scope!._active = null;
      node._value = false;
      // Notify after reconciliation so a focus listener can safely rebuild.
      scheduleMicrotask(() {
        if (node._owner == this && !node.hasFocus) node._notifyListeners();
      });
    }
    return _FocusTarget(node, widget.child);
  }

  @override
  void dispose() => _detach();
}

class _FocusTarget extends Widget {
  const _FocusTarget(this.node, this.child);
  final FocusNode node;
  final Widget child;
}

class EditableText extends StatelessWidget {
  const EditableText({
    required this.controller,
    required this.focusNode,
    this.onChanged,
    this.onSubmitted,
    this.maxLength,
    super.key,
  });
  final TextEditingController controller;
  final FocusNode focusNode;
  final int? maxLength;
  final void Function(String)? onChanged, onSubmitted;
  @override
  Widget build(BuildContext context) => Focus(
    focusNode: focusNode,
    child: TextField(
      controller: controller,
      hintText: '',
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      maxLength: maxLength,
    ),
  );
}

/// Records committed changes. Control undo and redo through a GlobalKey.
class UndoHistory<T> extends StatefulWidget {
  const UndoHistory({
    required this.value,
    required this.child,
    this.capacity = 50,
    super.key,
  });
  final ValueNotifier<T> value;
  final Widget child;
  final int capacity;
  @override
  UndoHistoryState<T> createState() => UndoHistoryState<T>();
}

class UndoHistoryState<T> extends State<UndoHistory<T>> {
  final _past = <T>[], _future = <T>[];
  late T _last;
  bool _restoring = false;
  bool get canUndo => _past.isNotEmpty;
  bool get canRedo => _future.isNotEmpty;
  void _attach() {
    _last = widget.value.value;
    widget.value.addListener(_record);
  }

  void _record() {
    if (!_restoring) {
      _past.add(_last);
      _future.clear();
      _trim();
    }
    _last = widget.value.value;
  }

  void _trim() {
    if (widget.capacity < 1)
      throw RangeError.value(widget.capacity, 'capacity');
    for (final list in [_past, _future]) {
      if (list.length > widget.capacity)
        list.removeRange(0, list.length - widget.capacity);
    }
  }

  void _move(List<T> from, List<T> to) {
    if (from.isEmpty) return;
    to.add(_last);
    _restoring = true;
    try {
      widget.value.value = from.removeLast();
    } finally {
      _restoring = false;
    }
  }

  void undo() => _move(_past, _future);
  void redo() => _move(_future, _past);
  @override
  void initState() {
    _trim();
    _attach();
  }

  @override
  void didUpdateWidget(UndoHistory<T> oldWidget) {
    if (widget.value != oldWidget.value) {
      oldWidget.value.removeListener(_record);
      _past.clear();
      _future.clear();
      _attach();
    }
    _trim();
  }

  @override
  void dispose() => widget.value.removeListener(_record);
  @override
  Widget build(BuildContext context) => widget.child;
}

class Autocomplete<T extends Object> extends StatefulWidget {
  const Autocomplete({
    required this.optionsBuilder,
    this.onSelected,
    this.displayStringForOption,
    this.maxOptions = 5,
    super.key,
  });
  final Iterable<T> Function(String) optionsBuilder;
  final String Function(T)? displayStringForOption;
  final void Function(T)? onSelected;
  final int maxOptions;
  @override
  State<Autocomplete<T>> createState() => _AutocompleteState<T>();
}

class _AutocompleteState<T extends Object> extends State<Autocomplete<T>> {
  final controller = TextEditingController();
  bool _open = false;
  String _label(T option) =>
      widget.displayStringForOption?.call(option) ?? option.toString();
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, limits) {
      final count = min(
        _nonNegative(widget.maxOptions, 'maxOptions'),
        max(0, (limits.maxHeight - 96) ~/ 88),
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SearchBar(
            controller: controller,
            onChanged: (text) => setState(() => _open = text.isNotEmpty),
          ),
          if (_open)
            for (final option
                in widget.optionsBuilder(controller.text).take(count))
              SizedBox(
                height: 88,
                child: ListTile(
                  title: Text(_label(option)),
                  onTap: () {
                    controller.text = _label(option);
                    setState(() => _open = false);
                    widget.onSelected?.call(option);
                  },
                ),
              ),
        ],
      );
    },
  );
  @override
  void dispose() => controller.dispose();
}

class TextSelectionToolbar extends StatelessWidget {
  const TextSelectionToolbar({required this.children, super.key});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) =>
      Wrap(spacing: 8, runSpacing: 8, children: children);
}

class TextSelectionToolbarTextButton extends StatelessWidget {
  const TextSelectionToolbarTextButton({
    required this.child,
    required this.onPressed,
    super.key,
  });
  final Widget child;
  final void Function()? onPressed;
  @override
  Widget build(BuildContext context) =>
      OutlinedButton(onPressed: onPressed, child: child);
}

class SelectionArea extends StatefulWidget {
  const SelectionArea({
    required this.child,
    this.onSelectionChanged,
    super.key,
  });
  final Widget child;
  final void Function(String)? onSelectionChanged;
  @override
  State<SelectionArea> createState() => _SelectionState();
}

class _SelectionState extends State<SelectionArea> {
  _SelectableState? active;
  void _select(_SelectableState owner, String text) {
    if (active != owner) active?._clear();
    active = text.isEmpty ? null : owner;
    widget.onSelectionChanged?.call(text);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class SelectableText extends StatefulWidget {
  const SelectableText(
    this.data, {
    this.style,
    this.onSelectionChanged,
    super.key,
  });
  final String data;
  final TextStyle? style;
  final void Function(String)? onSelectionChanged;
  @override
  State<SelectableText> createState() => _SelectableState();
}

class _SelectableState extends State<SelectableText> {
  int? start, end;
  _SelectionState? area;
  SelectionContainerState? container;
  List<RegExpMatch> get _words =>
      RegExp(r'\S+').allMatches(widget.data).toList();
  Rect? _bounds(int a, int b) {
    Rect? result;
    void visit(_Box box, int x, int y, Rect clip) {
      x += box.x;
      y += box.y;
      final visible = _intersection(clip, x, y, box.w, box.h);
      if (visible == null) return;
      final word = box.word;
      if (word != null &&
          word.owner == this &&
          word.index >= a &&
          word.index <= b)
        result = _union(result, visible);
      for (final child in box.children) {
        visit(child, x, y, visible);
      }
    }

    final app = _element!.app;
    final root = app._layoutRoot;
    if (root != null)
      visit(root, 0, 0, (x: 0, y: 0, w: app.width, h: app.height));
    return result;
  }

  void _clear() {
    if (mounted)
      setState(() {
        start = null;
        end = null;
      });
  }

  @override
  void didUpdateWidget(SelectableText oldWidget) {
    if (widget.data != oldWidget.data) {
      if (area?.active == this) area!.active = null;
      start = null;
      end = null;
    }
  }

  @override
  void dispose() {
    if (area?.active == this) area!.active = null;
  }

  @override
  Widget build(BuildContext context) {
    area = null;
    container = null;
    for (var e = (context as _Element).parent; e != null; e = e.parent) {
      if (e.state case SelectionContainerState group) {
        container ??= group;
      }
      if (e.state case _SelectionState owner) {
        area ??= owner;
      }
    }
    final words = _words;
    final color = DefaultSelectionStyle.colorOf(context);
    final style = widget.style ?? DefaultTextStyle.of(context);
    void select(int index) {
      if (container != null) {
        container!._select(this, index);
        return;
      }
      setState(() {
        if (start == null || start != end) {
          start = end = index;
        } else if (index == start) {
          start = end = null;
        } else {
          end = index;
        }
      });
      final text = start == null
          ? ''
          : widget.data.substring(
              words[min(start!, end!)].start,
              words[max(start!, end!)].end,
            );
      area?._select(this, text);
      final first = start == null ? 0 : min(start!, end!),
          last = end == null ? 0 : max(start!, end!);
      context
          .dependOnInheritedWidgetOfExactType<SelectionListener>()
          ?.onSelectionChanged(
            SelectionDetails(
              text: text,
              start: start == null ? 0 : words[first].start,
              end: end == null ? 0 : words[last].end,
              bounds: start == null ? null : _bounds(first, last),
            ),
          );
      widget.onSelectionChanged?.call(text);
    }

    return Wrap(
      spacing: style.fontSize ~/ 4,
      runSpacing: 8,
      children: [
        for (final (i, word) in words.indexed)
          _WordTarget(
            this,
            i,
            onTap: container?.widget.enabled == false ? null : () => select(i),
            child: Container(
              background:
                  start != null &&
                      i >= min(start!, end!) &&
                      i <= max(start!, end!)
                  ? color
                  : null,
              child: Text(word[0]!, style: style),
            ),
          ),
      ],
    );
  }
}
