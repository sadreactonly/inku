import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ink_device/ink_device.dart';

import 'commands.dart';

/// Only check page keys on Oasis. Other models can reverse their meanings.
Future<({bool touch, ButtonController? buttons})> findInputs(
  String base, {
  required bool checkButtons,
}) async {
  final inputs = Directory('$base/sys/class/input');
  var touch = false;
  ButtonController? buttons;
  if (!await inputs.exists()) return (touch: false, buttons: null);
  try {
    await for (final entry in inputs.list(followLinks: false)) {
      final name = entry.uri.pathSegments.where((s) => s.isNotEmpty).last;
      if (!RegExp(r'^event[0-9]+$').hasMatch(name)) continue;
      final caps = '${entry.path}/device/capabilities';
      final abs = File('$caps/abs');
      final keys = File('$caps/key');
      try {
        if (await abs.exists()) {
          final bits = await abs.readAsString();
          // ABS_MT_POSITION_X and ABS_MT_POSITION_Y.
          touch |= _hasAxis(bits, 53) && _hasAxis(bits, 54);
        }
        if (!checkButtons || !await keys.exists()) continue;
        final node = '/dev/input/$name';
        if (hasPageKeys(await keys.readAsString()) &&
            await File(node).exists() &&
            await File('/bin/cat').exists()) {
          buttons = _PageButtons(node);
        }
      } on FileSystemException {
        // Hotplug may remove one node while scanning the others.
        continue;
      }
    }
  } on FileSystemException {
    // Input is optional when the process cannot enumerate sysfs.
  }
  return (touch: touch, buttons: buttons);
}

bool hasPageKeys(String bits) => _hasAxis(bits, 104) && _hasAxis(bits, 109);

bool _hasAxis(String bits, int code) {
  // sysfs emits the most significant word first without leading zeroes.
  final words = bits.trim().split(RegExp(r'\s+')).reversed.toList();
  final wordSize = sizeOf<IntPtr>() * 8;
  final index = code ~/ wordSize;
  if (words.length <= index) return false;
  final word = int.tryParse(words[index], radix: 16);
  return word != null && (word & (1 << (code % wordSize))) != 0;
}

final class _PageButtons implements ButtonController {
  const _PageButtons(this.node);
  final String node;

  @override
  Stream<DeviceButton> get events =>
      decodePageKeys(watchCommand('/bin/cat', [node]), sizeOf<IntPtr>());
}

/// The Linux input_event timestamp uses two native words. A pipe read can
/// split a record or contain multiple records.
Stream<DeviceButton> decodePageKeys(Stream<List<int>> chunks, int wordBytes) {
  final offset = 2 * wordBytes;
  final record = ByteData(offset + 8);
  var position = 0;
  return chunks.expand((bytes) sync* {
    for (final byte in bytes) {
      record.setUint8(position++, byte);
      if (position != record.lengthInBytes) continue;
      position = 0;
      if (record.getUint16(offset, Endian.host) != 1 ||
          record.getInt32(offset + 4, Endian.host) != 1)
        continue;
      switch (record.getUint16(offset + 2, Endian.host)) {
        case 104:
          yield DeviceButton.pageForward;
        case 109:
          yield DeviceButton.pageBack;
      }
    }
  });
}
