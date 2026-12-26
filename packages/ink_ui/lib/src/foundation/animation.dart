part of '../framework.dart';

/// Linear animation with a conservative default cadence for e-ink displays.
/// Dispose the controller from the owning State.
class AnimationController implements ValueListenable<double> {
  AnimationController({
    required this.duration,
    this.frameInterval = const Duration(milliseconds: 100),
    double value = 0,
  }) : _value = value {
    if (duration.inMicroseconds <= 0 || frameInterval.inMilliseconds <= 0) {
      throw ArgumentError('Duration and frame interval must be positive');
    }
    if (!(value >= 0 && value <= 1)) throw RangeError.value(value);
  }

  final Duration duration, frameInterval;
  final _listeners = <void Function()>{};
  Timer? _timer;
  bool _disposed = false;
  double _value;
  @override
  double get value => _value;
  bool get isAnimating => _timer != null;

  void _check() {
    if (_disposed) throw StateError('AnimationController was disposed');
  }

  @override
  void addListener(void Function() listener) {
    _check();
    _listeners.add(listener);
  }

  @override
  void removeListener(void Function() listener) => _listeners.remove(listener);

  void forward() => _animate(1);
  void reverse() => _animate(0);
  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  void _animate(double target) {
    _check();
    stop();
    final start = value;
    if (target == start) return;
    final clock = Stopwatch()..start();
    final distance = (target - start).abs();
    final total = max(1, (duration.inMicroseconds * distance).round());
    Duration delay(int remaining) {
      // Timer truncates fractional milliseconds. Round up so a short tail
      // cannot turn into repeated zero-delay frames before the deadline.
      final micros = min(frameInterval.inMicroseconds, remaining);
      return Duration(milliseconds: (micros + 999) ~/ 1000);
    }

    void tick() {
      final elapsed = clock.elapsedMicroseconds;
      if (elapsed >= total) {
        stop();
        _value = target;
      } else {
        _value = start + (target - start) * elapsed / total;
        _timer = Timer(delay(total - elapsed), tick);
      }
      for (final listener in _listeners.toList()) {
        if (_listeners.contains(listener)) listener();
      }
    }

    _timer = Timer(delay(total), tick);
  }

  void dispose() {
    stop();
    _disposed = true;
    _listeners.clear();
  }
}

class AnimatedBuilder extends StatelessWidget {
  const AnimatedBuilder({
    required this.animation,
    required this.builder,
    this.child,
    super.key,
  });
  final AnimationController animation;
  final Widget Function(BuildContext, Widget?) builder;
  final Widget? child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
    valueListenable: animation,
    builder: (context, _, child) => builder(context, child),
    child: child,
  );
}
