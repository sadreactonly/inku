import 'dart:typed_data';
import 'package:ink_ui/ink.dart';
import 'package:ink_ui/src/framework.dart' show InkTree, Rect;
import 'package:test/test.dart';
import 'lifecycle_test.dart' show Host, HostState;

void main() {
  late HostState host;
  late InkTree tree;
  final pixels = Uint8List(200 * 120);
  void draw(Widget child) {
    tree = InkTree(Host((s) => host = s, child), 200, 120, Uint8List(1024));
    addTearDown(tree.dispose);
    tree.draw(pixels);
  }

  Rect? update(Widget child) {
    host.setState(() => host.child = child);
    return tree.draw(pixels);
  }

  test('every icon paints without font support and clears old pixels', () {
    draw(const Icon(Icons.add, size: 32));
    for (final symbol in IconData.values) {
      update(Icon(symbol, size: 32));
      expect(pixels, contains(0), reason: symbol.name);
      final clean = Uint8List(pixels.length);
      final fresh = InkTree(Icon(symbol, size: 32), 200, 120, Uint8List(1024));
      fresh.draw(clean);
      fresh.dispose();
      expect(pixels, orderedEquals(clean));
    }
  });
  test('theme repaints just the glyph and explicit color wins', () {
    Widget themed(int gray) => IconTheme(
      data: IconThemeData(size: 32, color: gray),
      child: const Icon(Icons.add),
    );
    draw(themed(64));
    expect(pixels[16 * 200 + 16], 64);
    expect(update(themed(100)), (x: 0, y: 0, w: 32, h: 32));
    expect(pixels[16 * 200 + 16], 100);
    update(
      const IconTheme(
        data: IconThemeData(color: 32),
        child: Icon(Icons.add, size: 32, color: 80),
      ),
    );
    expect(pixels[16 * 200 + 16], 80);
  });
  test('icon button owns the full target and disables nested handlers', () {
    int hits = 0;
    Widget button(bool enabled) => IconButton(
      onPressed: enabled ? () => hits++ : null,
      icon: GestureDetector(
        onTap: () => hits += 10,
        child: const Icon(Icons.add),
      ),
    );
    draw(button(true));
    tree.tap(0, 0);
    tree.tap(95, 95);
    tree.tap(96, 95);
    tree.tap(48, 48);
    expect(hits, 3);
    update(button(false));
    expect(pixels[48 * 200 + 48], 128);
    tree.tap(48, 48);
    expect(hits, 3);
  });
}
