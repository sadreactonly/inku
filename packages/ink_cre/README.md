# ink_cre

Use [ink_documents](../ink_documents/README.md) to open local, unencrypted
EPUBs. Version 0.2 implements every optional reflow capability. The
[headless example](example/features.dart) reads metadata, previews a cover,
follows a nested outline and a wrapped link, searches across pages and saves
two highlights. Its second invocation restores them under different fonts
and layouts. The [acceptance plan](../../docs/INK_CRE_0.2.md) describes the
fixtures and checks. InkReader integration and device deployment are separate.

## Build and verify

Run from the checkout root. Use Dart 3.9+, Python 3, curl, tar and shasum.
Install Xcode command line tools on macOS and make the following libraries
visible to pkg-config. Use HarfBuzz 6 or newer and libjpeg-turbo. The ARM
check uses a running Docker engine, Debian Bookworm and QEMU user mode.
The first build needs network access. If using a non-default Docker context,
export its name in `DOCKER_CONTEXT` before running the scripts.

```sh
brew install cmake ninja pkg-config freetype libpng jpeg-turbo harfbuzz fribidi
```

Run the two production smoke tests with test symbols disabled, then restore
instrumented builds. Each script builds the matching native library, runs
the original reader three times and starts the feature example twice in
separate processes. ARM uses AOT and a staged loader with networking disabled.

```sh
dart pub get
dart pub workspace list
sh packages/ink_cre/tool/verify_host.sh
dart test packages/ink_documents/test packages/ink_cre/test
INK_CRE_TEST=OFF sh packages/ink_cre/tool/verify_host.sh
INK_CRE_TEST=OFF sh packages/ink_cre/tool/verify_arm.sh
sh packages/ink_cre/tool/verify_arm.sh
sh packages/ink_cre/tool/verify_host.sh
dart format --output=none --set-exit-if-changed packages/ink_documents packages/ink_cre
dart analyze packages apps benchmarks
dart test
```

Both verification scripts build their own target and generate an original
two-chapter fixture and additional EPUB 2 and 3 cases under
`build/ink_cre/`. For the host test prerequisite alone, run `sh packages/ink_cre/native/build.sh host`. Use `arm` for the
cross-build and native probe. Default builds include test-only page inspection
and failure injection. Set `INK_CRE_TEST=OFF` for an adapter-only build,
then rebuild with the default before running tests. No host library is loaded
until the application selects CRE. To check an archived 0.1 library as
well as a library missing the ABI, set `INK_CRE_V1_LIBRARY` to its absolute
path for the adapter tests. ABI 2 requires rebuilding the native library.

The [headless example](example/read.dart) accepts the bridge, font, book,
output directory, pixel width, height, font size and a caller-supplied key
unique to the document revision. Use a fresh directory for each book. On
the first run it saves a late passage and writes two PGM files if available.
Later invocations restore the same anchor from `location.json`.

```sh
out="$PWD/build/ink_cre"
dest=$(mktemp -d "$out/host/run.XXXXXX")
dart run packages/ink_cre/example/read.dart "$out/host/libink_cre.dylib" \
  "$out/Roboto-Regular.ttf" "$out/book.epub" "$dest" 480 610 22 journal
dart run packages/ink_cre/example/read.dart "$out/host/libink_cre.dylib" \
  "$out/Roboto-Regular.ttf" "$out/book.epub" "$dest" 360 610 30 journal
```

## Application use

```dart
import 'package:ink_cre/ink_cre.dart';
import 'package:ink_documents/ink_documents.dart';

Future<PageRaster> read(String library, String font, String path, String key) async {
  final engine = CreEngine(libraryPath: library, fontPath: font);
  final session = await DocumentSession.open(engine, path, documentKey: key);
  try {
    final first = await session.layout(
      ReflowLayout(width: 480, height: 610, fontSize: 22),
    );
    final anchor = await session.capture(await first.page(0));
    final larger = await session.layout(
      ReflowLayout(width: 480, height: 610, fontSize: 30),
    );
    return await session.render(await larger.resolve(anchor),
        width: 480, height: 610);
  } finally {
    await session.close();
  }
}
```

