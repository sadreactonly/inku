import 'dart:typed_data';
import 'package:ink_ui/ink.dart';
import 'package:image/image.dart' as codec;
import 'data.dart';

const memoryPressure = bool.fromEnvironment('MEMORY_PRESSURE');
// Two full pages fit. The evicted cover is from the off-screen page.
Uint8List? recycled;
int reused = 0;
final library = Library<Uint8List>(
  release: memoryPressure ? (bytes) => recycled = bytes : null,
);
Future<Uint8List> decode(Uint8List bytes) async {
  if (const bool.fromEnvironment('NATIVE_JPEG_BENCH')) {
    final old = recycled;
    recycled = null;
    final jpeg = decodeJpegGrayscale(bytes, reusePixels: old);
    if (old != null && old.buffer == jpeg.pixels.buffer) reused++;
    if (!jpeg.native || jpeg.width != 144 || jpeg.height != 192)
      throw StateError('Expected native 144x192 JPEG');
    return jpeg.pixels;
  }
  final image = codec.JpegDecoder().decode(bytes)!;
  if (image.width != 144 || image.height != 192)
    throw StateError('Wrong dimensions');
  // The fixtures are grayscale JPEGs. Each color component is identical.
  final data = Uint8List(144 * 192);
  int pos = 0;
  for (final pixel in image) {
    data[pos++] = pixel.r.toInt();
  }
  return data;
}

Future<void> main() async {
  await library.load(0, decode);
  if (const bool.fromEnvironment('NATIVE_JPEG_BENCH'))
    print('JPEG: libjpeg-turbo');
  await runApp(const Shelf());
  if (memoryPressure) print('decoded_buffers_reused=$reused');
}

class Shelf extends StatefulWidget {
  const Shelf();
  @override
  State<Shelf> createState() => _ShelfState();
}

class _ShelfState extends State<Shelf> {
  int page = 0;
  Future<void> show(int next) async {
    await library.load(next, decode);
    setState(() => page = next);
  }

  @override
  Widget build(BuildContext c) => Scaffold(
    title: 'Cover pressure',
    body: Stack(
      children: [
        for (int cell = 0; cell < 9; cell++)
          Positioned(
            left: 40 + 405 * (cell % 3),
            top: 40 + 413 * (cell ~/ 3),
            width: 382,
            height: 389,
            child: book(9 * page + cell),
          ),
        for (final (x, label, target) in [
          (40, 'Previous', page - 1),
          (476, 'Home', 0),
          (912, 'Next', page + 1),
        ])
          Positioned(
            left: x,
            top: 1280,
            width: 320,
            height: 144,
            child: Button(
              onPressed: () => show(target),
              child: Text(label, fontSize: 40),
            ),
          ),
      ],
    ),
  );
  Widget book(int i) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(
        height: 277,
        child: Image.grayscale(
          library.cache[i]!,
          sourceWidth: 144,
          sourceHeight: 192,
        ),
      ),
      const SizedBox(height: 16),
      Text(library.title(i), fontSize: 40),
      const SizedBox(height: 8),
      Text(library.author(i), fontSize: 36),
    ],
  );
}
