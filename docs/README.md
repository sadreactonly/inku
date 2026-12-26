# Ink documentation

Use the [workspace overview](../README.md) for setup and package status.
The [root agent instructions](../AGENTS.md) cover repository conventions and
verification. Commands in these guides assume the repository root unless noted.

## Find a task

| Task | Read first | Inspect next |
| --- | --- | --- |
| Connect a coding agent | [Ink MCP and skills](../tooling/README.md#coding-agents) | [Server](../tooling/mcp/server.py) and [workspace skills](../tooling/skills/) |
| Build a screen or add a widget | [Framework quickstart](../packages/ink_ui/README.md) and [building a screen](INK_UI.md#building-a-screen) | [Public exports](../packages/ink_ui/lib/ink.dart), [widgets](../packages/ink_ui/lib/src/widgets/) and [examples](../packages/ink_ui/example/) |
| Change layout, lifecycle or repaint behavior | [Runtime](INK_UI.md#runtime) | [Widget tree](../packages/ink_ui/lib/src/framework.dart), [rendering](../packages/ink_ui/lib/src/rendering/rendering.dart) and [counter regression test](../packages/ink_ui/test/counter_test.dart) |
| Debug fonts, display or touch input | [E Ink controls](../tooling/simulator/README.md#e-ink-controls) | [Dart bridge](../packages/ink_ui/lib/src/kindle.dart), [native bridge](../packages/ink_ui/native/) and [host display](../tooling/simulator/display.c) |
| Work on selection or annotations | [Reading and annotations](INK_UI.md#reading-and-annotations) | [Text tools](../packages/ink_ui/lib/src/text/) and [selection example](../packages/ink_ui/example/selection.dart) |
| Create or package an app | [Standalone apps](../tooling/README.md#standalone-apps) and [build targets](../tooling/README.md#choose-a-build-target) | [Project generator](../tooling/cli/inku.dart) and [Kindle builder](../tooling/cli/build.sh) |
| Run a simulator or ARM guest | [macOS simulator](../tooling/simulator/README.md) and [ARM setup](../tooling/simulator/README.md#arm-linux-counter) | [Simulator launcher](../tooling/simulator/simulate.sh), [emulator launcher](../tooling/emulator/emulate.sh) and [panel tests](../tooling/emulator/test_panel.py) |
| Configure InkLab or an IDE | [InkLab setup](../tooling/simulator/README.md#run-ink_ui-apps-in-inklab) and [IDE wizards](../tooling/ide/README.md) | [Guest runner](../tooling/emulator/run-counter.sh) and [plugin packaging](../tooling/ide/package.sh) |
| Investigate performance | [Rendering and idle input](../benchmarks/quick_latest/README.md), [bookshelf](../benchmarks/bookshelf/README.md) or [cover cache pressure](../benchmarks/pressure/README.md) | Match the workload, device and measurement method before comparing results. |

## Reader and companion packages

[InkReader](../apps/ink_reader/README.md) is scaffolded.
The pure Dart document API supports both layout kinds. The existing [reader benchmark](../benchmarks/reader/ink.dart)
uses [precomputed pages](../benchmarks/reader/paginate.py).

- For Kindle hardware, lighting, sleep locks and events, see [ink_device](../packages/ink_device/README.md).
  Run `sh build.sh device` for the [graphical inspector](../packages/ink_device/example/inspector.dart)
  or build the [console inspector](../packages/ink_device/example/device_info.dart).
- For persistent settings, structured records and cache eviction, see [ink_storage](../packages/ink_storage/README.md).
- For document layout and rendering, start with [ink_documents](../packages/ink_documents/README.md)
  and then the relevant adapter, [ink_cre](../packages/ink_cre/README.md) or
  [ink_mupdf](../packages/ink_mupdf/README.md).
- To render PDFs, follow the [ink_mupdf build and verification guide](../packages/ink_mupdf/README.md#build-and-verify).
  See the [0.1 PDF milestone](INK_MUPDF.md) and the [MuPDF 0.2 implementation plan](INK_MUPDF_0.2.md).
- To read, search and highlight illustrated EPUBs, follow the [ink_cre build and verification guide](../packages/ink_cre/README.md#build-and-verify).
  See the [ink_cre 0.2 acceptance criteria](INK_CRE_0.2.md) and the
  [original reading and bookmark checks](INK_CRE_PLAN.md).
- For the 0.1 contract, acceptance tests and verification commands, see the
  [ink_documents guide](INK_DOCUMENTS.md).
- For search, outlines, links, text selection, annotation anchors and book
  information, see the [0.2 capability matrix](../packages/ink_documents/README.md#capability-matrix),
  [reader example](../packages/ink_documents/example/reader.dart) and
  [acceptance checks](INK_DOCUMENTS_0.2.md#6-integration-and-verification).

## Widget reports

Open the HTML reports locally in a browser. Edit the [generators and templates](../packages/ink_ui/tool/)
to change report behavior.

| Output | Purpose | Regeneration instructions |
| --- | --- | --- |
| [Widget inventory](widgets.html) | Compare Flutter and Ink UI widget names | [Flutter widget coverage](INK_UI.md#flutter-widget-coverage) |
| [Dependency report](widget_dependencies.html) and [JSON data](widget_dependencies.json) | Inspect dependencies and porting obstacles | [Investigating Flutter source ports](INK_UI.md#investigating-flutter-source-ports) |

## Historical material

The [0.1 implementation handoff](INK_UI_0.1.md) records the original scope and
acceptance criteria. Use the [current framework guide](INK_UI.md) for today's APIs.