- Supply trusted library and font paths. The default is Roboto at 100% line
  spacing. Set `fontFace`, `fallbackPath` and `fallbackFace` to register other
  faces, for example `DejaVuSans.ttf` with face `DejaVu Sans`. Supply both
  fallback arguments together. Set `lineSpacing` to 50–300 percent. Reopen
  to change these settings. The adapter runs blocking calls on one worker
  isolate from open through close. A mutex protects
  CRE globals. Only one open book per loaded bridge is supported. A second
  open returns `unsupported`. Close in `finally` to release the view and fonts.
- Use integer viewport dimensions of 80–4096 pixels and font sizes of 6–128
  pixels, rounded to the nearest integer and at most height minus 16. The
  built-in stylesheet uses a single page, eight-pixel margins and spine
  breaks. HarfBuzz shapes text and FriBidi resolves visual runs.
  Files must have an .epub suffix and EPUB mimetype. An encryption manifest
  is conservatively treated as locked, including font obfuscation.
- Retain the original location until the reader navigates. CRE captures the
  first visible text point with `getPageBookmark`. It serializes an XPointer
  and checks the restored point before using `getBookmarkPage`. A page with
  no usable text point yields `invalidLocation`. The application owns the
  key and persistence. On failed layout the bridge tries to restore the
  previous layout. If recovery also fails, page access fails until successful
  layout or reopen. Successful layout invalidates previous page references.
- Output is packed top-down Gray8, black 0 and white 255. The adapter renders
  through `LVGrayDrawBuf` and `drawPageTo` directly into the worker buffer
  for 1:1 integer regions. Other sizes use nearest-neighbor pixel centers
  and a temporary buffer bounded to the source region rounded outwards.
  The output limit is 16,777,216 pixels. The worker copies each result once
  into transferable storage and frees its native allocation. Callers keep
  the returned bytes independently of relayout and close.
  No Dart page cache is kept. CRE page caching is disabled and the glyph
  cache is 256 KiB. DOM and layout memory still depend on the book. The
  parser runs in process. Use trusted books for this development build.

## Content and limits

- CRE parses the OPF, including ordered creators, contributors and identifiers.
  An absent cover returns null. PNG and JPEG previews preserve aspect ratio
  and composite transparency over white. Unknown image formats cannot become
  synthetic covers. Invalid image headers may fail open. A damaged PNG pixel
  stream can fail later when requesting the cover.
- The archive is limited to 4,096 entries, 16 MiB per entry, 64 MiB of declared
  expanded data and a 1 MiB OPF. Absolute, duplicate and parent-traversing
  entry names are rejected. Images are limited to 8,192 pixels per axis and
  4,194,304 pixels, including embedded data images. A decoded four-channel
  plane is at most 16 MiB, excluding row tables and codec scratch space.
  These limits do not bound the entire process. Only use trusted local EPUBs.
- Outline batches traverse NCX or EPUB 3 navigation in document order.
  A parent without a destination remains a heading. The bridge retains one
  traversal cursor until pagination changes. Text links expose visible
  internal targets only. External and unresolved links have no hit boxes.
- Extraction uses the visible CRE DOM in logical order. Collapsed whitespace
  follows CRE, inline text joins without an added space, soft hyphens disappear
  and soft wraps preserve source spacing. Paragraph and hard breaks use LF,
  including the separator when a break lands between pages. An image-only
  page has empty text. Search reads text alone. Geometry uses page-local
  UTF-16 cluster spans and CRE rectangles, with no boxes for blank spaces.
- No page map survives a request. The [shared limits](../ink_documents/lib/src/features.dart)
  allow 65,536 UTF-16 units, 16,384 clusters, 32,768 boxes, 256 links and
  1,024 link boxes per page. Outline batches have at most 64 items and depth
  32. Labels have at most 1,024 UTF-16 units. Native tokens fit 4,096 UTF-8
  bytes. Over-limit results fail instead of returning a partial page.
- Existing version 1 page bookmarks retain the `ink_cre.xpointer.v1`
  namespace. Highlight tokens encode start or exclusive-end affinity at a
  source character. LF uses the preceding character so a break can move
  between pages. Store the original range JSON and a stable key for this
  book revision. Resolve again after layout or reopen.

## Verification record

