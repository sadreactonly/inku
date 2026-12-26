# Bookshelf Benchmark

Build from the repository root with `sh benchmarks/bookshelf/build.sh`.
The script checks the previous QuickMemory archive by SHA-256 and reuses its
Flutter engine, KOReader libraries, LuaJIT, fonts and launch timer. It requires
the local flutter-probe-cross Docker image, pinned Flutter SDK, FBInk checkout,
FreeType headers and Flutter snapshot generator used by earlier benchmarks.
Run `sh benchmarks/bookshelf/emulate.sh` to test the packaged ARM apps in QEMU.
The check validates sample order and compares first, next, middle, last and
restored frames. QEMU timing is only diagnostic.

Copy the contents of build/ShelfBench.zip to the Kindle storage root. Open
Bookshelf Benchmark once in the Library. Each launch creates a new
shelf-bench/result-YYYYMMDD-HHMMSS.txt with raw samples and three summary
lines. Require a PASS line and exit code 0 before comparing results.

Each process displays 1,000 numbered entries using twelve repeated synthetic
96×128 covers and titles. The three implementations are the ink_ui bookshelf
with a benchmark jump control, standard Flutter widgets on the software
Kindle embedder, and LuaJIT with KOReader FreeType and BlitBuffer primitives.
Flutter creates all twelve image handles before the first frame. The other
apps generate thumbnails on demand. This tests UI rendering with generated
covers, excluding library scanning, EPUB parsing and disk thumbnail decoding.

The same timer delivers six Next taps, six Previous taps and three jumps
(middle, last, home) followed by Close. Each process runs once, in ink_ui,
Flutter, LuaJIT order. Page-turn medians, worst times, mean process CPU,
mean refresh submission time and mean refreshed pixels cover the twelve
ordinary turns. Jumps are separate. Ready time begins at synthetic input
delivery and ends at the framebuffer refresh call. Startup includes process
launch through first frame, excluding unpacking. Peak RSS covers each process
lifetime. Idle CPU is a short initial sample. Physical panel settling and
touchscreen latency are outside these measurements.

## Four-way EPUB variant

Use `sh benchmarks/bookshelf/build.sh --epub` followed by
`sh benchmarks/bookshelf/emulate.sh --epub`. The build requires the frozen
pre-scaler ARM executable at build/epub-shelf/baseline, checked by SHA-256.
It was compiled after adding the shared file loader and before enabling the
thumbnail cache. Both ink_ui executables use the same native bridge. Only
the optimized app calls its new scaler. The emulator compares all captured
baseline and optimized frames byte for byte.

The input defaults to ~/Calibre Library. Set EPUB_LIBRARY to a directory
of 2–64 suitable EPUBs to change it. Python and ImageMagick extract grayscale
144×192 source images plus shortened ASCII titles and author names for the
Latin-1 test renderer. No EPUB content documents are copied. Keep the generated
build/EpubShelf.zip and emulator frames private as they contain library data.

Install the archive contents at the Kindle storage root. Launch EPUB Shelf
Benchmark. Results are saved in epub-shelf/result-*.txt. The four processes
are baseline, ink (optimized), flutter and lua. Require 48 regular turns,
12 jumps and exit code 0. Check the thumbnails line for hits, misses,
evictions and cached pixel bytes. This is a repeated-cover workload, not a
measurement of on-device EPUB parsing, file I/O for 1,000 unique books or
cold decoding of full-resolution JPEGs.
