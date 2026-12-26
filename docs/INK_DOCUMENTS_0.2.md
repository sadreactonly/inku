# ink_documents 0.2 implementation plan

## Goal to run

```text
/goal Implement ink_documents 0.2 according to docs/INK_DOCUMENTS_0.2.md. Follow AGENTS.md. Complete every phase, including the shared Dart algorithms, optional adapter contracts, tests, examples, documentation and compatibility checks. Independently review the changes, fix issues and run all verification gates. Report native and fixture evidence separately. Do not commit or push.
```

## Outcome

A reader using only [the public library](../packages/ink_documents/lib/ink_documents.dart)
can discover available features, follow a chapter or internal link, read page
text, search incrementally, select text, and restore a highlight after reopening
or changing font size. It can obtain optional book details and a bounded cover.
These operations must work through the shared API with deterministic fixed
and reflowable test backends. Implement the algorithms in production Dart.
Keep test data and fixture engines under [test](../packages/ink_documents/test/).

Preserve the [0.1 contract](INK_DOCUMENTS.md), including version 1 location
JSON, namespaces, Gray8 ownership, pixel budgets and session lifetime.
[CRE](../packages/ink_cre/README.md) and [MuPDF](../packages/ink_mupdf/README.md)
already render real files. Their native feature implementations are separate
goals. Neither should advertise a new capability until its backend supplies it.
InkReader owns engine choice, UI, notes, persistence, caches and refreshes.
Leave format probing, password entry, OCR, external URL launching and editing
source documents outside this milestone.

## 1. Compatibility and lifecycle

- Inspect current consumers and run the existing document tests first.
  Set the package version to `0.2.0` and update all workspace consumers,
  including the [EPUB](../packages/ink_cre/pubspec.yaml) and
  [PDF](../packages/ink_mupdf/pubspec.yaml) constraints, together. Resolve
  once at the root. Preserve unrelated lockfile entries.
- Keep the SDK-only runtime and existing part-file pattern. Add optional,
  independently implementable backend interfaces. Leave `DocumentEngine`,
  `DocumentBackend` and `ReflowBackend` requirements unchanged. Expose
  immutable `session.capabilities` derived from implemented interfaces.
  Plain text enables search, geometry enables hit testing and selection over
  text, and stable text endpoints enable durable ranges. Do not infer features
  from file extensions, namespaces or layout kind.
- Route every adapter call through the existing
  [session guards](../packages/ink_documents/lib/src/session.dart).
  Use private helpers inside one operation to avoid nested busy failures.
  Validate layout ownership before I/O. Successful relayout invalidates old
  pages, text snapshots and cursors. Failed relayout preserves them.
  Close drains active work exactly once and refuses new requests.
- Missing capabilities throw `DocumentException(DocumentFailure.unsupported)`.
  Distinguish supported empty results. Keep the existing failure enum and
  sanitize adapter failures. Use `malformed` for structurally invalid data,
  `invalidLocation` for unusable anchors, and existing argument, range and
  state errors for caller mistakes. Never include queries, excerpts, paths
  or opaque tokens in errors or logs.
- Define finite, documented limits for data returned per call, including
  text length, geometry, labels, outline depth, links and opaque tokens.
  Pass budgets to adapters before allocation. Validate results in release
  mode and reject excess or malformed output explicitly. Freeze or detach
  collections. Avoid retaining whole books, hidden caches or a second cursor
  for the reader's current page.

**Gate** — Compile unchanged legacy backend implementations. Test no, partial
and full capabilities, synchronous and async failures, stale and foreign
objects, overlap and close during successful and failed work. Use completion
signals instead of sleeps. Existing location JSON must still resolve.

## 2. Book information, outline and links

Suggested public names below describe the required behavior. Keep callers
independent of backend classes.

- `session.metadata` preserves title and author and adds optional language,
  publisher, identifiers and multiple contributors. Preserve the original
  getters. Return absent fields honestly. `session.cover(maxWidth, maxHeight)`
  requests an aspect-preserving, tightly packed Gray8 preview within both
  dimensions and `maxPixels`. Check dimensions using division before
  multiplication, validate byte length and retain output after close.
  A supported document without artwork returns null.
- `layout.outline(...)` returns bounded batches of entries in reading order,
  with depth, label and optional destination for non-clickable headings.
  Validate depth transitions across batches and ensure continuation advances.
  `layout.links(page)` returns internal targets with one or more in-bounds
  page rectangles. Exclude external actions. Define deterministic hit order
  for overlapping rectangles and exact edges.
- Backend destinations are either a fixed page and normalized point or an
  opaque reflow passage. The session constructs identity-bound
  [DocumentLocation](../packages/ink_documents/lib/src/location.dart) values.
  Resolve through the existing layout API. No implicit navigation or silent
  page-zero fallback.

**Gate** — Test missing artwork versus unsupported covers, retained pixels,
oversized requests, malformed metadata, nested headings across batches,
empty outlines, invalid depth, stalled cursors, link hit/miss and broken
destinations. Follow targets across zoom, relayout and reopen.

## 3. Text, hit testing and selection

