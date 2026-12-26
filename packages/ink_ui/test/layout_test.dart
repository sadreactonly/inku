import 'dart:typed_data';

import 'package:ink_ui/ink.dart';
import 'package:ink_ui/src/framework.dart' show InkTree;
import 'package:test/test.dart';

import 'lifecycle_test.dart' show Host, HostState;

void main() {
  test('geometry compares by value and validates finite nonnegative sizes', () {
    expect(Size(2, 3), Size(2, 3));
    expect(const Offset(-1, 2), const Offset(-1, 2));
    expect(const ValueKey(1), isNot(const ValueKey<Object>(1)));
    expect(Alignment.bottomRight, isNot(Alignment.topRight));
    expect(
      EdgeInsets.symmetric(horizontal: 3, vertical: 4),
      EdgeInsets.only(left: 3, right: 3, top: 4, bottom: 4),
    );
    final limits = BoxConstraints.tight(Size(2, 4));
    expect(limits.deflate(EdgeInsets.all(3)), BoxConstraints.tight(Size(0, 0)));
    expect(limits.constrain(Size(0, 100)), Size(2, 4));
    expect(() => Size(-1, 0), throwsRangeError);
    expect(() => EdgeInsets.all(-1), throwsRangeError);
    expect(
      () => BoxConstraints(maxWidth: -1, maxHeight: 1),
      throwsArgumentError,
    );
  });

  InkTree draw(Widget root, int width, int height, {Uint8List? pixels}) {
    final tree = InkTree(root, width, height, Uint8List(1024));
    addTearDown(tree.dispose);
    tree.draw(pixels ?? Uint8List(width * height));
    return tree;
  }

  test('container repaints only its bounds and clips oversized borders', () {
    late HostState host;
    final pixels = Uint8List(80);
    Widget build(int? gray, int border) => Center(
      child: Container(
        width: 6,
        height: 4,
        background: gray,
        borderWidth: border,
      ),
    );
    final tree = draw(
      Host((state) => host = state, build(128, 1)),
      10,
      8,
      pixels: pixels,
    );
    expect(pixels.sublist(30, 40), [
      255,
      255,
      0,
      128,
      128,
      128,
      128,
      0,
      255,
      255,
    ]);
    host.setState(() => host.child = build(90, 1));
    expect(tree.draw(pixels), (x: 2, y: 2, w: 6, h: 4));
    expect(pixels[33], 90);
    host.setState(() => host.child = build(null, 9));
    tree.draw(pixels);
    expect(pixels.where((p) => p == 0), hasLength(24));
    host.setState(() => host.child = build(null, 0));
    tree.draw(pixels);
    expect(pixels, everyElement(255));
  });

  Widget button(void Function() callback) =>
      Button(filled: true, onPressed: callback, child: const Text(''));

  for (final horizontal in [true, false]) {
    test(
      'flex splits odd pixels and respects exclusive tap bounds ($horizontal)',
      () {
        final hits = <int>[];
        final fixed = SizedBox(
          width: horizontal ? 60 : null,
          height: horizontal ? null : 60,
        );
        // On the row, 401 - 60 - 20 = 321, yielding 107 and 214.
        // On the column, 401 - 60 - 20 = 321, yielding 107 and 214.
        final children = [
          fixed,
          Expanded(
            child: horizontal ? const SizedBox() : button(() => hits.add(1)),
          ),
          Expanded(flex: 2, child: button(() => hits.add(2))),
        ];
        final tree = draw(
          horizontal
              ? Row(
                  spacing: 10,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                )
              : Column(
                  spacing: 10,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
          horizontal ? 401 : 360,
          horizontal ? 200 : 401,
        );
        if (horizontal) {
          tree.tap(186, 100);
          tree.tap(187, 100);
          tree.tap(400, 100);
          tree.tap(401, 100);
          expect(hits, [2, 2]);
        } else {
          tree.tap(5, 69);
          tree.tap(5, 70);
          tree.tap(5, 176);
          tree.tap(5, 177);
          tree.tap(5, 187);
          tree.tap(5, 400);
          tree.tap(5, 401);
          expect(hits, [1, 1, 2, 2]);
        }
      },
    );
  }

  test(
    'padding and alignment position a nested button and preserve exclusive edges',
    () {
      var taps = 0;
      final tree = draw(
        Padding(
          padding: EdgeInsets.all(12),
          child: Align(
            alignment: Alignment.bottomRight,
            child: SizedBox(
              width: 160,
              height: 100,
              child: button(() => taps++),
            ),
          ),
        ),
        501,
        350,
      );
      tree.tap(328, 238);
      tree.tap(329, 238);
      tree.tap(488, 337);
      tree.tap(489, 337);
      tree.tap(488, 338);
      expect(taps, 2);
    },
  );

  test('spaceBetween, loose flex, spacer and oversized insets compose', () {
    var taps = 0;
    final tree = draw(
      Column(
        children: [
          SizedBox(
            height: 180,
            child: Row(
              mainAxisSize: MainAxisSize.max,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                SizedBox(width: 120, child: button(() => taps += 1)),
                Flexible(
                  child: SizedBox(width: 120, child: button(() => taps += 10)),
                ),
              ],
            ),
          ),
          const Row(
            children: [SizedBox(width: 20), Spacer(), SizedBox(width: 20)],
          ),
          SizedBox(
            height: 40,
            child: Padding(
              padding: EdgeInsets.all(999),
              child: const SizedBox(),
            ),
          ),
        ],
      ),
      500,
      400,
    );
    tree.tap(0, 90);
    tree.tap(499, 90);
    tree.tap(500, 90);
    expect(taps, 11);
  });

  test(
    'pixel-identical rebuilds still replace callbacks after keyed reorder',
    () {
      late HostState host;
      final hits = <int>[];
      Widget row(bool reverse) {
        final buttons = [
          for (final i in [1, 2])
            Button(
              key: ValueKey(i),
              child: const Text(''),
              onPressed: () => hits.add(i),
            ),
        ];
        return Row(children: reverse ? buttons.reversed.toList() : buttons);
      }

      final pixels = Uint8List(700 * 200);
      final tree = draw(
        Host((value) => host = value, row(false)),
        700,
        200,
        pixels: pixels,
      );
      tree.tap(3, 4);
      host.setState(() => host.child = row(true));
      expect(tree.draw(pixels), isNull);
      tree.tap(3, 4);
      tree.tap(321, 4);
      expect(hits, [1, 2, 1]);
    },
  );

  test('zero space and one-child spaceBetween are deterministic', () {
    final zero = draw(
      const Row(
        children: [
          Expanded(child: SizedBox()),
          Spacer(),
        ],
      ),
      0,
      0,
    );
    expect(zero.draw(Uint8List(0)), isNull);
    var hits = 0;
    final one = draw(
      Row(
        mainAxisSize: MainAxisSize.max,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [button(() => hits++)],
      ),
      500,
      200,
    );
    one.tap(0, 0);
    one.tap(499, 0);
    expect(hits, 1);
  });

  test('moving a button clears its old bounds and uses the new hit region', () {
    late HostState host;
    var hits = 0;
    final pixels = Uint8List(500 * 200);
    final control = SizedBox(width: 120, child: button(() => hits++));
    final tree = draw(
      Host(
        (value) => host = value,
        Align(alignment: Alignment.topLeft, child: control),
      ),
      500,
      200,
      pixels: pixels,
    );
    expect(pixels[0], 0);
    host.setState(
      () =>
          host.child = Align(alignment: Alignment.bottomRight, child: control),
    );
    final damage = tree.draw(pixels)!;
    expect(damage, (x: 0, y: 0, w: 500, h: 200));
    expect(pixels[0], 255);
    expect(pixels.last, 0);
    tree.tap(0, 0);
    tree.tap(499, 199);
    expect(hits, 1);
  });

  test('invalid sizes, flex nesting and overflow fail before painting', () {
    for (final widget in [
      const SizedBox(width: -1),
      const Row(children: [Spacer(flex: 0)]),
      const Center(child: Expanded(child: SizedBox())),
      const Row(
        spacing: 20,
        children: [SizedBox(width: 90), SizedBox(width: 90)],
      ),
    ]) {
      final pixels = Uint8List(10000);
      final tree = InkTree(widget, 100, 100, Uint8List(1024));
      expect(
        () => tree.draw(pixels),
        throwsA(anyOf(isArgumentError, isStateError)),
      );
      expect(pixels.every((pixel) => pixel == 0), isTrue);
      tree.dispose();
    }
  });
}
