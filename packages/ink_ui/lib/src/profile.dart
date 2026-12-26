import 'dart:io';

/// One monotonic timeline per session. No input coordinates or text are logged.
class InkProfile {
  InkProfile({required this.cpuMicros, this.waitForPanel, this.log = print});
  final int Function() cpuMicros;
  final int Function()? waitForPanel;
  final void Function(String) log;
  final clock = Stopwatch()..start();
  int get now => clock.elapsedMicroseconds;
  int frames = 0, taps = 0;
  int? _tap;
  int buildEnd = 0, layoutEnd = 0, paintStart = 0;
  late int _start, _cpu;
  void tap() {
    taps++;
    _tap = now;
  }

  void beginDraw() {
    _cpu = cpuMicros();
    _start = now;
  }

  void noFrame() {
    if (_tap != null) log('profile tap=$taps frame=none');
    _tap = null;
  }

  void submitted(int painted, int pixels) {
    final end = now;
    final cpu = cpuMicros();
    final waitStart = now;
    final status = waitForPanel?.call();
    final done = now;
    final tap = _tap;
    _tap = null;
    frames++;
    log(
      'profile frame=$frames at_us=$end pixels=$pixels '
      '${frames == 1
          ? "startup_us=$end"
          : tap == null
          ? "source=update"
          : "tap=$taps tap_submit_us=${end - tap}"} '
      'build_us=${buildEnd - _start} layout_us=${layoutEnd - buildEnd} '
      'diff_us=${paintStart - layoutEnd} paint_us=${painted - paintStart} '
      'submit_us=${end - painted} draw_cpu_us=${cpu < 0 || _cpu < 0 ? -1 : cpu - _cpu} '
      '${status == null
          ? "panel=off"
          : status == 0
          ? "panel_wait_us=${done - waitStart}"
          : "panel_error=$status"} '
      'rss_bytes=${ProcessInfo.currentRss}',
    );
  }

  void finish() {
    noFrame();
    log(
      'profile end frames=$frames taps=$taps elapsed_us=$now '
      'process_cpu_us=${cpuMicros()} peak_rss_bytes=${ProcessInfo.maxRss}',
    );
  }
}
