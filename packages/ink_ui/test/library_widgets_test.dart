import 'dart:typed_data';

import 'package:image/image.dart' as codec;
import 'package:ink_ui/ink.dart';
import 'package:ink_ui/src/framework.dart' show InkTree;
import 'package:test/test.dart';

import 'lifecycle_test.dart' show Host, HostState;

void main() {
  late InkTree tree;
  late HostState host;
  late Uint8List pixels;
  void draw(Widget child, int width, int height) {
    tree = InkTree(
      Host((s) => host = s, child),
      width,
      height,
      Uint8List(1024)..fillRange(0, 1024, 255),
    );
    addTearDown(tree.dispose);
    pixels = Uint8List(width * height);
    tree.draw(pixels);
  }

  void update(Widget child) {
    host.setState(() => host.child = child);
    tree.draw(pixels);
  }

  test(
    'lazy grid skips gaps, clips partial rows, preserves hit coordinates and clamps the final row',
    () {
      final c = ScrollController();
      final built = <int>[], taps = <int>[];
      Widget grid(int count) => GridView.builder(
        controller: c,
        crossAxisCount: 2,
        mainAxisExtent: 20,
        mainAxisSpacing: 5,
        crossAxisSpacing: 4,
        itemCount: count,
        itemBuilder: (_, i) {
          built.add(i);
          return GestureDetector(
            onTap: () => taps.add(i),
            child: Container(background: i),
          );
        },
      );
      draw(grid(101), 44, 35);
      expect(built, [0, 1, 2, 3]);
      expect(c.maxScrollExtent, 1235);
      expect(pixels[20], 255);
      expect(pixels[21 * 44], 255);
      tree.tap(21, 4);
      tree.tap(40, 28);
      expect(taps, [3]);
      built.clear();
      c.jumpTo(22);
      tree.draw(pixels);
      expect(built, [2, 3, 4, 5]);
      expect(pixels.first, 255);
      expect(pixels[3 * 44], 2);
      c.jumpTo(99999);
      tree.draw(pixels);
      expect(pixels[34 * 44], 100);
      expect(pixels.last, 255);
      update(grid(1));
      expect(c.offset, 0);
      expect(pixels.first, 0);
      expect(pixels.last, 255);
    },
  );
  test(
    'thumbnail cache reuses remounted buffers and evicts the least recently used size',
    () {
      final a = Uint8List.fromList([21]),
          b = Uint8List.fromList([35]),
          c = Uint8List.fromList([64]);
      Widget image(Uint8List bytes) => Image.grayscale(
        bytes,
        sourceWidth: 1,
        sourceHeight: 1,
        width: 4,
        height: 4,
      );
      final calls = <int>[];
      final destinations = <Uint8List>{};
      tree = InkTree(
        Host((s) => host = s, image(a)),
        4,
        4,
        Uint8List(1024),
        thumbnailBytes: 32,
        scaleGray: (src, dst, sw, sh, dw, dh) {
          destinations.add(dst);
          calls.add(src.first);
          dst.fillRange(0, dst.length, src.first);
        },
      );
      addTearDown(tree.dispose);
      pixels = Uint8List(16);
      tree.draw(pixels);
      for (final bytes in [b, a, c, a, b]) {
        update(const SizedBox());
        update(image(bytes));
        expect(pixels, everyElement(bytes.first));
      }
      expect(calls, [21, 35, 64, 35]);
      expect(destinations, hasLength(2));
      expect(
        tree.thumbnailStats,
        'thumbnails hits=2 misses=4 evictions=2 bytes=32',
      );
    },
  );

  test(
    'native thumbnail copies receive the cropped source offset and pitch',
    () {
      var calls = 0;
      tree = InkTree(
        Host(
          (s) => host = s,
          Image.grayscale(
            Uint8List.fromList([1, 2, 3, 4]),
            sourceWidth: 4,
            sourceHeight: 1,
            width: 4,
            height: 4,
            fit: BoxFit.cover,
          ),
        ),
        4,
        4,
        Uint8List(1024),
        blitGray: (src, offset, pitch, area) {
          calls++;
          expect(
            [offset, pitch, area.x, area.y, area.w, area.h],
            [6, 16, 0, 0, 4, 4],
          );
          expect(src.sublist(offset, offset + 4), [2, 2, 3, 3]);
        },
      );
      addTearDown(tree.dispose);
      tree.draw(Uint8List(16));
      expect(calls, 1);
    },
  );

  test(
    'oversized images use clipped sampling and revised dimensions miss the cache',
    () {
      final data = Uint8List.fromList([1, 2, 3, 4]);
      Widget image(int w, int h, BoxFit fit) => Image.grayscale(
        data,
        sourceWidth: w,
        sourceHeight: h,
        width: 4,
        height: 4,
        fit: fit,
      );
      tree = InkTree(
        Host((s) => host = s, image(2, 2, BoxFit.fill)),
        4,
        4,
        Uint8List(1024),
        thumbnailBytes: 16,
      );
      addTearDown(tree.dispose);
      pixels = Uint8List(16);
      tree.draw(pixels);
      expect(pixels.take(4), [1, 1, 2, 2]);
      update(image(4, 1, BoxFit.fill));
      expect(pixels.take(4), [1, 2, 3, 4]);
      update(image(4, 1, BoxFit.cover));
      expect(pixels.take(4), [2, 2, 3, 3]);
      expect(
        tree.thumbnailStats,
        'thumbnails hits=0 misses=2 evictions=1 bytes=16',
      );
    },
  );

  test('image fits, crops, replaces buffers and clears old content', () {
    final raw = Uint8List.fromList([0, 50, 100, 150]);
    Widget image(BoxFit fit) => Image.grayscale(
      raw,
      sourceWidth: 4,
      sourceHeight: 1,
      width: 2,
      height: 1,
      fit: fit,
    );
    draw(image(BoxFit.cover), 2, 1);
    expect(pixels, [50, 100]);
    update(image(BoxFit.fill));
    expect(pixels, [0, 100]);
    update(
      Image.grayscale(
        Uint8List.fromList([17]),
        sourceWidth: 1,
        sourceHeight: 1,
      ),
    );
    expect(pixels, [17, 255]);
  });
  test('contained image leaves letterbox margins clear', () {
    draw(
      Image.grayscale(
        Uint8List.fromList([0, 50]),
        sourceWidth: 2,
        sourceHeight: 1,
        width: 4,
        height: 4,
      ),
      4,
      4,
    );
    expect(pixels, [
      255,
      255,
      255,
      255,
      0,
      0,
      50,
      50,
      0,
      0,
      50,
      50,
      255,
      255,
      255,
      255,
    ]);
  });
  test('PNG alpha blends onto paper and JPEG decodes to grayscale', () {
    final source = codec.Image(width: 2, height: 1, numChannels: 4);
    source.setPixelRgba(0, 0, 255, 0, 0, 255);
    source.setPixelRgba(1, 0, 0, 0, 0, 0);
    draw(Image.memory(codec.encodePng(source)), 2, 1);
    expect(pixels, [76, 255]);
    source.clear(codec.ColorRgb8(100, 100, 100));
    update(Image.memory(codec.encodeJpg(source, quality: 100)));
    expect(pixels.first, closeTo(100, 2));
  });
  test('invalid image uses fallback and recovers with new data', () {
    draw(
      Image.memory(
        Uint8List(3),
        width: 2,
        height: 1,
        errorBuilder: (_, error, stack) {
          expect(error, isA<FormatException>());
          return const Container(background: 70);
        },
      ),
      2,
      1,
    );
    expect(pixels, [70, 70]);
    update(Image.memory(codec.encodePng(codec.Image(width: 2, height: 1))));
    expect(pixels, [0, 0]);
  });
  test(
    'nested spans wrap as words across style boundaries, align and clip',
    () {
      draw(
        const RichText(
          maxLines: 2,
          lineSpacing: 2,
          textAlign: TextAlign.right,
          text: TextSpan(
            text: 'AA ',
            style: TextStyle(fontSize: 8, color: 32),
            children: [
              TextSpan(text: 'B'),
              TextSpan(text: 'C', style: TextStyle(fontSize: 16, color: 100)),
              TextSpan(text: '\nD'),
            ],
          ),
        ),
        32,
        40,
      );
      expect(pixels[15], 255);
      expect(pixels[16], 32);
      expect(pixels[10 * 32 + 8], 255);
      expect(pixels[18 * 32 + 8], 32);
      expect(pixels[10 * 32 + 16], 100);
      expect(pixels[28 * 32 + 24], 255);
    },
  );

  test(
    'a color-only span inherits its parent size and keeps explicit blank lines',
    () {
      draw(
        const RichText(
          text: TextSpan(
            style: TextStyle(fontSize: 8),
            text: 'A\n\n',
            children: [TextSpan(text: 'B', style: TextStyle(color: 88))],
          ),
        ),
        32,
        24,
      );
      expect(pixels.first, 0);
      expect(pixels[8 * 32], 255);
      expect(pixels[16 * 32], 88);
    },
  );

  test('scrolled image is clipped and reads the correct source rows', () {
    final scroll = ScrollController();
    final rows = Uint8List.fromList([10, 20, 30, 40]);
    draw(
      GridView.builder(
        controller: scroll,
        crossAxisCount: 1,
        mainAxisExtent: 4,
        itemCount: 2,
        itemBuilder: (_, i) =>
            Image.grayscale(rows, sourceWidth: 1, sourceHeight: 4),
      ),
      1,
      3,
    );
    scroll.jumpTo(3);
    tree.draw(pixels);
    expect(pixels, [40, 10, 20]);
  });
}
