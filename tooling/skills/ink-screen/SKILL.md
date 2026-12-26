---
name: ink-screen
description: Build or change an app screen, navigation flow, or paginated list in Ink UI for Kindle. Use for app composition with existing widgets.
---

# Build an Ink screen

Work from the Ink checkout root. Read “Building a screen” in docs/INK_UI.md.
Use search_ink_api and find_ink_references if available, or inspect
packages/ink_ui/lib/ink.dart and packages/ink_ui/example/gallery.dart.

- Import `package:ink_ui/ink.dart`. Follow the gallery's Navigator and Scaffold
  pattern. Pushed pages leave previous pages mounted. Pause expensive work
  while hidden and verify Back restores the selected page.
- Fit integer pixel constraints. Text shrinks to one line. Use Paragraph
  for wrapping and leave text color unset for automatic inversion.
- Size PagedList to the available height. For long uniform rows, use
  ListView.builder with itemExtent and tap controls for ScrollController.
  Input arrives on release, so provide a tap path for every action.
- Exercise empty data, the final partial page and a no-op tap. Follow
  packages/ink_ui/test/counter_test.dart for pixel and damage assertions.
  An unchanged draw should return null. On macOS use Show refresh in the
  simulator to check that a local change only repaints the affected area.

Run the applicable checks in AGENTS.md. Distinguish simulated refresh
bounds from optical behavior on a Kindle.
