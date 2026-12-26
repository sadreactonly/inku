import 'dart:typed_data';
import 'package:ink_ui/ink.dart';
import 'package:ink_ui/src/framework.dart' show InkTree;
import 'package:test/test.dart';

void main() {
  late InkTree tree;
  final pixels = Uint8List(800 * 600);
  void draw(Widget child) {
    tree = InkTree(child, 800, 600, Uint8List(1024)..fillRange(0, 1024, 255));
    addTearDown(tree.dispose);
    tree.draw(pixels);
  }

  test(
    '1000 books build only visible cells, including incomplete last row',
    () {
      final controller = ScrollController();
      final seen = <int>[];
      int? tap;
      int? offset;
      draw(
        NotificationListener<ScrollNotification>(
          onNotification: (n) {
            offset = n.offset;
            return true;
          },
          child: CustomScrollView(
            controller: controller,
            slivers: [
              const SliverToBoxAdapter(extent: 100, child: Text('Title')),
              SliverList.builder(
                itemExtent: 100,
                itemCount: 2,
                itemBuilder: (_, i) => Text('Recent $i'),
              ),
              SliverPadding(
                padding: EdgeInsets.only(
                  top: 20,
                  left: 10,
                  right: 10,
                  bottom: 30,
                ),
                sliver: SliverGrid.builder(
                  crossAxisCount: 3,
                  mainAxisExtent: 200,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 6,
                  itemCount: 1000,
                  itemBuilder: (_, i) {
                    seen.add(i);
                    return GestureDetector(
                      onTap: () => tap = i,
                      child: Container(background: i % 200),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      );
      expect(seen, [0, 1, 2, 3, 4, 5]);
      expect(controller.maxScrollExtent, 320 + 334 * 210 - 10 + 30 - 600);
      expect(pixels[321 * 800 + 9], 255);
      expect(pixels[321 * 800 + 10], 0);
      seen.clear();
      controller.jumpTo(600);
      tree.draw(pixels);
      expect(offset, 600);
      expect(seen, List.generate(12, (i) => i + 3));
      seen.clear();
      controller.jumpTo(1000000);
      tree.draw(pixels);
      expect(seen, [993, 994, 995, 996, 997, 998, 999]);
      tree.tap(42, 490);
      expect(tap, 999);
      tree.tap(540, 490);
      expect(tap, 999);
      expect(pixels[580 * 800 + 42], 255);
    },
  );
  test('empty sections and row spacing contribute no phantom trailing gap', () {
    final c = ScrollController();
    final built = <int>[];
    draw(
      CustomScrollView(
        controller: c,
        slivers: [
          SliverList.builder(
            itemCount: 0,
            itemExtent: 20,
            itemSpacing: 9,
            itemBuilder: (_, _) => throw StateError('empty'),
          ),
          SliverList.builder(
            itemCount: 10,
            itemExtent: 100,
            itemSpacing: 20,
            itemBuilder: (_, i) {
              built.add(i);
              return const Container(background: 42);
            },
          ),
        ],
      ),
    );
    expect(c.maxScrollExtent, 580);
    built.clear();
    c.jumpTo(100);
    tree.draw(pixels);
    expect(built, [1, 2, 3, 4, 5]);
    expect(pixels.first, 255);
    expect(pixels[20 * 800], 42);
  });
  test('const view rebinds inherited controller', () {
    final first = ScrollController(), second = ScrollController();
    final primary = ValueNotifier(first);
    draw(
      ValueListenableBuilder<ScrollController>(
        valueListenable: primary,
        builder: (_, c, _) => PrimaryScrollController(
          controller: c,
          child: const CustomScrollView(
            slivers: [SliverToBoxAdapter(extent: 900, child: SizedBox())],
          ),
        ),
      ),
    );
    expect(first.hasClients, isTrue);
    primary.value = second;
    tree.draw(pixels);
    expect(first.hasClients, isFalse);
    expect(second.maxScrollExtent, 300);
    tree.dispose();
    expect(second.hasClients, isFalse);
  });
  test(
    'build boundary isolates one cell and retries it on the next rebuild',
    () {
      final failed = ValueNotifier(true);
      final errors = <Object>[];
      int taps = 0;
      draw(
        ErrorWidget.boundary(
          onError: (e, s) => errors.add(e),
          child: ValueListenableBuilder<bool>(
            valueListenable: failed,
            builder: (_, fail, _) => CustomScrollView(
              slivers: [
                SliverGrid.builder(
                  crossAxisCount: 2,
                  itemCount: 2,
                  mainAxisExtent: 200,
                  itemBuilder: (_, i) {
                    if (i == 0 && fail) throw StateError('cover');
                    return GestureDetector(
                      onTap: () => taps++,
                      child: const Container(background: 35),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      );
      expect(errors.single, isA<StateError>());
      tree.tap(600, 80);
      expect(taps, 1);
      failed.value = false;
      tree.draw(pixels);
      expect(pixels[80 * 800 + 20], 35);
      tree.tap(20, 80);
      expect(taps, 2);
    },
  );
  test(
    'nested exclusion releases focus, blocks explicit requests and preserves taps',
    () async {
      final excluded = ValueNotifier(false);
      final node = FocusNode();
      final events = <bool>[];
      int taps = 0;
      draw(
        FocusScope(
          child: ValueListenableBuilder<bool>(
            valueListenable: excluded,
            builder: (_, blocked, _) => ExcludeFocus(
              excluding: blocked,
              child: ExcludeFocus(
                excluding: false,
                child: Focus(
                  focusNode: node,
                  onFocusChange: events.add,
                  child: GestureDetector(
                    onTap: () => taps++,
                    child: const SizedBox(width: 200, height: 200),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      tree.tap(20, 20);
      expect(node.hasFocus, true);
      excluded.value = true;
      tree.draw(pixels);
      await Future<void>.delayed(Duration.zero);
      node.requestFocus();
      tree.tap(20, 20);
      expect(node.hasFocus, false);
      expect(taps, 2);
      excluded.value = false;
      tree.draw(pixels);
      node.requestFocus();
      expect(events, [true, false, true]);
    },
  );
}
