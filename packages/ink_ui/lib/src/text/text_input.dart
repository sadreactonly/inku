part of '../framework.dart';

class TextEditingController extends ValueNotifier<String> {
  TextEditingController({String? text}) : super(text ?? '');
  String get text => value;
  set text(String next) => value = next;
  void clear() => text = '';
}

/// Single-line field. Tap to edit in the nearest Navigator and Done to apply.
class TextField extends StatefulWidget {
  const TextField({
    this.controller,
    this.hintText = 'Enter text',
    this.enabled = true,
    this.maxLength,
    this.onChanged,
    this.onSubmitted,
    super.key,
  }) : assert(maxLength == null || maxLength > 0);

  final TextEditingController? controller;
  final String hintText;
  final bool enabled;
  final int? maxLength;
  final void Function(String)? onChanged, onSubmitted;

  @override
  State<TextField> createState() => _TextFieldState();
}

class _TextFieldState extends State<TextField> {
  late final _internal = TextEditingController();
  TextEditingController get _controller => widget.controller ?? _internal;
  bool _editing = false;

  Future<void> _edit() async {
    if (_editing) return;
    final controller = _controller;
    final initial = controller.text;
    final maxLength = widget.maxLength;
    _editing = true;
    try {
      final result = await showDialog<String>(
        context: context,
        builder: (_) => _Keyboard(initial, maxLength),
      );
      if (!mounted ||
          result == null ||
          !widget.enabled ||
          _controller != controller ||
          controller.text != initial ||
          (widget.maxLength != null &&
              result.characters.length > widget.maxLength!)) {
        return;
      }
      if (result != initial) {
        controller.text = result;
        widget.onChanged?.call(result);
      }
      if (mounted) widget.onSubmitted?.call(result);
    } finally {
      _editing = false;
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: _controller,
    builder: (_, text, _) => TextFieldTapRegion(
      child: GestureDetector(
        onTap: widget.enabled ? _edit : null,
        child: Container(
          borderWidth: 2,
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: _InputLine(
            text.isEmpty ? widget.hintText : text,
            color: !widget.enabled || text.isEmpty ? 128 : null,
            tail: text.isNotEmpty,
          ),
        ),
      ),
    ),
  );

  @override
  void dispose() => _internal.dispose();
}

class Form extends StatefulWidget {
  const Form({required this.child, super.key});
  final Widget child;

  static FormState? maybeOf(BuildContext context) {
    for (
      var element = (context as _Element).parent;
      element != null;
      element = element.parent
    ) {
      if (element.state case FormState state) return state;
    }
    return null;
  }

  static FormState of(BuildContext context) =>
      maybeOf(context) ?? (throw StateError('No Form above this context'));

  @override
  FormState createState() => FormState();
}

class FormState extends State<Form> {
  final _fields = <_FormMember>{};

  bool validate() {
    var valid = true;
    for (final field in _fields.toList()) {
      if (field.mounted && !field._validate()) valid = false;
    }
    return valid;
  }

  void save() {
    for (final field in _fields.toList()) {
      if (field.mounted) field._save();
    }
  }

