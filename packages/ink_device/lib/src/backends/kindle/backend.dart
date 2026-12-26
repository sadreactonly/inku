import 'dart:ffi';
import 'dart:io';

import 'package:ink_device/ink_device.dart';

import 'buttons.dart';
import 'framebuffer.dart';
import 'powerd.dart';

const _paperwhite6 = {
  '33W',
  '33X',
  '346',
  '349',
  '3H3',
  '3H5',
  '3H8',
  '3HA',
  '3J5',
  '3JS',
};

const _oasis = {
  '0GC',
  '0GD',
  '0GR',
  '0GS',
  '0GT',
  '0GU',
  '0LM',
  '0LN',
  '0LP',
  '0LQ',
  '0P1',
  '0P2',
  '0P6',
  '0P7',
  '0P8',
  '0S1',
  '0S2',
  '0S3',
  '0S4',
  '0S7',
  '0SA',
  '11L',
  '0WQ',
  '0WP',
  '0WN',
  '0WM',
  '0WL',
};

/// Reads the Kindle filesystem. [root] may point at a captured device tree.
final class KindleDeviceBackend implements InkDeviceBackend {
  const KindleDeviceBackend({this.root = '/'});

  final String root;

  @override
  Future<InkDevice> open() async {
    final base = root == '/' ? '' : root;
    final id = await _read('$base/proc/usid', 'device identity');
    if (id == null) {
      throw const DeviceException(DeviceFailure.unsupported, 'Kindle identity');
    }
    // Some firmware exposes the C string terminator in the proc entry.
    if (!RegExp(r'^[A-Z0-9]{16}\x00?$').hasMatch(id)) {
      throw const DeviceException(DeviceFailure.invalidData, 'Kindle identity');
    }
    // Only the model code leaves this probe. Never expose the serial number.
    final code = id.startsWith('G') ? id.substring(3, 6) : null;
    final pw6 = _paperwhite6.contains(code);
    final oasis = _oasis.contains(code);
    final live = root == '/' && Platform.isLinux;
    final version = await _read('$base/etc/prettyversion.txt', 'firmware');
    final firmware = RegExp(
      r'\b\d+\.\d+(?:\.\d+)*\b',
    ).firstMatch(version ?? '')?.group(0);
    final display = readFramebuffer(
      '$base/dev/fb0',
      dpi: pw6 || oasis ? 300 : null,
    );
    final battery = await _findBattery('$base/sys/class/power_supply');
    final inputs = await findInputs(base, checkButtons: live && oasis);
    final device = InkDevice(
      info: DeviceInfo(
        manufacturer: 'Amazon',
        model: pw6
            ? 'Kindle Paperwhite 6'
            : oasis
            ? 'Kindle Oasis'
            : null,
        firmwareVersion: firmware,
        architecture: live ? Abi.current().toString().split('_').last : null,
        hasTouchscreen: inputs.touch,
      ),
      display: display,
      battery: battery,
      buttons: inputs.buttons,
    );
    if (!live) return device;
    return KindlePowerd.system.connect(device);
  }
}

Future<String?> _read(String path, String operation) async {
  try {
    return (await File(path).readAsString()).trim();
  } on FileSystemException catch (error) {
    switch (error.osError?.errorCode) {
      case 2: // ENOENT
        return null;
      case 1: // EPERM
      case 13: // EACCES
        throw DeviceException(DeviceFailure.accessDenied, operation);
      default:
        throw DeviceException(DeviceFailure.unavailable, operation);
    }
  } on FormatException {
    throw DeviceException(DeviceFailure.invalidData, operation);
  }
}

Future<BatteryController?> _findBattery(String supplies) async {
  // Prefer the main pack over an accessory battery.
  for (final name in [
    'bd71827_bat',
    'bd7181x_bat',
    'max77796-battery',
    'max77696-battery',
    'battery',
    'BAT0',
  ]) {
    final path = '$supplies/$name';
    if (await _read('$path/capacity', 'battery discovery') != null) {
      return _KindleBattery(path, switch (name) {
        'bd71827_bat' => '$supplies/bd71827_ac',
        'bd7181x_bat' => '$supplies/bd7181x_ac',
        'max77796-battery' => '$supplies/max77796-charger',
        _ => null,
      });
    }
  }
  return null;
}

final class _KindleBattery implements BatteryController {
  const _KindleBattery(this.path, this.charger);
  final String? charger;
  final String path;

  @override
  Future<BatteryStatus> read() async {
    final raw = await _read('$path/capacity', 'battery capacity');
    if (raw == null) {
      throw const DeviceException(
        DeviceFailure.unavailable,
        'battery capacity',
      );
    }
    final percentage = int.tryParse(raw, radix: 10);
    if (percentage == null || percentage < 0 || percentage > 100) {
      throw const DeviceException(
        DeviceFailure.invalidData,
        'battery capacity',
      );
    }
    final status =
        await _read('$path/status', 'battery status') ??
        (charger == null
            ? null
            : await _read('$charger/status', 'charger status'));
    final charging = switch (status?.toLowerCase()) {
      'charging' => true,
      'discharging' || 'not charging' || 'full' => false,
      _ => switch (await _read('$path/charging', 'battery charging')) {
        '1' => true,
        '0' => false,
        _ => null,
      },
    };
    final online = charger == null
        ? null
        : await _read('$charger/online', 'external power');
    return BatteryStatus(
      percentage: percentage,
      isCharging: charging,
      isPluggedIn: switch (online) {
        '1' => true,
        '0' => false,
        _ => null,
      },
    );
  }
}
