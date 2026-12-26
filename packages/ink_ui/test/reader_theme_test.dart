import 'dart:typed_data';

import 'package:ink_ui/src/framework.dart';
import 'package:test/test.dart';

class _Theme extends StatefulWidget {
  const _Theme();

  @override
  State<_Theme> createState() => _ThemeState();
}

class _ThemeState extends State<_Theme> {
  bool dark = false;

  @override
  Widget build(BuildContext context) => Scaffold(
    dark: dark,
    body: Center(
      child: Button(
        onPressed: () => setState(() => dark = !dark),
        child: const Text('Switch'),
      ),
    ),
  );
}

void main() {
  test('theme switch repaints and reverses every pixel', () {
    final tree = InkTree(
      const _Theme(),
      900,
      800,
      Uint8List(1024)..fillRange(0, 1024, 85),
    );
    addTearDown(tree.dispose);
    final pixels = Uint8List(900 * 800);
    tree.draw(pixels);
    final light = Uint8List.fromList(pixels);
    tree.tap(450, 516);
    expect(tree.draw(pixels), (x: 0, y: 0, w: 900, h: 800));
    expect(pixels, orderedEquals(light.map((p) => 255 - p)));
    tree.tap(450, 516);
    tree.draw(pixels);
    expect(pixels, orderedEquals(light));
  });
}
