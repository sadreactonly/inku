# ink_ui for Kindle

Run `sh simulate.sh packages/ink_ui/example/gallery.dart` on macOS. Use Next, open a chapter,
tap Complete or Undo, then Back. The original page stays selected. Close exits
the root screen. Reading goals is the second entry on the first page. Choose
a target, add pages, pause input and expand the help panel. From a chapter, open Settings to try dark mode, the preview
checkbox and text size radio buttons. These settings apply to the preview
and reset when you leave that page. Build the Paperwhite package with `sh build.sh gallery`.
The archive is `build/InkGallery.zip`.

## Building a screen

Import `package:ink_ui/ink.dart`. Start with `runApp(const Navigator(home: Library()))`.
See [the gallery](../packages/ink_ui/example/gallery.dart) for a working app. Use a Scaffold for the
Kindle title and exit control. Push a widget with `Navigator.of(context).push(page)`.
The top page alone receives taps. Popping restores the previous page's state.
Hidden pages remain mounted, so pause expensive work before pushing another page.

- Layout uses integer pixels. Use Row and Column with Expanded for remaining
  space, Wrap for horizontal runs and Stack for overlays. LayoutBuilder exposes
  the local constraints. Stack consumes the available area.
- Use Text for one line that shrinks to fit. Paragraph wraps at whitespace,
  preserves line breaks and truncates at the height or line limit. Set a
  DefaultTextStyle above a subtree. Grayscale colors are absolute from 0 to 255.
  Omit text color for automatic inversion in dark mode and filled buttons.
- Use PagedList for explicit page turns. Set itemsPerPage to fit the available
  height. For pixel scrolling, supply ListView.builder with a ScrollController,
  itemExtent and itemCount. Bind a Button to
  `controller.jumpTo(controller.offset + 120)`. Only visible rows are built.
  Input reports taps on release. Drag gestures are unavailable.
- Switch, Radio and their ListTile variants use controlled values. Update
  the value in setState. A null onChanged disables the control. CheckboxListTile
  provides a full-row target. LinearProgressIndicator accepts a value from 0 to 1.
- Use Card for bordered groups. ConstrainedBox limits its child and AspectRatio
  fits it inside the available area. IndexedStack fills that area and retains
  inactive children. Visibility replaces a hidden child. IgnorePointer allows
  taps to reach a lower layer without changing the visual result.
- Positioned and Positioned.fill are direct Stack children. The stack clips
  overflow. FractionallySizedBox scales its child relative to available space.
  ColoredBox fills the child bounds with an absolute grayscale value.
- Offstage keeps hidden state mounted. AbsorbPointer blocks taps on its subtree
  and layers below it. ExpansionTile can preserve collapsed children with
  maintainState. Chip, ActionChip, ChoiceChip and FilterChip work inside Wrap.
- ValueNotifier and ValueListenableBuilder connect a changing value to widgets.
  Update the notifier by assigning a new value. Dispose it in the owning State.
- Use ValueKey for sibling identity. Keep a GlobalKey on the owning State
  when moving a subtree between parents. InheritedWidget values are looked up
  with `context.dependOnInheritedWidgetOfExactType<T>()`. Dirty frames currently
  rebuild the tree, then repaint changed bounds.
- Create futures, streams and controllers outside build. FutureBuilder ignores
  superseded completions. StreamBuilder cancels its subscription on disposal.
  Check mounted before calling setState after an await. Dispose timers and
  animation controllers in State.dispose.
- AnimatedBuilder listens to AnimationController. The default frame interval
  is 100 ms. Prefer slower transitions on e-ink. Test refresh quality on hardware.
- Place text fields under a Navigator so taps can open the on-screen keyboard.
  The keyboard edits a single-line draft at the end of the text. Done applies
  the draft and Cancel discards it. Use a TextEditingController to read or
  change the field value. Dispose controllers you create.
- Use a GlobalKey<FormState> to validate, save or reset a Form with
  TextFormField children. See packages/ink_ui/example/reading_note.dart for a complete flow.

## Reading and annotations

Run `sh simulate.sh packages/ink_ui/example/bookshelf.dart` to page through 1,000 sample
entries using twelve reusable thumbnails and titles. CustomScrollView shares
one vertical ScrollController across SliverList.builder, SliverGrid.builder,
SliverPadding and SliverToBoxAdapter. Supply fixed row heights and an explicit
adapter extent. Only rows intersecting the viewport are built. The view uses
the nearest PrimaryScrollController when available unless given a controller.

- Wrap a subtree with ErrorWidget.boundary and provide an onError callback for
  diagnostics. Failed builds show a fallback until the next rebuild. Lifecycle,
  layout and paint failures still propagate.
- Use ExcludeFocus around covered content to release focus and block requests
  from descendant Focus nodes. Pair it with ModalBarrier for tap blocking.

Run `sh simulate.sh packages/ink_ui/example/passages.dart` to try the reading journal. Tap the
first and last words of a passage, then Save passage. Use Find passage to
search saved text or Actions → Undo save to remove the newest entry. Notes
last for this session.

- Use SelectionArea for single passages. For two taps across paragraphs, wrap
  SelectableText children in SelectionContainer with a SelectionListener above
  it. SelectionContainer.disabled excludes captions or controls. The journal
  uses SelectableRegion with TextSelectionTheme and an AdaptiveTextSelectionToolbar
  that fits above or below the selected words.
- Wrap each page in an Overlay for MenuAnchor, SearchAnchor and selection actions.
  OverlayPortal keeps the popup in its owner's inherited context. A transparent
  ModalBarrier blocks background taps. For custom menus, paint the
  CompositedTransformTarget before its CompositedTransformFollower using the
  same LayerLink. Positions use integer translation in the overlay.
