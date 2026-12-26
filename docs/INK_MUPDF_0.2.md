# ink_mupdf 0.2 implementation plan

## Goal to run

```text
/goal Fully implement ink_mupdf v0.2 according to docs/INK_MUPDF_0.2.md. Complete all six phases and every acceptance criterion. Follow AGENTS.md. Implement every optional ink_documents v0.2 fixed-layout capability using real MuPDF, including metadata, cover previews, navigation, structured text, geometry, search, selection, durable highlights and worker isolation. Preserve existing rendering, saved locations and viewer behavior. Independently review native safety, Unicode, coordinate transforms, memory, resource ownership and Kindle performance. Fix findings and run all host, release, simulator, emulated ARM and workspace checks. Report evidence and blockers separately. Do not commit or push.
```

## Outcome and scope

A caller opens a local PDF with [MuPdfEngine](../packages/ink_mupdf/lib/ink_mupdf.dart)
and [DocumentSession](../packages/ink_documents/lib/ink_documents.dart), inspects
book information, follows a named destination, searches across pages, drags
a selection and restores both highlights in another process. The overlays
must match visible ink on cropped, intrinsically rotated and zoomed pages.
Demonstrate the workflow on macOS and Linux ARM hard-float under QEMU.

Use the [shared contract](../packages/ink_documents/README.md#capability-matrix)
and [0.1 regression record](INK_MUPDF.md). Keep implementation, examples and
tests in [ink_mupdf](../packages/ink_mupdf/), plus relevant status documentation.
Set the package version to 0.2.0. Preserve `ink_documents: ^0.2.0`, the
`MuPdfEngine({String? libraryPath})` constructor and setup failures, namespace
`ink_mupdf`, version 1 locations, independent sessions and fixed layout.
Keep the public Dart API compatible. Identify any real contract blocker before
proposing a shared change. Leave CRE and InkReader untouched.

| Backend | Required PDF behavior |
| --- | --- |
| MetadataBackend | Title and author getters plus available language, publisher, identifiers and contributors |
| CoverBackend | Bounded Gray8 preview from embedded first-page thumbnail artwork, null when absent |
| OutlineBackend | Nested, ordered bookmarks, non-clickable headings and advancing batches |
| LinkBackend | Internal link rectangles and fixed-page destinations with normalized points |
| TextBackend | Stable per-page logical text and separators for incremental search |
| GeometryBackend | UTF-16 clusters with clipped visible-page boxes derived from glyph quads |
| FixedRangeBackend | Stable page and offset pairs across reopen for the same document revision |

Keep capability discovery, literal search, selection, clipping, range JSON
and validation in ink_documents. Highlights are app-owned data. Do not edit
PDFs, add PDF annotation writing, OCR, password entry, forms, external actions,
network access, arbitrary viewer rotation or device deployment. Keep the
existing viewer as the UI regression path. Add a headless public example
for the complete workflow.

## 1. Baseline and deterministic PDFs

- Run the existing [build and checks](../packages/ink_mupdf/README.md#build-and-verify)
  before implementation. Record the pinned MuPDF version, native exports,
  dependencies, sizes, render timings and RSS. Save a genuine serialized 0.1
  location on the rotated second page with a nonzero normalized point as a
  literal regression input. Retain an old library under the build tree for
  ABI mismatch testing. Preserve the original PDFs, native probe and 100-cycle test.
- Extend [fixture generation](../packages/ink_mupdf/tool/fixture.py) with
  deterministic, self-authored files under `build/ink_mupdf/`. Include
  asymmetric nonzero crop origins, portrait and landscape, 0/90/180/270
  degree page rotations, mixed page sizes, a non-default UserUnit and
  fractional coordinates. Put known ink patches, link rectangles and text
  inside, outside and across crop edges. Calculate expected visible points
  and pixel samples independently of the adapter.
- Include Unicode Info and XMP fields with explicit precedence conflicts,
  catalog language, multiple creators and identifiers, a first-page /Thumb
  with asymmetric gray patches, and files missing optional resources. Include
  a scanned image-only page and a blank page. Use original or redistributable
  embedded fonts with explicit ToUnicode mappings and retain their notices.
- Include repeated words, split drawing operations, whitespace, multiline
  text, columns, combining marks, a supplementary scalar, a ligature mapping
  to multiple scalars, mixed RTL/LTR and a known phrase across a page break.
  Author an independent expected text and position table. Include nested
  outlines, named and explicit destinations, overlapping links, broken
  targets, external actions and hostile or oversized optional data.
- Keep locked, unreadable, non-PDF, malformed and damaged-stream coverage.
  Include a valid page after a failing page. Use generated inputs only.

**Gate** — Original native, Dart and ARM checks pass. The recorded location,
fixture identities, text, destinations, sample pixels and baseline measurements
are available before replacing the bridge.

## 2. Native ABI, ownership and worker lifetime

- Extend [bridge.h](../packages/ink_mupdf/native/bridge.h),
  [bridge.c](../packages/ink_mupdf/native/bridge.c) and Dart FFI together.
  Move the private ABI from 1 to 2. Check the version before binding added
  symbols. Keep constructor validation for missing, old and incomplete
  libraries. Resolve paths consistently from both package and workspace roots.
- Replace the per-render `Isolate.run` and borrowed handle address with a
  long-lived worker per open backend. Create, use and dispose the MuPDF
  context and document exclusively there. Run open, bounds, metadata,
  navigation, extraction, rendering and close off the caller. Respect MuPDF
  context serialization. Two documents must remain independently usable.
  Transfer owned results only, with bounded copies and no native addresses
  in messages. Preserve synchronous getters using data returned during open.
- Use fixed-width ABI fields, explicit UTF-8 byte lengths and documented
  ownership. Check counts, byte arithmetic, finite coordinates and capacity
  before allocation or copying on 32-bit ARM. Apply [DocumentLimits](../packages/ink_documents/lib/src/features.dart)
  in native code and validate decoded data in Dart. Fail explicitly on
  overflow or malformed output. Never return truncated successes.
- Keep throwing MuPDF calls within `fz_try`, `fz_always` and `fz_catch`.
  Use `fz_var` for values live across longjmp. Drop partially constructed
  objects, streams, pages, lists, devices, pixmaps and buffers exactly once.
  Check cookies for recoverable content errors. Keep paths, queries, metadata,
  URLs, excerpts and native diagnostics out of failures and logs.
- Preserve overlap rejection, close draining and repeated close completion.
  Handle worker startup, unexpected exit, pending requests and failed open
  without hanging or leaking ports. Never kill a live worker on normal close.
  Add test-only synchronization and resource counters behind
  `INK_MUPDF_TEST`. Pass the flag through both host and Docker builds.
  Release behavior must work with instrumentation compiled out.

**Gate** — Exercise deterministic pending render and extraction, caller event
progress, close during work, failed startup and retry, independent sessions,
failed operations followed by valid work, and retained output after close.
Verify actual ABI 1 rejection and original crop, zoom, lock and error behavior.

## 3. Book details and embedded artwork

- Inspect the pinned `fz_lookup_metadata`, PDF Info, catalog /Lang and XMP
  APIs. Decode PDF strings to well-formed Unicode. Prefer explicit Info title
  and author for the getters, fall back to XMP where absent. Preserve ordered
  XMP creators and contributors, publisher, language and identifiers where
  supplied. Prefer catalog language. Use an unsplit Info author as a single
  fallback contributor. Never invent fields from filenames, producer strings
  or internal object IDs. Return null or empty lists for missing values.
- Bound decoded metadata streams and XML work before parsing. Disable
  external resolution. Handle incomplete or malformed optional fields
  without losing basic rendering. Enforce the shared item and label ceilings.
- Use the first visible page's embedded PDF /Thumb image as cover artwork.
  Resolve indirect objects, inspect dimensions before decoding, account
  for masks and color conversion, fit without distortion and composite over
  white. Honor the thumbnail's displayed orientation exactly once. Return
  independent tightly packed Gray8 samples. A missing thumbnail returns null.
  Document how callers can use the existing page renderer for a first-page
  preview when no artwork exists.
- Document and enforce encoded, decoded, dimension, sample and output caps.
  Preserve the 16 MiB per-document MuPDF store and 8,388,608 output-pixel
  limit. Include codec scratch space and transfer copies in the memory review.
  Reject corrupt or oversized resources safely and keep the next page usable.

**Gate** — Verify exact Unicode fields, precedence and order, missing fields,
aspect ratios, gray patches, transparency, missing and damaged thumbnails,
oversized resources and retained bytes after relayout and close.

## 4. Structured text, geometry and incremental search

- Inspect the pinned Fitz structured-text headers and implementation.
  Start with `fz_new_stext_page_from_page_with_cookie` or an equivalent
  bounded device. In the pinned Makerules, `extract=no` disables DOCX output.
  Verify structured text with a real probe before changing build flags.
  Keep JavaScript, network and unrelated export dependencies disabled.
- Define a deterministic extraction policy for blocks, lines, spaces,
  synthetic gaps, hyphens, ligatures, ActualText, missing mappings and bidi
  runs. Use MuPDF logical data and ToUnicode. Document limits for untagged
  columns and ambiguous encodings. Respect PDF copy permissions and test
  the restricted case without affecting allowed rendering. No OCR or
  fabricated text. Blank and image-only pages return empty text and geometry.
- Build text and geometry from the same ordered source. Convert Unicode
  scalars to UTF-16 offsets explicitly. Preserve source whitespace and
  choose deterministic empty, space or LF page separators. Never split a
  surrogate pair, combining sequence or shared glyph in cluster geometry.
  Use real glyph quads, allow multiple boxes and no-ink whitespace, and
  clip to the visible page. Keep exact search offsets inside clusters.
- Share one coordinate convention with `ink_pdf_size` and `ink_pdf_render`.
  Use top-left visible page points after intrinsic crop, rotation and scale.
  Verify what MuPDF already transformed. Apply the page origin only once.
  Map overlays through `RenderRegion` in Dart. Test fractional crops,
  unequal output scaling, rotated text, gaps, edges and out-of-crop ink.
- Extract one requested page at a time. Bound native structured-text work
  as well as serialized results. Drop temporaries promptly. Document any
  cache's page and byte limits, invalidation and ownership. Search must
  never render, transfer geometry or scan ahead when the caller stops.
  Use call counters to check page budgets, including resumed pages.
- Exercise shared search with one-page and one-hit batches, both case modes,
  zero-hit continuations, repeated hits and the cross-page phrase. Compare
  all offsets and reconstructed fragments with the independently authored
  expectations. Verify forward and reverse drags, multiline selections,
  partial ligatures and clipped boxes against rendered ink.

**Gate** — Exact logical text and cluster boundaries survive repeated loads,
zoom and crop. Search order and continuations agree across budgets. Verify
empty pages, excessive text, cluster and box counts, damaged content and
recovery with the real bridge.

## 5. Navigation and durable highlights

- Use the pinned outline iterator or equivalent bounded traversal. Preserve
  depth-first order, headings without targets and valid transitions across
  batches. Avoid rescanning the entire prefix on every sequential batch.
  Handle empty outlines, invalid nodes, cycles, excessive depth and labels.
  Verify one-entry batches inside a subtree and restarting an earlier cursor.
- Inspect `fz_load_links`, `fz_resolve_link_dest` and the PDF destination
  code. Support direct and named internal GoTo targets including XYZ, Fit,
  FitH, FitV and FitR. Convert the resolved destination on the **target**
  page to a zero-based `FixedTarget` and normalized point. Document defaults
  for unspecified axes and fit modes. Check page references and finite
  coordinates before normalization. Never redirect an invalid target to page zero.
- Return page-local clipped link rectangles in deterministic order. Test
  multibox links, rotation, overlap priority, inclusive left/top and exclusive
  right/bottom edges, misses and taps mapped back from a cropped raster.
  Omit broken or external links. Preserve a heading with a null destination
  where appropriate. Never execute URI, remote GoTo, Launch or script actions.
- Implement [FixedRangeBackend](../packages/ink_documents/lib/src/ranges.dart)
  using the same extraction offsets across reopen. Use the shared version 1
  range codec. Save a search hit and a reversed drag as JSON. In a fresh
  process reopen the same revision and require identical text, page indices,
  UTF-16 offsets and correctly repositioned visible boxes at different zoom
  and crop settings. Test separators, exclusive page and document ends,
  corrupt, foreign, stale and out-of-bounds positions. Retain the original
  0.1 bookmark unchanged and verify its page, point and actual content.

**Gate** — Follow a link and a nested outline entry to independently verified
points on a rotated, cropped page. Restore both saved highlights and the
legacy location across processes on host and ARM. Verify geometry without
mutating the active page or original PDF.

## 6. Consumer, performance and release verification

- Add a headless example under `packages/ink_mupdf/example/` using only
  ink_documents operations after constructing the engine. Check every
  capability and supported empty state. Run twice with the same output
  directory to prove persistence. Keep the [viewer](../packages/ink_mupdf/example/viewer.dart)
  and [original smoke](../packages/ink_mupdf/tool/smoke.dart) working.
- Add `tool/verify_host.sh` and extend [arm_smoke.sh](../packages/ink_mupdf/tool/arm_smoke.sh).
  Each builds its own target and runs both consumer passes. Keep test
  hooks and probes out of release-only consumers. Inspect exported symbols
  in both modes. Use fresh ARM staging, AOT executables, generated PDFs,
  the matching loader and runtime libraries. Verify armhf architecture and
  every loaded dependency offline, with no accidental host fallback.
- Keep setup tests independent of native artifacts. Put real PDF coverage
  in [integration_test](../packages/ink_mupdf/integration_test/) and run it
  explicitly. Extend stress checks over 100 host cycles and at least 20 ARM
  cycles through open, metadata, preview, outline, links, search, selection,
  restore, render and close. Record first and warm timings, peak RSS, retained
  RSS after warmup, live resources and staged sizes against baseline. Run
  the native leak check with feature paths exercised. Investigate growth,
  repeated decoding, excess copies and performance regressions.
- Verify the simulator viewer with Next, Previous, disabled end controls,
  Close, locked and malformed files. Check stable idle frames and repaint
  bounds with Show refresh or equivalent headless instrumentation. Separate
  simulator, emulated ARM and physical-device evidence. QEMU user mode
  cannot verify Kindle firmware, actual memory pressure, ghosting or latency.
- Independently review FFI ownership, exceptions, worker shutdown, input
  limits, Unicode, coordinate transforms and Kindle costs. Fix findings
  and rerun affected checks. Update the package README, workspace overview,
  [capability matrix](../packages/ink_documents/README.md#capability-matrix)
  and [index](README.md). Preserve CRE status. Document build prerequisites,
  source pins, notices, ABI migration, preview policy and extraction limits.

### Verification sequence

Run from the checkout root. The two verify scripts must support the commands
below after implementation. The existing build script, integration suite and
ARM smoke are the starting point for phase 1. Run release smoke before
rebuilding in test mode. Format only changed Dart files.

```sh
dart pub get
dart pub workspace list
sh packages/ink_mupdf/tool/build.sh mac
sh packages/ink_mupdf/tool/verify_host.sh
dart test packages/ink_documents/test packages/ink_mupdf/test
dart test packages/ink_mupdf/integration_test -r expanded
(cd build/ink_mupdf && leaks --atExit -- ./mac/probe)
INK_MUPDF_TEST=OFF sh packages/ink_mupdf/tool/verify_host.sh
INK_MUPDF_TEST=OFF sh packages/ink_mupdf/tool/arm_smoke.sh
sh packages/ink_mupdf/tool/arm_smoke.sh
sh packages/ink_mupdf/tool/verify_host.sh
./simulate.sh packages/ink_mupdf/example/viewer.dart
dart format --output=none --set-exit-if-changed packages/ink_mupdf
dart analyze packages apps benchmarks
dart test
git diff --check
git status --short
```

**Final gate** — Report all six gates with measured evidence, commands,
remaining limitations and any blocked verification. Inspect untracked
files directly when there is no tracked baseline. A successful build,
an advertised interface or a fixture-only backend cannot establish support.
Keep generated artifacts under `build/ink_mupdf/`. Preserve unrelated work.
Do not commit or push.
