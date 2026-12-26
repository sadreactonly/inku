# ink_ui

A Dart widget framework for grayscale Kindle displays. Apps import
`package:ink_ui/ink.dart`. The macOS simulator and Kindle use the same widget tree.

## Run an example

From the checkout root, install Dart 3.9 or later, Xcode Command Line Tools,
FreeType and pkg-config. Then run the gallery on macOS.

```sh
dart pub get
./simulate.sh packages/ink_ui/example/gallery.dart
```

Open a chapter, toggle completion and go back. The gallery should keep its page.
Turn on **Show refresh** to inspect which rectangle the app asks to update.

## Find the implementation

| Area | Start here |
| --- | --- |
| Public widgets and app entry | [lib/ink.dart](lib/ink.dart) |
| Widget lifecycle and framework parts | [framework.dart](lib/src/framework.dart) |
| Layout, hit testing and painting | [rendering.dart](lib/src/rendering/rendering.dart) |
| Display, text and input bindings | [kindle.dart](lib/src/kindle.dart) and [native](native) |
| Stateful app and refresh checks | [Counter](example/counter.dart) and [its test](test/counter_test.dart) |

Run `dart test packages/ink_ui/test/counter_test.dart` from the root for a focused check.
See the [widget guide](../../docs/INK_UI.md) for layout, navigation and report generation,
or [tooling](../../tooling/README.md) for packaging and ARM verification.

## JPEG covers

`Image.memory(bytes)` uses the bundled libjpeg-turbo library for ordinary
8-bit JPEGs on Kindle. The Dart decoder handles hosts without the library,
EXIF rotation or mirroring, and unsupported color or precision modes.
The eight-megapixel limit applies on both paths. PNG handling is unchanged.

Use `decodeJpegGrayscale(bytes)` when caching decoded covers outside the
widget tree. It returns width, height, packed grayscale pixels and a
`native` flag. Treat the pixels as immutable when passing them to
`Image.grayscale`. For a native Mac test, run
`dart -DINK_TURBOJPEG=/opt/homebrew/opt/jpeg-turbo/lib/libturbojpeg.dylib packages/ink_ui/test/jpeg_test.dart`
from the checkout root with libjpeg-turbo installed at that path.

The thumbnail cache automatically recycles same-size scaled buffers on
eviction. For a decoded image cache, pass an evicted, writable buffer to
`decodeJpegGrayscale(bytes, reusePixels: discarded)` only after all users have
released it. An exact-size buffer is overwritten. Always use the returned
pixel view so the renderer recognizes the new image. The
[pressure benchmark](../../benchmarks/pressure/README.md#memory-comparison)
shows this pattern with two pages of decoded covers.
