# Developer tools

For installed SDKs see [Standalone apps](#standalone-apps). Run these development commands from the checkout root. The shell launchers forward
arguments to the implementations below. Relative example paths resolve from the root.

| Command | Implementation | Result |
| --- | --- | --- |
| `./ink create ../my_reader` | [CLI](cli/inku.dart) | New standalone Dart project |
| `./simulate.sh` | [Simulator](simulator/simulate.sh) | Counter in a macOS window |
| `sh build.sh ui` | [Builder](cli/build.sh) | `build/InkWidgets.zip` |
| `./emulate.sh --test` | [Emulator](emulator/emulate.sh) | Headless ARM counter check |
| `./tooling/ide/package.sh` | [IDE packager](ide/package.sh) | VS Code and Android Studio packages |

## Coding agents

Edit skills in [tooling/skills](skills/). The SDK's `.agents/skills` link
points there for automatic discovery.

Open the checkout root in Codex or VS Code. The reusable skills work
without MCP. Agents without skill discovery can read the linked files directly.

- [`$ink`](skills/ink/SKILL.md) is the starting point for building apps.
  Try “Use $ink to build a Kindle reading list that remembers completed books.”
  `./ink create` copies this skill into new apps. For an older project,
  copy `tooling/skills/ink` from the SDK to `.agents/skills/ink` in the app.
  Copies stay at the version you installed until you update them.
- [`$ink-screen`](skills/ink-screen/SKILL.md) guides app composition.
  Try “Use $ink-screen to add a paginated library that keeps its page on Back.”
- [`$ink-widget-port`](skills/ink-widget-port/SKILL.md) guides framework work.
  Try “Use $ink-widget-port to check what GridView would need before editing.”

For live lookup, install `uv` on PATH. The [Codex](../.codex/config.toml)
and [VS Code](../.vscode/mcp.json) settings register the local `ink` server.
Review the checkout before trusting it. Start a new session at the root.
Check registration with `codex mcp get ink`. Other stdio clients can run
`uv run --script /absolute/path/to/tooling/mcp/server.py`.
The first launch may download Python and the MCP SDK. No API key is needed.

The server provides three read-only tools. It cannot run builds or modify a guest.

| Tool | Example input | Result |
| --- | --- | --- |
| `search_ink_api` | `{"query":"list"}` | Public names containing the query, ignoring case. Omit it for all exports. |
| `find_ink_references` | `{"name":"Navigator"}` | Export status and first matching line per file in source, examples and tests |
| `flutter_widget_report` | `{"name":"Text"}` | Live export status and a [generated dependency row](../docs/INK_UI.md#investigating-flutter-source-ports) with Flutter revision |

Report data can lag the source. A null row means the report lacks that name.
Run `uv run --script tooling/mcp/test_server.py` to verify the stdio handshake
and all three tools from a temporary working directory.

## Choose a build target

The builder uses Dart, Git, Docker and ZIP utilities. The first build fetches
pinned sources. For FreeType headers outside the default Homebrew location,
set `FT_HEADERS` to the directory containing `ft2build.h`.

| Argument to `sh build.sh` | Output under `build/` | App |
| --- | --- | --- |
| `codex` | `InkCodex.zip` | Kindle Finder chat client |
| `ui` | `InkWidgets.zip` | Widget counter used by the ARM check |
| `device` | `InkDevice.zip` | Read-only Kindle device inspector |
| `gallery` | `InkGallery.zip` | Navigation and widgets |
| `reading` | `InkReading.zip` | Reading checklist |
| `field-notes` | `InkFieldNotes.zip` | Journal with menus and bookmark dialogs |
| `note` | `InkReadingNote.zip` | Note editing |
| `reader` | `InkReader.zip` | Pre-paginated reader benchmark |
| `counter` | `InkCounter.zip` | Legacy counter |
| `probe` (default) | `InkProbe.zip` | Hardware probe |

Rebuild the counter before running the emulator after changes.

```sh
sh build.sh ui && ./emulate.sh --test
```

The default check boots an Amazon-derived kernel. Use `./emulate.sh --debian --test`
for the Debian guest. See [setup and limitations](simulator/README.md) for
prerequisites, refresh behavior and persistent guest configuration.

## Standalone apps

Use the [editor wizards](ide/README.md) for a terminal-free setup. For a global CLI on
Apple Silicon with macOS 14 or later, use Homebrew.

```sh
brew tap sadreactonly/inku https://github.com/sadreactonly/inku.git
brew install --cask sadreactonly/inku/inku
inku doctor
inku create my_reader
cd my_reader
inku run
```

Edit `bin/main.dart` and save to restart the Mac simulator. Use `inku devices`
to list targets or `inku run --example gallery` to explore the SDK. Run
`inku upgrade` for Homebrew updates. Keep the SDK at the same path since the
generated Dart dependency references it directly. From a checkout, put
the absolute path to its `bin` on PATH to use the same commands.

With the Kindle build prerequisites above, `inku build kindle` produces
`build/InkUI_my_reader.zip`. Both `inku install` and `inku run -d inklab`
modify a configured InkLab guest. The legacy `./ink run` still targets InkLab.
Use `./ink run -d simulator` for a local preview without a global command.

### Packaging the Mac SDK

Build both editor packages with `./tooling/ide/package.sh`. On Apple Silicon
with CMake and Xcode tools, set `DART_SDK` to the standalone Dart SDK directory.
Optionally set `INKU_SIGN_IDENTITY` to a Developer ID Application identity.
Run `./tooling/release/package.sh` and then `python3 -B tooling/release/smoke.py`.
The smoke test opens a simulator and downloads packages into an isolated cache.
Only publish the three release archives and their SHA-256 files. Update the
version and SDK digest in `Casks/inku.rb` for each release.

### Profiling on Kindle

Run `sh build.sh field-notes --profile` to build `build/InkFieldNotesProfile.zip`.
Use `--profile-panel` instead to wait for the driver after each submission.
Both variants use the same Profile tile and leave the regular app intact.
The flags also work with the ui, gallery, reading, note and reader targets.
Close with X to flush totals. Each launch writes a new
`ink-field-notes-profile/profile-*.txt` on the device. Remove old logs as needed.

Times are microseconds. Startup begins at framework initialization after Dart
starts and ends at first submission. Tap timing starts when the input loop
receives a tap and covers the next draw through submission. A tap without
an immediate frame is marked separately. Later asynchronous updates have
their own frames. Build measures reconciliation, layout includes deferred
builders, and submit includes the framebuffer copy. Panel wait is additional
blocking time until driver acknowledgement. It can delay subsequent input
and cannot measure optical settling. A panel error means timing is unavailable.
Draw CPU covers draw through submission. Process CPU includes VM startup,
so its time span differs from framework elapsed time. RSS is in bytes.
