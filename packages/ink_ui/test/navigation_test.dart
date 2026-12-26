import 'dart:typed_data';
import 'package:ink_ui/ink.dart';
import 'package:ink_ui/src/framework.dart' show InkTree;
import 'package:test/test.dart';

void main() {
  late InkTree tree;
  final pixels = Uint8List(800 * 600);
  void draw(Widget widget) {
    tree = InkTree(
      Navigator(home: widget),
      800,
      600,
      Uint8List(1024)..fillRange(0, 1024, 255),
    );
    addTearDown(tree.dispose);
    tree.draw(pixels);
  }

  test('page turns build one page, clamp at boundaries and detach', () {
    final controller = PageController(initialPage: 3);
    final built = <int>[], changes = <int>[];
    draw(
      PageView.builder(
        controller: controller,
        itemCount: 5000,
        onPageChanged: changes.add,
        itemBuilder: (_, i) {
          built.add(i);
          return Text('$i');
        },
      ),
    );
    controller.jumpToPage(6000);
    tree.draw(pixels);
    controller.nextPage();
    expect(tree.draw(pixels), isNull);
    controller.previousPage();
    tree.draw(pixels);
    expect(built, [3, 4999, 4998]);
    expect(changes, [4999, 4998]);
    tree.dispose();
    expect(controller.hasClients, false);
  });
  test('tab view retains mounted field state and switches hit targets', () {
    final key = GlobalKey<State>();
    int hits = 0;
    draw(
      DefaultTabController(
        length: 2,
        child: Column(
          children: [
            const TabBar(
              tabs: [
                Tab(text: 'A'),
                Tab(text: 'B'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  TextField(key: key),
                  TextButton(onPressed: () => hits++, child: const Text('Tap')),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    final state = key.currentState;
    expect(state, isNotNull);
    tree.tap(600, 40);
    tree.draw(pixels);
    tree.tap(25, 125);
    expect(hits, 1);
    tree.tap(120, 40);
    tree.draw(pixels);
    expect(key.currentState, same(state));
  });
  test(
    'disabled menu entry stays open, checked entry returns its value',
    () async {
      int? selected;
      draw(
        PopupMenuButton<int>(
          onSelected: (i) => selected = i,
          itemBuilder: (_) => const [
            PopupMenuItem(value: 1, enabled: false, child: Text('Disabled')),
            PopupMenuDivider(),
            CheckedPopupMenuItem(value: 2, checked: true, child: Text('Two')),
          ],
        ),
      );
      tree.tap(40, 40);
      tree.draw(pixels);
      tree.tap(400, 245);
      expect(tree.draw(pixels), isNull);
      tree.tap(400, 360);
      await Future<void>.delayed(Duration.zero);
      expect(selected, 2);
    },
  );
  test(
    'drawer starts at left, skips headers when indexing and blocks background',
    () {
      int? destination;
      draw(
        DrawerButton(
          drawer: NavigationDrawer(
            onDestinationSelected: (i) => destination = i,
            children: const [
              DrawerHeader(child: Text('Title')),
              NavigationDrawerDestination(
                label: Text('A'),
                icon: Icon(Icons.add),
              ),
              NavigationDrawerDestination(
                label: Text('B'),
                icon: Icon(Icons.menu),
              ),
            ],
          ),
        ),
      );
      final original = Uint8List.fromList(pixels);
      tree.tap(40, 40);
      tree.draw(pixels);
      expect(pixels[300 * 800], 0);
      tree.tap(50, 270);
      expect(destination, 1);
      tree.tap(720, 100);
      tree.draw(pixels);
      expect(pixels, original);
    },
  );
  test('stepper respects disabled steps and routes continue', () {
    int hits = 0;
    draw(
      Stepper(
        steps: const [
          Step(title: Text('One'), content: Text('Details')),
          Step(title: Text('Two'), content: Text('Next'), enabled: false),
        ],
        onStepTapped: (_) => hits += 10,
        onStepContinue: () => hits++,
      ),
    );
    tree.tap(80, 220);
    expect(hits, 0);
    tree.tap(610, 340);
    expect(hits, 1);
  });
}
