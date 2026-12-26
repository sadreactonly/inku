import 'dart:typed_data';

import 'package:ink_ui/ink.dart';
import 'package:ink_ui/src/framework.dart' show InkTree;
import 'package:test/test.dart';

import 'lifecycle_test.dart' show Host, HostState, Item, ItemState;

void main() {
  test(
    'text defaults update through unchanged children and allow overrides',
    () {
      late HostState host;
      Widget theme(int color) => DefaultTextStyle(
        style: TextStyle(fontSize: 8, color: color),
        child: const Row(
          children: [
            Text('A'),
            Text('A', style: TextStyle(fontSize: 8, color: 12)),
          ],
        ),
      );
      final pixels = Uint8List(128);
      final tree = InkTree(
        Host((s) => host = s, theme(30)),
        16,
        8,
        Uint8List(1024)..[520] = 1,
      );
      addTearDown(tree.dispose);
      tree.draw(pixels);
      expect(pixels[0], 30);
      expect(pixels[8], 12);
      host.setState(() => host.child = theme(90));
      expect(tree.draw(pixels), (x: 0, y: 0, w: 8, h: 8));
      expect(pixels[0], 90);
    },
  );

  test('list tile includes padding and delegates taps to nested controls', () {
    final taps = <String>[];
    final tree = InkTree(
      Column(
        children: [
          ListTile(
            title: const Text('A'),
            subtitle: const Text('B'),
            onTap: () => taps.add('tile'),
            trailing: GestureDetector(
              onTap: () => taps.add('action'),
              child: const SizedBox(width: 80, height: 80),
            ),
          ),
          const Divider(),
        ],
      ),
      600,
      400,
      Uint8List(1024),
    );
    addTearDown(tree.dispose);
    final pixels = Uint8List(600 * 400);
    tree.draw(pixels);
    tree.tap(0, 0);
    tree.tap(550, 70);
    tree.tap(20, 144);
    expect(taps, ['tile', 'action']);
    expect(pixels[600 * 144], 0);
    expect(pixels[600 * 146], 255);
  });

  test('global key moves in both directions and detaches on removal', () {
    final key = GlobalKey<ItemState>();
    final log = <String>[];
    late HostState host;
    Widget row(int index) => Row(
      children: [
        for (int i = 0; i < 2; i++)
          SizedBox(
            width: 20,
            child: i == index ? Item('A', log, key: key) : null,
          ),
      ],
    );
    final tree = InkTree(
      Host((s) => host = s, row(0)),
      40,
      20,
      Uint8List(1024),
    );
    addTearDown(tree.dispose);
    final pixels = Uint8List(800);
    tree.draw(pixels);
    final original = key.currentState!;
    for (final i in [1, 0, -1]) {
      host.setState(() => host.child = row(i));
      tree.draw(pixels);
      if (i >= 0) expect(key.currentState, same(original));
    }
    expect(original.mounted, isFalse);
    expect(key.currentContext, isNull);
  });

  test(
    'animation invalidates frames without taps and stops on dispose',
    () async {
      final controller = AnimationController(
        duration: const Duration(milliseconds: 15),
      );
      addTearDown(controller.dispose);
      final tree = InkTree(
        AnimatedBuilder(
          animation: controller,
          builder: (_, child) => Container(
            width: 4,
            height: 4,
            background: (controller.value * 200).round(),
          ),
        ),
        4,
        4,
        Uint8List(1024),
      );
      addTearDown(tree.dispose);
      final pixels = Uint8List(16);
      tree.draw(pixels);
      expect(pixels, everyElement(0));
      controller.forward();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(tree.draw(pixels), isNotNull);
      expect(pixels, everyElement(200));
      controller.reverse();
      controller.dispose();
      expect(controller.isAnimating, isFalse);
    },
  );

  test('navigation retains the home state and paints only the top page', () {
    final key = GlobalKey<NavigatorState>();
    final home = GlobalKey<ItemState>();
    final tree = InkTree(
      Navigator(
        key: key,
        home: Item('home', [], key: home),
      ),
      20,
      20,
      Uint8List(1024),
    );
    addTearDown(tree.dispose);
    final pixels = Uint8List(400);
    tree.draw(pixels);
    final original = home.currentState!;
    final nav = Navigator.of(home.currentContext!);
    expect(nav.pop(), isFalse);
    nav.push(const Container(width: 20, height: 20, background: 12));
    tree.draw(pixels);
    expect(pixels, everyElement(12));
    expect(nav.pop(), isTrue);
    tree.draw(pixels);
    expect(home.currentState, same(original));
    expect(pixels, everyElement(255));
  });

  test('covered layout builders keep their globally keyed children', () {
    final nav = GlobalKey<NavigatorState>();
    final item = GlobalKey<ItemState>();
    final tree = InkTree(
      Navigator(
        key: nav,
        home: LayoutBuilder(
          builder: (_, limits) => Center(child: Item('home', [], key: item)),
        ),
      ),
      20,
      20,
      Uint8List(1024),
    );
    addTearDown(tree.dispose);
    final pixels = Uint8List(400);
    tree.draw(pixels);
    final original = item.currentState!;
    nav.currentState!.push(const SizedBox());
    tree.draw(pixels);
    expect(original.mounted, isTrue);
    nav.currentState!.pop();
    tree.draw(pixels);
    expect(item.currentState, same(original));
  });

  test('pop and push in one frame create fresh route state', () {
    final key = GlobalKey<NavigatorState>();
    final tree = InkTree(
      Navigator(key: key, home: const SizedBox()),
      20,
      20,
      Uint8List(1024),
    );
    addTearDown(tree.dispose);
    final pixels = Uint8List(400);
    tree.draw(pixels);
    final nav = key.currentState!;
    final states = <ItemState>[];
    final page = Item('page', [], ready: states.add);
    nav.push(page);
    tree.draw(pixels);
    nav.pop();
    nav.push(page);
    tree.draw(pixels);
    expect(states, hasLength(2));
    expect(states.first.mounted, isFalse);
    expect(states.last.mounted, isTrue);
  });

  test('paged list builds visible items and handles both page directions', () {
    final seen = <int>[];
    final tree = InkTree(
      PagedList(
        itemCount: 3,
        itemsPerPage: 2,
        itemBuilder: (_, i) {
          seen.add(i);
          return Text('$i');
        },
      ),
      1200,
      800,
      Uint8List(1024),
    );
    addTearDown(tree.dispose);
    final pixels = Uint8List(960000);
    tree.draw(pixels);
    expect(seen, [0, 1]);
    tree.tap(1050, 730);
    tree.draw(pixels);
    expect(seen, [0, 1, 2]);
    // Two releases can reach the same button before the next frame.
    tree.tap(130, 730);
    tree.tap(130, 730);
    tree.draw(pixels);
    expect(seen, [0, 1, 2, 0, 1]);
  });

  test('wrapped rows use run spacing and frontmost stack target wins', () {
    final hits = <int>[];
    Widget target(int i) => GestureDetector(
      onTap: () => hits.add(i),
      child: const SizedBox(width: 8, height: 8),
    );
    final tree = InkTree(
      Stack(
        children: [
          Wrap(
            spacing: 1,
            runSpacing: 2,
            children: [target(0), target(1), target(2)],
          ),
          target(3),
        ],
      ),
      17,
      18,
      Uint8List(1024),
    );
    addTearDown(tree.dispose);
    tree.draw(Uint8List(306));
    tree.tap(0, 0);
    tree.tap(9, 0);
    tree.tap(0, 9);
    tree.tap(0, 10);
    expect(hits, [3, 1, 2]);
  });

  test(
    'scrolling clips paint, damage and hits and builds only visible rows',
    () {
      final controller = ScrollController();
      final seen = <int>[], taps = <int>[];
      final tree = InkTree(
        Padding(
          padding: EdgeInsets.all(2),
          child: ListView.builder(
            controller: controller,
            itemCount: 100,
            itemExtent: 8,
            itemBuilder: (_, i) {
              seen.add(i);
              return GestureDetector(
                onTap: () => taps.add(i),
                child: Container(background: i),
              );
            },
          ),
        ),
        12,
        20,
        Uint8List(1024),
      );
      final pixels = Uint8List(240);
      tree.draw(pixels);
      expect(seen, [0, 1]);
      seen.clear();
      controller.jumpTo(5);
      expect(tree.draw(pixels), (x: 2, y: 2, w: 8, h: 16));
      expect(seen, [0, 1, 2]);
      expect(
        [
          for (final y in [1, 2, 5, 17, 18]) pixels[y * 12 + 3],
        ],
        [255, 0, 1, 2, 255],
      );
      for (final y in [1, 2, 5, 17, 18]) {
        tree.tap(3, y);
      }
      expect(taps, [0, 1, 2]);
      controller.jumpTo(10000);
      tree.draw(pixels);
      expect(controller.offset, 784);
      expect(pixels[2 * 12 + 3], 98);
      tree.dispose();
      expect(controller.hasClients, isFalse);
    },
  );

  test(
    'paragraph wraps at words, respects hard breaks and clips excess lines',
    () {
      final lines = <String>[];
      final tree = InkTree(
        const Paragraph(
          'one two three\nfour\nfive',
          style: TextStyle(fontSize: 8),
          lineSpacing: 2,
          maxLines: 3,
        ),
        56,
        48,
        Uint8List(1024),
        rasterizeText: (text, size, w, h) {
          lines.add(text);
          return null;
        },
      );
      addTearDown(tree.dispose);
      tree.draw(Uint8List(56 * 48));
      expect(lines, ['one two', 'three', 'four']);
    },
  );
}