  void reset() {
    for (final field in _fields.toList()) {
      if (field.mounted) field._reset();
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class TextFormField extends StatefulWidget {
  const TextFormField({
    this.controller,
    this.initialValue,
    this.hintText = 'Enter text',
    this.enabled = true,
    this.maxLength,
    this.validator,
    this.onSaved,
    this.onChanged,
    this.onFieldSubmitted,
    super.key,
  }) : assert(controller == null || initialValue == null),
       assert(maxLength == null || maxLength > 0);

  final TextEditingController? controller;
  final String? initialValue;
  final String hintText;
  final bool enabled;
  final int? maxLength;
  final String? Function(String)? validator;
  final void Function(String)? onSaved, onChanged, onFieldSubmitted;

  @override
  State<TextFormField> createState() => _TextFormFieldState();
}

class _TextFormFieldState extends State<TextFormField> implements _FormMember {
  @override
  void _save() => widget.onSaved?.call(_controller.text);
  late final _internal = TextEditingController(text: widget.initialValue);
  TextEditingController get _controller => widget.controller ?? _internal;
  late String _initial;
  FormState? _form;
  String? _error;

  @override
  void initState() => _initial = _controller.text;

  @override
  void didUpdateWidget(TextFormField oldWidget) {
    if (widget.controller != oldWidget.controller) {
      _initial = _controller.text;
      _error = null;
    } else if (widget.controller == null &&
        widget.initialValue != oldWidget.initialValue) {
      _initial = widget.initialValue ?? '';
    }
  }

  bool _validate() {
    final error = widget.enabled
        ? widget.validator?.call(_controller.text)
        : null;
    if (error != _error) setState(() => _error = error);
    return error == null;
  }

  void _reset() {
    _controller.text = _initial;
    setState(() => _error = null);
  }

  @override
  Widget build(BuildContext context) {
    final form = Form.maybeOf(context);
    if (form != _form) {
      _form?._fields.remove(this);
      form?._fields.add(this);
      _form = form;
    }
    return Column(
      spacing: 6,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _controller,
          hintText: widget.hintText,
          maxLength: widget.maxLength,
          enabled: widget.enabled,
          onChanged: (value) {
            if (_error != null) setState(() => _error = null);
            widget.onChanged?.call(value);
          },
          onSubmitted: widget.onFieldSubmitted,
        ),
        if (_error case final error?) _InputLine(error, color: 64),
      ],
    );
  }

  @override
  void dispose() {
    _form?._fields.remove(this);
    _internal.dispose();
  }
}

class _InputLine extends StatelessWidget {
  const _InputLine(this.text, {this.color, this.tail = false});
  final String text;
  final int? color;
  final bool tail;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, limits) {
      final size = min(32, limits.maxHeight);
      if (size < 8 || limits.maxWidth < 8) return const SizedBox();
      final measure = (context as _Element).app.measureText;
      final line = text.replaceAll(RegExp(r'[\r\n\t]'), ' ');
      final characters =
          (tail
                  ? line.characters.takeLast(limits.maxWidth)
                  : line.characters.take(limits.maxWidth))
              .toList();
      String preview(int count) =>
          (tail
                  ? characters.skip(characters.length - count)
                  : characters.take(count))
              .join();
      int width(String value) =>
          measure?.call(value, size) ?? value.length * (size ~/ 8 * 8);
      var visible = preview(characters.length);
      if (width(visible) > limits.maxWidth) {
        var low = 0, high = characters.length;
        while (low < high) {
          final middle = (low + high + 1) ~/ 2;
          if (width(preview(middle)) <= limits.maxWidth) {
            low = middle;
          } else {
            high = middle - 1;
          }
        }
        visible = preview(low);
      }
      return SizedBox(
        width: limits.maxWidth,
        height: size,
        child: Text(
          visible,
          textAlign: TextAlign.left,
          style: TextStyle(fontSize: size, color: color),
        ),
      );
    },
  );
}

class _Keyboard extends StatefulWidget {
  const _Keyboard(this.initial, this.maxLength);
  final String initial;
  final int? maxLength;

  @override
  State<_Keyboard> createState() => _KeyboardState();
}

class _KeyboardState extends State<_Keyboard> {
  late String _draft = widget.initial;
  bool _shift = false, _symbols = false, _finished = false;

  void _insert(String value) {
    if (_finished) return;
    final next = _draft + value;
    if (widget.maxLength case final limit?) {
      if (next.characters.length > limit) return;
    }
    setState(() {
      _draft = next;
      _shift = false;
    });
  }

  void _finish(String? result) {
    if (_finished) return;
    _finished = true;
    Navigator.of(context).pop(result);
  }

  Widget _key(String label, int height, void Function() action) =>
      GestureDetector(
        onTap: action,
        child: Container(
          height: height,
          borderWidth: 1,
          padding: EdgeInsets.symmetric(horizontal: 3, vertical: 4),
          child: Center(child: Text(label, fontSize: 28)),
        ),
      );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, limits) {
      final keyHeight = min(84, max(0, (limits.maxHeight - 48) ~/ 6));
      final rows = _symbols
          ? ['1234567890', '@#%&*+-=/', '.,?!:;()']
          : ['qwertyuiop', 'asdfghjkl', 'zxcvbnm'];
      return Container(
        width: min(1100, limits.maxWidth),
        padding: EdgeInsets.all(16),
        borderWidth: 2,
        background: 255,
        child: Column(
          spacing: 2,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(height: keyHeight, child: _InputLine(_draft, tail: true)),
            for (final row in rows)
              Row(
                children: [
                  for (final letter in row.split(''))
                    Expanded(
                      child: _key(
                        _shift && !_symbols ? letter.toUpperCase() : letter,
                        keyHeight,
                        () => _insert(
                          _shift && !_symbols ? letter.toUpperCase() : letter,
                        ),
                      ),
                    ),
                ],
              ),
            Row(
              children: [
                Expanded(
                  child: _key(
                    _symbols ? 'ABC' : '123',
                    keyHeight,
                    () => setState(() => _symbols = !_symbols),
                  ),
                ),
                Expanded(
                  child: _key(
                    _shift ? 'Shift on' : 'Shift',
                    keyHeight,
                    () => setState(() => _shift = !_shift),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: _key('Space', keyHeight, () => _insert(' ')),
                ),
                Expanded(
                  child: _key('Delete', keyHeight, () {
                    if (!_finished && _draft.isNotEmpty) {
                      setState(
                        () => _draft = _draft.characters.skipLast(1).toString(),
                      );
                    }
                  }),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(child: _key('Cancel', keyHeight, () => _finish(null))),
                Expanded(child: _key('Done', keyHeight, () => _finish(_draft))),
              ],
            ),
          ],
        ),
      );
    },
  );
}
