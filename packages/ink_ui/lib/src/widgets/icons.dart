part of '../framework.dart';

/// Original monochrome symbols. Each row is a 16-bit scanline, MSB first.
enum IconData {
  // dart format off
  add([
    0x0000, 0x0000, 0x0180, 0x0180, 0x0180, 0x0180, 0x0180, 0x3ffc,
    0x3ffc, 0x0180, 0x0180, 0x0180, 0x0180, 0x0180, 0x0000, 0x0000,
  ]),
  remove([
    0x0000, 0x0000, 0x0000, 0x0000, 0x0000, 0x0000, 0x0000, 0x3ffc,
    0x3ffc, 0x0000, 0x0000, 0x0000, 0x0000, 0x0000, 0x0000, 0x0000,
  ]),
  close([
    0x0000, 0x0000, 0x300c, 0x1818, 0x0c30, 0x0660, 0x03c0, 0x0180,
    0x0180, 0x03c0, 0x0660, 0x0c30, 0x1818, 0x300c, 0x0000, 0x0000,
  ]),
  menu([
    0x0000, 0x0000, 0x7ffe, 0x7ffe, 0x0000, 0x0000, 0x0000, 0x7ffe,
    0x7ffe, 0x0000, 0x0000, 0x0000, 0x7ffe, 0x7ffe, 0x0000, 0x0000,
  ]),
  check([
    0x0000, 0x0000, 0x0000, 0x0006, 0x000c, 0x0018, 0x0030, 0x4060,
    0x20c0, 0x1180, 0x0b00, 0x0600, 0x0400, 0x0000, 0x0000, 0x0000,
  ]),
  chevronLeft([
    0x0000, 0x0000, 0x0060, 0x00c0, 0x0180, 0x0300, 0x0600, 0x0c00,
    0x0c00, 0x0600, 0x0300, 0x0180, 0x00c0, 0x0060, 0x0000, 0x0000,
  ]),
  chevronRight([
    0x0000, 0x0000, 0x0600, 0x0300, 0x0180, 0x00c0, 0x0060, 0x0030,
    0x0030, 0x0060, 0x00c0, 0x0180, 0x0300, 0x0600, 0x0000, 0x0000,
  ]),
  arrowBack([
    0x0000, 0x0000, 0x0180, 0x0300, 0x0600, 0x0c00, 0x1800, 0x3ffe,
    0x3ffe, 0x1800, 0x0c00, 0x0600, 0x0300, 0x0180, 0x0000, 0x0000,
  ]),
  arrowForward([
    0x0000, 0x0000, 0x0180, 0x00c0, 0x0060, 0x0030, 0x0018, 0x7ffc,
    0x7ffc, 0x0018, 0x0030, 0x0060, 0x00c0, 0x0180, 0x0000, 0x0000,
  ]),
  bookmark([
    0x0000, 0x1ff8, 0x1ff8, 0x1ff8, 0x1ff8, 0x1ff8, 0x1ff8, 0x1ff8,
    0x1ff8, 0x1ff8, 0x1ff8, 0x1e78, 0x1c38, 0x1818, 0x1008, 0x0000,
  ]),
  bookmarkBorder([
    0x0000, 0x1ff8, 0x1ff8, 0x1818, 0x1818, 0x1818, 0x1818, 0x1818,
    0x1818, 0x1818, 0x1998, 0x1bd8, 0x1e78, 0x1c38, 0x1818, 0x0000,
  ]),
  search([
    0x0000, 0x0f00, 0x1f80, 0x30c0, 0x6060, 0x6060, 0x6060, 0x6060,
    0x30c0, 0x1fe0, 0x0f70, 0x0038, 0x001c, 0x000e, 0x0006, 0x0000,
  ]);

  // dart format on
  const IconData(this._rows);
  final List<int> _rows;

  void _paint(_Canvas canvas, int x, int y, int size, int color) {
    if (size == 0) return;
    for (int row = 0; row < 16; row++) {
      final bits = _rows[row];
      if (bits == 0) continue;
      final top = row * size ~/ 16;
      final bottom = max(top + 1, (row + 1) * size ~/ 16);
      int start = -1;
      for (int col = 0; col <= 16; col++) {
        if (col < 16 && bits & (0x8000 >> col) != 0) {
          if (start < 0) start = col;
        } else if (start >= 0) {
          final left = start * size ~/ 16;
          final right = max(left + 1, col * size ~/ 16);
          canvas.fill(x + left, y + top, right - left, bottom - top, color);
          start = -1;
        }
      }
    }
  }
}

abstract final class Icons {
  static const add = IconData.add,
      remove = IconData.remove,
      close = IconData.close,
      menu = IconData.menu,
      check = IconData.check,
      search = IconData.search,
      bookmark = IconData.bookmark,
      bookmarkBorder = IconData.bookmarkBorder,
      chevronLeft = IconData.chevronLeft,
      chevronRight = IconData.chevronRight,
      arrowBack = IconData.arrowBack,
      arrowForward = IconData.arrowForward;
}

class IconThemeData {
  const IconThemeData({this.size = 48, this.color})
    : assert(size > 0),
      assert(color == null || color >= 0 && color <= 255);
  final int size;
  final int? color;
}

class IconTheme extends InheritedWidget {
  const IconTheme({required this.data, required super.child, super.key});
  final IconThemeData data;
  static IconThemeData of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<IconTheme>()?.data ??
      const IconThemeData();
}

class Icon extends Widget {
  const Icon(this.icon, {this.size, this.color, super.key})
    : assert(size == null || size > 0),
      assert(color == null || color >= 0 && color <= 255);
  final IconData icon;
  final int? size, color;
}

class IconButton extends StatelessWidget {
  const IconButton({
    required this.icon,
    required this.onPressed,
    this.iconSize,
    this.color,
    this.disabledColor = 128,
    super.key,
  });
  final Widget icon;
  final void Function()? onPressed;
  final int? iconSize, color;
  final int disabledColor;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final size = iconSize ?? theme.size;
    final extent = max(96, size + 32);
    return GestureDetector(
      onTap: onPressed,
      child: IgnorePointer(
        child: SizedBox(
          width: extent,
          height: extent,
          child: Center(
            child: IconTheme(
              data: IconThemeData(
                size: size,
                color: onPressed == null ? disabledColor : color ?? theme.color,
              ),
              child: icon,
            ),
          ),
        ),
      ),
    );
  }
}
