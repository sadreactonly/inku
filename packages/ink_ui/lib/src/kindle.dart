import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'framework.dart' hide Size;
import 'profile.dart';

// The native bridge validates this Paperwhite's Y8 dimensions and stride.
const width = 1272;
const height = 1696;
const screen = (x: 0, y: 0, w: width, h: height);

typedef NativeRefresh = Int32 Function(Int32, Int32, Int32, Int32);
typedef Refresh = int Function(int, int, int, int);
typedef _NativeFontLine =
    Pointer<Uint8> Function(
      Pointer<Uint32>,
      Size,
      Int32,
      Int32,
      Int32,
      Pointer<Int32>,
    );
typedef _FontLine =
    Pointer<Uint8> Function(
      Pointer<Uint32>,
      int,
      int,
      int,
      int,
      Pointer<Int32>,
    );

// Layout and the line cache may independently retain a mask. Keep the native
// allocation alive through the last blit, even after cache eviction.
final class _NativeMask extends TextMask implements Finalizable {
  _NativeMask(
    int w,
    int h,
    this.pointer,
    NativeFinalizer release,
    this.planBytes,
    this.back,
    int baseline,
  ) : super(
        w,
        h,
        planBytes > 0 ? _empty : pointer.asTypedList(w * h),
        baseline: baseline > 0 ? baseline : null,
      ) {
    release.attach(
      this,
      pointer.cast(),
      externalSize: planBytes > 0 ? planBytes : w * h,
    );
  }
  static final _empty = Uint8List(0);
  final int planBytes;
  final _BackBuffer? back;
  @override
  Uint8List readAlpha() {
    if (planBytes == 0) return alpha;
    final dst = calloc<Uint8>(width * height);
    try {
      if (back!._plan!(dst, pointer, width, 0, width, height, 255) == 0)
        throw StateError('Cannot render transformed text');
      return Uint8List.fromList(dst.asTypedList(width * height));
    } finally {
      calloc.free(dst);
    }
  }

  final Pointer<Uint8> pointer;
}

class _SystemTypeface {
  _SystemTypeface(DynamicLibrary library, this.back)
    : _finalizer = library.providesSymbol('ink_blit')
          ? NativeFinalizer(library.lookup('ink_font_free'))
          : null,
      _measure = library.providesSymbol('ink_font_width')
          ? library.lookupFunction<
              Int32 Function(Pointer<Uint32>, Size, Int32),
              int Function(Pointer<Uint32>, int, int)
            >('ink_font_width')
          : null,
      _load = library.lookupFunction<Int32 Function(), int Function()>(
        'ink_font_open',
      ),
      _render = library.lookupFunction<_NativeFontLine, _FontLine>(
        library.providesSymbol('ink_blit') &&
                library.providesSymbol('ink_font_plan') &&
                library.providesSymbol('ink_blit_plan')
            ? (library.providesSymbol('ink_font_plan_with_baseline')
                  ? 'ink_font_plan_with_baseline'
                  : 'ink_font_plan')
            : 'ink_font_line',
      ),
      _release = library
          .lookupFunction<
            Void Function(Pointer<Uint8>),
            void Function(Pointer<Uint8>)
          >('ink_font_free'),
      close = library.lookupFunction<Void Function(), void Function()>(
        'ink_font_close',
      );

  final _BackBuffer? back;
  final NativeFinalizer? _finalizer;
  final int Function() _load;
  final _FontLine _render;
  final int Function(Pointer<Uint32>, int, int)? _measure;

  int? measure(String text, int size) {
    final measure = _measure;
    if (measure == null) return null;
    final runes = text.runes.toList();
    final input = calloc<Uint32>(runes.length);
    try {
      input.asTypedList(runes.length).setAll(0, runes);
      final width = measure(input, runes.length, size);
      return width < 0 ? null : width;
    } finally {
      calloc.free(input);
    }
  }

  final void Function(Pointer<Uint8>) _release;
  final void Function() close;
  final _cache = <(String, int, int, int), TextMask?>{};

  static _SystemTypeface? open(DynamicLibrary library, _BackBuffer? back) {
    try {
      final face = _SystemTypeface(library, back);
      return face._load() != 0 ? face : null;
    } on ArgumentError {
      // Older builds of the native bridge only provide the bitmap face.
      return null;
    }
  }

