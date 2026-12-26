import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:image/image.dart' as codec;

/// Packed 8-bit grayscale, with one byte per pixel in row-major order.
typedef GrayJpeg = ({int width, int height, Uint8List pixels, bool native});

const _maxPixels = 8000000;
final _turbo = _TurboJpeg.open();

/// Uses the bundled TurboJPEG decoder on Kindle, or Dart on other hosts.
///
/// [reusePixels] transfers an unused, writable buffer from a discarded image.
/// Do not pass pixels still displayed or referenced by another consumer.
/// A length mismatch allocates new storage. Always use the returned view.
GrayJpeg decodeJpegGrayscale(Uint8List bytes, {Uint8List? reusePixels}) {
  if (bytes.length < 2 || bytes[0] != 255 || bytes[1] != 216)
    throw const FormatException('Expected JPEG');
  final result = _turbo?.decode(bytes, reusePixels);
  if (result != null) return result;
  final decoder = codec.JpegDecoder();
  final info = decoder.startDecode(bytes);
  if (info == null ||
      info.width <= 0 ||
      info.height <= 0 ||
      info.width > _maxPixels ~/ info.height)
    throw const FormatException('Invalid JPEG or over 8 megapixels');
  final frame = decoder.decodeFrame(0);
  if (frame == null) throw const FormatException('Invalid JPEG data');
  final gray = _destination(frame.width * frame.height, reusePixels);
  int i = 0;
  for (final p in frame) {
    gray[i++] =
        (255 *
                (p.rNormalized * 0.299 +
                    p.gNormalized * 0.587 +
                    p.bNormalized * 0.114))
            .round()
            .clamp(0, 255);
  }
  return (
    width: frame.width,
    height: frame.height,
    pixels: gray,
    native: false,
  );
}

// Image identity is the thumbnail cache key. A fresh view prevents an old
// scaled thumbnail from being returned for new pixels in the same storage.
Uint8List _destination(int length, Uint8List? reuse) =>
    reuse != null && reuse.length == length
    ? Uint8List.sublistView(reuse)
    : Uint8List(length);

typedef _Handle = Pointer<Void>;
typedef _Header = Int32 Function(_Handle, Pointer<Uint8>, Size);
typedef _Read =
    Int32 Function(_Handle, Pointer<Uint8>, Size, Pointer<Uint8>, Int32, Int32);

// TurboJPEG 3.x C ABI. The pinned Kindle HF build exposes the versioned initializer.
class _TurboJpeg {
  static _TurboJpeg? open() {
    const override = String.fromEnvironment('INK_TURBOJPEG');
    if (override.isEmpty && Abi.current() != Abi.linuxArm) return null;
    try {
      return _TurboJpeg(
        DynamicLibrary.open(
          override.isEmpty ? 'libturbojpeg.so.0.5.0' : override,
        ),
      );
    } on ArgumentError {
      return null;
    }
  }

  _TurboJpeg(DynamicLibrary lib)
    : init = _initializer(lib),
      destroy = lib
          .lookupFunction<Void Function(_Handle), void Function(_Handle)>(
            'tj3Destroy',
          ),
      set = lib
          .lookupFunction<
            Int32 Function(_Handle, Int32, Int32),
            int Function(_Handle, int, int)
          >('tj3Set'),
      get = lib
          .lookupFunction<
            Int32 Function(_Handle, Int32),
            int Function(_Handle, int)
          >('tj3Get'),
      header = lib
          .lookupFunction<_Header, int Function(_Handle, Pointer<Uint8>, int)>(
            'tj3DecompressHeader',
          ),
      read = lib
          .lookupFunction<
            _Read,
            int Function(_Handle, Pointer<Uint8>, int, Pointer<Uint8>, int, int)
          >('tj3Decompress8');

  static _Handle Function() _initializer(DynamicLibrary lib) {
    const decompress = 1;
    if (lib.providesSymbol('tj3Init')) {
      final init = lib
          .lookupFunction<_Handle Function(Int32), _Handle Function(int)>(
            'tj3Init',
          );
      return () => init(decompress);
    }
    final init = lib
        .lookupFunction<
          _Handle Function(Int32, Int32),
          _Handle Function(int, int)
        >('tj3InitVersion');
    return () => init(decompress, 3002000);
  }

  final _Handle Function() init;
  final void Function(_Handle) destroy;
  final int Function(_Handle, int, int) set;
  final int Function(_Handle, int) get;
  final int Function(_Handle, Pointer<Uint8>, int) header;
  final int Function(_Handle, Pointer<Uint8>, int, Pointer<Uint8>, int, int)
  read;

  GrayJpeg? decode(Uint8List bytes, Uint8List? reusePixels) => using((arena) {
    const widthParam = 5,
        heightParam = 6,
        precision = 7,
        colorSpace = 8,
        scanLimit = 13,
        maxMemory = 23,
        maxPixels = 24,
        grayFormat = 6;
    final handle = init();
    if (handle == nullptr) throw StateError('TurboJPEG initialization failed');
    arena.onReleaseAll(() => destroy(handle));
    if (set(handle, maxPixels, _maxPixels) != 0 ||
        set(handle, maxMemory, 32) != 0 ||
        set(handle, scanLimit, 100) != 0)
      throw StateError('TurboJPEG limits unavailable');
    final input = arena<Uint8>(bytes.length);
    input.asTypedList(bytes.length).setAll(0, bytes);
    if (header(handle, input, bytes.length) != 0)
      throw const FormatException('Invalid JPEG header');
    final width = get(handle, widthParam), height = get(handle, heightParam);
    if (width <= 0 || height <= 0 || width > _maxPixels ~/ height)
      throw const FormatException('Invalid JPEG or over 8 megapixels');
    // CMYK, YCCK and high-precision streams need a different conversion.
    if (get(handle, precision) != 8 || get(handle, colorSpace) > 2) return null;
    // The Dart codec applies EXIF rotation and mirroring. TurboJPEG returns
    // stored scanlines. Check only marker segments before compressed data.
    if (_needsOrientation(bytes)) return null;
    final length = width * height;
    final output = arena<Uint8>(length);
    if (read(handle, input, bytes.length, output, width, grayFormat) != 0)
      throw const FormatException('Invalid JPEG data');
    final pixels = _destination(length, reusePixels)
      ..setAll(0, output.asTypedList(length));
    return (width: width, height: height, pixels: pixels, native: true);
  });
}

bool _needsOrientation(Uint8List bytes) {
  int pos = 2;
  while (pos + 3 < bytes.length && bytes[pos] == 0xff) {
    while (pos < bytes.length && bytes[pos] == 0xff) {
      pos++;
    }
    if (pos + 2 >= bytes.length) break;
    final marker = bytes[pos++];
    if (marker == 0xda || marker == 0xd9) break;
    if (marker == 0xe1) {
      final orientation = codec.decodeJpgExif(bytes)?.imageIfd.orientation;
      return orientation != null && orientation > 1;
    }
    final size = (bytes[pos] << 8) | bytes[pos + 1];
    if (size < 2) break;
    pos += size;
  }
  return false;
}
