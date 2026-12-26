# ink_cre 0.2 implementation plan

## Goal to run

```text
/goal Fully implement ink_cre v0.2 according to docs/INK_CRE_0.2.md. Follow AGENTS.md. Deliver every phase and acceptance gate using real generated EPUBs and the production CREngine bridge. Preserve existing reading and saved locations. Independently review native safety, Unicode, resource ownership and Kindle performance, fix findings and run all host, release, ARM and workspace checks. Report evidence and blockers separately. Do not commit or push.
```

## Outcome and boundaries

A caller supplies [CreEngine](../packages/ink_cre/lib/ink_cre.dart) to
[DocumentSession](../packages/ink_documents/lib/ink_documents.dart), opens a
local unencrypted EPUB, reads its details and cover, follows the outline and
internal links, searches for a phrase, selects it and restores the exact
highlight after closing and changing typography. Demonstrate this through
the public API on macOS and Linux ARM hard-float under QEMU.

Use [the shared capability matrix and limits](../packages/ink_documents/README.md#capability-matrix)
as the contract. Implement all optional interfaces below in the adapter.
Search, selection algorithms, clipping, range JSON and capability discovery
already live in Dart. Keep them there.

| Backend | Required CRE evidence |
| --- | --- |
| MetadataBackend | OPF language, publisher, multiple creators and identifiers |
| CoverBackend | Actual cover bytes decoded to a fitted Gray8 preview |
| OutlineBackend | Nested EPUB 3 navigation and EPUB 2 NCX, with advancing batches |
| LinkBackend | Page-local hit boxes and resolvable internal passages |
| TextBackend | Logical text and separators supporting incremental search |
| GeometryBackend | Ordered UTF-16 clusters with page-space ink boxes |
| ReflowRangeBackend | Stable start and exclusive-end text boundary locators |

Keep changes in [ink_cre](../packages/ink_cre/), plus relevant status and
verification documentation. Set its version to 0.2.0 and check workspace
consumers. Keep the existing `ink_documents: ^0.2.0` dependency. Preserve
the public constructor, `ink_cre.xpointer.v1` namespace, version 1 bookmarks,
default Roboto settings, original examples and one-book-per-loaded-bridge
rule. Keep the shared API compatible. Document any concrete contract blocker
before proposing a shared change. Leave InkReader UI, persistence, PDF,
DRM, remote resources, simultaneous books and physical deployment separate.

## 1. Establish a native baseline and fixtures

- Run the existing [host verification](../packages/ink_cre/tool/verify_host.sh)
  and adapter tests before edits. Record page counts, bookmark behavior,
  render timings and memory. Preserve a real pre-upgrade serialized location
  for the unchanged original book and verify it after the upgrade.
- Extend [fixture.py](../packages/ink_cre/native/fixture.py) without changing
  existing fixtures. Generate deterministic original EPUB 2 and 3 files with
  known metadata, nested headings, fragment links across chapters, a wrapped
  link, an external link, distinct JPEG and PNG cover and inline artwork,
  image-only content and a long searchable passage. Include repeated terms,
  split inline elements, explicit whitespace, soft hyphens, combining marks,
  supplementary characters and mixed-direction text. Use fonts with known
  coverage for geometry assertions. Include a minimal book without optional
  resources, malformed input, broken destinations and oversized image cases.
- Keep expected strings, destinations and asymmetric pixel patterns independent
  of adapter output. Generate under `build/ink_cre/`. Never use private books.
  Inspect the pinned engine in the build tree. Change build inputs in the
  repository and keep the extracted dependency reproducible.

**Gate** — The original native and Dart checks pass. Generated EPUBs have
known contents and identities. Describe how old locations will be checked.

## 2. Production bridge and worker lifetime

- Extend [bridge.h](../packages/ink_cre/native/bridge.h),
  [bridge.cpp](../packages/ink_cre/native/bridge.cpp) and Dart FFI together.
  Version the changed ABI and reject mismatched libraries before using new
  symbols. Keep test-only probes behind `INK_CRE_TEST`. Production methods
  must work with that flag off. Preserve the ability of existing tests to
  inject layout failures and independently inspect visible text.
- Use fixed-width fields, explicit UTF-8 lengths, checked counts, bounded
  buffers and documented ownership. Check size arithmetic on 32-bit ARM
  before allocating or copying. Enforce [DocumentLimits](../packages/ink_documents/lib/src/features.dart)
  in native code and validate decoded data in Dart. Never silently truncate
  text, tokens or geometry. Contain C++ exceptions, free temporary data on all
  exits and preserve safe failure categories. Keep paths, excerpts, queries
  and tokens out of errors and logs.
- Run blocking native work, including open, layout, extraction, rendering and
  close, on a long-lived worker isolate per active backend. Keep handles and
  CRE global access inside the worker and use the existing process-wide lock.
  Transfer independent buffers with bounded copies. Preserve existing session
  overlap rejection, close draining and shared completion. Handle worker
  startup, failure, pending replies, cleanup and retry without hangs or leaked
  ports. Never terminate a worker while it owns a live handle during normal close.
- Test old or incomplete libraries, missing fonts, failed open, concurrent
  open rejection, failed relayout rollback, close during extraction and
  rendering, repeated close and successful reopen. Use deterministic signals
  to prove the caller can process events while native work is pending.

**Gate** — Original reading tests still pass. Verify worker isolation,
resource release and byte ownership after close. Keep the release and test
library modes independently verifiable.

## 3. Typography, images and book information

- Replace hard-coded font selection with backward-compatible, opt-in trusted
  font and fallback configuration on the engine. Keep viewport and size in
  `ReflowLayout`. Exercise a second face and line spacing, including reflow,
  rollback, missing fonts and returning to defaults. Verify actual rendered
  glyphs and logical ordering for combining and bidirectional samples. Use
  the pinned engine's shaping and bidi support where needed.
- [CMake](../packages/ink_cre/native/CMakeLists.txt) currently disables image
  decoders and advanced shaping. Enable the required PNG, JPEG and typography
  support consistently on host and ARM. Update [Docker inputs](../packages/ink_cre/native/Dockerfile),
  [cross-build](../packages/ink_cre/native/arm.sh) and
  [staging](../packages/ink_cre/native/stage.sh). Check architecture, runtime
  dependencies, license notices, source pins and bundled font permissions.
  Do not rely on fonts or libraries installed only on the developer machine.
- Read package metadata through CRE or a bounded native package reader where
  CRE drops fields. Preserve contributor order and Unicode. Keep original
  title and author getters. Support manifest cover declarations for EPUB 2
  and 3. Inspect `getCoverPageImageStream` and `getCoverPageImage`. A missing
  cover returns null. Never substitute generated artwork or a page screenshot.
- Fit cover previews without distortion and render inline images at their
  correct position with grayscale conversion and alpha over white. Validate
  archive expansion, source dimensions, decode memory and destination pixels
  before allocation. Document concrete byte, dimension and cache ceilings.
  Reject unsafe archive paths and external resources without fetching them.
  Keep image-only pages renderable and searchable as empty text.

**Gate** — Compare expected metadata, image aspect ratio, alpha, orientation
and sampled gray patches with tolerances for JPEG. Verify cropped image
rendering, missing and damaged artwork, excessive dimensions and continued
operation after failure. Retain cover and page bytes across relayout and close.

## 4. Logical text, geometry and search

- Build a single consistent mapping between visible CRE DOM text boundaries,
  logical UTF-16 offsets and rendered page coordinates. Start with
  `getPageDocumentRange` and the pinned engine's range and glyph APIs.
  The existing test-only `CRE_TEST_TEXT` may serve as a probe. Use actual
  layout data in production. Avoid OCR, estimated character widths and
  reading the entire book into Dart.
- Implement [TextBackend and GeometryBackend](../packages/ink_documents/lib/src/text.dart).
  Preserve logical reading order, paragraph breaks and visible whitespace.
  Define how collapsed spaces, discretionary hyphens, inline nodes and page
  splits map to text. Return empty, space or LF separators according to
  content. A soft wrap must not insert an extra word boundary. Ensure the
  same passage stays searchable across font and viewport changes.
- Convert CRE character positions to Dart UTF-16 explicitly. Never bisect
  surrogate pairs, combined glyphs or ligatures in selection geometry. Support
  disjoint rectangles, right-to-left runs, no-ink whitespace and clipping.
  Account for margins and page origin once. Preserve the reader's current
  position when inspecting arbitrary pages. Keep any mapping cache bounded
  to a documented number of pages and bytes, invalidating on layout change.
- Exercise shared `layout.search` with tiny page and hit budgets, case modes,
  zero-hit continuation, repeated matches and a phrase crossing a real page
  break. Compare expected offsets, reconstructed text and hit order across
  batches. Instrument calls to show search never rasterizes pages, requests
  geometry unnecessarily or scans ahead after the caller stops.

**Gate** — On real files, verify known words against rendered ink, hit/miss
points, forward and reversed drags, multiline and cross-page selections and
fractional crop/zoom overlays. Check exact logical text independently of
geometry. Exercise empty pages and over-limit output.

## 5. Outline, internal navigation and durable highlights

- Traverse CRE's `getToc()` or equivalent in reading order. Preserve nested
  headings and non-clickable parents. Return bounded batches with valid depth
  transitions, stable offsets and no repeat or skip. Test EPUB 3 navigation,
  EPUB 2 NCX, no outline and a batch boundary inside a subtree.
- Inspect `getCurrentPageLinks` and DOM ranges. Return only internal targets
  with in-bounds boxes on the requested page. Resolve relative chapter paths
  and fragments without navigating the view. For element targets locate a
  corresponding visible passage. Distinguish unresolved destinations from
  valid headings. Never redirect failures to page zero or execute actions.
- Implement [ReflowRangeBackend](../packages/ink_documents/lib/src/ranges.dart)
  with versioned opaque text-boundary tokens tied to stable DOM positions.
  Handle start and exclusive-end affinity, including node, chapter, page
  and document ends. Keep page-start bookmarks and text endpoints distinct.
  Validate syntax, length, node type, offsets and canonical resolution before
  dereferencing untrusted positions. Missing or incompatible anchors fail
  with `invalidLocation`. Preserve the original anchors through each reflow.

**Gate** — Follow a link and an outline entry to an independently verified
passage. Save a multi-page search hit and a dragged selection as JSON. Close,
reopen in a fresh process, change font size, width and face, then return to
the original layout. Require identical selected text, updated visible boxes
and no drift. Test corrupted and foreign ranges and unchanged 0.1 bookmarks.

## 6. Integration, performance and release verification

- Add a headless public-consumer example and tests using real generated files.
  After engine construction use only `ink_documents` operations. Exercise all
  advertised capabilities and supported empty states. Include a release smoke
  path independent of test symbols. Wire these into both verification scripts,
  including ARM AOT executables, fixtures, fonts, codecs and offline loader
  checks. Keep the existing 0.1 regression scenarios.
- Extend [check.dart](../packages/ink_cre/tool/check.dart) or an adjacent
  driver to exercise repeated open, layout, search, select, restore, render
  and close cycles. Record host and emulated ARM timings, retained memory
  after warmup, peak usage, staged size and dependency changes against the
  baseline. Investigate growth, excessive copies and regressions before
  acceptance. Use deterministic resource counters where RSS is inconclusive.
- Independently review FFI ownership, buffer limits, worker shutdown, text
  mapping and bookmark compatibility. Fix findings and rerun affected checks.
  Update the package README, shared capability matrix, workspace overview
  and [index](README.md) with verified behavior, limits and commands. Preserve
  MuPDF status. Report native host, emulated ARM, simulator and physical
  hardware evidence separately. QEMU user mode cannot establish Kindle
  firmware compatibility, panel quality or actual touch latency.

Run from the checkout root. Follow the [build guide](../packages/ink_cre/README.md#build-and-verify)
for prerequisites. Format only changed Dart files. Run the new production
smoke against each release build before rebuilding in test mode. Provide
the exact smoke commands in the README and make them part of verification.

```sh
dart pub get
dart pub workspace list
sh packages/ink_cre/tool/verify_host.sh
dart test packages/ink_documents/test packages/ink_cre/test
INK_CRE_TEST=OFF sh packages/ink_cre/native/build.sh host
INK_CRE_TEST=OFF sh packages/ink_cre/native/build.sh arm
sh packages/ink_cre/tool/verify_arm.sh
sh packages/ink_cre/tool/verify_host.sh
dart format --output=none --set-exit-if-changed packages/ink_cre
dart analyze packages apps benchmarks
dart test
git diff --check
git status --short
```

Inspect untracked files directly. Report each gate with its evidence and
any remaining blocker. A fixture backend, an exported symbol or a successful
build alone cannot establish feature support. Keep generated artifacts under
the existing build tree and preserve unrelated work.
