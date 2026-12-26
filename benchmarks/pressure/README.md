# Cover Pressure Benchmark

From the project root run `sh benchmarks/bookshelf/build.sh --pressure`
and `sh benchmarks/bookshelf/emulate.sh --pressure`. This uses the bookshelf
toolchain and the matching KOReader JPEG module, TurboJPEG bindings and
ARM library from build/three/koreader. Install the contents of
build/CoverPressure.zip at the Kindle storage root. Run Cover Pressure
Benchmark once. Read cover-pressure/result-*.txt and require the four
summaries, PASS and exit code 0.

The seeded generator writes 252 separate 144×192 JPEGs in a single indexed
file. Apps read the requested byte ranges from the extracted file in /tmp.
Cold means no decoded or scaled image for that entry in the app. Filesystem
cache flushing, EPUB parsing, package extraction and physical panel settling
are outside the timed workload.

Each process starts on page zero and uses a two-page LRU of 18 decoded
images. The initial nine decodes are included in startup. Every process then
receives the same 36 taps.

- Cold covers 27 forward turns, nine new JPEGs per turn.
- Warm alternates between pages 26 and 27 five times, with zero new decodes.
- Return goes to pages 25, 24, 23 and home, nine re-decodes per turn.

Each process must decode 288 JPEGs and evict 270 decoded images. The separate
ink_ui scaled-thumbnail cache should record 45 hits, 288 misses and 270
evictions. Both ink_ui builds use the same Dart JPEG workload. The baseline
disables native scaling and sets the scaled cache budget to zero to exercise
the previous direct sampling path. Flutter uses its image codec and RawImage.
LuaJIT uses KOReader TurboJPEG and BlitBuffer. The controls share a fixed
nine-cell layout, independent of lazy list prefetch.

The summaries report median tap-to-frame-ready times by phase and peak
process RSS. Each phase line also reports median load time (reads, decoding
and cache management), mean process CPU time, mean refresh submission time
and worst tap-to-ready time. Each process runs once in a fixed order.
Emulation checks the sequence, cache counts, revisited frames and baseline
pixel equivalence. Compare speeds only from the physical device.

## Native JPEG comparison

Run `sh benchmarks/pressure/jpeg.sh` with the original, checksum-pinned
`build/CoverPressure.zip` present, then `sh benchmarks/bookshelf/emulate.sh --jpeg`.
The new archive is `build/JpegPressure.zip`. The control is the preceding
optimized ink_ui executable with native scaling and the 1 MiB thumbnail cache.
Flutter, LuaJIT, the bridge and the JPEG inputs are unchanged. The new ink_ui
app requires a native decode for every cache miss. The ARM check compares 16
frame pairs with a tolerance of three grayscale levels for decoder rounding.

Run **JPEG Pressure Benchmark** once and read `jpeg-pressure/result-*.txt`.
Verify the libjpeg-turbo marker, 288 decodes and 270 evictions per app,
four summaries, PASS and exit code 0. Compare cold and return medians
separately from warm page turns.

## Memory comparison

Run `sh benchmarks/pressure/memory.sh` with the original `build/JpegPressure.zip`
present, then `sh benchmarks/bookshelf/emulate.sh --memory`. The package keeps
the prior native JPEG executable as baseline and reuses the same Flutter,
LuaJIT and fixture files. Only the new build loads optimized.so for native
thumbnail copies. The baseline retains its original bridge. Both ink_ui builds keep 18 decoded images
and a 1 MiB thumbnail budget. The optimized build reads compressed bytes into
a reusable scratch buffer and hands the discarded off-screen page's pixel
storage back to the decoder. The framework reuses same-size scaled buffers
on eviction. The ARM check requires byte-identical captures.

Install the contents of `build/MemoryPressure.zip` at the storage root. Run
**Memory Pressure Benchmark** once and read `memory-pressure/result-*.txt`.
Require 270 decoded buffers reused and the usual four-run PASS. A negative
peak delta means lower peak RSS for optimized ink_ui. A time ratio below one
means a faster median. Check the memory samples at steps 0, 14 and 28 as well
as the final peak. Use physical-device data for performance decisions.
