import 'dart:typed_data';
import 'package:ink_ui/ink.dart';
import 'package:ink_ui/src/framework.dart' show InkTree;
import 'package:test/test.dart';

void main() {
  late InkTree tree;
  final pixels = Uint8List(800 * 600);
  late BuildContext context;
  void draw(Widget child) {
    tree = InkTree(
      MaterialApp(
        home: Builder(
          builder: (c) {
            context = c;
            return child;
          },
        ),
      ),
      800,
      600,
      Uint8List(1024)..fillRange(0, 1024, 255),
    );
    addTearDown(tree.dispose);
    tree.draw(pixels);
  }

  test('search clears external controller and emits a single change', () {
    final c = TextEditingController(text: 'Book');
    addTearDown(c.dispose);
    final events = <String>[];
    draw(SearchBar(controller: c, onChanged: events.add));
    tree.tap(760, 40);
    tree.draw(pixels);
    tree.tap(760, 40);
    expect(events, ['']);
    expect(c.text, '');
  });
  test(
    'bottom sheet anchors to bottom, guards outside and returns value',
    () async {
      draw(const SizedBox());
      final result = showModalBottomSheet<int>(
        context: context,
        isDismissible: false,
        builder: (c) => TextButton(
          onPressed: () => Navigator.of(c).pop(9),
          child: const Text('Done'),
        ),
      );
      tree.draw(pixels);
      expect(pixels.first, 255);
      expect(pixels.last, 0);
      tree.tap(10, 10);
      expect(Navigator.of(context).canPop, true);
      tree.tap(400, 540);
      expect(Navigator.of(context).canPop, false);
      expect(await result, 9);
    },
  );
  test('submenu action closes only the menu', () {
    int hits = 0;
    draw(
      MenuBar(
        children: [
          SubmenuButton(
            menuChildren: [
              MenuItemButton(
                onPressed: () => hits++,
                child: const Text('Edit'),
              ),
            ],
            child: const Text('File'),
          ),
        ],
      ),
    );
    tree.tap(45, 40);
    tree.draw(pixels);
    expect(Navigator.of(context).canPop, true);
    tree.tap(400, 300);
    expect(hits, 1);
    expect(Navigator.of(context).canPop, false);
  });
  test(
    'orientation uses local constraints, selector and listenable track changes',
    () {
      final tabs = TabController(length: 2);
      addTearDown(tabs.dispose);
      draw(
        SizedBox(
          width: 200,
          height: 300,
          child: OrientationBuilder(
            builder: (_, orientation) {
              expect(orientation, Orientation.portrait);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TabPageSelector(controller: tabs),
                  ListenableBuilder(
                    listenable: tabs,
                    builder: (_, _) => Text('${tabs.index}'),
                  ),
                ],
              );
            },
          ),
        ),
      );
      expect(pixels[10 * 800 + 10], 0);
      tabs.index = 1;
      tree.draw(pixels);
      expect(pixels[10 * 800 + 10], 255);
      expect(pixels[10 * 800 + 46], 0);
    },
  );
  test('rail ignores disabled targets and dispatches enabled destinations', () {
    final changes = <int>[];
    draw(
      NavigationRail(
        selectedIndex: 0,
        onDestinationSelected: changes.add,
        destinations: const [
          NavigationRailDestination(
            icon: Icon(Icons.menu),
            label: Text('Home'),
          ),
          NavigationRailDestination(
            icon: Icon(Icons.add),
            label: Text('Add'),
            disabled: true,
          ),
        ],
      ),
    );
    tree.tap(50, 50);
    tree.tap(50, 150);
    expect(changes, [0]);
  });
  test('chip delete is independent of selection', () {
    int deleted = 0;
    final selected = <bool>[];
    draw(
      InputChip(
        label: const Text('A'),
        onSelected: selected.add,
        onDeleted: () => deleted++,
      ),
    );
    tree.tap(25, 48);
    tree.tap(200, 48);
    expect(selected, [true]);
    expect(deleted, 1);
  });
}
