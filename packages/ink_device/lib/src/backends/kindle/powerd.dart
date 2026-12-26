import 'dart:convert';
import 'dart:io';

import 'package:ink_device/ink_device.dart';

import 'commands.dart';

const _service = 'com.lab126.powerd';
const _brightness = 'flIntensity';
const _warmth = 'currentAmberLevel';
const _prevent = 'preventScreenSaver';

final class KindlePowerd {
  KindlePowerd({this.bin = '/usr/bin'});
  static final system = KindlePowerd();
  late final _inhibitor = _Inhibitor(this);
  final String bin;

  Future<int> read(String name, int max) async {
    final raw = await runCommand('$bin/lipc-get-prop', ['-i', _service, name]);
    final value = int.tryParse(raw, radix: 10);
    if (value == null || value < 0 || value > max) {
      throw DeviceException(DeviceFailure.invalidData, 'read $name');
    }
    return value;
  }

  Future<bool> _supports(String name, int max) async {
    try {
      await read(name, max);
      return true;
    } on DeviceException {
      return false;
    }
  }

  Future<void> write(String name, int value) async {
    await runCommand('$bin/lipc-set-prop', ['-i', _service, name, '$value']);
  }

  Future<InkDevice> connect(InkDevice base) async {
    final getter = await File('$bin/lipc-get-prop').exists();
    final controls = getter && await File('$bin/lipc-set-prop').exists();
    final lights = controls && await _supports(_brightness, 24);
    final battery =
        base.battery ??
        (getter && await _supports('battLevel', 100)
            ? _Battery(this, await _supports('isCharging', 1))
            : null);
    return InkDevice(
      info: base.info,
      display: base.display,
      battery: battery,
      buttons: base.buttons,
      frontlight: lights ? _Light(this, await _supports(_warmth, 24)) : null,
      power: controls && await _supports(_prevent, 1)
          ? _Power(_inhibitor)
          : null,
      lifecycle: await File('$bin/lipc-wait-event').exists()
          ? _Lifecycle('$bin/lipc-wait-event')
          : null,
    );
  }
}

final class _Battery implements BatteryController {
  const _Battery(this.service, this.hasStatus);
  final KindlePowerd service;
  final bool hasStatus;

  @override
  Future<BatteryStatus> read() async => BatteryStatus(
    percentage: await service.read('battLevel', 100),
    isCharging: hasStatus ? await service.read('isCharging', 1) == 1 : null,
  );
}

final class _Light implements FrontlightController {
  const _Light(this.service, this.hasWarmLight);
  final KindlePowerd service;

  @override
  final bool hasWarmLight;

  Future<int> _percent(String name) async =>
      (await service.read(name, 24) * 100 / 24).round();

  @override
  Future<FrontlightState> read() async => FrontlightState(
    brightness: await _percent(_brightness),
    warmth: hasWarmLight ? await _percent(_warmth) : null,
  );

  Future<void> _set(String name, int value) async {
    RangeError.checkValueInInterval(value, 0, 100, 'percentage');
    await service.write(name, (value * 24 / 100).round());
  }

  @override
  Future<void> setBrightness(int percentage) => _set(_brightness, percentage);

  @override
  Future<void> setWarmth(int percentage) async {
    if (!hasWarmLight) {
      throw const DeviceException(DeviceFailure.unsupported, 'warmth');
    }
    await _set(_warmth, percentage);
  }
}

// Powerd exposes one flag for the whole system. Share transitions across all
// handles in this isolate, but let each handle dispose only its own locks.
final class _Inhibitor {
  _Inhibitor(this.service);
  final KindlePowerd service;
  bool _changed = false;
  int _count = 0;
  Future<void> _pending = Future.value();

  Future<T> queue<T>(Future<T> Function() action) {
    final next = _pending.then((_) => action());
    _pending = next.then<void>((_) {}, onError: (Object _) {});
    return next;
  }

  Future<void> acquire() async {
    if (_count == 0 && await service.read(_prevent, 1) == 0) {
      await service.write(_prevent, 1);
      _changed = true;
    }
    _count++;
  }

  Future<void> release(int count) async {
    if (count == _count && _changed) {
      await service.write(_prevent, 0);
      _changed = false;
    }
    _count -= count;
  }
}

final class _Power implements PowerController {
  _Power(this.inhibitor);
  final _Inhibitor inhibitor;
  final _locks = <_Lock>{};
  bool _closed = false;

  @override
  Future<SleepLock> preventSleep() => inhibitor.queue(() async {
    if (_closed) throw StateError('Power controller is closed');
    await inhibitor.acquire();
    final lock = _Lock(this);
    _locks.add(lock);
    return lock;
  });

  Future<void> release(_Lock lock) => inhibitor.queue(() async {
    if (!_locks.contains(lock)) return;
    await inhibitor.release(1);
    _locks.remove(lock);
  });

  @override
  Future<void> dispose() => inhibitor.queue(() async {
    _closed = true;
    await inhibitor.release(_locks.length);
    _locks.clear();
  });
}

final class _Lock implements SleepLock {
  _Lock(this.owner);
  final _Power owner;

  @override
  Future<void> release() => owner.release(this);
}

final class _Lifecycle implements LifecycleController {
  const _Lifecycle(this.tool);
  final String tool;

  static const _names = {
    'goingToScreenSaver': DeviceEvent.screenLocked,
    'outOfScreenSaver': DeviceEvent.screenUnlocked,
    'readyToSuspend': DeviceEvent.suspending,
    'wakeupFromSuspend': DeviceEvent.resumed,
  };

  @override
  Stream<DeviceEvent> get events {
    final lines = watchCommand(tool, [
      '-m',
      _service,
      _names.keys.join(','),
    ]).transform(utf8.decoder).transform(const LineSplitter());
    return lines.expand((line) sync* {
      for (final word in line.split(RegExp(r'[^a-zA-Z]+'))) {
        final event = _names[word];
        if (event != null) {
          yield event;
          return;
        }
      }
    });
  }
}
