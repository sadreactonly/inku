import 'dart:typed_data';

import 'package:ink_ui/ink.dart';
import 'package:ink_ui/src/framework.dart' show InkTree, TextMask;
import 'package:test/test.dart';

import 'lifecycle_test.dart' show Host, HostState;

void main() {
  const style = TextStyle(fontSize: 8, color: 80);
  test('bitmap text aligns in a fixed box and clears old glyphs', () {
    late HostState host;
    final font = Uint8List(1024)..[65 * 8] = 1;
    final tree = InkTree(
      SizedBox(
        width: 24,
        child: Host(
          (state) => host = state,
          const Text('A', style: style, textAlign: TextAlign.left),
        ),
      ),
      24,
      8,
      font,
    );
    addTearDown(tree.dispose);
    final pixels = Uint8List(192);
    tree.draw(pixels);
    expect(pixels.first, 80);
    host.setState(
      () => host.child = const Text(
        'A',
        style: style,
        textAlign: TextAlign.right,
      ),
    );
    tree.draw(pixels);
    expect(pixels.first, 255);
    expect(pixels[16], 80);
  });

  test('cached glyphs repaint on color change and respect explicit size', () {
    late HostState host;
    final mask = TextMask(2, 1, Uint8List.fromList([255, 128]));
    final tree = InkTree(
      SizedBox(
        width: 6,
        child: Host(
          (state) => host = state,
          const Text('A', style: style, fontSize: 16),
        ),
      ),
      6,
      1,
      Uint8List(1024),
      rasterizeText: (_, size, w, h) {
        expect(size, 16);
        return mask;
      },
    );
    addTearDown(tree.dispose);
    final pixels = Uint8List(6);
    tree.draw(pixels);
    expect(pixels, [255, 255, 80, 167, 255, 255]);
    host.setState(
      () => host.child = const Text(
        'A',
        style: TextStyle(fontSize: 16, color: 20),
      ),
    );
    expect(tree.draw(pixels), (x: 2, y: 0, w: 2, h: 1));
    expect(pixels, [255, 255, 20, 137, 255, 255]);
  });
}
