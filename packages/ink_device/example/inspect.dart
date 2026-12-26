import 'package:ink_device/ink_device.dart';
import 'package:ink_device/kindle.dart';

/// Shared by the console and on-device inspector. No hardware writes.
Future<Map<String, String>> inspectDevice() async {
  final device = await InkDevice.open(backend: const KindleDeviceBackend());
  try {
    final display = device.display;
    final battery = await device.battery?.read();
    final light = await device.frontlight?.read();
    final capabilities = device.capabilities;
    return {
      'Manufacturer': device.info.manufacturer,
      'Architecture': device.info.architecture ?? 'Unknown',
      'Model': device.info.model ?? 'Unknown Kindle',
      'Firmware': device.info.firmwareVersion ?? 'Unknown',
      'Display': display == null
          ? 'Unavailable'
          : '${display.width} x ${display.height}  /  ${display.orientation.name}',
      'Pixel density': display?.dpi == null ? 'Unknown' : '${display!.dpi} DPI',
      'Framebuffer': display?.bitsPerPixel == null
          ? 'Unknown'
          : '${display!.bitsPerPixel} bits per pixel',
      'Touchscreen': capabilities.hasTouchscreen ? 'Detected' : 'Unavailable',
      'Battery': battery == null ? 'Unavailable' : '${battery.percentage}%',
      'Charging': switch (battery?.isCharging) {
        true => 'Yes',
        false => 'No',
        null => 'Unknown',
      },
      'Wired power': switch (battery?.isPluggedIn) {
        true => 'Connected',
        false => 'Disconnected',
        null => 'Unknown',
      },
      'Brightness': light == null ? 'Unavailable' : '${light.brightness}%',
      'Warmth': light?.warmth == null ? 'Unavailable' : '${light!.warmth}%',
      'Sleep prevention': capabilities.canPreventSleep
          ? 'Supported'
          : 'Unavailable',
      'Lifecycle events': capabilities.hasLifecycle
          ? 'Supported'
          : 'Unavailable',
      'Page buttons': capabilities.hasPageButtons ? 'Supported' : 'Unavailable',
    };
  } finally {
    await device.dispose();
  }
}