  TextMask? rasterize(String text, int size, int width, int height) {
    final key = (text, size, width, height);
    if (_cache.containsKey(key)) return _cache[key];
    final runes = text.runes.toList();
    final input = calloc<Uint32>(runes.length);
    final dimensions = calloc<Int32>(4);
    try {
      input.asTypedList(runes.length).setAll(0, runes);
      final mask = _render(
        input,
        runes.length,
        size,
        width,
        height,
        dimensions,
      );
      TextMask? result;
      if (mask != nullptr) {
        final w = dimensions[0], h = dimensions[1];
        final release = _finalizer;
        if (release != null) {
          result = _NativeMask(
            w,
            h,
            mask,
            release,
            dimensions[2],
            back,
            dimensions[3],
          );
        } else
          try {
            result = TextMask(
              w,
              h,
              Uint8List.fromList(mask.asTypedList(w * h)),
            );
          } finally {
            _release(mask);
          }
      }
      if (result == null ||
          (result is _NativeMask && result.planBytes > 0
                  ? result.planBytes
                  : result.alpha.length) <=
              65536) {
        if (_cache.length == 32) _cache.remove(_cache.keys.first);
        _cache[key] = result;
      }
      return result;
    } finally {
      calloc.free(dimensions);
      calloc.free(input);
    }
  }
}

ScaleGray? _nativeScaler(DynamicLibrary lib) {
  if (!lib.providesSymbol('ink_scale_gray')) return null;
  final scale = lib
      .lookupFunction<
        Void Function(
          Pointer<Uint8>,
          Pointer<Uint8>,
          Int32,
          Int32,
          Int32,
          Int32,
        ),
        void Function(Pointer<Uint8>, Pointer<Uint8>, int, int, int, int)
      >('ink_scale_gray', isLeaf: true);
  return (src, dst, sw, sh, dw, dh) {
    final input = malloc<Uint8>(src.length + dst.length);
    try {
      final output = input + src.length;
      input.asTypedList(src.length).setAll(0, src);
      scale(input, output, sw, sh, dw, dh);
      dst.setAll(0, output.asTypedList(dst.length));
    } finally {
      malloc.free(input);
    }
  };
}

class _BackBuffer {
  _BackBuffer(DynamicLibrary lib)
    : _plan = lib.providesSymbol('ink_blit_plan')
          ? lib.lookupFunction<
              Int32 Function(
                Pointer<Uint8>,
                Pointer<Uint8>,
                Int32,
                Int32,
                Int32,
                Int32,
                Int32,
              ),
              int Function(
                Pointer<Uint8>,
                Pointer<Uint8>,
                int,
                int,
                int,
                int,
                int,
              )
            >('ink_blit_plan')
          : null,
      _blit = lib
          .lookupFunction<
            Void Function(
              Pointer<Uint8>,
              Pointer<Uint8>,
              Int32,
              Int32,
              Int32,
              Int32,
              Int32,
            ),
            void Function(
              Pointer<Uint8>,
              Pointer<Uint8>,
              int,
              int,
              int,
              int,
              int,
            )
          >('ink_blit', isLeaf: true),
      _copy = lib
          .lookupFunction<
            Void Function(Pointer<Uint8>, Pointer<Uint8>, Int32, Int32, Int32),
            void Function(Pointer<Uint8>, Pointer<Uint8>, int, int, int)
          >('ink_copy_region', isLeaf: true),
      _clear = lib.providesSymbol('ink_clear_region')
          ? lib.lookupFunction<
              Void Function(Pointer<Uint8>, Int32, Int32, Int32, Int32),
              void Function(Pointer<Uint8>, int, int, int, int)
            >('ink_clear_region', isLeaf: true)
          : null,
      data = calloc<Uint8>(width * height);

  final Pointer<Uint8> data;
  final void Function(Pointer<Uint8>, int, int, int, int)? _clear;

  Pointer<Uint8> _scratch = nullptr;
  int _capacity = 0;
  BlitGray? imageBlitter(DynamicLibrary lib) {
    if (!lib.providesSymbol('ink_copy_gray')) return null;
    final copy = lib
        .lookupFunction<
          Void Function(
            Pointer<Uint8>,
            Pointer<Uint8>,
            Int32,
            Int32,
            Int32,
            Int32,
          ),
          void Function(Pointer<Uint8>, Pointer<Uint8>, int, int, int, int)
        >('ink_copy_gray', isLeaf: true);
    return (pixels, offset, pitch, area) {
      // Stage only the rows intersecting this refresh. The thumbnail budget
      // bounds scratch capacity. Reuse it for all subsequent smaller images.
      final n = (area.h - 1) * pitch + area.w;
      if (n > _capacity) {
        final next = malloc<Uint8>(n);
        if (_scratch != nullptr) malloc.free(_scratch);
        _scratch = next;
        _capacity = n;
      }
      _scratch.asTypedList(n).setRange(0, n, pixels, offset);
      copy(
        data + area.y * width + area.x,
        _scratch,
        width,
        pitch,
        area.w,
        area.h,
      );
    };
  }

