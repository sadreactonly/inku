# Inku

Build Dart apps for E Ink. Preview them on an Apple Silicon Mac with macOS 14 or later.

1. [Download the VS Code extension](https://github.com/sadreactonly/inku/releases/latest/download/ink-ui-wizard-vscode.vsix) and choose **Extensions → … → Install from VSIX…**.
2. Run **Inku: New Project** and choose **Download Inku SDK**. Enter a name and choose a parent folder.
3. Trust your new project and press **F5**. Edit `bin/main.dart` and save to restart the simulator.

See [editor setup](tooling/ide/README.md) for Android Studio or [install the CLI](tooling/README.md#standalone-apps) for Homebrew.

## Workspace

This Dart workspace contains the Ink UI framework, companion packages, developer tools and InkReader.
Start with the [documentation index](docs/README.md), [framework quickstart](packages/ink_ui/README.md) or [agent instructions](AGENTS.md).
Run workspace commands from the repository root with Dart 3.9 or newer.

| Location | Responsibility |
| --- | --- |
| [packages/ink_ui](packages/ink_ui/README.md) | Framework, Kindle native bridge, examples, tests and widget report generators |
| [packages/ink_device](packages/ink_device/README.md) | Kindle discovery, battery, frontlight, sleep locks and input events |
| [packages/ink_storage](packages/ink_storage/README.md) | File-backed preferences, JSON records and bounded binary disk cache |
| [packages/ink_documents](packages/ink_documents/README.md) | Format-independent document API |
| [packages/ink_cre](packages/ink_cre/README.md), [packages/ink_mupdf](packages/ink_mupdf/README.md) | Optional document engine adapters |
| [apps/ink_reader](apps/ink_reader/README.md) | Reader UI, library, bookmarks and reading history |
| [tooling](tooling/README.md) | CLI, simulator, emulator and IDE integrations |
| [benchmarks](benchmarks), [experiments](experiments) | Performance comparisons and prototypes |

The pure Dart document API supports reflowable and fixed-layout sessions.
Version 0.2 adds optional search, selection, annotation ranges, book details,
outlines and links. See the [capability matrix](packages/ink_documents/README.md#capability-matrix)
for the features available in each native adapter.
[ink_cre](packages/ink_cre/README.md) 0.2 renders illustrated EPUBs and supports all optional reflow features on macOS and emulated ARM.
[ink_mupdf](packages/ink_mupdf/README.md) renders fixed-layout PDFs on macOS and emulated ARM.
InkReader is still scaffolded.
Keep engine dependencies in the adapters so UI-only apps can use the framework independently.
The existing `sh build.sh reader` target runs the pre-paginated benchmark in `benchmarks/reader/`.

## Development

```sh
dart pub get
dart pub workspace list
dart analyze packages apps benchmarks
sh packages/ink_cre/native/build.sh host
dart test
python3 -B -m unittest discover -s tooling/emulator
```

Run `./simulate.sh` for the macOS counter. Run `sh build.sh ui && ./emulate.sh --test`
to rebuild the Kindle ZIP and test it in a headless ARM guest.

See the [framework guide](docs/INK_UI.md), [simulator and emulator setup](tooling/simulator/README.md)
and [IDE project wizards](tooling/ide/README.md).

## External projects

Coding agents can use [`$ink`](tooling/skills/ink/SKILL.md) to build apps with
Ink UI. New projects include the skill. See [agent setup](tooling/README.md#coding-agents)
for existing projects and optional MCP tools.

Use `./ink create ../my_reader` to generate a project. The IDE wizards accept the
SDK folder containing `bin/inku`. For projects created before the workspace move,
append `/packages/ink_ui` to the existing `ink_ui` path in the project's `pubspec.yaml`
and run `dart pub get` there. Keep the import `package:ink_ui/ink.dart` unchanged.

## License

Original Inku code is [MIT licensed](LICENSE). Third-party code, fonts and native dependencies retain their own licenses. See the [SDK notices](tooling/release/NOTICE.md) and the adapter guides before redistribution.
