---
name: ink-widget-port
description: Assess or implement a Flutter widget port in the Ink UI framework, including dependency gaps, public exports and repaint regression tests.
---

# Port a widget to Ink

From the checkout root, read “Investigating Flutter source ports” in
docs/INK_UI.md. Call flutter_widget_report with the exact Flutter name
or look up its row in docs/widget_dependencies.json. A null row means
the inventory has no entry. Check the live export in packages/ink_ui/lib/ink.dart
and use find_ink_references or rg to inspect behavior before adding a class.

1. Compare the requested constructor, state and interaction behavior with
   existing Ink widgets. Trace missing types and uiPath to the actual
   behavior required. Static references can be optional. Record any parity gaps.
2. Prefer composition in the relevant part of packages/ink_ui/lib/src/framework.dart.
   Keep the grayscale renderer independent of Flutter and dart:ui. Preserve
   applicable license notices when adapting upstream source. Expose the public
   API through lib/ink.dart in that package.
3. Add a focused test under packages/ink_ui/test. Model initial draw, input,
   changed pixels within damage bounds and a subsequent idle draw on
   counter_test.dart. Include removal or shrinkage to catch stale pixels.
4. Follow AGENTS.md for Dart checks. For inventory changes, follow the
   widget report regeneration commands in docs/INK_UI.md and check the
   Flutter revision before interpreting generated differences.
