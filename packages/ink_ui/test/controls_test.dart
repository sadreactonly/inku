import 'dart:typed_data';

import 'package:ink_ui/ink.dart';
import 'package:ink_ui/src/framework.dart' show InkTree;
import 'package:test/test.dart';

import 'lifecycle_test.dart' show Host, HostState, Item, ItemState;

void main() {
  late HostState host;
  late InkTree tree;
  late Uint8List pixels;
  void draw(Widget widget, {int width = 600, int height = 400}) {
    pixels = Uint8List(width * height);
    tree = InkTree(
      Host((s) => host = s, widget),
      width,
      height,
      Uint8List(1024)..fillRange(0, 1024, 255),
    );
    addTearDown(tree.dispose);
    tree.draw(pixels);
  }

  void update(Widget widget) => host.setState(() => host.child = widget);

  test('switch taps change only the track and disabled input is inert', () {
    final changes = <bool>[];
    draw(Switch(value: false, onChanged: changes.add));
    expect(pixels[40 * 600 + 40], 0);
    tree.tap(0, 0);
    expect(changes, [true]);
    update(Switch(value: true, onChanged: changes.add));
    expect(tree.draw(pixels), (x: 16, y: 16, w: 96, h: 48));
    expect(pixels[40 * 600 + 40], 255);
    expect(pixels[40 * 600 + 90], 0);
    update(const Switch(value: true, onChanged: null));
    tree.draw(pixels);
    tree.tap(90, 40);
    expect(pixels[40 * 600 + 90], 128);
    expect(changes, [true]);
  });

  test(
    'tile labels and marks share one callback and radio respects selection',
    () {
      final changes = <Object>[];
      draw(
        Column(
          children: [
            SwitchListTile(
              title: const Text('A'),
              value: false,
              onChanged: changes.add,
            ),
            CheckboxListTile(
              title: const Text('B'),
              value: true,
              onChanged: changes.add,
            ),
            RadioListTile<int>(
              title: const Text('C'),
              value: 2,
              groupValue: 1,
              onChanged: (int value) => changes.add(value),
            ),
          ],
        ),
      );
      tree.tap(30, 60);
      tree.tap(510, 60);
      tree.tap(535, 180);
      tree.tap(64, 300);
      tree.tap(300, 300);
      expect(changes, [true, true, false, 2, 2]);
      expect(pixels[300 * 600 + 64], 255);
      update(Radio<int>(value: 2, groupValue: 2, onChanged: changes.add));
      tree.draw(pixels);
      tree.tap(40, 40);
      expect(changes, hasLength(5));
      expect(pixels[40 * 600 + 40], 0);
      expect(pixels[16 * 600 + 16], 255);
    },
  );

  test('progress clamps values and clears old fill on reverse', () {
    draw(const LinearProgressIndicator(value: 2), width: 100, height: 24);
    expect(pixels, everyElement(0));
    update(const LinearProgressIndicator(value: .25));
    tree.draw(pixels);
    expect(pixels[24], 0);
    expect(pixels[25], 255);
    update(const LinearProgressIndicator(value: -1));
    expect(tree.draw(pixels), (x: 0, y: 0, w: 25, h: 24));
    expect(pixels[0], 255);
    expect(pixels.last, 0);
  });

  test('constraints limit aspect ratio and card border follows the child', () {
    draw(
      ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 120, maxHeight: 100),
        child: AspectRatio(
          aspectRatio: 2,
          child: Card(
            padding: EdgeInsets.all(0),
            child: const Container(background: 80),
          ),
        ),
      ),
    );
    expect(pixels[0], 0);
    expect(pixels[2 * 600 + 2], 80);
    expect(pixels[59 * 600 + 119], 0);
    expect(pixels[60 * 600], 255);
    expect(pixels[120], 255);
  });

  test(
    'indexed stack retains hidden state and limits input to the active child',
    () {
      final key = GlobalKey<ItemState>();
      final taps = <int>[];
      Widget stack(int? index) => IndexedStack(
        index: index,
        children: [
          Item('home', [], key: key),
          GestureDetector(
            onTap: () => taps.add(1),
            child: const SizedBox(width: 20, height: 20),
          ),
        ],
      );
      draw(stack(0));
      final original = key.currentState!;
      tree.tap(5, 5);
      update(stack(1));
      tree.draw(pixels);
      tree.tap(5, 5);
      update(stack(null));
      tree.draw(pixels);
      tree.tap(5, 5);
      expect(taps, [1]);
      expect(key.currentState, same(original));
    },
  );

  test(
    'IgnorePointer passes taps through while Visibility replaces content',
    () {
      final hits = <int>[];
      Widget layer(int id) => GestureDetector(
        onTap: () => hits.add(id),
        child: Container(width: 20, height: 20, background: id),
      );
      draw(
        Stack(
          children: [
            layer(1),
            IgnorePointer(child: layer(2)),
          ],
        ),
      );
      expect(pixels.first, 2);
      tree.tap(1, 1);
      update(
        Visibility(visible: false, replacement: layer(3), child: layer(4)),
      );
      tree.draw(pixels);
      expect(pixels.first, 3);
      tree.tap(1, 1);
      expect(hits, [1, 3]);
    },
  );
}
