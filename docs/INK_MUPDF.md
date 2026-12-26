# Implement ink_mupdf

The local milestone is complete. See the [build guide](../packages/ink_mupdf/README.md)
and [verification results](#verification-results). The original goal follows.

## Run order

Run the [ink_documents goal](INK_DOCUMENTS.md) first. Step 1 can proceed
independently. From step 2 onward, use the delivered contracts and passing
shared tests. Coordinate edits to shared files with the [EPUB goal](INK_CRE_PLAN.md).

## Goal to run

```text
Implement the PDF milestone in docs/INK_MUPDF.md end to end. Follow AGENTS.md,
inspect the current tree first, and execute all five steps in order. Use real
MuPDF on macOS and Linux ARM hard-float. Read docs/INK_DOCUMENTS.md. If the
shared API is missing, finish step 1 and report the prerequisite without
creating a competing API. Deliver the fixed-layout implementation,
native adapter, fixture tests, simulator viewer and headless ARM proof.
Run the acceptance checks and report evidence for each, separating blocked
checks from passes. Keep changes local. Do not publish, deploy, provision a
guest, change the project license or replace the reader benchmark.
```

## Outcome and boundaries

A developer can open a local PDF, inspect its page count and page sizes,
render a full page or a clipped region to grayscale, navigate in a minimal
example and close the document safely. The same Dart adapter must render
a known PDF in an ARM executable without a desktop MuPDF installation.

At planning time [ink_documents](../packages/ink_documents/README.md),
[ink_mupdf](../packages/ink_mupdf/README.md) and
[InkReader](../apps/ink_reader/README.md) have manifests only. Use the existing
workspace names. Keep the example in the adapter package and leave
`sh build.sh reader` pointing at [the benchmark](../benchmarks/reader/ink.dart).

Defer EPUB and CREngine, text extraction, search, links, annotations, password
entry, persistent reading state, gestures, prefetch and a distributable Kindle
viewer. A password-required PDF must return a specific failure. Do not run
document scripts, open external links or fetch remote resources.

## 1. Prove the native build first

- Under `packages/ink_mupdf/native/` and `tool/`, pin a supported
  [MuPDF source release](https://mupdf.com/releases) and verify its checksum
  before extraction. Record source, version, build flags, bundled dependencies
  and notices. Review AGPL or commercial terms before distribution. Leave
  distribution and license selection outside this local goal.
- Build a private dynamic library for the host Mac and a Linux armhf shared
  object using the [existing cross-toolchain](../packages/ink_ui/native/Dockerfile)
  as a reference. Keep downloads and outputs under `build/ink_mupdf/`, isolate
  architectures, support cached offline rebuilds and avoid adding MuPDF to
  ordinary UI builds. Include required fonts. Inspect runtime dependencies.
- Create a small, reproducible, self-authored two-page PDF with known dimensions,
  black, white and gray patches, text and distinct corner marks. Give page two
  a nonzero crop origin and intrinsic rotation. Record expected coordinates
  independently of the renderer. Use this same fixture throughout.
- Prove a C probe can open it, count two pages, sample a rendered patch and
  release resources on macOS and under qemu-arm with an armhf sysroot.
  Resolve architecture, loader and font issues here before building the UI.
  Reuse the probe as a bridge test.

## 2. Implement the shared fixed-layout contract

Declare the workspace dependency on `ink_documents` in `ink_mupdf`. Use
[the shared contract](INK_DOCUMENTS.md#contract) and its tests as
the authority. Keep all public operations after adapter creation accessible
through that API. Write the integration scenarios here and make them pass
with the bridge in step 3. Report any incompatible contract before changing it.

- Open a local path asynchronously, expose fixed layout and return a positive
  page count with zero-based access. Reject reflow options, invalid indices,
  foreign pages and pages from a superseded layout. Zoom preserves pagination.
- Normalize the visible crop after intrinsic rotation to top-left origin,
  x right and y down, in points. Map a full page or in-bounds source rectangle
  to explicit destination dimensions. Test fractional source edges, inverse
  mapping and rejection of empty, non-finite or out-of-bounds regions.
  Return tightly packed row-major Gray8 bytes (0 black, 255 white, no alpha).
- Round-trip a page index and normalized point through the shared location
  codec. Close, reopen, change zoom and verify the same point. Reject wrong
  keys, namespaces and invalid anchors without falling back to page zero.
- Match shared failure categories including locked, malformed, unreadable and
  unsupported input. Keep paths and native diagnostics out of public errors.
  Report a missing or incompatible native library as an actionable setup error.

## 3. Bind and render safely

- Expose `packages/ink_mupdf/lib/ink_mupdf.dart` over a narrow private C ABI.
  Load the library only when requested, check its ABI version and support an
  explicit library path for tests. Use fixed-width status codes, opaque handles
  and documented ownership. Keep every throwing MuPDF call inside native
  exception handling with cleanup on every path. Follow the pinned release's
  [C API guide](https://mupdf.readthedocs.io/en/latest/reference/c/index.html).
- Open files by path, restrict the adapter to PDF and distinguish password
  protection from corruption. Reject overlapping operations.
  Close rejects new work, waits for pending work and shares completion across
  callers. Test close during a render and use after close. Release pages, devices, pixmaps,
  documents and contexts deterministically, including after partial failures.
  Never expose native pointers or borrowed sample memory to consumers.
- Render directly into a clip-sized grayscale pixmap on white. Account for
  native stride and origin. Apply crop and rotation exactly once. Transfer
  pixels to Dart-owned storage that stays valid after subsequent renders and
  close. Document peak copies, the finite MuPDF store budget and the output
  byte cap. Check arithmetic on both sides of FFI including 32-bit overflow.
  A tiny clip at high zoom must not allocate a full zoomed page.
- Run real-library tests for both fixture pages, fractional scale, edge clips,
  rotated coordinates, a path with spaces, missing, non-PDF, malformed and
  password-protected files, excessive requests, repeat close and failed opens.
  Compare interior pixels and clip samples against full renders, allowing for
  antialiasing near edges. Verify old results survive close. Stress at least
  100 open/render/close cycles and report observed memory growth and any leaks.
  Keep native integration checks explicit and fail clearly if the library
  is absent. Ordinary workspace tests must remain runnable without it.

## 4. Show the result in Ink UI

Add `packages/ink_mupdf/example/viewer.dart` with an `ink_ui` dev dependency.
Use the fixture by default and document a local PDF override compatible with
[the simulator launcher](../tooling/simulator/simulate.sh). Use
[Image.grayscale](../packages/ink_ui/lib/src/widgets/library_widgets.dart)
with the actual raster dimensions. Fit to available space, preserve aspect
ratio, display page number and count, disable navigation at the ends and
provide exit and readable error states.

Render only on open, page change or viewport change. Keep native work out of
widget build and paint. Bound outstanding requests and ignore stale results.
Release the document on exit. Verify next, previous, exit and bad input in
the simulator. Inspect **Show refresh** for stale pixels, idle redraws and
unnecessary full-screen updates. Keep zoom UI out of this example.

## 5. Verify the complete ARM path and document it

Provide one repeatable headless script that compiles a Dart smoke entry point
with `dart compile exe --target-os=linux --target-arch=arm`, stages the
fixture, armhf bridge and required libraries in an isolated directory and
runs it with qemu-arm and the target sysroot. Use the public Dart API.
Assert page count, orientation, dimensions, grayscale samples, a clipped
render and a handled error. Exit nonzero on mismatch or loader failure.
Report executable and library sizes, first render time and repeated render
memory measurements with the test environment. Keep private books out of logs.

Update the adapter README, workspace status and documentation index.
Document exact commands for clean setup, host tests, viewer, ARM smoke and
troubleshooting. Register pure suites in [dart_test.yaml](../dart_test.yaml).
Keep native-only tests outside default discovery and document their invocation.

## Acceptance checklist

- [x] Run `dart pub get` and `dart pub workspace list`. Format changed Dart
  files, run `dart analyze packages apps benchmarks`, affected suites and
  `dart test`. Identify any pre-existing failures separately.
- [x] Rebuild from pinned inputs and run the real native tests on macOS.
  Report library version, geometry checks, memory limits and stress results.
- [x] Run `./simulate.sh packages/ink_mupdf/example/viewer.dart` after host
  setup. Record navigation, refresh and exit observations.
- [x] Run the dedicated Dart ARM smoke from step 5. A C probe alone is
  insufficient. If Kindle bridge or packaging changes, also run
  `sh build.sh ui && ./emulate.sh --test`. The existing
  [emulator packer](../tooling/emulator/pack.sh) loads `InkWidgets.zip`,
  so that check covers UI regressions only.
- [x] Request independent read-only review of native ownership, page transforms
  and ARM loading. Address findings and rerun affected checks.
- [x] Review the diff, untracked files and final status. Report simulator,
  emulated ARM and physical Kindle separately. Hardware is optional. Leave
  panel settling, ghosting and touch latency unverified without a device.
  For any unmet gate, give the failing command, cause and remaining work.

## Verification results

These are sample observations from the two-page fixture with MuPDF 1.28.7,
not performance targets. Both native probes passed, including the damaged
content stream added after independent review. The workspace analyzer found
no issues. All 200 default tests and seven explicit PDF integration tests
passed. No existing Kindle bridge or ZIP packaging changed.

| Environment | Observations |
| --- | --- |
| Apple Silicon, macOS 27.2.1 | The host bridge was 37,853,168 bytes. Over 100 open, render and close cycles at 400 × 600, Dart test process RSS went from 159,236,096 to 167,182,336 bytes. The last 50 cycles added 81,920 bytes. The separate native probe reported zero leaked bytes under macOS leaks. |
| Ink simulator at 1272 × 1696 | Next and Previous switched orientations correctly. Show refresh reported 1272 × 1432 on page turns, excluding the header. The end control was disabled and Close exited cleanly. A headless run of the simulator bridge verified stable idle frames, pixel-identical return to page one and distinct malformed and password-required screens. |
| Debian Bookworm armhf under qemu-arm | The AOT executable was 4,878,168 bytes and the shared library 37,049,924 bytes. The first 400 × 600 render took 62,756 microseconds in this run. Process RSS went from 33,267,712 to 37,314,560 bytes across 20 more 640 × 320 renders. |
| Physical Kindle | Untested. Loader compatibility on device, panel settling, ghosting and touch latency remain unverified. |

RSS includes runtime and allocator effects. The 16 MiB store budget and
8 MiB raster limit apply independently of process RSS.
