import 'dart:typed_data';

import 'package:ink_ui/ink.dart';
import 'package:ink_ui/src/framework.dart' show InkTree;
import 'package:test/test.dart';

import 'lifecycle_test.dart' show Host, HostState, Item, ItemState;
import '../example/gallery.dart' show ReadingGoals;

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
      Uint8List(1024),
    );
    addTearDown(tree.dispose);
    tree.draw(pixels);
  }

  test('positioned edges and fractions constrain paint, damage and taps', () {
    var hits = 0;
    Widget stack(double fraction) => Padding(
      padding: EdgeInsets.all(2),
      child: Stack(
        children: [
          Positioned.fill(
            left: -4,
            right: 4,
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: fraction,
              child: GestureDetector(
                onTap: () => hits++,
                child: const ColoredBox(color: 32, child: SizedBox()),
              ),
            ),
          ),
          const Positioned(
            right: 0,
            bottom: 0,
            width: 2,
            height: 2,
            child: Container(background: 48),
          ),
        ],
      ),
    );
    draw(stack(.5), width: 20, height: 12);
    expect(pixels.sublist(40, 48), [255, 255, 32, 32, 32, 32, 255, 255]);
    expect(pixels[9 * 20 + 17], 48);
    tree.tap(1, 2);
    tree.tap(2, 2);
    tree.tap(6, 2);
    expect(hits, 1);
    host.setState(() => host.child = stack(1));
    expect(tree.draw(pixels), (x: 2, y: 2, w: 12, h: 8));
  });

  test('absorbing layer blocks children and lower layers until released', () {
    final hits = <int>[];
    Widget layer(int i) => GestureDetector(
      onTap: () => hits.add(i),
      child: const SizedBox(width: 20, height: 20),
    );
    Widget build(bool active) => Stack(
      children: [
        layer(1),
        AbsorbPointer(absorbing: active, child: layer(2)),
      ],
    );
    draw(build(true));
    tree.tap(1, 1);
    expect(hits, isEmpty);
    host.setState(() => host.child = build(false));
    expect(tree.draw(pixels), isNull);
    tree.tap(1, 1);
    expect(hits, [2]);
  });

  test('expansion retains offstage state and removes hidden targets', () {
    final key = GlobalKey<ItemState>();
    final changes = <bool>[];
    var hits = 0;
    draw(
      ExpansionTile(
        title: const Text('More'),
        maintainState: true,
        onExpansionChanged: changes.add,
        children: [
          GestureDetector(
            onTap: () => hits++,
            child: Item('child', [], key: key),
          ),
        ],
      ),
    );
    final original = key.currentState!;
    for (var i = 0; i < 2; i++) {
      tree.tap(20, 20);
      tree.draw(pixels);
      tree.tap(2, 90);
    }
    expect(changes, [true, false]);
    expect(hits, 1);
    expect(key.currentState, same(original));
  });

  test('chips report selection once for mark and label taps', () {
    final changes = <bool>[];
    draw(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ChoiceChip(
            label: const Text('A'),
            selected: false,
            onSelected: changes.add,
          ),
          FilterChip(
            label: const Text('B'),
            selected: true,
            onSelected: changes.add,
          ),
          const ActionChip(label: Text('C'), onPressed: null),
        ],
      ),
    );
    tree.tap(60, 50);
    tree.tap(140, 50);
    tree.tap(60, 170);
    tree.tap(140, 170);
    tree.tap(20, 250);
    expect(changes, [true, true, false, false]);
  });

  test(
    'value builder swaps subscriptions, ignores repeats and detaches on disposal',
    () {
      final first = ValueNotifier(12), second = ValueNotifier(30);
      var builds = 0;
      Widget build(ValueNotifier<int> source) => ValueListenableBuilder<int>(
        valueListenable: source,
        child: const SizedBox(width: 8, height: 8),
        builder: (_, value, child) {
          builds++;
          return ColoredBox(color: value, child: child!);
        },
      );
      draw(build(first));
      first.value = 12;
      tree.draw(pixels);
      expect(builds, 1);
      host.setState(() => host.child = build(second));
      tree.draw(pixels);
      first.value = 13;
      tree.draw(pixels);
      expect(builds, 2);
      second.value = 45;
      expect(tree.draw(pixels), (x: 0, y: 0, w: 8, h: 8));
      expect(pixels.first, 45);
      tree.dispose();
      second.value = 46;
      first.dispose();
      second.dispose();
      expect(() => second.value = 50, throwsStateError);
    },
  );

  test('goals demo paints progress and blocks additions when paused', () {
    draw(const ReadingGoals(), width: 1272, height: 1696);
    tree.tap(80, 710);
    tree.draw(pixels);
    expect(pixels[614 * 1272 + 80], 0);
    tree.tap(890, 710);
    tree.draw(pixels);
    tree.tap(80, 710);
    expect(tree.draw(pixels), isNull);
    expect(pixels[614 * 1272 + 145], 255);
  });
}
