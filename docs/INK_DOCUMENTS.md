# ink_documents 0.1 contract and verification

## Goal

The pure Dart API in [ink_documents](../packages/ink_documents/)
lets one reader open a local document through an application-selected
adapter, lay it out, navigate, render grayscale pixels, save a location,
close, reopen and resume. The [shared consumer tests](../packages/ink_documents/test/session_test.dart)
run that flow with both deterministic fixtures. The [page tests](../packages/ink_documents/test/pages_test.dart)
cover reflow, location validation, region rendering and zoom.

See the [package README](../packages/ink_documents/README.md) for a complete usage example.
The [benchmark book](../experiments/flutter_counter/lib/book.dart) already
relocates a chapter and word across two precomputed editions. Use that behavior
as a regression scenario without importing the prototype or requiring generated
book data. Real EPUB and PDF decoding require separate adapter goals.

## Package boundaries

| Owner | Responsibility |
| --- | --- |
| ink_documents | Public Dart interfaces, validated values, location encoding, page geometry, grayscale output and shared failure semantics |
| [ink_cre](../packages/ink_cre/) | Native handles, EPUB parsing, typography, pagination and passage resolution |
| [ink_mupdf](../packages/ink_mupdf/) | Native handles, PDF parsing, page bounds, rotation normalization and rasterization |
| [InkReader](../apps/ink_reader/) | Adapter selection, document identity, current position, controls, bookmark records, persistence and refresh policy |

Use one public export at `lib/ink_documents.dart`. Keep runtime dependencies
limited to the Dart SDK. Never expose engine handles, UI classes or storage
models. Keep fixture implementations under `test/`.

<a id="proposed-contract"></a>

## Contract

[DocumentSession](../packages/ink_documents/lib/src/session.dart) serializes access by
rejecting overlapping calls. [DocumentLocation](../packages/ink_documents/lib/src/location.dart)
encodes version 1 locations. [RenderRegion](../packages/ink_documents/lib/src/geometry.dart)
maps between source and destination coordinates.

1. **Open and close.** An injected engine opens a local path and returns a
   session with a layout kind and optional title and author. Use futures for
   engine work. Allow one operation at a time per session. Reject overlapping
   work explicitly. Closing rejects new work, waits for pending work and releases
   resources once, even after failure. Repeated close calls share completion.
   The adapter cleans up partial opens. Futures alone do not guarantee that
   native work runs off the UI isolate.
2. **Layout and navigate.** A successful layout returns a snapshot with a
   positive page count and zero-based page access. Reflow accepts a content
   area in pixels and font size in pixels. Fixed pages retain their intrinsic
   bounds across zoom levels. Reject mismatched options. A new successful
   layout invalidates previous page references, including for rendering.
   Reject foreign references. Keep next, previous and boundary behavior in
   the reader using index and count. Avoid a second mutable cursor.
3. **Resume.** Capture a page-start location and resolve it to the containing
   page under the current layout. For reflow, use an opaque adapter locator
   independent of pagination. For fixed layout, use a page index and normalized
   point so a reader can restore a viewport. Encode version, adapter namespace,
   app-supplied document key and payload as JSON-safe data. Validate on decode
   and resolution. Reject unknown versions, incompatible keys or adapters and
   missing anchors explicitly. Never silently jump to page zero. Keep the
   original anchor across repeated reflows until the user navigates.
4. **Render.** Define page bounds in adapter-normalized page units with a
   top-left origin, x right and y down. Request a full page or in-bounds
   source rectangle and explicit destination pixel dimensions. Map rectangle
   edges to output edges, with inverse mapping for hit tests. The caller
   chooses aspect ratio and fit. Return tightly packed row-major Gray8
   `Uint8List` data, black 0 and white 255, compatible with
   [Image.grayscale](../packages/ink_ui/lib/src/widgets/library_widgets.dart).
   Output must remain readable after another render or close. Avoid redundant
   copies, hidden page caches and full-page intermediates for small regions.
5. **Failures.** Distinguish unsupported, unreadable, malformed, locked,
   invalid-location and rendering/layout failures with stable categories.
   Document argument, range and lifecycle errors separately. Validate finite
   coordinates, positive dimensions, bounds and exact byte length in release
   mode. Check requested pixel counts against a documented adapter limit
   before allocation using overflow-safe arithmetic. Avoid leaking paths,
   native diagnostics or book contents in public errors.

## Acceptance criteria

1. **Public API and lifecycle.** Write a consumer test using only the public
   export and injected fixtures. Cover failed open, first and last pages,
   invalid indexes, concurrent requests, close during work, double close and
   use after close. Use deterministic completion signals instead of sleeps.
2. **Reflow and resume.** Use synthetic chapters with different page breaks
   at two font sizes. Verify a saved passage moves to a different page,
   survives JSON round-trip and reopening, and resolves back after a second
   reflow without drifting. Test chapter boundaries, stale pages, corrupt
   payloads and a locator from another book or adapter.
3. **Fixed layout and pixels.** Use two differently sized pages with an
   asymmetric known pixel pattern. Check full and cropped bytes, zoom without
   repagination, coordinate round-trips, retained output and invalid dimensions.
   Verify a fixed point survives reopening and zoom. Run shared lifecycle
   and navigation tests against both fixtures. Keep assertions on observable
   results so real adapters can run the same scenarios later.
4. **Integration and review.** Document a minimal open-to-close example with
   cleanup in `finally`. Update package and workspace status, the documentation
   index and this plan to reflect delivered behavior. Review the public API
   against both adapters and check that tests exercise production validation
   and geometry code. Do not count fixture behavior as native engine evidence.

## Verification

The package declares `test` as a dev dependency. Both suites are included via [dart_test.yaml](../dart_test.yaml).
From the workspace root run the following during implementation.

```sh
dart pub get
dart pub workspace list
dart format packages/ink_documents
dart test packages/ink_documents/test
dart analyze packages apps benchmarks
dart test
```

Confirm the root test run discovers the new suites. Inspect changes to the
single workspace lockfile and preserve unrelated work. Report failures and
any unverified behavior separately.

## Follow-up goals

The [CRE tests](../packages/ink_cre/test/cre_test.dart) and
[MuPDF integration suite](../packages/ink_mupdf/integration_test/pdf_test.dart)
exercise the 0.1 contract with real documents. The
[0.2 implementation plan](INK_DOCUMENTS_0.2.md) covers the next shared
reading features and keeps native adapter work separate.