- `layout.text(page)` returns an immutable page snapshot in logical reading
  order. Define half-open UTF-16 offsets into the exact returned string.
  Preserve whitespace and newlines. An image-only page may return empty text.
  Reject boundaries that split surrogate pairs.
- With geometry, expose ordered text clusters with start/end offsets and
  page-space boxes. Allow multiple boxes, text without ink and visual order
  differing from logical order. Validate monotonic non-overlapping logical
  spans and finite rectangles inside page bounds. Keep combined glyphs
  together when selecting. Define hit testing for gaps, shared edges and
  overlaps. A miss returns null.
- Implement point-to-cluster lookup, forward and reversed selection, selected
  text and highlight rectangles in shared Dart. For multiple pages retain
  ordered endpoints and fetch one page's fragments at a time. Define empty
  selection and intervening page separators. Clip boxes to the visible
  [RenderRegion](../packages/ink_documents/lib/src/geometry.dart) before
  mapping to pixels. Never rasterize a page to obtain text or geometry.

**Gate** — Exercise multiline, right-to-left, supplementary characters,
combining marks, ligatures, whitespace, empty pages, backwards drags,
cross-page selection and invalid spans. Check exact text and rectangles
under fractional cropping and zoom using handwritten expectations.

## 4. Incremental document search

- Implement `layout.search(query, ...)` over the same text API. Provide a
  literal, case-sensitive default and a documented case-insensitive mode
  with offsets mapped back to the original string. Specify whitespace,
  non-overlapping match order and page boundaries. Support cross-page
  phrases with a defined separator and bounded carry between batches.
- Return ordered, layout-bound ranges with a bounded context snippet and
  optional geometry. A search hit must be navigable without geometry or
  persistence support. Use a caller-driven continuation tied to the query,
  options and layout. Bound both pages scanned and hits returned per call,
  including a page with more hits than the batch limit. No background scan.
  Stopping requests cancels further work. Distinguish a zero-hit batch with
  more work from end of search.
- Reject empty queries, invalid limits and foreign or stale continuations.
  Document default and maximum query, snippet and batch sizes.

**Gate** — Verify first and last hits, repeated terms, mixed case, Unicode,
a match split across a batch boundary, no matches and an empty page.
Concatenating tiny batches must equal the expected full result without
skips or duplicates. Instrument fixture reads to prove bounded work,
no calls after stopping and no render requests. Verify close during a scan.

## 5. Durable annotation anchors

- Add a separately versioned `DocumentRange` JSON codec. Capture start and
  exclusive end from a selection or search result. Bind both to one document
  revision, adapter namespace and layout kind. Store fixed page plus stable
  logical text offset for fixed layouts with stable extraction. Reflow
  requires opaque adapter text-boundary locators independent of page breaks.
  Page-start bookmarks alone cannot identify a selected passage.
- Provide capture and resolve operations through the session and current
  layout. Verify identity before backend access, validate resolved endpoints
  and ordering, then recover current page fragments on demand. Support end
  of page and document. Reject missing, reversed, empty, mixed, corrupt or
  unknown-version anchors explicitly. Preserve original anchors through
  repeated reflow. Leave annotation IDs, colors, notes and storage to apps.

**Gate** — Capture a multi-page passage, JSON round-trip, close, reopen,
change font size twice and verify the same text with newly computed boxes.
Repeat for a fixed document under zoom. Test invalid revisions, namespaces,
offsets, vanished passages and a text backend without durable anchoring.

## 6. Integration and verification

- Add a public-consumer test for each layout kind that follows an outline
  and link, finds a phrase, selects it, restores its range and checks visible
  rectangles. Exercise unsupported paths with the original fixtures. Keep
  expected results independent of the production algorithms.
- Add a compiled, tested reader example accepting an injected engine. Show
  capability checks, bounded search, save/restore and cleanup in `finally`.
  Update the [package README](../packages/ink_documents/README.md),
  [index](README.md) and workspace overview with a capability matrix separating
  shared support, fixture evidence and each real adapter's verified features.
- Independently review compatibility, validation, Unicode offsets, memory
  bounds, asynchronous lifetime and error privacy. Fix findings and rerun
  affected checks. Confirm [root discovery](../dart_test.yaml) includes new
  document tests. Run from the checkout root on macOS.

```sh
dart pub get
dart pub workspace list
dart format packages/ink_documents/lib packages/ink_documents/test packages/ink_documents/example
dart test packages/ink_documents/test
dart analyze packages apps benchmarks
sh packages/ink_cre/native/build.sh host
sh packages/ink_mupdf/tool/build.sh mac
dart test packages/ink_cre/test packages/ink_mupdf/test
dart test packages/ink_mupdf/integration_test -r expanded
dart test
git diff --check
git status --short
```

Format any other edited Dart files individually. Follow each adapter README
for host prerequisites. Report blocked checks and their causes separately.
Passing fixtures prove shared behavior. Native tests must independently
demonstrate existing EPUB reflow/resume and PDF crop/zoom still work.
Report untested ARM and physical device behavior explicitly. Preserve
unrelated changes and inspect untracked files directly.
