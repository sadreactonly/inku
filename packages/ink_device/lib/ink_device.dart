/// Device information and optional hardware controls.
library;

import 'dart:async';

abstract interface class InkDeviceBackend {
  Future<InkDevice> open();
}

/// A snapshot of device information with optional live controllers.
final class InkDevice {
  const InkDevice({
    required this.info,
    this.display,
    this.battery,
    this.frontlight,
    this.power,
    this.lifecycle,
    this.buttons,
  });

  static Future<InkDevice> open({required InkDeviceBackend backend}) =>
      backend.open();

  final DeviceInfo info;
  final DisplayInfo? display;
  final BatteryController? battery;

  final FrontlightController? frontlight;
  final PowerController? power;
  final LifecycleController? lifecycle;
  final ButtonController? buttons;

  /// Releases any outstanding sleep locks. Cancel event subscriptions separately.
  Future<void> dispose() async => power?.dispose();

  DeviceCapabilities get capabilities => DeviceCapabilities(
    hasDisplay: display != null,
    hasTouchscreen: info.hasTouchscreen,
    hasBattery: battery != null,
    hasFrontlight: frontlight != null,
    hasWarmLight: frontlight?.hasWarmLight ?? false,
    canPreventSleep: power != null,
    hasLifecycle: lifecycle != null,
    hasPageButtons: buttons != null,
  );
}

final class DeviceInfo {
  const DeviceInfo({
    required this.manufacturer,
    this.model,
    this.firmwareVersion,
    this.architecture,
    this.hasTouchscreen = false,
  });

  final String manufacturer;
  final String? model;
  final String? firmwareVersion;

  /// Architecture of the running application ABI.
  final String? architecture;
  final bool hasTouchscreen;
}

final class DisplayInfo {
  const DisplayInfo({
    required this.width,
    required this.height,
    this.dpi,
    this.bitsPerPixel,
  });

  /// Visible pixels, excluding any offscreen buffer.
  final int width;
  final int height;
  final int? dpi;

  /// Framebuffer depth, independent of the physical panel's gray levels.
  final int? bitsPerPixel;

  DisplayOrientation get orientation => width > height
      ? DisplayOrientation.landscape
      : DisplayOrientation.portrait;
}

/// Describes features exposed by the active backend.
final class DeviceCapabilities {
  const DeviceCapabilities({
    required this.hasDisplay,
    required this.hasBattery,
    this.hasTouchscreen = false,
    this.hasFrontlight = false,
    this.hasWarmLight = false,
    this.canPreventSleep = false,
    this.hasLifecycle = false,
    this.hasPageButtons = false,
  });

  final bool hasDisplay;
  final bool hasBattery;
  final bool hasTouchscreen;
  final bool hasFrontlight;
  final bool hasWarmLight;
  final bool canPreventSleep;
  final bool hasLifecycle;
  final bool hasPageButtons;
}

abstract interface class BatteryController {
  /// Reads a fresh sample. A missing charge state does not imply discharging.
  Future<BatteryStatus> read();
}

final class BatteryStatus {
  const BatteryStatus({
    required this.percentage,
    this.isCharging,
    this.isPluggedIn,
  });

  final int percentage;
  final bool? isCharging;

  /// A wired power source is connected, even if the battery is already full.
  final bool? isPluggedIn;
}

enum DeviceFailure { unsupported, accessDenied, invalidData, unavailable }

final class DeviceException implements Exception {
  const DeviceException(this.reason, this.operation);

  final DeviceFailure reason;
  final String operation;

  @override
  String toString() => 'DeviceException(${reason.name}): $operation';
}

enum DisplayOrientation { portrait, landscape }

/// Values are percentages. Hardware may round them to the nearest supported step.
final class FrontlightState {
  const FrontlightState({required this.brightness, this.warmth});
  final int brightness;
  final int? warmth;
}

abstract interface class FrontlightController {
  bool get hasWarmLight;
  Future<FrontlightState> read();
  Future<void> setBrightness(int percentage);
  Future<void> setWarmth(int percentage);
}

abstract interface class PowerController {
  Future<SleepLock> preventSleep();
  Future<void> dispose();
}

abstract interface class SleepLock {
  Future<void> release();
}

enum DeviceEvent { suspending, resumed, screenLocked, screenUnlocked }

abstract interface class LifecycleController {
  Stream<DeviceEvent> get events;
}

enum DeviceButton { pageForward, pageBack }

abstract interface class ButtonController {
  Stream<DeviceButton> get events;
}

extension BatteryUpdates on BatteryController {
  /// A fresh sample followed by changes. No timer runs without a listener.
  Stream<BatteryStatus> get changes => watch();

  Stream<BatteryStatus> watch({
    Duration interval = const Duration(minutes: 1),
  }) {
    if (interval <= Duration.zero)
      throw ArgumentError.value(interval, 'interval');
    late final StreamController<BatteryStatus> controller;
    Timer? timer;
    var reading = false;
    Future<void> sample() async {
      if (reading || !controller.hasListener || controller.isPaused) return;
      reading = true;
      try {
        final value = await read();
        if (controller.hasListener) controller.add(value);
      } catch (error, stack) {
        if (controller.hasListener) controller.addError(error, stack);
      } finally {
        reading = false;
        if (controller.hasListener && !controller.isPaused) {
          timer = Timer(interval, sample);
        }
      }
    }

    controller = StreamController(
      onListen: sample,
      onPause: () => timer?.cancel(),
      onResume: sample,
      onCancel: () => timer?.cancel(),
    );
    return controller.stream.distinct(
      (a, b) =>
          a.percentage == b.percentage &&
          a.isCharging == b.isCharging &&
          a.isPluggedIn == b.isPluggedIn,
    );
  }
}
