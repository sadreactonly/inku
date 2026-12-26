# Implement ink_cre for EPUB

## Goal to run

```text
Implement all five gates in docs/INK_CRE_PLAN.md following AGENTS.md.
Start gate 1 immediately in parallel with ink_documents. During parallel
work, write only under packages/ink_cre/ and build/ink_cre/. Leave manifests,
Pub state, shared files and ink_documents untouched. Build and test the real
native CREngine bridge on macOS and probe it on Linux ARM HF under QEMU.
Before gate 2, follow the handoff checklist in this plan. Continue directly
if ready. Otherwise finish independent native work, recheck and pause with
the missing prerequisite and resume point. Never invent a substitute API.
On resume, verify the handoff again and reuse verified native work.
Run each gate's checks, fix failures and record commands and results.
Finish with an independent read-only review of native ownership, reflow and
ARM loading, address findings, then rerun affected checks. Report blockers
and skipped checks explicitly. Do not commit, publish or modify a persistent guest.
```

## Parallel work and ownership

Start this goal alongside the [ink_documents goal](INK_DOCUMENTS.md) in the
same checkout. The documents goal owns its package, shared test discovery,
workspace dependency resolution and shared documentation during parallel work.
The CRE goal owns its native sources, fixture generator, native tests and
package-local instructions. Keep downloads and artifacts under `build/ink_cre/`.
Defer manifest changes, `dart pub get`, workspace formatting and edits to
`dart_test.yaml`, the root README and documentation index until handoff.

## Outcome and boundaries

A headless Dart example opens a local, unencrypted, text-based EPUB, lays it
out, renders readable grayscale pages, turns pages and restores a passage
after changing font size, changing viewport and restarting the process.
A caller uses only [ink_documents](../packages/ink_documents/README.md)
after constructing the [ink_cre](../packages/ink_cre/README.md) adapter.

Implement the adapter against the delivered shared API. Keep engine code,
native dependencies and fonts optional for other apps. Leave InkReader, storage, MuPDF, ink_ui and the pre-paginated
`sh build.sh reader` benchmark unchanged. Defer other formats, DRM support,
search, selection, annotations, library UI, page prefetch and device deployment.
This milestone demonstrates the adapter, not full EPUB conformance.

## 1. Prove the engine and build path

