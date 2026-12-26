import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ink_device/ink_device.dart';
import 'package:ink_device/src/backends/kindle/buttons.dart';
import 'package:ink_device/src/backends/kindle/powerd.dart';
import 'package:test/test.dart';

void main() {
  group('Kindle power service', () {
    late Directory bin;
    File file(String name) => File('${bin.path}/$name');
    void install(String name, String script) {
      final command = file(name)
        ..writeAsStringSync('#!/bin/sh\nset -eu\ncd "${bin.path}"\n$script\n');
      expect(Process.runSync('chmod', ['700', command.path]).exitCode, 0);
    }

    Future<InkDevice> open() => KindlePowerd(
      bin: bin.path,
    ).connect(const InkDevice(info: DeviceInfo(manufacturer: 'Amazon')));

    setUp(() {
      bin = Directory.systemTemp.createTempSync('ink service ');
      install('lipc-get-prop', r'''
test "$1" = -i && test "$2" = com.lab126.powerd || exit 2
cat "$3"
''');
      install('lipc-set-prop', r'''
test "$1" = -i && test "$2" = com.lab126.powerd || exit 2
test ! -f fail
echo "$3 $4" >> writes
echo "$4" > "$3"
''');
      file('flIntensity').writeAsStringSync('18');
      file('preventScreenSaver').writeAsStringSync('0');
    });
    tearDown(() => bin.deleteSync(recursive: true));

    test(
      'uses the Kindle scale and rejects out-of-range values before writes',
      () async {
        file('currentAmberLevel').writeAsStringSync('6');
        final device = await open();
        final light = device.frontlight!;
        expect(device.capabilities.hasWarmLight, isTrue);
        expect((await light.read()).brightness, 75);
        expect((await light.read()).warmth, 25);
        await expectLater(light.setBrightness(-1), throwsRangeError);
        await expectLater(light.setWarmth(101), throwsRangeError);
        expect(file('writes').existsSync(), isFalse);
        await light.setBrightness(50);
        await light.setWarmth(100);
        await light.setBrightness(0);
        expect(file('writes').readAsLinesSync(), [
          'flIntensity 12',
          'currentAmberLevel 24',
          'flIntensity 0',
        ]);
        file('flIntensity').writeAsStringSync('25');
        await expectLater(light.read(), throwsA(isA<DeviceException>()));
      },
    );

    test('unavailable properties do not invent capabilities', () async {
      final device = await open();
      expect(device.capabilities.hasWarmLight, isFalse);
      expect((await device.frontlight!.read()).warmth, isNull);
      await expectLater(
        device.frontlight!.setWarmth(50),
        throwsA(
          isA<DeviceException>().having(
            (e) => e.reason,
            'reason',
            DeviceFailure.unsupported,
          ),
        ),
      );
      file('flIntensity').deleteSync();
      expect((await open()).frontlight, isNull);
      expect(file('writes').existsSync(), isFalse);
    });

    test('falls back to battery properties and rereads changes', () async {
      file('battLevel').writeAsStringSync('42');
      file('isCharging').writeAsStringSync('1');
      final battery = (await open()).battery!;
      expect((await battery.read()).isCharging, isTrue);
      final first = Completer<void>();
      final samples = battery
          .watch(interval: const Duration(milliseconds: 10))
          .take(2)
          .map((sample) {
            if (!first.isCompleted) first.complete();
            return sample.percentage;
          })
          .toList();
      await first.future.timeout(const Duration(seconds: 3));
      file('battLevel').writeAsStringSync('41');
      expect(await samples.timeout(const Duration(seconds: 3)), [42, 41]);
    });

    test(
      'concurrent locks restore once, retries failed release, disposal is safe',
      () async {
        final device = await open();
        final power = device.power!;
        final locks = await Future.wait([
          power.preventSleep(),
          power.preventSleep(),
        ]);
        await locks.first.release();
        await locks.first.release();
        expect(file('writes').readAsLinesSync(), ['preventScreenSaver 1']);
        file('fail').createSync();
        await expectLater(
          locks.last.release(),
          throwsA(isA<DeviceException>()),
        );
        file('fail').deleteSync();
        await device.dispose();
        await locks.last.release();
        expect(file('writes').readAsLinesSync(), [
          'preventScreenSaver 1',
          'preventScreenSaver 0',
        ]);
        await expectLater(power.preventSleep(), throwsStateError);
      },
    );

    test('separate handles cannot release each other’s sleep locks', () async {
      final service = KindlePowerd(bin: bin.path);
      const base = InkDevice(info: DeviceInfo(manufacturer: 'Amazon'));
      final a = await service.connect(base);
      final b = await service.connect(base);
      await Future.wait([a.power!.preventSleep(), b.power!.preventSleep()]);
      await a.dispose();
      await a.dispose();
      expect(file('writes').readAsLinesSync(), ['preventScreenSaver 1']);
      await b.dispose();
      expect(file('writes').readAsLinesSync(), [
        'preventScreenSaver 1',
        'preventScreenSaver 0',
      ]);
    });

    test('leaves an existing sleep inhibitor untouched', () async {
      file('preventScreenSaver').writeAsStringSync('1');
      final power = (await open()).power!;
      final lock = await power.preventSleep();
      await lock.release();
      expect(file('writes').existsSync(), isFalse);
    });

    test(
      'maps only recognized events and stops idle child on cancel',
      () async {
        install('lipc-wait-event', r'''
echo $$ > pid
echo 'irrelevant'
echo 'goingToScreenSaver 2 '
echo 'readyToSuspend 3'
echo 'wakeupFromSuspend 1'
echo 'outOfScreenSaver 1 '
exec sleep 30
''');
        final device = await open();
        final events = await device.lifecycle!.events
            .take(4)
            .toList()
            .timeout(const Duration(seconds: 3));
        expect(events, [
          DeviceEvent.screenLocked,
          DeviceEvent.suspending,
          DeviceEvent.resumed,
          DeviceEvent.screenUnlocked,
        ]);
        final pid = int.parse(file('pid').readAsStringSync());
        expect(Process.runSync('kill', ['-0', '$pid']).exitCode, isNot(0));
      },
    );

    test('unexpected event monitor exit reports an error', () async {
      install('lipc-wait-event', 'exit 1');
      final device = await open();
      await expectLater(
        device.lifecycle!.events.drain<void>(),
        throwsA(isA<DeviceException>()),
      );
    });
  });

  test('checks both page keys in the Linux input capability mask', () {
    final bits = sizeOf<IntPtr>() * 8;
    final words = List.filled(104 ~/ bits + 1, '0');
    words.first = (1 << (104 % bits)).toRadixString(16);
    expect(hasPageKeys(words.join(' ')), isFalse);
    words.first = ((1 << (104 % bits)) | (1 << (109 % bits))).toRadixString(16);
    expect(hasPageKeys(words.join(' ')), isTrue);
    expect(hasPageKeys('invalid'), isFalse);
  });

  for (final word in [4, 8]) {
    test(
      'decodes split ${word * 8}-bit input records and ignores repeats and releases',
      () async {
        List<int> key(int code, int value) {
          final offset = word * 2;
          final data = ByteData(offset + 8)
            ..setUint16(offset, 1, Endian.host)
            ..setUint16(offset + 2, code, Endian.host)
            ..setInt32(offset + 4, value, Endian.host);
          return data.buffer.asUint8List();
        }

        final bytes = [
          ...key(104, 1),
          ...key(104, 2),
          ...key(104, 0),
          ...key(99, 1),
          ...key(109, 1),
        ];
        final chunks = Stream.fromIterable([
          bytes.sublist(0, 5),
          bytes.sublist(5),
        ]);
        expect(await decodePageKeys(chunks, word).toList(), [
          DeviceButton.pageForward,
          DeviceButton.pageBack,
        ]);
      },
    );
  }
}
