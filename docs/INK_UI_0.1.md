# Ink UI 0.1 implementation handoff

Implement the foundation, widget lifecycle and layout engine for the existing pure Dart `ink_ui` package. A developer should be able to compose a nested, stateful screen without calculating screen coordinates. The proven Paperwhite counter is the compatibility test.

## Starting point

Work in the existing `flutter-to-kindle` workspace. At planning time Git tracked **zero files**. A fresh checkout would omit the working prototype. Inspect `git status --short -uall` first. Preserve existing sources and IDE files. Keep the work local.

| File | Current responsibility |
| --- | --- |
| `packages/ink_ui/lib/ink.dart` | Public imports for applications |
| `packages/ink_ui/lib/src/framework.dart` | Widget definitions, state, keyed elements, synchronous frame loop in InkTree |
| `packages/ink_ui/lib/src/rendering/rendering.dart` | Layout, hit testing, changed rectangles and clipped bitmap painting |
| `packages/ink_ui/lib/src/kindle.dart`, `packages/ink_ui/native/counter.c` | Dart FFI, FBInk, input, screen restoration |
| `packages/ink_ui/example/counter.dart` | Working widget app built with `sh build.sh ui` |
| `packages/ink_ui/example/legacy_counter.dart`, `packages/ink_ui/example/legacy_probe.dart` | Earlier hardware demos with separate build targets |

Keep the public import `package:ink_ui/ink.dart`, synchronous `runApp`, existing constructors, callbacks, raw `Object?` keys and the current counter source working. Use Dart 3.9-compatible code. Keep device access behind the existing bridge. Desktop tests must run without a Kindle, Docker, FBInk or generated files.

## Deliver in order

### 1. Capture the working behavior

Add repeatable host tests in `packages/ink_ui/test/` using `package:test` as a dev dependency. Use `InkTree`, a memory-backed Y8 buffer and deterministic glyph bytes with distinguishable digits. The ignored `build/verify_widgets.dart` is a local reference only. Test the original counter before changing internals.

- At 1272 × 1696 the first draw covers the screen. Tap plus at (810, 1050), minus at (450, 1050), reset at (640, 1280), close at (1050, 120). The gap at (636, 1050) is inert.
- Verify increment, decrement, negative counts, 9 → 10 → 9, reset and repeated reset. Compare incremental output byte-for-byte to an independently rendered full frame for each state. Check that pixels outside reported bounds stay untouched. A single-digit update stays within the 192 × 192 number box at (540, 700). An unchanged frame returns null.
- Keep these tests green throughout. Fix discrepancies in test assumptions against the working baseline before refactoring.

### 2. Define foundation and lifecycle

Add immutable, value-comparable `Size`, `Offset`, `EdgeInsets`, `Alignment`, `BoxConstraints` and `ValueKey<T>`. Use integer pixels for sizes and positions. Support all, symmetric and only insets, nine alignment presets, tight and loose constraints, constrain and deflate. Reject negative sizes, invalid ranges and invalid flex factors in release builds. Clamp deflated limits to zero. Keep limits finite for 0.1.

Separate element reconciliation from measurement. The current `_Element.build` creates children inside layout and uses invocation order for identity. Reconcile once in declaration order, then lay out the resulting children. Measuring flex children later must never change their identity, repeat builds or trigger lifecycle hooks. Keep the lightweight render boxes and incremental painter. A dirty frame may rebuild the widget tree.

- Mount state once. Provide `widget`, `context` and `mounted` during `initState`. On a compatible new configuration, assign the new widget, call `didUpdateWidget(T oldWidget)`, then build. Skip the update hook for the identical widget instance. A dirty child must still rebuild under a constant parent.
- Preserve state by runtime type and local key, or type and sibling position for unkeyed children. Support mixed keyed and unkeyed siblings. Reject duplicate sibling keys before updating that list. Test reorder, insertion, removal, type change and key change with lifecycle counters.
- Coalesce synchronous `setState` calls until the next draw. Reject calls during build or disposal and after unmount before running the callback. Dispose descendants first, exactly once, including on close and error cleanup. Repeated tree disposal is safe. Ignore interaction after close. Keep cleanup and framebuffer restoration reliable when a build fails.

### 3. Implement constrained layout

Parents pass constraints down, children return sizes, parents place children. Keep native screen dimensions out of layout code. Give the root the available screen bounds. Preserve the existing scaffold header, button sizing, bitmap text fitting and intrinsic defaults for rows and columns.

| Public surface | Contract |
| --- | --- |
| `SizedBox`, `Padding`, `Align`, `Center` | Optional width, height and child on SizedBox. Deflate padding before child layout. Align positions a loosely measured child within available space. Center uses center alignment. |
| `Row`, `Column` | Preserve spacing, default to mainAxisSize.min, mainAxisAlignment.start and crossAxisAlignment.center. Support min/max size, start/center/end/spaceBetween on the main axis and start/center/end/stretch on the cross axis. |
| `Expanded`, `Flexible`, `Spacer` | Direct flex children. Subtract fixed children and gaps first. Allocate remaining pixels by positive integer flex using cumulative integer division. Expanded and Spacer consume their allocation, Flexible defaults to loose. Flex children use available main-axis space even in a shrink-wrapped group. |

Use the same geometry for paint, hit testing and refresh bounds. Clip to the display and damage region. Clear both old and new occupied areas when content moves or shrinks. Preserve reverse paint-order hit testing, exclusive right and bottom edges, and callbacks from the latest build even when pixels are identical. Report unsupported nesting and overflow with descriptive errors before painting. Handle empty groups, one-child spaceBetween, zero space, oversized insets and odd pixel splits deterministically.

Test both axes and nested layouts at multiple sizes. For example, a 401 px row with a 60 px fixed child, two 10 px gaps and Expanded factors 1 and 2 must allocate 107 and 214 px. Test taps just inside and outside a padded, aligned button and after a keyed reorder. Exercise the new widgets in a composed test screen.

### 4. Verify and report

- Run `dart pub get`, format changed Dart files, then run `dart analyze lib example test`, `dart test`, `sh build.sh ui`, `unzip -t build/InkWidgets.zip` and `git diff --check`. Review untracked files explicitly. The build needs Docker and Linux ARM cross-compilation. Report blocked checks precisely.
- Preserve the fast path. No full-frame pixel scan, fresh screen-sized scratch buffer per tap or unconditional panel refresh. Check idle, no-op, single-digit and layout-changing frames. If timing locally, use identical AOT workloads before and after. Report host timing separately from panel latency.
- Deliver the working package, tests, existing counter build, changed-file summary, verification results and remaining limitations. Physical acceptance is a separate user test on the Paperwhite 6. Verify tap response, clean transitions across digit widths, partial refresh, Close, long-press exit and return to the library when device access is available and installation is requested.

## Scope boundary

Keep typography, styling and Container decoration for 0.2. Defer Stack, Wrap, scrolling, navigation, inherited dependencies, global keys, asynchronous scheduling, animations, a simulator, CLI redesign, publishing and additional devices. Introduce no Flutter SDK dependency. Use the existing Dart library and part-file organization unless a concrete implementation issue requires a change.
