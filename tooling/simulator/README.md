# Ink UI on macOS

Open the project and press **F5** in VS Code with the Inku extension, or choose
**Run Inku Simulator** in Android Studio. With the global CLI, run `inku run`
from the app folder. Relative assets resolve from that folder.

Click to tap. Enable **Show refresh** to outline the area Ink UI asked the
display to update. Resize the window to scale the fixed 1272 × 1696 page.
**Restart** or ⌘R resets the app. Saving Dart files under `packages/ink_ui/lib/` or the
app’s `bin/` or `lib/` directory restarts the Dart process and clears its state.
Check the Inku output channel or the launching terminal for compilation errors. Close the window or press ⌘Q to quit.

AppKit displays the actual Ink UI grayscale output from a Mac Dart process.
The host copies complete frames through a private temporary directory, so
the outline represents the requested Kindle refresh, not Mac window damage.
Use hardware for ARM performance, e-paper timing, ghosting and touch behavior.

### Building from source

From the checkout root, run `./simulate.sh` for the counter or
`./simulate.sh packages/ink_ui/example/reading.dart` for the checklist.
This development path requires Dart, Xcode Command Line Tools, FreeType and
pkg-config (`brew install freetype pkg-config`). Relaunch after editing Swift or C.

## ARM Linux counter

Run `./emulate.sh` from the project root with Docker Desktop running, Python
3.8+ and the Mac Swift compiler. The first launch downloads build dependencies
and the Amazon source archive if missing. It cross-compiles the kernel in
the case-sensitive Docker volume `ink-sangria-515`. Allow several minutes.
The default image is `build/emulator/amazon/zImage` (5.15.41-ink-virt).
Use `./emulate.sh --debian` to run the independent Debian 6.1 fallback
without downloading or compiling the Amazon kernel. Both support `--fast`
and `--test`. The test checks the reported kernel before accepting results.

The source checksum is pinned in `tooling/emulator/build-kernel.sh`. The build uses
`tooling/emulator/virt.config` for QEMU ARM virt, skips the absent CFA Kconfig and
three unconditional MediaTek media engines, and restores PSCI power-off for
the virtual board. This is a virtual-board build of Amazon’s source, not a
boot image for a physical Kindle. Both targets build matching evdev and
Ink panel modules and keep their initramfs files in separate directories.

The launcher reuses `build/InkWidgets.zip` or runs `sh build.sh ui` if missing.
After changing Dart code, explicitly run `sh build.sh ui && ./emulate.sh`.
Restart or ⌘R reboots the same image. Auto-restart on save remains exclusive
to `./simulate.sh`.

Run `./emulate.sh --test` for a headless boot, 0–10 count, decrement, reset,
frame comparison and shutdown. The ephemeral guest has 256 MiB RAM and no
network. It boots the selected ARM kernel and BusyBox on QEMU virt, extracts the
package under `/mnt/us` at image build time and runs its original launcher,
Dart executable and FBInk library. The guest module provides a synthetic
Paperwhite 6 identity, mmap and screen geometry on `/dev/fb0`, a single-slot
`pt_mt` evdev touchscreen and MTK refresh submissions. The serial relay sends
compressed rectangles to the Mac. Completion follows the host panel model’s final frame. Amazon firmware and
physical panel electronics remain outside the model. The original counter closes after 60 seconds without
a first tap. Use Restart to boot again.

### E-ink controls

Run `./emulate.sh` for Auto or `./emulate.sh --fast` for ARM execution with
no added display delay. Switch modes in the window at any time. Changes take
effect on the next refresh. The separate `./simulate.sh` Mac path stays fast.

Auto follows the Sangria controller rules below. The overrides
model A2 and DU at two levels, DU4 at four, and GL16 and GC16 at sixteen.
The base delay (0–500 ms) is multiplied by 0.55, 0.8, 1, 1.5 and 2 respectively.
A flashing clean update uses three times the base delay. The status shows simulated
delay only, excluding QEMU and host processing.

