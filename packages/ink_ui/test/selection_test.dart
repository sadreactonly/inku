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
      Navigator(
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

  test('slider uses local coordinates, snaps and reaches both ends', () {
    final changes = <double>[];
    draw(
      Center(
        child: SizedBox(
          width: 400,
          child: Slider(
            min: 10,
            max: 30,
            value: 10,
            divisions: 4,
            onChanged: changes.add,
          ),
        ),
      ),
    );
    tree.tap(199, 300);
    tree.tap(200, 300);
    tree.tap(300, 300);
    tree.tap(430, 300);
    tree.tap(599, 300);
    tree.tap(600, 300);
    expect(changes, [15, 20, 30]);
  });
  test('zero span disables slider', () {
    draw(Slider(min: 3, max: 3, value: 3, onChanged: (_) => fail('disabled')));
    tree.tap(20, 20);
    expect(pixels[20 * 800 + 10], 128);
  });
  test(
    'dialog blocks underlying actions, returns value and restores page',
    () async {
      int hits = 0;
      draw(
        GestureDetector(
          onTap: () => hits++,
          child: Container(width: 800, height: 600, background: 220),
        ),
      );
      final before = Uint8List.fromList(pixels);
      final result = showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (c) => AlertDialog(
          title: const Text('Confirm'),
          content: const Text('Save changes?'),
          actions: [
            Button(
              onPressed: () => Navigator.of(c).pop(true),
              child: const Text('Save'),
            ),
          ],
        ),
      );
      tree.draw(pixels);
      expect(pixels, isNot(orderedEquals(before)));
      tree.tap(1, 1);
      tree.tap(400, 300);
      expect(hits, 0);
      expect(Navigator.of(context).canPop, isTrue);
      tree.tap(160, 380);
      expect(Navigator.of(context).canPop, isFalse);
      expect(await result, true);
      tree.draw(pixels);
      expect(pixels, orderedEquals(before));
      tree.tap(1, 1);
      expect(hits, 1);
    },
  );
  test(
    'outside dismissal and nested dialogs pop one route at a time',
    () async {
      draw(const Text('Home'));
      Future<int?> open() => showDialog<int>(
        context: context,
        builder: (_) => const AlertDialog(title: Text('Test')),
      );
      final outer = open();
      final inner = open();
      tree.draw(pixels);
      tree.tap(0, 0);
      expect(await inner, isNull);
      tree.draw(pixels);
      expect(Navigator.of(context).canPop, isTrue);
      Navigator.of(context).pop(3);
      expect(await outer, 3);
    },
  );
  test(
    'dropdown skips disabled entries and retains selection after dismissal',
    () async {
      final selected = <int?>[];
      draw(
        DropdownMenu<int>(
          onSelected: selected.add,
          dropdownMenuEntries: const [
            DropdownMenuEntry(value: 1, label: 'One', enabled: false),
            DropdownMenuEntry(value: 2, label: 'Two'),
          ],
        ),
      );
      tree.tap(100, 40);
      tree.draw(pixels);
      tree.tap(200, 250);
      expect(Navigator.of(context).canPop, isTrue);
      tree.tap(200, 350);
      await Future<void>.delayed(Duration.zero);
      expect(selected, [2]);
      tree.draw(pixels);
      final saved = Uint8List.fromList(pixels);
      tree.tap(100, 40);
      tree.draw(pixels);
      tree.tap(2, 2);
      await Future<void>.delayed(Duration.zero);
      tree.draw(pixels);
      expect(selected, [2]);
      expect(pixels, orderedEquals(saved));
    },
  );
  test('long dropdown reaches later pages', () async {
    final selected = <int?>[];
    draw(
      DropdownMenu<int>(
        onSelected: selected.add,
        dropdownMenuEntries: List.generate(
          10,
          (i) => DropdownMenuEntry(value: i, label: 'Item $i'),
        ),
      ),
    );
    tree.tap(100, 40);
    tree.draw(pixels);
    tree.tap(670, 470);
    tree.draw(pixels);
    tree.tap(160, 140);
    await Future<void>.delayed(Duration.zero);
    expect(selected, [3]);
  });

  test('disposing a navigator cancels pending dialog results', () async {
    draw(const Text('Home'));
    final result = showDialog<bool>(
      context: context,
      builder: (_) => const AlertDialog(title: Text('Save?')),
    );
    tree.draw(pixels);
    tree.dispose();
    expect(await result, isNull);
  });

  test(
    'wrong dialog result leaves the route available for a valid answer',
    () async {
      draw(const Text('Home'));
      final result = showDialog<int>(
        context: context,
        builder: (_) => const AlertDialog(title: Text('Select')),
      );
      final nav = Navigator.of(context);
      expect(() => nav.pop('invalid'), throwsA(isA<TypeError>()));
      expect(nav.canPop, isTrue);
      nav.pop(42);
      expect(await result, 42);
    },
  );
}
