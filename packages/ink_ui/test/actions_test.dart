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

  test('actions own nested targets and disabled buttons suppress input', () {
    int hits = 0;
    draw(
      Flex(
        direction: Axis.vertical,
        children: [
          for (final enabled in [true, false])
            FilledButton(
              onPressed: enabled ? () => hits++ : null,
              child: GestureDetector(
                onTap: () => hits += 10,
                child: const Text('A'),
              ),
            ),
        ],
      ),
    );
    tree.tap(25, 48);
    tree.tap(25, 145);
    expect(hits, 1);
  });
  test(
    'segmented multi-select preserves caller set and disabled selection',
    () {
      final original = {1};
      final changes = <Set<int>>[];
      draw(
        SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 1, label: Text('A')),
            ButtonSegment(value: 2, label: Text('B')),
            ButtonSegment(value: 3, label: Text('C'), enabled: false),
          ],
          selected: original,
          multiSelectionEnabled: true,
          onSelectionChanged: changes.add,
        ),
      );
      for (final x in [120, 400, 670]) {
        tree.tap(x, 40);
      }
      expect(changes, [
        {1, 2},
      ]);
      expect(original, {1});
    },
  );
  test(
    'navigation stays at bottom and a custom app bar closes a pushed page',
    () {
      final key = GlobalKey<NavigatorState>();
      int index = 0;
      draw(
        Navigator(
          key: key,
          home: Scaffold(
            appBar: const AppBar(title: Text('Home')),
            body: const Text('Body'),
            bottomNavigationBar: NavigationBar(
              onDestinationSelected: (i) => index = i,
              destinations: const [
                NavigationDestination(icon: Icon(Icons.menu), label: 'A'),
                NavigationDestination(icon: Icon(Icons.add), label: 'B'),
              ],
            ),
          ),
        ),
      );
      tree.tap(630, 555);
      expect(index, 1);
      key.currentState!.push(
        const Scaffold(
          appBar: AppBar(title: Text('Other')),
          body: Text('B'),
        ),
      );
      tree.draw(pixels);
      tree.tap(40, 48);
      expect(key.currentState!.canPop, false);
    },
  );
  test(
    'replacement snackbar survives the old timeout and action dismisses it',
    () async {
      final key = GlobalKey<ScaffoldMessengerState>();
      var hits = 0;
      draw(ScaffoldMessenger(key: key, child: const SizedBox()));
      key.currentState!.showSnackBar(
        const SnackBar(content: Text('Old'), duration: Duration.zero),
      );
      key.currentState!.showSnackBar(
        SnackBar(
          content: const Text('New'),
          action: SnackBarAction(label: 'Undo', onPressed: () => hits++),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      tree.draw(pixels);
      tree.tap(530, 530);
      expect(hits, 1);
      tree.draw(pixels);
      expect(pixels.every((v) => v == 255), true);
    },
  );
  test('simple dialog returns the tapped value', () async {
    late BuildContext ctx;
    draw(
      Navigator(
        home: Builder(
          builder: (c) {
            ctx = c;
            return const SizedBox();
          },
        ),
      ),
    );
    final result = showDialog<int>(
      context: ctx,
      builder: (c) => SimpleDialog(
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.of(c).pop(7),
            child: const Text('Pick'),
          ),
        ],
      ),
    );
    tree.draw(pixels);
    tree.tap(400, 300);
    expect(Navigator.of(ctx).canPop, false);
    expect(await result, 7);
  });

  test('stateful builder updates toggles alongside a vertical divider', () {
    int active = 0;
    draw(
      KeyedSubtree(
        key: const ValueKey('tools'),
        child: BottomAppBar(
          child: SizedBox(
            height: 110,
            child: Flex(
              direction: Axis.horizontal,
              children: [
                const VerticalDivider(width: 20, thickness: 4),
                Expanded(
                  child: StatefulBuilder(
                    builder: (_, refresh) => ToggleButtons(
                      isSelected: [active == 0, active == 1],
                      onPressed: (index) => refresh(() => active = index),
                      children: const [Text('A'), Text('B')],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(pixels[40 * 800 + 26], 0);
    tree.tap(610, 60);
    expect(active, 1);
    expect(tree.draw(pixels), isNotNull);
  });

  test('modal overlay preserves the home app bar', () {
    late BuildContext ctx;
    draw(
      Navigator(
        home: Builder(
          builder: (c) {
            ctx = c;
            return const Scaffold(
              appBar: AppBar(title: Text('List')),
              body: SizedBox(),
            );
          },
        ),
      ),
    );
    final before = pixels.sublist(0, 800 * 78);
    showDialog<void>(
      context: ctx,
      builder: (_) => const Dialog(child: Text('Title')),
    );
    tree.draw(pixels);
    expect(pixels.sublist(0, 800 * 78), before);
  });
}