Ghost controls residual contrast (0–25%) before waveform and transition
weighting. A cleaning cycle clears residue across the screen every 3, 6, 10
or 20 updates, or choose No cycle. Full requests still clean. Disable Flash
to suppress the inverted and white frames while retaining cleanup.
These are adjustable estimates, not measured Paperwhite timing or waveforms.

Run `python3 -B -m unittest discover -s tooling/emulator` to test panel behavior.

### Paperwhite 6 compatibility

The reference is [Amazon's 12th-generation Paperwhite release 5.17.1.0.4](https://s3.amazonaws.com/kindledownloads/Kindle_src_5.17.1.0.4_4351970007.tar.gz).
It includes Linux 5.15.41, Sangria board files and HWTCON v2. The physical
device reported 5.15.41-lab126. Its exact firmware build is unknown.
Run `sh tooling/emulator/sangria-source.sh` to verify and extract the reference files
under `build/kernel/source`. With the Amazon header present, `./emulate.sh --test`
also cross-checks ARM struct offsets and ioctl numbers at compile time.

The Sangria DTS and hwtcon_fb.c specify a 107 × 144 mm panel and a double-height
virtual framebuffer. The emulator maps both pages, using the first for display.
For AUTO, hwtcon_core_handle_auto_waveform selects DU for binary targets,
GC16 for shaded targets and GL16 for extended prior shades, with GCK16 and
GLKW16 night variants. The hardware histogram is approximated from pixels
and prior REGAL updates. The day-mode auto_waveform_replacement rule promotes
eligible DU, GL16 and partial GC16 regions wider than 424 and taller than 424
pixels to full-mode REAGL unless the guest fast flag is set. This flag is
independent of the host Fast preview. Periodic cleaning defaults to off.

The app uses the project's pinned FBInk revision
`c5235d1ba7d6b939924cca2508ec91f2e15eec03`. See the
[MTK interface](https://github.com/NiLuJe/FBInk/blob/c5235d1ba7d6b939924cca2508ec91f2e15eec03/eink/mtk-kindle.h)
and [waveform notes](https://github.com/NiLuJe/FBInk/blob/c5235d1ba7d6b939924cca2508ec91f2e15eec03/fbink.h).

A send returns after the guest relay snapshots the pixels. A completion wait
blocks until the host publishes the settled image. The emulator serializes
updates with a single active panel transaction. A full-mode refresh can flash
only the requested rectangle. The optional cleaning cycle is a simulator
policy and may expand an update to the whole panel. Select No cycle to rely
on guest requests alone.

DU preserves gray targets. A2 forces black and white. DU, DU4 and A2 skip
flashes. The relay forwards per-update inversion and monochrome flags. Auto
also recognizes guest REAGL, REAGLD, GCK16, GLKW16 and DUNM requests using
approximate grayscale profiles. Vendor waveform tables, controller scheduling,
hardware dithering and temperature response are not reproduced.

### KOReader compatibility check

Run `./emulate.sh --koreader` for the stock Kindle HF release in a fresh
ARM guest. Click Alice.txt, then click the right or left edge to turn pages.
Add `--fast` to bypass panel effects. The first run downloads and verifies
KOReader and the Project Gutenberg text. Changes disappear on shutdown.

`./emulate.sh --koreader --test` uses the fast panel and the same tap transport
to open the book, advance and return. It checks the page body and saves four
PGMs in `build/emulator/amazon-koreader/`, then stops QEMU. This tests rendering
and input, not app shutdown, Amazon services, networking or physical panel timing.

### Paperwhite 6 firmware window on macOS

The optional [eink-emulator](https://github.com/katadelos/eink-emulator)
checkout in `build/eink-emulator` has its own persistent `pw6` instance.
From the repository root run `./tooling/emulator/paperwhite.sh`, select **Tasks:
Run Task → Kindle Paperwhite 6** in VS Code or use the **Kindle Paperwhite 6**
run configuration in Android Studio with the Shell Script plugin. Close
the QEMU window before switching launchers. This boots the reader only.
It does not deploy the current Dart project.

The checkout, firmware, SSH keys and saved disk are local, ignored and lost
if you clear build/. For a fresh installation follow upstream's Mac host
requirements, clone into that directory, then run these commands there.

```sh
./eink build
./eink create pw6 --model kindle-paperwhite-6 --profile production --firmware 5.20.1 --no-opkg
```

Tested with upstream a991abe. Use Homebrew e2fsprogs ahead of Android's
mke2fs and put KindleTool on PATH during creation. If the initial QEMU
build fails on nettle/sha.h with Nettle 4, run the following from the
upstream checkout and retry creation.

```sh
(cd qemu/build && ./pyvenv/bin/meson configure -Dnettle=disabled -Dgnutls=disabled -Db_lto=false)
./eink build
```

The guest has emulator-specific startup changes, networking and localhost
SSH forwards on 2222 and 2223. Use test data. Serial output goes to
`machines/pw6/pw6.serial.log` in the checkout. With the guest running,
`python3 scripts/eink-qmp.py --machine pw6 status` checks QEMU.

### Run ink_ui apps in InkLab

Start a Paperwhite 6 in InkLab Device Hub. From VS Code's **Run Task**
menu or Android Studio's run configuration menu, choose **Run ink_ui Counter
in InkLab** or **Run ink_ui Reader in InkLab**. Both configurations build and
install the selected ARM package over the guest's USB SSH forward, then open
it in InkLab. Tap **Close** before running another app.

The launcher reads the selected backend from the neighboring InkLab
checkout. Set `INKLAB_ROOT` if InkLab lives elsewhere. If another reader
started first, set `INKLAB_SSH_PORT` to pw6's USB SSH port shown in its
reader menu and set `INKLAB_MACHINE` to its name. A single running reader is
selected automatically. For a terminal run, use
`./tooling/emulator/run-counter.sh --inklab` or
`./tooling/emulator/run-counter.sh --inklab --reader`.

For a guest with Kindle scriptlet support, add `--install-only` to install
the counter without opening it over SSH. In the virtual Kindle Library,
open **Ink Widgets** or **Ink Reader**. The local `pw6` guest uses the ARM hard-float
extractor and launcher from [KindleModding Hotfix 2.5.0](https://github.com/KindleModding/Hotfix/releases/tag/2.5.0).
Their registration lives in the guest's app registry and persists on its disk.
The InkLab guest registers the extractor under `/usr/lib/ccat`. A non-root
dispatcher accepts both ink_ui tiles, and a guest udev rule grants the
Kindle framework group access to its framebuffer and touchscreen. These
settings apply to the prepared `pw6` disk.

To provision a fresh Paperwhite 6 guest with firmware 5.20.1, start it in
InkLab and run the command below from the ink_ui project. Use a short guest
name if the backend is in a deep directory because macOS limits socket
path length. Pass the USB SSH port shown in the InkLab reader menu.

```sh
./tooling/emulator/provision-inklab-library.sh p6l 2222
```

The provisioner uses KindleTool to extract the two scriptlet binaries from
the pinned Hotfix archive and backs up the guest's app registry before
registering them. Set `KINDLETOOL` to its executable path if needed.
Stop and start a newly provisioned guest, then open **Ink Widgets** or
**Ink Reader** in the Library. To update just one tile, add `--install-only`
to its terminal command.

### Create an ink_ui project

From the SDK checkout, run `./ink create my_reader`. You can also give it
a new destination path, such as `./ink create ../my_reader`. The scaffold uses
this checkout as a local Dart dependency and includes a starter counter in
`bin/main.dart`. Choose **Run Inku Simulator** to preview locally.

From the generated project, run `./ink build` to produce a Kindle ZIP,
`./ink run` to build and open it in InkLab, or `./ink install` to install it
for the Kindle Library. To prepare Library support without installing either
SDK example, use `./tooling/emulator/provision-inklab-library.sh p6l 2222 --handlers-only`
from the SDK checkout. That command also updates older InkLab dispatchers to
recognize generated project tiles.

Use the [IDE project wizards](../ide/README.md) to create the same project
from VS Code or Android Studio.
