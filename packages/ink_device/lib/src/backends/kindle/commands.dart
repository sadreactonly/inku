import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ink_device/ink_device.dart';

/// Execute firmware tools directly. Keep subprocess output out of exceptions.
Future<Process> _start(String tool, List<String> args) async {
  try {
    final child = await Process.start(tool, args);
    unawaited(child.stdin.close());
    unawaited(child.stderr.drain<void>());
    return child;
  } on ProcessException catch (error) {
    throw DeviceException(
      error.errorCode == 13
          ? DeviceFailure.accessDenied
          : DeviceFailure.unavailable,
      'start device service',
    );
  }
}

Future<String> runCommand(String tool, List<String> args) async {
  final child = await _start(tool, args);
  final timeout = Timer(
    const Duration(seconds: 3),
    () => child.kill(ProcessSignal.sigkill),
  );
  try {
    final output = await child.stdout.transform(utf8.decoder).join();
    if (await child.exitCode != 0) {
      throw const DeviceException(DeviceFailure.unavailable, 'device property');
    }
    return output.trim();
  } on FormatException {
    throw const DeviceException(DeviceFailure.invalidData, 'device property');
  } finally {
    timeout.cancel();
  }
}

/// An async generator waiting for stdout cannot be cancelled until the next
/// event. Kill the child directly on cancellation, including during startup.
Stream<List<int>> watchCommand(String tool, List<String> args) {
  late final StreamController<List<int>> controller;
  Process? process;
  StreamSubscription<List<int>>? output;
  var cancelled = false;
  Future<void> run() async {
    try {
      final child = process = await _start(tool, args);
      if (cancelled) {
        child.kill(ProcessSignal.sigkill);
        await child.stdout.drain<void>();
      } else {
        output = child.stdout.listen(
          controller.add,
          onError: controller.addError,
        );
        if (controller.isPaused) output!.pause();
        await output!.asFuture<void>();
      }
      await child.exitCode;
      if (!cancelled) {
        controller.addError(
          const DeviceException(
            DeviceFailure.unavailable,
            'device event stream ended',
          ),
        );
      }
    } catch (error, stack) {
      if (!cancelled) controller.addError(error, stack);
    } finally {
      await controller.close();
    }
  }

  controller = StreamController(
    onListen: run,
    onPause: () => output?.pause(),
    onResume: () => output?.resume(),
    onCancel: () async {
      cancelled = true;
      process?.kill(ProcessSignal.sigkill);
      output?.resume();
      await process?.exitCode;
    },
  );
  return controller.stream;
}
