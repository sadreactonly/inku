---
name: ink
description: Build, extend, debug, and package Dart apps using the Ink UI framework for Kindle E Ink displays. Use for ink_ui projects, ink.json apps, or requests to build a Kindle app with Ink, including adapting a Flutter app to Ink's public APIs.
---

# Develop an Ink app

Ink has a Flutter-like widget tree and its own Dart renderer. Use Dart tooling
and `package:ink_ui/ink.dart`. Flutter engine libraries, Material routes,
`dart:ui` and Flutter plugins are unavailable in an Ink app.

## Locate the app and SDK

- In a generated app, start with `ink.json`, `pubspec.yaml` and `bin/main.dart`.
  Resolve the `ink_ui` path dependency relative to the pubspec. That directory
  is the UI package. Its parent’s parent is the SDK checkout.
- Inside the SDK, the UI package is `packages/ink_ui`. Keep app features
  in the requested app or example. For a new standalone app, run
  `inku create my_reader` from the parent directory, then work in that new directory.
  Choose a fresh lowercase project name with underscores and digits.
- Inspect the UI package's `lib/ink.dart` exports and the actual constructor
  in `lib/src` before assuming a Flutter argument exists. If Ink MCP is
  connected, use `search_ink_api` and `find_ink_references` to locate examples.
  Keep app imports public. Compose missing behavior from available widgets.

## Start with a working interaction

This complete entry point keeps checkmarks across page turns in memory.
Adapt the pattern to existing app state when editing an app.

```dart
import 'package:ink_ui/ink.dart';

void main() => runApp(const Navigator(home: Chapters()));

class Chapters extends StatefulWidget {
  const Chapters({super.key});

  @override
  State<Chapters> createState() => _ChaptersState();
}

class _ChaptersState extends State<Chapters> {
  final read = List<bool>.filled(13, false);

  @override
  Widget build(BuildContext context) => Scaffold(
    title: 'Chapters',
    body: PagedList(
      itemCount: read.length,
      itemsPerPage: 5,
      itemBuilder: (context, index) => CheckboxListTile(
        title: Text('Chapter ${index + 1}'),
        value: read[index],
        onChanged: (value) => setState(() => read[index] = value),
      ),
    ),
  );
}
```

## Choose Ink patterns

- **Layout.** Work in integer pixels. Use Row or Column with spacing and
  Expanded for remaining space. Use LayoutBuilder for local constraints.
  Text shrinks to one line. Paragraph wraps. Grayscale runs from 0 (black)
  to 255 (white). Let text inherit color for dark mode and filled buttons.
- **Input.** Design for taps on release. Give scrolling an explicit control.
  Use PagedList for page turns, or ListView.builder with itemExtent,
  itemCount and a ScrollController driven by buttons. Check the last page
  and empty state. Keep page size within the available height.
- **Navigation.** Use a Scaffold with a string title. From a descendant of
  Navigator, call `Navigator.of(context).push(const Details())` for a
  Details widget. Back restores the underlying page. Hidden pages stay
  mounted, so suspend background updates while covered.
- **Forms.** Put TextField under Navigator for the single-line keyboard.
  Done commits a draft and Cancel discards it. Use Form, GlobalKey<FormState>
  and TextFormField for validation. Dispose owned controllers.
- **State.** Keep build free of I/O. Create futures and streams once per
  input change, render loading, error and empty states, and check mounted
  after awaits. Cancel subscriptions and timers on disposal. Prefer updates
  on meaningful events so an idle screen requires no refresh.
- **Persistence and hardware.** Declare companion packages in the app's
  pubspec when needed. Follow the SDK's `packages/ink_storage/README.md`
  for durable app-owned paths and settings. The launcher can stage files
  under /tmp. Check capabilities via ink_device before enabling hardware
  actions. For books, see ink_documents and the ink_cre or ink_mupdf adapter
  guides for native build requirements.

## Find examples and verify

Under the UI package, see `example/gallery.dart` for navigation,
`example/reading_note.dart` for forms, `example/bookshelf.dart` for lazy
lists and `example/selection.dart` for selection. Consult the SDK's
`docs/INK_UI.md` for runtime details.

In a standalone app, use `inku run` or `./ink run -d simulator` to preview locally.
Use the bundled `dart-sdk/bin/dart` if Dart is missing from PATH.
Run `dart pub get` on dependency changes,
format edited Dart files, run `dart analyze` and the project's tests if
present. Use `./ink build` for a Kindle ZIP. Both `./ink install` and
`./ink run` modify an InkLab guest. Use them only for requested deployment.

For SDK work follow AGENTS.md. On macOS, run
`./simulate.sh packages/ink_ui/example/gallery.dart` from the SDK for the
gallery. Use Show refresh to inspect repaint bounds. Verify state after
Back and check that unchanged taps leave the screen idle. Distinguish
host checks from physical Kindle touch and ghosting measurements.
