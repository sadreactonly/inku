import 'dart:ui' as ui;
import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import '../../../benchmarks/pressure/data.dart';

final library = Library<ui.Image>(release: (image) => image.dispose());
Future<ui.Image> decode(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await library.load(0, decode);
  runApp(
    const Directionality(textDirection: TextDirection.ltr, child: Shelf()),
  );
}

class Shelf extends StatefulWidget {
  const Shelf({super.key});
  @override
  State<Shelf> createState() => _ShelfState();
}

class _ShelfState extends State<Shelf> {
  int page = 0;
  Future<void> show(int next) async {
    await library.load(next, decode);
    setState(() => page = next);
  }

  Widget label(String text, [double size = 40]) => Text(
    text,
    maxLines: 1,
    style: TextStyle(
      fontFamily: 'Roboto',
      fontSize: size,
      height: 1,
      color: const Color(0xff000000),
    ),
  );
  Widget button(int x, int y, String text, VoidCallback tap) => Positioned(
    left: x.toDouble(),
    top: y.toDouble(),
    width: 320,
    height: 144,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: tap,
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(border: Border.all(width: 5)),
        child: label(text),
      ),
    ),
  );
  Widget book(int i) => Column(
    children: [
      RawImage(
        image: library.cache[i],
        width: 382,
        height: 277,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.none,
      ),
      const SizedBox(height: 16),
      label(library.title(i)),
      const SizedBox(height: 8),
      label(library.author(i), 36),
    ],
  );
  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xffffffff),
    child: Stack(
      children: [
        Positioned(left: 64, top: 90, child: label('Cover pressure', 48)),
        button(
          888,
          42,
          'Close',
          () => const MethodChannel('kindle').invokeMethod<void>('close'),
        ),
        const Positioned(
          left: 64,
          top: 228,
          width: 1144,
          height: 4,
          child: ColoredBox(color: Color(0xff000000)),
        ),
        for (int cell = 0; cell < 9; cell++)
          Positioned(
            left: 40.0 + 405 * (cell % 3),
            top: 272.0 + 413 * (cell ~/ 3),
            width: 382,
            height: 389,
            child: book(9 * page + cell),
          ),
        button(40, 1512, 'Previous', () => show(page - 1)),
        button(476, 1512, 'Home', () => show(0)),
        button(912, 1512, 'Next', () => show(page + 1)),
      ],
    ),
  );
}
