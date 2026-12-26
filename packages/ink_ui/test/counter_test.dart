import 'dart:typed_data';

import 'package:ink_ui/src/framework.dart';
import 'package:test/test.dart';

import '../example/counter.dart';

final font = Uint8List.fromList(
  List.generate(1024, (i) => (i ~/ 8 + i % 8) & 255),
);

void main() {
  test('Paperwhite counter retains correct pixels and refresh bounds', () {
    const width = 1272, height = 1696;
    final tree = InkTree(const CounterApp(), width, height, font);
    addTearDown(tree.dispose);
    final pixels = Uint8List(width * height);
    expect(tree.draw(pixels), (x: 0, y: 0, w: width, h: height));
    expect(tree.draw(pixels), isNull);
    tree.tap(636, 1050);
    expect(tree.draw(pixels), isNull);

    void change(int x, int y, int expected) {
      final previous = Uint8List.fromList(pixels);
      tree.tap(x, y);
      final damage = tree.draw(pixels)!;
      if (x == 810 && expected < 10) {
        expect(damage.x, greaterThanOrEqualTo(540));
        expect(damage.x + damage.w, lessThanOrEqualTo(732));
      }
      expect(damage.y, greaterThanOrEqualTo(700));
      expect(damage.y + damage.h, lessThanOrEqualTo(892));
      for (var row = 0; row < height; row++) {
        final start = row * width;
        if (row >= damage.y && row < damage.y + damage.h) {
          expect(
            pixels.sublist(start, start + damage.x),
            previous.sublist(start, start + damage.x),
          );
          final right = start + damage.x + damage.w;
          expect(
            pixels.sublist(right, start + width),
            previous.sublist(right, start + width),
          );
        } else {
          expect(
            pixels.sublist(start, start + width),
            previous.sublist(start, start + width),
          );
        }
      }
      final full = Uint8List(pixels.length);
      final fresh = InkTree(_CounterAt(expected), width, height, font);
      fresh.draw(full);
      fresh.dispose();
      expect(pixels, full);
    }

    change(450, 1050, -1);
    change(640, 1280, 0);
    tree.tap(640, 1280);
    expect(tree.draw(pixels), isNull);
    for (var count = 1; count <= 10; count++) {
      change(810, 1050, count);
    }
    change(450, 1050, 9);
    change(640, 1280, 0);
    tree.tap(1050, 120);
    expect(tree.closed, isTrue);
  });
}

class _CounterAt extends StatelessWidget {
  const _CounterAt(this.count);
  final int count;

  @override
  Widget build(BuildContext context) => Scaffold(
    title: 'Ink Widgets',
    body: Center(
      child: Column(
        spacing: 72,
        children: [
          const Text('Counter', fontSize: 56),
          Text('$count', fontSize: 192),
          Row(
            spacing: 48,
            children: [
              Button(onPressed: () {}, child: const Text('-', fontSize: 96)),
              Button(
                filled: true,
                onPressed: () {},
                child: const Text('+', fontSize: 96),
              ),
            ],
          ),
          Button(onPressed: () {}, child: const Text('Reset')),
        ],
      ),
    ),
  );
}
