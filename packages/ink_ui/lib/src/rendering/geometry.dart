part of '../framework.dart';

typedef _Insets = ({int left, int top, int right, int bottom});

abstract class _Value {
  const _Value();
  Object get _value;

  @override
  bool operator ==(Object other) =>
      other is _Value &&
      other.runtimeType == runtimeType &&
      other._value == _value;

  @override
  int get hashCode => Object.hash(runtimeType, _value);
}

int _nonNegative(int value, String name) =>
    RangeError.checkNotNegative(value, name);

final class Size extends _Value {
  Size(int width, int height)
    : width = _nonNegative(width, 'width'),
      height = _nonNegative(height, 'height');

  final int width, height;

  @override
  Object get _value => (width, height);
}

final class Offset extends _Value {
  const Offset(this.dx, this.dy);
  final int dx, dy;

  @override
  Object get _value => (dx, dy);
}

final class EdgeInsets extends _Value {
  EdgeInsets.all(int value)
    : this.only(left: value, top: value, right: value, bottom: value);

  EdgeInsets.symmetric({int horizontal = 0, int vertical = 0})
    : this.only(
        left: horizontal,
        right: horizontal,
        top: vertical,
        bottom: vertical,
      );

  EdgeInsets.only({int left = 0, int top = 0, int right = 0, int bottom = 0})
    : left = _nonNegative(left, 'left'),
      top = _nonNegative(top, 'top'),
      right = _nonNegative(right, 'right'),
      bottom = _nonNegative(bottom, 'bottom');

  final int left, top, right, bottom;
  int get horizontal => left + right;
  int get vertical => top + bottom;

  @override
  _Insets get _value => (left: left, top: top, right: right, bottom: bottom);
}

final class Alignment extends _Value {
  const Alignment._(this.x, this.y);
  final int x, y;

  static const topLeft = Alignment._(-1, -1);
  static const topCenter = Alignment._(0, -1);
  static const topRight = Alignment._(1, -1);
  static const centerLeft = Alignment._(-1, 0);
  static const center = Alignment._(0, 0);
  static const centerRight = Alignment._(1, 0);
  static const bottomLeft = Alignment._(-1, 1);
  static const bottomCenter = Alignment._(0, 1);
  static const bottomRight = Alignment._(1, 1);

  Offset _position(int freeWidth, int freeHeight) =>
      Offset((x + 1) * freeWidth ~/ 2, (y + 1) * freeHeight ~/ 2);

  @override
  Object get _value => (x, y);
}

final class BoxConstraints extends _Value {
  BoxConstraints({
    this.minWidth = 0,
    required this.maxWidth,
    this.minHeight = 0,
    required this.maxHeight,
  }) {
    _nonNegative(minWidth, 'minWidth');
    _nonNegative(minHeight, 'minHeight');
    if (maxWidth < minWidth || maxHeight < minHeight) {
      throw ArgumentError('Maximum dimensions must be at least the minimum');
    }
  }

  BoxConstraints.tight(Size size)
    : this(
        minWidth: size.width,
        maxWidth: size.width,
        minHeight: size.height,
        maxHeight: size.height,
      );

  BoxConstraints.loose(Size size)
    : this(maxWidth: size.width, maxHeight: size.height);

  final int minWidth, maxWidth, minHeight, maxHeight;

  Size constrain(Size size) => Size(
    size.width.clamp(minWidth, maxWidth),
    size.height.clamp(minHeight, maxHeight),
  );

  BoxConstraints deflate(EdgeInsets insets) => BoxConstraints(
    minWidth: max(0, minWidth - insets.horizontal),
    maxWidth: max(0, maxWidth - insets.horizontal),
    minHeight: max(0, minHeight - insets.vertical),
    maxHeight: max(0, maxHeight - insets.vertical),
  );

  @override
  Object get _value => (minWidth, maxWidth, minHeight, maxHeight);
}

final class ValueKey<T> extends _Value {
  const ValueKey(this.value);
  final T value;

  @override
  Object get _value => (value,);
}
