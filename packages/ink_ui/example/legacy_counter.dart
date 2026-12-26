import 'dart:ffi';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

const width = 1272;
const height = 1696;

class Box {
  const Box(this.x, this.y, this.w, this.h);
  final int x, y, w, h;

  bool contains(int px, int py) =>
      px >= x && px < x + w && py >= y && py < y + h;
}

const screen = Box(0, 0, width, height);
const number = Box(64, 480, 1144, 256);

enum Button {
  close(Box(904, 48, 304, 144), 'Close'),
  minus(Box(164, 856, 440, 224), '-'),
  plus(Box(668, 856, 440, 224), '+'),
  reset(Box(164, 1144, 944, 164), 'Reset');

  const Button(this.box, this.label);
  final Box box;
  final String label;
}

class Counter {
  int value = 0;
  bool closed = false;

  void tap(int x, int y) {
    for (final button in Button.values) {
      if (!button.box.contains(x, y)) continue;
      switch (button) {
        case Button.close:
          closed = true;
        case Button.minus:
          value--;
        case Button.plus:
          value++;
        case Button.reset:
          value = 0;
      }
      return;
    }
  }
}

class Canvas {
  Canvas(this.pixels, this.font);
  final Uint8List pixels, font;

  void fill(Box box, int gray) {
    for (var y = box.y; y < box.y + box.h; y++) {
      final start = y * width + box.x;
      pixels.fillRange(start, start + box.w, gray);
    }
  }

  void text(Box box, String label, int scale, {int gray = 0}) {
    final size = min(scale, box.w ~/ (8 * label.length));
    var left = box.x + (box.w - label.length * 8 * size) ~/ 2;
    final top = box.y + (box.h - 8 * size) ~/ 2;
    for (final code in label.codeUnits) {
      for (var row = 0; row < 8; row++) {
        final bits = font[code * 8 + row];
        for (var col = 0; col < 8; col++) {
          if ((bits & (1 << col)) != 0) {
            fill(Box(left + col * size, top + row * size, size, size), gray);
          }
        }
      }
      left += 8 * size;
    }
  }

  void drawValue(int value) {
    fill(number, 255);
    text(number, value.toString(), 26);
  }

  void drawScreen() {
    fill(screen, 255);
    text(const Box(64, 48, 168, 144), 'Ink', 7);
    fill(const Box(64, 236, 1144, 4), 0);
    text(const Box(0, 314, width, 120), 'Counter', 7);
    drawValue(0);
    for (final button in Button.values) {
      final box = button.box;
      fill(box, 0);
      if (button == Button.plus) {
        text(box, button.label, 14, gray: 255);
      } else {
        fill(Box(box.x + 5, box.y + 5, box.w - 10, box.h - 10), 255);
        text(box, button.label, button == Button.minus ? 14 : 6);
      }
    }
    text(const Box(0, 1460, width, 80), 'Hold anywhere to exit', 4);
  }
}

typedef NativeRefresh = Int32 Function(Int32, Int32, Int32, Int32);
typedef Refresh = int Function(int, int, int, int);

void main() {
  final lib = DynamicLibrary.open('./libink.so');
  final start = lib
      .lookupFunction<Pointer<Uint8> Function(), Pointer<Uint8> Function()>(
        'ink_start',
      );
  final font = lib
      .lookupFunction<Pointer<Uint8> Function(), Pointer<Uint8> Function()>(
        'ink_font',
      );
  final tap = lib.lookupFunction<Int32 Function(), int Function()>('ink_tap');
  final refresh = lib.lookupFunction<NativeRefresh, Refresh>('ink_refresh');
  final close = lib.lookupFunction<Void Function(), void Function()>(
    'ink_close',
  );

  void present(Box box) {
    if (refresh(box.x, box.y, box.w, box.h) < 0) {
      throw StateError('FBInk refresh failed');
    }
  }

  final buffer = start();
  if (buffer == nullptr) throw StateError('Display or touchscreen unavailable');
  try {
    final pixels = buffer.asTypedList(width * height);
    final original = Uint8List.fromList(pixels);
    final canvas = Canvas(pixels, font().asTypedList(128 * 8));
    final counter = Counter();
    try {
      canvas.drawScreen();
      present(screen);
      stderr.writeln('Ink Counter ready');
      while (!counter.closed) {
        final point = tap();
        if (point == -1) break;
        if (point < 0) throw StateError('Touch stream interrupted');
        final x = point % width;
        final y = point ~/ width;
        final previous = counter.value;
        counter.tap(x, y);
        stderr.writeln('Tap ($x, $y), value ${counter.value}');
        if (counter.value != previous) {
          canvas.drawValue(counter.value);
          present(number);
        }
      }
    } finally {
      pixels.setAll(0, original);
      present(screen);
    }
  } finally {
    close();
  }
  stderr.writeln('Ink Counter closed');
}
