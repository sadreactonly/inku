# Quick Latest Benchmark

Run `sh benchmarks/quick_latest/build.sh` from the project root, then
`sh benchmarks/quick_latest/emulate.sh`. The build requires the original
`build/QuickNative.zip` from the December 25 Paperwhite benchmark. Its SHA-256
is pinned so rebuilding an old target from current sources cannot silently
replace the baseline. The build also uses the existing flutter-probe-cross
Docker image, FBInk checkout, and FreeType headers.

Copy the contents of `build/QuickLatest.zip` to the Kindle storage root.
Run Quick Latest Benchmark from the Library once. Each launch writes a new
`quick-latest/result-YYYYMMDD-HHMMSS.txt` on the device. Look for eight
combined rows, the PASS marker and a zero exit code.

- latest uses the current ink_ui counter and reader and the polling input loop.
- native uses the previous optimized ink_ui binaries with native compositing.
- flutter uses the archived optimized Flutter embedder and Ink widgets.
- lua uses the archived LuaJIT and KOReader rendering primitives.

Each counter gets 17 scored updates. Each reader gets six forward and six
backward turns, then the same extra reader controls. Only page turns contribute
to reader medians. The reader reverses the counter run order. A ratio below
1 means less time than native. The dry run also compares saved reader frames
between the two ink_ui builds. QEMU timings are not hardware results.

The timer starts on delivery of the scripted tap. The 32 ms poll cadence
can add real input latency before delivery. These measurements exclude that
wait, archive extraction and physical panel settling. Startup includes process
launch through the first ready frame. Idle CPU is sampled during the short
initial pause. It is not a battery-life measurement.

## SIMD comparison

Keep the original QuickLatest.zip from the December 25 run. Use
`sh benchmarks/quick_latest/build.sh --simd` followed by
`sh benchmarks/quick_latest/emulate.sh --simd`. The separate QuickSIMD.zip
launches **Quick SIMD Benchmark** and writes results in quick-simd.
In this mode, latest is the new vectorized renderer and native is the exact
previous Quick Latest executable with its polling bridge. Both use the same
async scheduling. Flutter, LuaJIT, fonts and page data remain unchanged.

To verify all grayscale blends and partial-row boundaries on the host, run
`cc -O3 packages/ink_ui/native/composite.c packages/ink_ui/test/composite_test.c -o build/test-composite && build/test-composite`.
Use the ARMv7 cross-compiler with `-mfpu=neon` to check the Kindle SIMD path.

## Idle input comparison

Use `sh benchmarks/quick_latest/build.sh --idle` with the pinned QuickSIMD.zip
and QuickNative.zip, then `sh benchmarks/quick_latest/emulate.sh --idle`.
QuickIdle.zip installs **Quick Idle Benchmark** under quick-idle.
The latest app uses input readiness notifications. The native reference uses
the previous SIMD executable with 32 ms polling. The two ink_ui binaries
receive identical timer bridges with a six-second idle sample on hardware.
Flutter and LuaJIT retain their original shorter idle window for context.
The dry run checks event mode and frame equality with shortened delays.
Use the hardware log's idle CPU times to assess savings, not QEMU timings.