On macOS arm64 and emulated Debian armhf with Dart 3.13.4, the same fixture
passage (`Harbour048`) moved from zero-based page 22 of 30 to 38 of 52
after increasing type, then 56 of 76 after narrowing the viewport. Restoring
the original layout returned to 22. The [check](tool/check.dart) uses a
fresh process and verifies visible text separately from the saved token.
The native probe compares cropped pixels and verifies rollback after an
injected pagination failure. Dart tests cover ownership, errors, session
lifetime, chapter boundaries, scaling and invalid locations.

On both targets the illustrated fixtures had 19 pages at 360 × 450 and
22 px with Roboto and DejaVu fallback. The same search hit and reversed
drag survived a fresh process, 285 × 450 at 28 px, DejaVu Sans at 125%
line spacing and the return to the initial layout. The alternate face
produced 23 → 55 → 23 pages. Roboto produced 19 → 33 → 19.

| Sample | macOS Dart JIT | ARM Dart AOT under QEMU |
| --- | ---: | ---: |
| First open, layout, resolve and render | 20.88 ms | 139.10 ms |
| Larger type, resolve and render | 3.81 ms | 45.33 ms |
| Narrower layout, resolve and render | 3.55 ms | 47.25 ms |
| Median next page, 90 samples | 355 µs | 3,459 µs |
| Reading RSS, cycles 5 → 30 | 222.49 → 245.42 MB | 51.65 → 58.26 MB |
| Reading process peak | 274.24 MB | 63.39 MB |
| Mean illustrated workflow, 15 cycles | 3.91 ms | 48.24 ms |
| Illustrated RSS, cycles 5 → 15 | 232.44 → 233.29 MB | 60.08 → 60.05 MB |
| Illustrated process peak | 273.30 MB | 60.49 MB |

The original reader uses 480 × 610 at 22 then 30 px and 360 × 610 at
30 px. Each of 30 cycles renders four pages. Before the upgrade the host
median was 163 µs and RSS reached 217.32 MB. The recorded 0.1 ARM median
was 1,191 µs with final RSS of 42.79 MB. A separate warm host measurement
of just the native renderer rose from 114 to 202 µs with shaping enabled.
The end-to-end test also includes worker messaging and one transferable
copy per raster. The last two RSS samples differed by less than 0.2 MB on
both targets. Test counters found zero live books or outstanding bridge
query buffers after each close. RSS includes runtime and emulator overhead.

ARM staging uses a fresh `build/ink_cre/arm/stage.*` directory. The scripts
check loader paths for each executable and the shared library. New direct
dependencies include libpng, libjpeg, HarfBuzz and FriBidi. Using CRE's own
OPF parser avoided shipping another XML and ICU stack. The stage grew from
15 MiB in 0.1 to 24 MiB with the additional example, font, fixtures and
libraries. Production smoke staging used 19 MiB. The Debian armhf release
bridge references GLIBC_2.33 and the instrumented build references GLIBC_2.34.
These are headless samples. Simulator UI, a full guest, Kindle firmware,
touch latency and physical display behavior remain unverified. Do not
install the test sysroot on a device.

## Sources and distribution

[build.sh](native/build.sh) verifies the SHA-256 digests of the
[CREngine archive](https://github.com/koreader/crengine/tree/3bf141c8f963338121cf5abb3698a3bf6d7181c8)
and [xxHash 0.8.3 header](https://github.com/Cyan4973/xxHash/blob/v0.8.3/xxhash.h).
See [CMake options](native/CMakeLists.txt) and the [C ABI](native/bridge.h).
Under `build/ink_cre/`, inspect `source/README.TXT`, `source/cr3gui/COPYING`
(GPLv2), `source/crengine/qimagescale/QIMAGETRANSFORM_LICENSE.txt`, the
BSD notice in `xxhash.h`, `Roboto_LICENSE.txt` (Apache 2.0) and
`DejaVu_LICENSE.txt` (Bitstream Vera terms for the unmodified font).
The build pins the Debian DejaVu 2.37-6 package by SHA-256. CMake adapts
copies of the pinned sources for outline fidelity, cluster advances, image
limits and libpng error cleanup. The extracted source stays unchanged.

Before distributing binaries, retain notices, include license texts and
provide corresponding source and build instructions for GPL-covered code
under [GPLv2 sections 1–3](https://www.gnu.org/licenses/old-licenses/gpl-2.0.html).
Resolve the combined application’s licensing and review all linked and
staged runtime libraries, including FreeType and zlib, before shipping.
The local test stage is not a distribution package.
