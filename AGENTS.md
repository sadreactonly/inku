# Ink workspace instructions

Ink is a Dart workspace for a Kindle E Ink UI framework, companion packages and
InkReader. This file applies across the repository. Run commands from the
checkout root unless a guide specifies another directory.

## Where to start

1. Check `git status --short`. Preserve untracked work. When Git has no tracked
   baseline, inspect affected files directly before and after editing.
2. Open the [documentation index](docs/README.md). Follow the row for your task
   to the relevant guide and source files. Use the [workspace overview](README.md)
   for package status and the nearest README for local conventions.
3. Trace the current implementation and its tests. The 0.1 handoff is historical.
   If a guide disagrees with the code, verify the behavior and correct the relevant
   documentation as part of the change.

Start with [`$ink`](tooling/skills/ink/SKILL.md) for application development.
For screen composition and Flutter widget ports, see the optional
[Ink skills and read-only MCP tools](tooling/README.md#coding-agents).

## Repository structure and dependencies

- `packages/ink_ui/` owns the framework, display and input bridge, examples and
  tests. Keep book formats and application features out of the framework.
- Keep `ink_device` vendor-neutral. Put hardware implementations in
  `packages/ink_device/lib/src/backends/<platform>/` with separate public imports.
  Use capabilities in application logic. Keep device serials out of logs.
- Keep reusable persistence in `packages/ink_storage/` and app-specific data
  models in the consuming app.
- `packages/ink_documents/` defines the planned document contracts. Keep them
  independent of widgets and engines. `ink_cre` and `ink_mupdf` own their
  respective bindings. Applications choose which adapters to include.
- `apps/ink_reader/` owns library management, reading history and bookmarks.
  `sh build.sh reader` packages the separate fixture in `benchmarks/reader/`.
- `tooling/` owns the CLI, simulator, emulator and IDE integrations. Keep root
  launchers thin and preserve quoting, exit codes and use from other directories.

## Development conventions

- Use Dart Pub workspaces, one root lockfile and `resolution: workspace` in members.
  Declare dependencies in the package that uses them.
- Expose framework APIs through `packages/ink_ui/lib/ink.dart`. Follow the existing
  `lib/src/framework.dart` part-file pattern for widgets. Keep native code,
  examples and tests alongside their package.
- Put shared guides in `docs/` and package-specific usage in the owning README.
  Update [the index](docs/README.md) when adding, moving or retiring a guide.
  Link to the authoritative instructions instead of duplicating them.

## E Ink constraints

- Preserve incremental rendering. Check dirty rectangles for both stale pixels
  and unnecessary full-screen refreshes. Preserve screen restoration on exit.
- Prefer event-driven input and idle waiting. Avoid continuous animation,
  busy polling and redraws when the visible state is unchanged.
- Bound image and glyph caches. Check memory use before adding full-page buffer
  copies. Keep the grayscale path working on the simulator and Kindle.

## Build and run

- After workspace or dependency changes, run `dart pub get` and `dart pub workspace list`.
- Run `./simulate.sh` for the counter or pass a relevant example path.
  Use **Show refresh** to inspect repaint bounds.
- For Kindle bridge or packaging changes, run `sh build.sh ui && ./emulate.sh --test`.
  The emulator reuses an existing ZIP. See [tooling](tooling/README.md) for
  prerequisites, other targets and standalone projects.

## Verification

- For Dart changes, format affected files, run `dart analyze packages apps benchmarks`
  and start with the affected tests. Run `dart test` for framework changes.
  Check [dart_test.yaml](dart_test.yaml) when adding suites. Include new test
  directories in discovery or run those suites explicitly.
- For emulator panel changes run `python3 -B -m unittest discover -s tooling/emulator`.
  Report simulator, emulated ARM and physical Kindle results separately.
  Physical panel settling, ghosting and touch latency require hardware.
- For documentation-only edits, check links, headings, file paths and commands
  against the current tree. Skip unrelated builds and test suites.

## Generated files and local state

Edit widget report generators and templates in `packages/ink_ui/tool/` before
[regenerating reports](docs/README.md#widget-reports). Preserve `build/`.
It can contain persistent guest disks, SSH keys and private library data.
Keep those out of commits and reports. Use headless checks for local validation.
Installing or provisioning an InkLab guest changes its state.