- Start with [KOReader's CREngine fork](https://github.com/koreader/crengine).
  Inspect [LVDocView](https://github.com/koreader/crengine/blob/master/crengine/include/lvdocview.h)
  and the selected revision's build files, font initialization, styles,
  bookmark serialization and draw buffer implementation. Record the exact
  revision, source verification, required dependencies, build options and
  license files. Document distribution obligations and unresolved questions
  before shipping. Do not depend on a local KOReader installation.
- Put reproducible build scripts and a thin C++ bridge under
  `packages/ink_cre/native/`. Keep fetched sources and outputs in
  `build/ink_cre/` with separate host and ARM directories. Use a known,
  licensed font and explicit resource paths. Avoid system font discovery.
- Generate a small original EPUB fixture with two spine items, distinct
  chapter markers, Unicode text and enough unique paragraphs to span many
  pages. Include a late passage whose page changes during reflow. Use the
  same file on both targets. No personal books or precomputed pagination.
- First prove native open, pagination, drawing and bookmark round-trip on
  macOS. Cross-build and load a minimal ARM probe early. The [UI cross image](../packages/ink_ui/native/Dockerfile)
  provides a C compiler and QEMU. Supply the ARM C++ toolchain and required
  libraries separately for CRE. Check runtime dependencies and symbol versions.
- Export a small versioned C ABI with opaque handles, fixed-width values,
  explicit buffer lengths, status codes and documented ownership. Catch C++
  exceptions at the boundary. Release partially initialized resources on
  failure. Make font and engine global lifetime explicit. Serialize access
  where required and reject unsupported concurrent sessions predictably.

**Pass when** a clean adapter build produces a readable host page, a bookmark
resolves after relayout, and an ARM probe loads the built library under QEMU.
Record the upstream symbols and pixel conventions actually observed before
designing the Dart boundary. If a required capability is missing, document
the failure before changing engine or target.

## Handoff before gate 2

1. Check that the documents goal has finished its contract and released
   shared files. Use its completion report or updated package status and
   verification evidence. An export file or test discovery entry alone
   does not establish readiness.
2. Inspect `packages/ink_documents/lib/ink_documents.dart` and its public
   types. Confirm the engine and reflow backend cover open, layout, region
   rendering, page-start capture, location resolution and close. Verify
   lifecycle, reflow and fixed-layout suites exist and run
   `dart test packages/ink_documents/test` from the root. Require passing
   tests against the actual checkout.
3. If either check is pending, use remaining independent work to test
   native cleanup, malformed input, crop accuracy and repeated reflow.
   Recheck once after that work. If still blocked, report completed checks,
   artifact paths and the exact missing condition. Pause without marking
   the goal complete. On resume, repeat this checklist and rerun affected
   native checks if inputs changed. Avoid polling or rebuilding unchanged work.
4. Once ready, reread shared files before editing. Preserve all other
   registrations and dependencies. Keep `packages/ink_documents/` read-only
   throughout. Report contract gaps to its owner.

## 2. Connect the shared contract

- Verify the [document contract](INK_DOCUMENTS.md) and its tests against
  the actual public export. Use the delivered names. Report any material
  mismatch before changing shared semantics. Add `lib/ink_cre.dart`, declare
  the workspace dependency on `ink_documents` and a compatible `test` dev
  dependency in `ink_cre`. Register its tests in [dart_test.yaml](../dart_test.yaml).
- Map local open, optional metadata, asynchronous session lifetime, pixel
  viewport and font size to CRE. Return layout snapshots with zero-based
  page references. Reject foreign and stale pages. The caller owns the
  current index and document key. Keep native cursor changes internal.
- Map native failures to shared categories, including unreadable, malformed,
  unsupported and locked input when identifiable. Keep paths and diagnostics
  out of public errors. Validate finite bounds and byte counts before native
  calls and document an overflow-safe allocation limit for ARM.
- Reuse the shared consumer scenarios against the real adapter as operations
  land. Cover overlapping requests, close during work, repeated close and
  cleanup after failure. Do not use fixture engines as evidence for CRE.

**Pass when** the existing document suites pass and the adapter consumer
compiles against the shared API with only construction specific to CRE.

## 3. Bind and render real pages

- Load the library through Dart FFI using a deterministic path and check ABI
  compatibility. Bind only the operations needed above. Document the calling
  isolate and any blocking work. Keep layout and rendering out of paint loops.
- Configure single-page mode with no engine chrome. Verify source stride and
  polarity, normalize pixels once and avoid redundant page copies. Start
  without a Dart page cache. Return tightly packed Gray8 (black 0, white 255).
  Support full pages and in-bounds crops at requested dimensions. Compare
  a 1:1 crop with the same bytes in a full render and test nonuniform scaling.
  Avoid a full-page intermediate for small crops. Document any engine limits.
  Bound native caches where supported and document
  any remaining limits. Never expose freed native memory.
- Add a headless example under `packages/ink_cre/example/` that accepts a
  path, layout and output directory and writes PGM files plus page diagnostics.
  Use the same adapter and public API as a future reader.

**Pass when** page A → B → A yields distinct adjacent text pages and identical
A pixels at fixed settings. Inspect the PGM for legible upright text, margins
and polarity. Test first/last bounds, missing library, bad path, corrupt EPUB,
invalid dimensions, repeated close, use after close and retained page bytes.
A native test command must fail clearly if its prerequisites are absent.

## 4. Preserve the passage

- Capture a native content anchor at the first visible text before reflow.
  Resolve it in the new layout and display its containing page. Have the caller keep the
  anchor through repeated settings changes until the user navigates. Define
  behavior for a page with no text. Page numbers and percentages are unsuitable
  as the primary location.
- Use the shared versioned envelope, adapter namespace and caller’s book key. Reject
  malformed, incompatible and wrong-book locations without silently jumping
  to the beginning. Keep persistence in the caller. Define recovery if a
  relayout fails so stale page indexes cannot be used.
- Use a test-only native inspection helper if necessary to check the visible
  text range independently of the returned location. Do not add text
  extraction to the shared API solely for this test.

**Pass when** a known late marker at the anchor remains on the displayed page
after larger type, a narrower viewport, repeated changes and a fresh process
restoring the serialized location. Require a page count and index change in
at least one case. Check a chapter boundary, a different EPUB and a damaged
token. Comparing a saved token to itself is insufficient.

## 5. Verify the complete adapter

- Provide documented, repeatable host and ARM commands under the adapter.
  Compile the example with `dart compile exe --target-os=linux --target-arch=arm`
  and an explicit input and output. Stage the bridge, transitive libraries,
  font, styles and fixture. Run the Dart executable under `qemu-arm` with the
  matching armhf sysroot, from outside the source directory. Exercise open,
  navigation, render, reflow, reopen and close. Check semantic results on each
  target without requiring byte-identical rasterization across platforms.
- Measure cold open through first render, subsequent page turns, relayout,
  raster bytes and memory over repeated open/render/close cycles. Report
  configuration and sample counts. Investigate sustained growth with native
  leak diagnostics. Distinguish emulator overhead from device measurements.
- Update the ink_cre README, workspace status and the documentation index with
  actual commands, limitations and results. Include an example consuming the
  shared contract. Keep generated outputs out of source control.

Run from the workspace root after dependency changes and with host artifacts
prepared for native tests.

```sh
dart pub get
dart pub workspace list
dart format --output=none --set-exit-if-changed packages/ink_documents packages/ink_cre
dart analyze packages apps benchmarks
dart test packages/ink_documents/test
dart test packages/ink_cre/test
dart test
git diff --check
git status --short
```

Format affected Dart files before the formatting check. Inspect new files
directly when untracked. If packaging or the Kindle bridge changes, also run
`sh build.sh ui && ./emulate.sh --test`. That checks the counter only.
Run panel tests if the emulator panel changes per [AGENTS.md](../AGENTS.md).

**Done when** all five gates have evidence, independent review findings are
resolved, and the final report lists exact reproduction commands, measurements,
remaining limitations and separate results for macOS host, ARM user-mode,
simulator, full guest and physical Kindle. Mark untested environments explicitly.
Simulator UI, panel behavior and hardware validation are outside this goal.