  void dispose() {
    if (_scratch != nullptr) malloc.free(_scratch);
    calloc.free(data);
  }

  void clear(Rect box, int gray) {
    _clear!(data + box.y * width + box.x, width, box.w, box.h, gray);
  }

  final void Function(Pointer<Uint8>, Pointer<Uint8>, int, int, int, int, int)
  _blit;
  final int Function(Pointer<Uint8>, Pointer<Uint8>, int, int, int, int, int)?
  _plan;
  final void Function(Pointer<Uint8>, Pointer<Uint8>, int, int, int) _copy;

  void draw(TextMask mask, int offset, int source, int w, int h, int ink) {
    final alpha = (mask as _NativeMask).pointer;
    if (mask.planBytes > 0) {
      if (_plan!(data + offset, alpha, width, source, w, h, ink) == 0) {
        throw StateError('Cannot render native text');
      }
      return;
    }
    _blit(data + offset, alpha + source, width, mask.width, w, h, ink);
  }

  void present(Pointer<Uint8> display, Rect box) {
    final offset = box.y * width + box.x;
    _copy(display + offset, data + offset, width, box.w, box.h);
  }
}

typedef _InputCallback = NativeFunction<Void Function()>;

class _InputWatch {
  _InputWatch(DynamicLibrary lib)
    : _arm = lib.lookupFunction<Int32 Function(), int Function()>(
        'ink_watch_arm',
      ),
      _stop = lib.lookupFunction<Void Function(), void Function()>(
        'ink_watch_stop',
      ) {
    final start = lib
        .lookupFunction<
          Int32 Function(Pointer<_InputCallback>),
          int Function(Pointer<_InputCallback>)
        >('ink_watch_start');
    _callback = NativeCallable<Void Function()>.listener(_ready);
    if (start(_callback.nativeFunction) != 0) {
      _callback.close();
      throw StateError('Cannot start input watcher');
    }
  }

  final int Function() _arm;
  final void Function() _stop;
  late final NativeCallable<Void Function()> _callback;
  void Function()? _pending;

  void _ready() {
    final notify = _pending;
    _pending = null;
    notify?.call();
  }

  void arm(void Function() notify) {
    _pending = notify;
    if (_arm() != 0) throw StateError('Cannot wait for input');
  }

  void close() {
    _pending = null;
    _stop();
    _callback.close();
  }
}

