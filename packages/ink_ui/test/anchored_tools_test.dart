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

  test('portal preserves inherited values and disappears with owner', () {
    final portal = OverlayPortalController(initiallyVisible: true);
    final present = ValueNotifier(true);
    draw(
      Overlay(
        child: ValueListenableBuilder<bool>(
          valueListenable: present,
          builder: (_, show, _) => show
              ? TextSelectionTheme(
                  selectionColor: 88,
                  child: OverlayPortal(
                    controller: portal,
                    child: const SizedBox(),
                    overlayChildBuilder: (c) => Positioned(
                      left: 70,
                      top: 30,
                      child: Container(
                        width: 80,
                        height: 60,
                        background: TextSelectionTheme.maybeOf(
                          c,
                        )!.selectionColor,
                      ),
                    ),
                  ),
                )
              : const SizedBox(),
        ),
      ),
    );
    expect(pixels[40 * 800 + 75], 88);
    present.value = false;
    tree.draw(pixels);
    expect(pixels[40 * 800 + 75], 255);
  });
  test(
    'transparent modal barrier blocks background and only panel needs refresh',
    () {
      final portal = OverlayPortalController();
      int taps = 0;
      draw(
        Overlay(
          child: OverlayPortal(
            controller: portal,
            barrier: ModalBarrier(onDismiss: portal.hide),
            overlayChildBuilder: (_) =>
                const Container(width: 100, height: 70, background: 20),
            child: GestureDetector(
              onTap: () => taps++,
              child: const SizedBox(width: 800, height: 600),
            ),
          ),
        ),
      );
      portal.show();
      expect(tree.draw(pixels), (x: 0, y: 0, w: 100, h: 70));
      tree.tap(500, 300);
      expect(taps, 0);
      expect(tree.draw(pixels), (x: 0, y: 0, w: 100, h: 70));
      tree.tap(500, 300);
      expect(taps, 1);
    },
  );
  test(
    'target follows layout, flips at edge and detaches without stale taps',
    () {
      final link = LayerLink();
      final y = ValueNotifier(120);
      int taps = 0;
      draw(
        ValueListenableBuilder<int>(
          valueListenable: y,
          builder: (_, top, _) => Stack(
            children: [
              if (top >= 0)
                Positioned(
                  left: 740,
                  top: top,
                  child: CompositedTransformTarget(
                    link: link,
                    child: const SizedBox(width: 60, height: 40),
                  ),
                ),
              CompositedTransformFollower(
                link: link,
                fitToViewport: true,
                showWhenUnlinked: false,
                targetAnchor: Alignment.bottomLeft,
                offset: const Offset(4, 5),
                child: GestureDetector(
                  onTap: () => taps++,
                  child: const Container(
                    width: 100,
                    height: 70,
                    background: 20,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      expect(pixels[165 * 800 + 700], 20);
      tree.tap(705, 168);
      y.value = 550;
      tree.draw(pixels);
      expect(pixels[165 * 800 + 700], 255);
      tree.tap(705, 481);
      y.value = -1;
      tree.draw(pixels);
      tree.tap(705, 481);
      expect(taps, 2);
      expect(pixels[481 * 800 + 705], 255);
    },
  );
  test('menu item closes portal without a Navigator', () {
    int taps = 0;
    final menu = MenuController();
    draw(
      Overlay(
        child: MenuAnchor(
          controller: menu,
          builder: (_, m) => GestureDetector(
            onTap: m.toggle,
            child: const SizedBox(width: 150, height: 60),
          ),
          menuChildren: [
            MenuItemButton(onPressed: () => taps++, child: const Text('Save')),
          ],
        ),
      ),
    );
    tree.tap(20, 20);
    tree.draw(pixels);
    tree.tap(45, 95);
    expect(menu.isOpen, isFalse);
    expect(taps, 1);
  });
  test(
    'themed region places actions below first line and clears selection',
    () {
      SelectionDetails? details;
      draw(
        Overlay(
          child: TextSelectionTheme(
            toolbarColor: 100,
            toolbarGap: 10,
            child: SelectableRegion(
              onSelectionChanged: (d) => details = d,
              toolbarBuilder: (_, d, clear) => [
                GestureDetector(
                  onTap: clear,
                  child: const SizedBox(width: 100, height: 50),
                ),
              ],
              child: const SelectableText('one two'),
            ),
          ),
        ),
      );
      tree.tap(10, 20);
      tree.draw(pixels);
      expect(details!.text, 'one');
      expect(pixels[70 * 800 + 50], 100);
      tree.tap(50, 70);
      tree.draw(pixels);
      expect(details!.text, isEmpty);
      expect(pixels[70 * 800 + 50], 255);
    },
  );
  test(
    'search limits results, submits original value and remembers recent choice',
    () {
      final field = TextEditingController();
      String? saved;
      int built = 0;
      Iterable<String> matches(String query) sync* {
        for (var i = 0; i < 10; i++) {
          built++;
          yield '$query result\n$i';
        }
      }

      draw(
        Overlay(
          child: SearchAnchor(
            controller: field,
            maxSuggestions: 2,
            suggestionsBuilder: matches,
            onSelected: (s) => saved = s,
          ),
        ),
      );
      tree.tap(20, 20);
      tree.draw(pixels);
      expect(built, 2);
      field.text = 'ink';
      tree.draw(pixels);
      tree.tap(70, 165);
      tree.draw(pixels);
      expect(saved, 'ink result\n0');
      expect(field.text, isEmpty);
      final before = built;
      tree.tap(20, 20);
      tree.draw(pixels);
      expect(built, before);
    },
  );
}
