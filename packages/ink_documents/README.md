# ink_documents

Version 0.2 provides a pure Dart reading session, adapter interfaces, saved
locations and grayscale rendering contracts. Supply a `DocumentEngine` from
the application. [ink_cre](../ink_cre/) handles illustrated EPUBs and
[ink_mupdf](../ink_mupdf/) handles PDFs. The [test fixtures](test/fixtures.dart) exercise both layout
kinds without opening real files.

## Read a page

The application supplies a stable key for this document revision and chooses
the viewport and fit. This example renders a small preview at the page aspect
ratio, capped at 300 pixels wide and the adapter's pixel budget.

```dart
import 'dart:convert';
import 'dart:math' as math;
import 'package:ink_documents/ink_documents.dart';

Future<({PageRaster preview, String bookmark})> read(
  DocumentEngine engine,
  String path,
  String key, {
  String? saved,
}) async {
  final session = await DocumentSession.open(engine, path, documentKey: key);
  try {
    final layout = await session.layout(switch (session.kind) {
      LayoutKind.fixed => const FixedLayout(),
      LayoutKind.reflowable => ReflowLayout(width: 600, height: 800, fontSize: 24),
    });
    final location = saved == null
        ? null
        : DocumentLocation.fromJson(jsonDecode(saved));
    final page = location == null
        ? await layout.page(0)
        : await layout.resolve(location);
    final ratio = page.bounds.height / page.bounds.width;
    final width = math.min(300, math.sqrt(session.maxPixels / ratio).floor());
    if (width < 1) throw StateError('Preview exceeds the pixel budget');
    final height = math.max(1, (width * ratio).floor());
    final preview = await session.render(page, width: width, height: height);
    final bookmark = location ?? await session.capture(page);
    return (preview: preview, bookmark: jsonEncode(bookmark));
  } finally {
    await session.close();
  }
}
```

## Reader rules

- Await each operation before starting the next. Close waits for pending work
  and returns the same future on every call. Each successful layout replaces
  the previous snapshot. Fetch pages by index from 0 through `pageCount - 1`.
- Save a new location when the reader navigates. Across font changes, resolve
  the original location each time. Recapturing the start of the containing
  page can gradually move the reader backward. Fixed pages accept a normalized
  `point` in [0, 1] on each axis, defaulting to the top left. Multiply it by
  the restored page dimensions to recover the viewport position.
- Page coordinates increase right and down from the top left. For zoom, pass
  a source `PageRect` and desired pixel size to `render`. Use the returned
  region's `toPage` and `toPixels` for hit testing and overlays. The packed
  bytes (black 0, white 255) can go directly to `Image.grayscale` with the
  raster's width and height. They remain valid after close.
- Handle `DocumentException.failure` by category. Invalid locations include
  unsupported versions, mismatched identity and missing passages. Handle
  invalid JSON syntax at `jsonDecode`. Invalid arguments or pixel budgets
  produce `ArgumentError`, invalid page indices produce `RangeError`, and
  stale or foreign references, overlap and closed sessions produce `StateError`.

## Adapter rules

Implement [DocumentEngine and DocumentBackend](lib/ink_documents.dart).
Use `ReflowBackend` for passage locators. Validate opaque anchors before
native calls. Clean up failed opens and preserve the prior layout on failed
relayout. Return stable metadata and a positive `maxPixels` per render based
on the adapter's memory budget. The session checks this limit before calling
the renderer. Allocate only the requested region and transfer independent
storage for every raster. The session checks byte length and keeps no cache.
Adapters own native scheduling and must translate failures into safe categories.

## Capability matrix

Inspect `session.capabilities` after opening each book. An optional backend
interface enables a feature for that session. The Dart reading algorithms
work with either layout kind. The [CRE example](../ink_cre/example/features.dart) exercises all optional
reflow features with native EPUBs. [Consumer tests](test/ranges_test.dart) exercise the new
features with [deterministic data](test/reading_fixtures.dart).

| Operation | Shared API | Fixed and reflow fixtures | CRE 0.2 EPUB | MuPDF PDF |
| --- | --- | --- | --- | --- |
| Layout, render and resume | Session and location | Tested | Tested reflow and resume | Tested crop, rotation, zoom and resume |
| Title and author | Nullable getters | Tested | Title and author | Both null |
| Extra book details and Gray8 cover | Optional | Tested | OPF and JPEG/PNG | Unavailable |
| Outline and internal links | Optional | Tested | NCX and EPUB 3 navigation | Unavailable |
| Extraction and search | Optional | Tested | Logical UTF-16 text | Unavailable |
| Cluster geometry and selection | Optional | Tested | Shaped glyph clusters | Unavailable |
| Durable text ranges | Optional | Tested | XPointer boundaries | Unavailable |

The [reader example](example/reader.dart) accepts an injected engine and
shows bounded requests, saving, restoring and closing. Run it through
`dart test packages/ink_documents/test/ranges_test.dart` from the workspace root.

### Book information and navigation

