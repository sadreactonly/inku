import 'dart:io';

import 'package:ink_device/ink_device.dart';

import 'inspect.dart';

Future<void> main() async {
  try {
    final report = await inspectDevice();
    report.forEach((label, value) => print('$label: $value'));
  } on DeviceException catch (error) {
    stderr.writeln(error);
    exitCode = 1;
  }
}