- SearchAnchor queries suggestions after the keyboard commits a change. Results
  are limited to the available space. Set showRecent to false for mutable lists
  where removed entries should disappear immediately.
- Insert floating actions with OverlayEntry in an Overlay. Use one TapRegionSurface
  and matching TapRegion group IDs for a passage and its toolbar. TextFieldTapRegion
  groups accessory controls with the field.
- RootRestorationScope calls your synchronous load and save callbacks. Choose a
  durable store for progress across launches. DefaultAssetBundle takes an
  app-provided byte loader. Pass PrimaryScrollController.of(context) to scroll
  views and use NotificationListener for scroll and page changes.
- Use InputDecorator, DropdownMenuFormField and RadioGroup for settings.
  OverflowBar stacks actions when space runs out. DecoratedBox and
  PositionedDirectional support styled panels and direction-aware placement.
  PaginatedDataTable builds rows for the visible page.
- EditableText uses the single-line tap keyboard. Autocomplete lists matches
  after Done. UndoHistory records committed notifier changes. Group Focus nodes
  in FocusScope for exclusive focus.
- Wrap SingleChildScrollView with Scrollbar using the same ScrollController.
  Call jumpTo from page buttons. A PageStorageBucket retains keyed offsets while
  the bucket lives. For longer-lived state, pass a mutable map to RestorationScope
  and persist that map in the app. PopScope guards pushed navigator routes.
- Localizations receives a locale and translated string map. Directionality
  mirrors flex layout. The text renderer still needs shaping and bidirectional
  text support for complex scripts. Theme sets inherited text and icon styles.
- Table uses column weights. DataTable reports sort requests to the caller.
  LicensePage takes a map of package names to license texts.
- CustomPaint provides grayscale rectangles, lines and filled circles. RotatedBox
  uses quarter turns. FittedBox scales a screen-bounded source with nearest-neighbor
  sampling. Both transforms allocate a temporary grayscale surface when painting.
  Rebuild the native bridge for FreeType baseline metrics.

## Runtime

Rebuild the native bridge when upgrading existing packages. The current Mac
and Kindle bridges wait for input using a native one-shot file descriptor
watcher. A state change or close wakes the Dart loop independently. Timers
and animations still run. The Kindle retains the first-touch safety timeout
and long-press exit. Look for `Ink UI: event-driven input` in the log.
Older nonblocking bridges use the 32 ms polling fallback. Blocking bridges
cannot advance timers while awaiting a tap. Idle CPU and battery life are
different measurements.

Run `dart analyze packages/ink_ui` and `dart test` for desktop checks.

## Flutter widget coverage

Open [the searchable widget inventory](widgets.html) in a browser.
Select **Missing** and **Current constructible** to exclude base types and
deprecated classes, or **Kindle shortlist** for suggested additions.
Name matches indicate public widget names only. Check constructors, layout,
input and painting before assuming Flutter compatibility.

Run `dart packages/ink_ui/tool/widget_catalog.dart` from the repository root after updating
the SDK or adding ink_ui exports. If Dart comes from a standalone installation,
pass the Flutter SDK directory as an argument. The generator reads public
exports and resolved Widget ancestry in both packages. It requires an initialized
Flutter checkout with package configuration and a cached version file.
Edit recommendations in `packages/ink_ui/tool/kindle_fit.dart`. Both reports use the same review.
New missing widget names appear as Unreviewed until classified.
The generated HTML is self-contained. Source links require internet access.

## Investigating Flutter source ports

Open the [dependency report](widget_dependencies.html) and expand a widget
for its source line, analyzer errors, local helpers, widget dependencies and
shortest detected path to dart:ui. Use **Most referenced** to identify common
prerequisites. Counts are the number of missing widgets that directly reference
a type, including references through local helpers. A reference may be optional.

Run `dart packages/ink_ui/tool/widget_dependencies.dart` from the repository root to refresh the
HTML and [JSON](widget_dependencies.json). Pass a Flutter SDK directory
when using standalone Dart. Use `--smoke` with a trusted SDK to also run the
extracted StatefulBuilder in an ink_ui tree and check initial paint, a tap and
the resulting dirty rectangle. This probe runs on the host without loading
the Flutter engine. No extracted classes are installed in ink_ui.

The library scan follows resolved imports and exports. The widget scan uses
the same inventory as the checklist and follows class references, private
declarations and typedefs in the same library, including part files. It stops
at other public declarations. Widget paths continue through missing public
widget names and stop at ink_ui name matches. This is a static approximation.
It can include dead code and miss dependencies behind other public APIs,
dynamic calls, conditional imports or incompatible ink_ui implementations.

Each current constructible class is analyzed in isolation using Dart standard
library imports and ink_ui. A second pass tries callback aliases for VoidCallback,
ValueChanged, ValueGetter, WidgetBuilder, IndexedWidgetBuilder, TransitionBuilder
and StateSetter. The report keeps the lower error count. A clean analyzer
result does not guarantee equivalent runtime behavior. Error counts include
cascading diagnostics and should not be interpreted as hours of work.
A missing dependency can be trivial to replace or require a subsystem.
For example, Form references dart:ui through VoidCallback, while GridView needs
the scroll and sliver infrastructure even without a direct dart:ui reference.

Start with StatefulBuilder, then investigate KeyedSubtree and OrientationBuilder.
For library grids, adapt the existing ListView and PagedList layout instead of
assuming Flutter slivers are available. For an actual source port, retain
the applicable copyright and license notices from the pinned Flutter SDK.