- `await session.metadata` includes the original title and author. The
  `metadata` flag indicates extended fields from `MetadataBackend`. Absent
  language and publisher are null. Missing identifiers and contributors
  produce empty lists. `CoverBackend` fits a preview inside the requested
  box without distortion. `session.cover(maxWidth: 120, maxHeight: 160)`
  returns null when supported but missing. The bounding box must fit
  `maxPixels`. The adapter transfers independent packed Gray8 bytes.
- `await layout.outline(limit: 32, cursor: cursor)` reads up to 32 entries by
  default. `OutlineBackend` starts at offset zero and returns the next offset
  equal to the current offset plus the number returned, or null at the end.
  Depth starts at zero and can increase by one per entry. A heading can
  have a null destination. Pass the batch's `next` to fetch another batch.
- `await layout.links(page)` gets the page's internal links. `LinkBackend`
  excludes external actions. Convert taps with `region.toPage`, then call
  `hitTest`. The first matching link wins. Use `await layout.resolve(target)`
  for a hit or outline destination. The library binds `FixedTarget` or
  `PassageTarget` to the open document's identity.

### Page text and selection

`TextBackend` enables `await layout.text(page)` and search. Return stable,
well-formed text in logical reading order for each layout. Preserve all
whitespace. Supply an empty separator for continuous text, a space for a word
break or LF for a line break. The final page has no trailing separator.
An image-only page can return empty text.

`GeometryBackend` adds ordered, disjoint clusters. UTF-16 offsets include
the start and exclude the end. A boundary cannot split a surrogate pair.
The adapter groups combined glyphs and supplies zero or more box rectangles
per cluster, independent of visual order. For both links and clusters, top
and left edges are included, bottom and right excluded. The first matching
entry wins and gaps return null.

```dart
final text = await layout.text(page);
final selection = text.drag(startPoint, text, endPoint);
if (selection != null) {
  final fragment = await selection.fragment(page.index);
  final highlights = fragment.visibleBoxes(raster.region);
  // Draw the clipped pixel rectangles in the reader's overlay.
}
```

Pass another page's snapshot as the second argument to drag across pages.
`select(offset, other, otherOffset)` accepts either direction and expands
partial clusters. Equal offsets on one page and adjacent touching boundaries
without a separator return null. Use endpoints on selected text when both
outer pages would contribute nothing. Noncanonical distant endpoints are
rejected to avoid scanning intervening pages. Fetch fragments one at a time
from `start.page` through `end.page`. Concatenating their text includes each
intervening separator once. Boxes are in page space until clipped and mapped.

### Search and saved ranges

`layout.search(query)` performs literal, non-overlapping matches in reading
order. It treats whitespace and page separators literally. The default is
case-sensitive. With `caseSensitive: false`, each Unicode scalar compares by
the first scalar of its Dart lowercase mapping. There is no locale tailoring,
normalization or multi-character expansion. Endpoints map to the original
UTF-16 string. A hit's snippet contains the exact match with up to 32 preceding
scalars. Its range navigates via `layout.page(hit.range.start.page)`.
Fragments have empty box lists on text-only backends. A match inside a
cluster keeps its exact text and highlights the entire intersected cluster.

Continue with the same query, case setting and layout until `batch.next`
is null, even when `batch.hits` is empty. Stopping requests stops scanning.
A cursor holds bounded match state and can resume partway through a page.
Reads count toward the page budget even on that resumed page. Search never
requests geometry or rasterization.

Save `jsonEncode(await session.captureRange(range))`. Restore with
`await layout.resolveRange(DocumentRange.fromJson(jsonDecode(saved)))`.
The range codec has its own version 1 with adapter, document revision,
layout kind, start and exclusive end. Existing `DocumentLocation` JSON is
unchanged. `FixedRangeBackend` promises stable page and text offsets.
`ReflowRangeBackend` supplies opaque, distinct boundary tokens. Validate
tokens before native use and preserve endpoint affinity at page breaks.
Retain the original range across reflow. Notes, colors and storage belong
to the app.

### Limits and failures

Adapters receive [documentLimits](lib/src/features.dart) and must check
budgets before allocating. String lengths below use UTF-16 code units.

| Per-call budget | Limit |
| --- | --- |
| Label or metadata field | 1,024 |
| Identifiers, contributors, outline entries | 64 each |
| Outline depth | 0–32 |
| New anchor token, range namespace or revision key | 4,096 each |
| Links and link boxes per page | 256 links and 1,024 boxes |
| Text, clusters and cluster boxes per page | 65,536 units, 16,384 clusters and 32,768 boxes |
| Query and snippet | 1–512 query units, up to 544 snippet scalars |
| Search pages and hits | 4 pages and 16 hits by default, up to 32 pages and 128 hits |

An absent optional operation raises `DocumentFailure.unsupported` through
`DocumentException`. Invalid adapter structures raise `malformed` and unusable
destinations or range data raise `invalidLocation`. Invalid input limits use
`ArgumentError`. Do not reuse text snapshots, selections or cursors after a
successful relayout or close. The original session's single-operation rule
applies to all adapter work. Keep adapter calls off the UI isolate when they
block. Avoid logging book text, tokens, paths or search queries.

See the [0.1 compatibility guide](../../docs/INK_DOCUMENTS.md) and the
[0.2 acceptance criteria](../../docs/INK_DOCUMENTS_0.2.md).
