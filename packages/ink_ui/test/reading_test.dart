import 'dart:typed_data';

import 'package:ink_ui/ink.dart';
import 'package:ink_ui/src/framework.dart' show InkTree;
import 'package:test/test.dart';

import '../example/reading.dart';

void main() {
  final font = Uint8List(1024)..fillRange(0, 1024, 255);

  test(
    'a controlled checkbox toggles from its label and repaints its mark',
    () {
      final changes = <bool>[];
      final tree = InkTree(_Toggle(changes), 400, 150, font);
      addTearDown(tree.dispose);
      final pixels = Uint8List(400 * 150);
      tree.draw(pixels);
      final original = Uint8List.fromList(pixels);
      tree.tap(300, 30);
      expect(tree.draw(pixels), isNull);
      tree.tap(90, 30);
      expect(tree.draw(pixels), (x: 0, y: 24, w: 48, h: 48));
      expect(changes, [true]);
      expect(pixels, isNot(original));
      tree.tap(10, 30);
      expect(tree.draw(pixels), isNotNull);
      expect(changes, [true, false]);
      expect(pixels, original);
    },
  );

  test('reading checklist toggles rows, resets, and closes at Kindle size', () {
    final tree = InkTree(const ReadingApp(), 1272, 1696, font);
    addTearDown(tree.dispose);
    final pixels = Uint8List(1272 * 1696);
    tree.draw(pixels);
    final original = Uint8List.fromList(pixels);
    for (final y in [540, 665]) {
      tree.tap(250, y);
      final damage = tree.draw(pixels)!;
      expect(damage.h, lessThan(400));
      expect(pixels[y * 1272 + 88], 0);
    }
    tree.tap(200, 1050);
    expect(tree.draw(pixels), isNotNull);
    expect(pixels, original);
    tree.tap(200, 1050);
    expect(tree.draw(pixels), isNull);
    tree.tap(1050, 120);
    expect(tree.closed, isTrue);
  });
}

class _Toggle extends StatefulWidget {
  const _Toggle(this.changes);

  final List<bool> changes;

  @override
  State<_Toggle> createState() => _ToggleState();
}

class _ToggleState extends State<_Toggle> {
  bool checked = false;

  @override
  Widget build(BuildContext context) {
    return Checkbox(
      label: 'Read',
      value: checked,
      onChanged: (value) => setState(() {
        checked = value;
        widget.changes.add(value);
      }),
    );
  }
}
