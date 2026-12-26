import 'dart:io';
import 'dart:ffi';

import 'package:ink_device/ink_device.dart';
import 'package:ink_device/kindle.dart';
import 'package:test/test.dart';

void main() {
  late Directory root;
  const mainPack = 'sys/class/power_supply/bd71827_bat';

  File write(String path, String value) {
    final file = File('${root.path}/$path')..createSync(recursive: true);
    return file..writeAsStringSync(value);
  }

  Future<InkDevice> open() =>
      InkDevice.open(backend: KindleDeviceBackend(root: root.path));

  Matcher fails(DeviceFailure reason) =>
      throwsA(isA<DeviceException>().having((e) => e.reason, 'reason', reason));

  setUp(() {
    root = Directory.systemTemp.createTempSync('ink-device-');
    write('proc/usid', 'G0033X0000000000\n');
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('recognizes the emulator identity without assuming hardware', () async {
    write('etc/prettyversion.txt', 'Kindle 5.20.1 (123456)\n');
    final device = await open();
    expect(device.info.manufacturer, 'Amazon');
    expect(device.info.model, 'Kindle Paperwhite 6');
    expect(device.info.firmwareVersion, '5.20.1');
    expect(device.capabilities.hasBattery, isFalse);
    expect(device.capabilities.hasDisplay, isFalse);
    expect(device.display, isNull);
    expect(device.battery, isNull);
  });

  test(
    'accepts the NUL-terminated identity from Paperwhite firmware',
    () async {
      write('proc/usid', 'G003J50000000000\x00');
      write('usr/bin/lipc-wait-event', 'unexpected');
      final device = await open();
      expect(device.info.model, 'Kindle Paperwhite 6');
      expect(device.lifecycle, isNull);
      expect(device.frontlight, isNull);
    },
  );

  test('unknown models can still supply battery data', () async {
    write('proc/usid', 'G009990000000000');
    write('sys/class/power_supply/BAT0/capacity', '0');
    final device = await open();
    expect(device.info.model, isNull);
    expect(device.info.firmwareVersion, isNull);
    expect(device.capabilities.hasBattery, isTrue);
    expect((await device.battery!.read()).percentage, 0);
  });

  test(
    'detects multitouch without turning other input nodes into page buttons',
    () async {
      final abs = write(
        'sys/class/input/event2/device/capabilities/abs',
        sizeOf<IntPtr>() == 4 ? '600000 0' : '60000000000000',
      );
      final device = await open();
      expect(device.capabilities.hasTouchscreen, isTrue);
      expect(device.capabilities.hasPageButtons, isFalse);
      abs.writeAsStringSync('0');
      expect((await open()).capabilities.hasTouchscreen, isFalse);
    },
  );

  test('external power and charging are independent', () async {
    write('$mainPack/capacity', '100');
    write('$mainPack/status', 'Full');
    final ac = write('sys/class/power_supply/bd71827_ac/online', '1');
    final battery = (await open()).battery!;
    expect((await battery.read()).isPluggedIn, isTrue);
    expect((await battery.read()).isCharging, isFalse);
    ac.writeAsStringSync('0');
    expect((await battery.read()).isPluggedIn, isFalse);
  });

  test('a missing identity is unsupported', () async {
    File('${root.path}/proc/usid').deleteSync();
    await expectLater(open(), fails(DeviceFailure.unsupported));
  });

  test(
    'malformed identities are rejected without leaking their contents',
    () async {
      const secret = 'invalid-serial';
      write('proc/usid', secret);
      await expectLater(
        open(),
        throwsA(
          isA<DeviceException>()
              .having((e) => e.reason, 'reason', DeviceFailure.invalidData)
              .having((e) => e.toString(), 'message', isNot(contains(secret))),
        ),
      );
    },
  );

  test('reads live samples from the main battery', () async {
    write('sys/class/power_supply/BAT0/capacity', '50');
    final capacity = write('$mainPack/capacity', '75\n');
    final status = write('$mainPack/status', 'Charging\n');
    final battery = (await open()).battery!;
    final first = await battery.read();
    expect(first.percentage, 75);
    expect(first.isCharging, isTrue);
    capacity.writeAsStringSync('100');
    status.writeAsStringSync('Full');
    final next = await battery.read();
    expect(next.percentage, 100);
    expect(next.isCharging, isFalse);
    status.writeAsStringSync('Discharging');
    expect((await battery.read()).isCharging, isFalse);
  });

  test(
    'unknown charging state stays unknown unless a flag is present',
    () async {
      write('$mainPack/capacity', '49');
      final battery = (await open()).battery!;
      expect((await battery.read()).isCharging, isNull);
      write('$mainPack/status', 'Unknown');
      final flag = write('$mainPack/charging', '1');
      expect((await battery.read()).isCharging, isTrue);
      flag.writeAsStringSync('0');
      expect((await battery.read()).isCharging, isFalse);
    },
  );

  test(
    'rejects invalid measurements and reports a disconnected battery',
    () async {
      final capacity = write('$mainPack/capacity', '42');
      final battery = (await open()).battery!;
      for (final invalid in ['-1', '101', '', '0x25', 'not available']) {
        capacity.writeAsStringSync(invalid);
        await expectLater(battery.read(), fails(DeviceFailure.invalidData));
      }
      capacity.deleteSync();
      await expectLater(battery.read(), fails(DeviceFailure.unavailable));
    },
  );
}
