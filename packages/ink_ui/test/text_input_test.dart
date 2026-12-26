import 'dart:typed_data';

import 'package:ink_ui/ink.dart';
import 'package:ink_ui/src/framework.dart' show InkTree;
import 'package:test/test.dart';

void main() {
  late InkTree tree;
  late Uint8List pixels;
  void draw(Widget widget) {
    tree = InkTree(
      Navigator(home: widget),
      800,
      600,
      Uint8List(1024)..fillRange(0, 1024, 255),
    );
    pixels = Uint8List(800 * 600);
    addTearDown(tree.dispose);
    tree.draw(pixels);
  }

  test(
    'keyboard edits a draft, bounds refresh, and commits with Done',
    () async {
      final controller = TextEditingController(text: 'e\u0301');
      addTearDown(controller.dispose);
      final changed = <String>[];
      final submitted = <String>[];
      draw(
        TextField(
          controller: controller,
          maxLength: 1,
          onChanged: changed.add,
          onSubmitted: submitted.add,
        ),
      );
      tree.tap(20, 20);
      tree.draw(pixels);
      tree.tap(60, 160); // q, rejected by the one-character limit.
      expect(tree.draw(pixels), isNull);
      tree.tap(700, 410); // Delete the entire combining sequence.
      tree.draw(pixels);
      tree.tap(60, 160);
      final dirty = tree.draw(pixels)!;
      expect(dirty.y + dirty.h, lessThan(129));
      expect(controller.text, 'e\u0301');
      tree.tap(600, 520);
      await Future<void>.delayed(Duration.zero);
      expect(controller.text, 'q');
      expect(changed, ['q']);
      expect(submitted, ['q']);
    },
  );

  test('cancel discards input and disabled fields stay closed', () async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    draw(
      Column(
        children: [
          TextField(controller: controller),
          const TextField(enabled: false),
        ],
      ),
    );
    tree.tap(20, 80);
    expect(tree.draw(pixels), isNull);
    final original = Uint8List.fromList(pixels);
    tree.tap(20, 20);
    tree.draw(pixels);
    tree.tap(60, 160);
    tree.draw(pixels);
    tree.tap(180, 520);
    await Future<void>.delayed(Duration.zero);
    tree.draw(pixels);
    expect(controller.text, '');
    expect(pixels, original);
  });

  test('keyboard enters capitals, spaces and symbols', () async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    draw(TextField(controller: controller));
    void tap(int x, int y) {
      tree.tap(x, y);
      tree.draw(pixels);
    }

    tap(20, 20);
    tap(230, 410); // Shift.
    tap(60, 160); // Q.
    tap(440, 410); // Space.
    tap(100, 410); // Symbols.
    tap(60, 160); // 1.
    tap(600, 520);
    await Future<void>.delayed(Duration.zero);
    expect(controller.text, 'Q 1');
  });

  test('form validates every field, saves, and resets errors and values', () {
    final form = GlobalKey<FormState>();
    final controller = TextEditingController(text: 'Ada');
    addTearDown(controller.dispose);
    final saved = <String>[];
    var validations = 0;
    draw(
      Form(
        key: form,
        child: Column(
          children: [
            TextFormField(
              controller: controller,
              onSaved: saved.add,
              validator: (text) {
                validations++;
                return text.isEmpty ? 'Name required' : null;
              },
            ),
            TextFormField(
              initialValue: 'Note',
              onSaved: saved.add,
              validator: (_) {
                validations++;
                return null;
              },
            ),
          ],
        ),
      ),
    );
    final state = form.currentState!;
    controller.clear();
    expect(state.validate(), isFalse);
    expect(validations, 2);
    tree.draw(pixels);
    state.reset();
    expect(controller.text, 'Ada');
    expect(tree.draw(pixels), isNotNull);
    expect(state.validate(), isTrue);
    state.save();
    expect(saved, ['Ada', 'Note']);
  });
}