// The Mac launcher selects its display bridge at compile time. Kindle AOT
// builds keep the local library and use the same rendering and input loop.
Future<void> runApp(Widget root) async {
  final lib = DynamicLibrary.open(
    const String.fromEnvironment('INK_BRIDGE', defaultValue: './libink.so'),
  );
  final start = lib
      .lookupFunction<Pointer<Uint8> Function(), Pointer<Uint8> Function()>(
        'ink_start',
      );
  final font = lib
      .lookupFunction<Pointer<Uint8> Function(), Pointer<Uint8> Function()>(
        'ink_font',
      );
  final polling = lib.providesSymbol('ink_poll_tap');
  final tap = lib.lookupFunction<Int32 Function(), int Function()>(
    polling ? 'ink_poll_tap' : 'ink_tap',
  );
  final refresh = lib.lookupFunction<NativeRefresh, Refresh>('ink_refresh');
  final close = lib.lookupFunction<Void Function(), void Function()>(
    'ink_close',
  );

  final profile = const bool.fromEnvironment('INK_PROFILE')
      ? InkProfile(
          cpuMicros: lib.lookupFunction<Int64 Function(), int Function()>(
            'ink_cpu_us',
          ),
          waitForPanel: const bool.fromEnvironment('INK_PROFILE_PANEL')
              ? lib.lookupFunction<Int32 Function(), int Function()>(
                  'ink_wait_panel',
                )
              : null,
        )
      : null;
  final buffer = start();
  _BackBuffer? back;
  void present(Rect box) {
    back?.present(buffer, box);
    if (refresh(box.x, box.y, box.w, box.h) < 0) {
      throw StateError('FBInk refresh failed');
    }
  }

  if (buffer == nullptr) throw StateError('Display or touchscreen unavailable');
  _SystemTypeface? typeface;
  try {
    if (lib.providesSymbol('ink_blit')) {
      back = _BackBuffer(lib);
      print('Ink UI: native compositing');
    }
    final pixels = (back?.data ?? buffer).asTypedList(width * height);
    typeface = _SystemTypeface.open(lib, back);
    const legacy = bool.fromEnvironment('INK_LEGACY_IMAGES');
    final scaler = legacy ? null : _nativeScaler(lib);
    if (scaler != null) print('Ink UI: native image scaling');
    final tree = InkTree(
      root,
      width,
      height,
      font().asTypedList(128 * 8),
      rasterizeText: typeface?.rasterize,
      measureText: typeface?.measure,
      blitMask: back?.draw,
      blitGray: back?.imageBlitter(lib),
      scaleGray: scaler,
      thumbnailBytes: legacy ? 0 : 1024 * 1024,
      clearRegion: back?._clear == null ? null : back!.clear,
    );
    try {
      final restore = _saveScreen(lib, buffer, back, pixels);
      try {
        print('Ink UI: incremental rendering');
        final watch = polling && lib.providesSymbol('ink_watch_start')
            ? _InputWatch(lib)
            : null;
        try {
          if (watch != null) print('Ink UI: event-driven input');
          await runInputLoop(
            tree,
            pixels,
            tap,
            present,
            profile: profile,
            polling: polling,
            arm: watch?.arm,
          );
        } finally {
          watch?.close();
          profile?.finish();
        }
      } finally {
        restore();
        present(screen);
      }
    } finally {
      if (profile != null || const bool.fromEnvironment("EPUB_BENCH"))
        print(tree.thumbnailStats);
      tree.dispose();
    }
  } finally {
    back?.dispose();
    typeface?.close();
    close();
  }
}

/// Runs the display bridge. Older benchmark adapters supply blocking taps.
Future<void> runInputLoop(
  InkTree tree,
  Uint8List pixels,
  int Function() tap,
  void Function(Rect) present, {
  InkProfile? profile,
  required bool polling,
  void Function(void Function())? arm,
}) async {
  var armed = false;
  void ready() {
    armed = false;
    tree.wake();
  }

  while (!tree.closed) {
    final region = tree.draw(pixels, profile: profile);
    if (region != null) {
      final painted = profile?.now;
      present(region);
      if (profile != null) profile.submitted(painted!, region.w * region.h);
    } else {
      profile?.noFrame();
    }
    if (tree.closed) break;
    // Animation and timer updates can redraw without rearming the input fd.
    if (armed) {
      await tree.waitForEvent();
      continue;
    }
    final point = tap();
    if (polling && point == -3) {
      if (arm == null) {
        // Compatibility with earlier nonblocking bridges.
        await Future<void>.delayed(const Duration(milliseconds: 32));
      } else {
        armed = true;
        arm(ready);
        if (armed) await tree.waitForEvent();
      }
      continue;
    }
    if (point == -1) break;
    if (point < 0) throw StateError('Touch stream interrupted');
    profile?.tap();
    tree.tap(point % tree.width, point ~/ tree.width);
    // A busy input queue must still let timers and pending closes run.
    if (polling && !tree.closed) await Future<void>.delayed(Duration.zero);
  }
}

void Function() _saveScreen(
  DynamicLibrary lib,
  Pointer<Uint8> display,
  _BackBuffer? back,
  Uint8List pixels,
) {
  final size = pixels.length;
  if (back != null &&
      lib.providesSymbol('ink_save_screen') &&
      lib.providesSymbol('ink_restore_screen')) {
    final save = lib
        .lookupFunction<
          Pointer<Uint8> Function(Pointer<Uint8>, Pointer<Uint8>, Int32),
          Pointer<Uint8> Function(Pointer<Uint8>, Pointer<Uint8>, int)
        >('ink_save_screen');
    final restore = lib
        .lookupFunction<
          Void Function(Pointer<Uint8>, Pointer<Uint8>, Int32),
          void Function(Pointer<Uint8>, Pointer<Uint8>, int)
        >('ink_restore_screen');
    final saved = save(display, back.data, size);
    if (saved != nullptr) return () => restore(saved, back.data, size);
  }
  final original = Uint8List.fromList(display.asTypedList(size));
  return () => pixels.setAll(0, original);
}
