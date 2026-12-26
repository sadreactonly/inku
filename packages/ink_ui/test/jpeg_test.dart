import 'dart:typed_data';
import 'package:image/image.dart' as codec;
import 'package:ink_ui/ink.dart';
import 'package:test/test.dart';

void main() {
  test('decoder reuses exact-size storage with a fresh cache identity', () {
    final previous = Uint8List(66)..fillRange(0, 66, 34);
    final slice = Uint8List.sublistView(previous, 1, 65);
    final bytes = codec.encodeJpg(
      codec.Image(width: 8, height: 8)..clear(codec.ColorRgb8(150, 150, 150)),
    );
    final jpeg = decodeJpegGrayscale(bytes, reusePixels: slice);
    expect(identical(jpeg.pixels, slice), isFalse);
    expect(slice, everyElement(closeTo(150, 2)));
    expect([previous.first, previous.last], [34, 34]);
    previous.fillRange(0, 66, 11);
    final other = decodeJpegGrayscale(bytes, reusePixels: previous);
    expect(previous, everyElement(11));
    expect(other.pixels, everyElement(closeTo(150, 2)));
  });
  test('JPEG converts color to packed grayscale and owns its output', () {
    final red = codec.Image(width: 17, height: 9)
      ..clear(codec.ColorRgb8(255, 0, 0));
    final data = codec.encodeJpg(red, quality: 100);
    final result = decodeJpegGrayscale(data);
    if (const String.fromEnvironment('INK_TURBOJPEG').isNotEmpty)
      expect(result.native, isTrue);
    data.fillRange(0, data.length, 0);
    expect((result.width, result.height), (17, 9));
    expect(result.pixels, hasLength(153));
    expect(result.pixels, everyElement(closeTo(76, 2)));
  });
  test('JPEG orientation is applied once', () {
    final source = codec.Image(width: 16, height: 8);
    source.exif.imageIfd.orientation = 6;
    final jpeg = codec.encodeJpg(source);
    final result = decodeJpegGrayscale(jpeg);
    expect((result.width, result.height), (8, 16));
  });
  test('bad headers and oversized JPEG dimensions are rejected', () {
    for (final data in [
      Uint8List(0),
      Uint8List.fromList([255, 216, 255, 217]),
    ]) {
      expect(() => decodeJpegGrayscale(data), throwsFormatException);
    }
    final data = codec.encodeJpg(codec.Image(width: 8, height: 8));
    final sof = List.generate(
      data.length - 1,
      (i) => i,
    ).firstWhere((i) => data[i] == 255 && data[i + 1] == 192);
    data.setRange(sof + 5, sof + 9, [0x10, 0, 0x10, 0]);
    expect(() => decodeJpegGrayscale(data), throwsFormatException);
  });
}
