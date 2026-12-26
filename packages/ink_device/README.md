# ink_device

The [public API](lib/ink_device.dart) exposes device information and optional
controllers. Choose the [Kindle backend](lib/kindle.dart) at app startup. Other
code can use the same API regardless of manufacturer. The package has no runtime
dependency on ink_ui. Its graphical example uses ink_ui as a dev dependency.

## Inspect a Kindle

From the repository root, run `sh build.sh device` to create
`build/InkDevice.zip`. The [Ink UI inspector](example/inspector.dart) reads the
current device state on startup and when you tap **Refresh**. It makes no changes
to lighting or sleep settings. See the [build guide](../../tooling/README.md)
for prerequisites. The UI currently uses the Paperwhite 6 display bridge.

For a standalone [console report](example/device_info.dart), run these commands
with the ARM toolchain installed, then run the executable on a Kindle Linux
filesystem that allows execution.

```sh
mkdir -p build
dart compile exe --target-os=linux --target-arch=arm packages/ink_device/example/device_info.dart -o build/device-info-arm
```

## Use the API

```dart
import 'package:ink_device/ink_device.dart';
import 'package:ink_device/kindle.dart';

Future<void> readDevice() async {
  final device = await InkDevice.open(backend: const KindleDeviceBackend());
  try {
    print(device.info.model ?? 'Unknown Kindle');
    final battery = await device.battery?.read();
    if (battery != null) print('${battery.percentage}%');
    final light = device.frontlight;
    if (light != null) {
      await light.setBrightness(50);
      if (light.hasWarmLight) await light.setWarmth(25);
    }
  } finally {
    await device.dispose();
  }
}
```

Opening a device takes a snapshot of available capabilities. Reopen to detect
changed hardware. Optional controllers are null when unavailable. Missing
measurements stay unknown. Catch `DeviceException` for unsupported devices,
invalid data, access errors and unavailable services.

| API | Kindle behavior |
| --- | --- |
| `info` | Recognizes Paperwhite 6 and Oasis family codes in `/proc/usid`. The serial stays private. Firmware comes from `/etc/prettyversion.txt`. Architecture describes the running ABI. |
| `display` | Queries visible framebuffer geometry and pixel depth. Orientation follows width and height. Known profiles provide nominal DPI. |
| `capabilities.hasTouchscreen` | Checks for multitouch X and Y axes in Linux input capabilities. |
| `battery.read()` | Reads main-pack sysfs files with a powerd fallback when no pack is found. Charging and wired power are separate nullable readings. |
| `battery.changes` | Emits a sample, then changed values at one-minute intervals. Use `watch(interval: ...)` to change the interval. Pausing or cancelling stops the timer. |
| `frontlight` | Reads and sets brightness and optional warmth using powerd. Percentages from 0 to 100 round to the nearest of 25 native levels. Read back the hardware value when rounding matters. |
| `power.preventSleep()` | Returns a releasable lock on powerd's screen saver inhibitor. See ownership below. |
| `lifecycle.events` | Listens for screen saver entry and exit, suspend preparation and wake. Screen events describe the screen saver, independent of passcode state. |
| `buttons.events` | On identified Oasis devices with a matching input node, reports page-forward and page-back key presses. Ignores releases and repeats. |

### Resource ownership

Release sleep locks in a `finally` block. Multiple handles in one Dart isolate
share the powerd inhibitor. The last release restores the setting only if Ink
enabled it. An inhibitor already set before acquisition is preserved. The flag
is system-wide, so coordinate with other processes that change it. Disposing a
device releases its remaining locks. Process termination cannot guarantee cleanup.

```dart
Future<void> whileAwake(InkDevice device, Future<void> Function() work) async {
  final lock = await device.power?.preventSleep();
  try {
    await work();
  } finally {
    await lock?.release();
  }
}
```

Each event getter creates a single-subscription stream. Cancel subscriptions
when leaving a screen, before disposing the device. Lifecycle and button
listeners start firmware tools only while subscribed. Handle stream errors
if a tool exits unexpectedly.

## Verification and limitations

Run `dart test packages/ink_device/test` for filesystem fixtures, subprocess
tests, lock handling, events and input decoding. A non-root filesystem passed
to `KindleDeviceBackend(root: ...)` never launches programs from that directory.
On a Mac without a captured identity, opening the Kindle backend returns
`DeviceFailure.unsupported`.

The minimal ARM guest exposes a Paperwhite identity and framebuffer without
powerd. A Paperwhite 6 firmware 5.20.1 snapshot also exercised battery readings,
light changes, sleep locks and screen saver entry and exit. Suspend and resume
mapping and Oasis button decoding have fixture coverage. Verify physical
light output, deep sleep, button mappings and power usage on real hardware.

## Add a backend

Implement `InkDeviceBackend.open()` and return an `InkDevice` with the available
controllers. Keep platform code in `lib/src/backends/<platform>/` and export it
from a separate public library such as `lib/kindle.dart`. Keep app behavior
capability-driven. The [Ink UI bridge](../ink_ui/lib/src/kindle.dart) owns
drawing and touch dispatch.
