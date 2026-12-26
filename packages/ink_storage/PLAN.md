# ink_storage 0.1 implementation goal

Implement and verify all three public APIs in `package:ink_storage/ink_storage.dart`.
Follow [workspace instructions](../../AGENTS.md). Finish each layer with tests
before proceeding. The goal is complete only when all three work together.

| API | Use | Persistence unit |
| --- | --- | --- |
| `InkPreferences` | Settings and restoration | Small JSON snapshot |
| `InkStore` | Structured records such as reading positions | One JSON file per record |
| `InkCache` | Disposable covers, thumbnails and rendered pages | One binary file per entry |

## Scope

- Use Dart SDK libraries only at runtime. Keep the package independent of
  Flutter, Ink UI, Kindle services and document engines. Add `test` as a dev
  dependency using the workspace convention.
- Use one UTF-8 JSON file per preferences instance, with a versioned envelope such as
  `{"version":1,"values":{"fontSize":24}}`. This is for small snapshots that
  fit in memory. Each changed save rewrites the file.
- The app chooses absolute file or directory paths and owns keys, models and migrations.
  A Kindle launcher [may run in a temporary directory](../../tooling/cli/InkCounter.sh).
  Never derive persistent storage from the executable or working directory.
- Assume one owner per file or dedicated directory. Exclude cross-process coordination, databases,
  secondary indexes, encryption, automatic backups and background
  timers. Keep InkReader, the framework and launchers unchanged.

## Phase 1 — InkPreferences

Export `InkPreferences` from `lib/ink_storage.dart`. Use the following surface.

| Member | Behavior |
| --- | --- |
| `static Future<InkPreferences> open(File file)` | Reject relative paths. Load and validate an existing file. A missing file starts empty without writing. |
| `Object? get(String key)` | Read the last committed value synchronously. Missing keys return null. |
| `bool containsKey(String key)` | Distinguish stored null from absence. |
| `Map<String, Object?> snapshot()` | Return a detached, mutable copy of all values. |
| `Future<void> set(String key, Object? value)` | Save one key, including explicit null. |
| `Future<void> remove(String key)` | Delete one key. Missing keys are a no-op. |
| `Future<void> replaceAll(Map<String, Object?> values)` | Save a complete snapshot in one commit. An empty map clears the store. |

For both preferences and structured records, allow strings, booleans, integers, finite doubles, null, lists and string-keyed
maps recursively. Treat keys as opaque strings, including slashes. Reject
cycles, non-string keys, non-finite numbers and arbitrary objects with
`ArgumentError`. Snapshot inputs at invocation, before any asynchronous gap.
Return detached collections from reads. Callers must await writes and handle
errors. No open file handles or pending work should remain after writes settle.

### Implementation sequence

1. **Package and codec.** Wire test discovery into [dart_test.yaml](../../dart_test.yaml).
   Implement validation, copying and decoding. Treat empty, truncated, invalid
   UTF-8, malformed JSON or invalid envelopes as `FormatException`. Report an
   unknown integer format version as `UnsupportedError`. Propagate filesystem
   errors, including access failures. Never reset or overwrite unreadable data.
2. **Commit path.** Serialize mutations in invocation order per instance.
   Compute each update from the latest successful state. Skip unchanged writes
   using structural equality, preserving numeric types. Create missing parents
   on first save. Write a unique temporary sibling, flush and close it, then
   rename over the destination. Never delete the destination first. Publish
   the new in-memory state only after replacement succeeds. Clean up owned
   temporary files on failure without masking the original error. A rejected
   operation must leave the queue usable. Document filesystem assumptions and
   avoid promising durability across sudden power loss.
3. **Usage and documentation.** Add a runnable example in
   `example/preferences.dart` that uses a temporary directory, saves multiple
   settings, reopens, checks the values and cleans up. Update the
   [package README](README.md), [workspace overview](../../README.md) and
   [documentation index](../../docs/README.md) to describe actual status.
   Show how a host can initialize [RestorationScope](../ink_ui/lib/src/foundation/reading_state.dart)
   from a dedicated store's snapshot and save the map with `replaceAll`.
   Its `onWrite` callback is synchronous. Show how the host tracks pending
   saves, handles async failures and awaits completion before exit. Explain
   that an async failure cannot roll back the widget's map automatically.

### Acceptance tests

Use isolated temporary directories and real file I/O. Keep tests deterministic.

- Missing file, nested parents, relative-path rejection, two independent files,
  Unicode values, slash keys, explicit null, nested lists and maps, removal,
  replacement and clear all behave as documented across reopen.
- Mutating inputs immediately after calling a write or mutating a returned
  collection cannot change committed data. Invalid values fail without a write.
- Corrupt and future-version files retain their exact bytes after failed open.
  A directory at the file path or another I/O error cannot appear as empty data.
- Start overlapping writes without awaiting each one. Verify call order,
  preserved unrelated updates, committed reads and final contents after reopen.
  Verify unchanged operations skip replacement without relying on timing.
- Force a failure before rename, verify the prior file and in-memory snapshot,
  check temporary-file cleanup and successfully save again on the same instance.
  Use a narrow internal test seam if needed. Avoid permission-dependent tests.

## Shared directory rules for phases 2 and 3

- Use separate, app-supplied absolute directories for each collection or cache.
  Create missing directories. Never clear a directory recursively.
- Treat IDs and cache keys as opaque text. Accept 1–100 UTF-8 bytes of valid
  Unicode. Encode bytes as lowercase hex with distinct fixed prefixes and
  extensions for records and cache files. This avoids path traversal and
  collisions on case-insensitive filesystems. Reject invalid keys before I/O.
- Use trusted app-owned roots. Ignore unrelated files and temporary siblings
  during enumeration. Never follow symlinks for entries or overwrite them.
  Reuse phase 1's temporary-file replacement and per-instance queue. Serialize
  asynchronous reads with mutations. Failed operations must leave the queue
  usable. Avoid polling, periodic writes and unbounded in-memory payload caches.
- Test separate roots, case distinctions, Unicode, path-like keys, invalid
  lengths, unrelated files, symlinks, reopen and overlapping operations for
  both layers. Verify no operation touches a file outside its root.

## Phase 2 — InkStore

Open with `await InkStore.open(Directory directory)`. Each instance represents
one collection. Store a versioned JSON envelope per ID, reusing the preferences
codec. Apps own the fields and any model conversions. Implement these methods.

| Method | Result |
| --- | --- |
| `get(String id)` | `Future<Map<String, Object?>?>`, null for missing |
| `put(String id, Map<String, Object?> record)` | `Future<void>`, insert or replace one complete record |
| `remove(String id)` | `Future<void>`, missing is a no-op |
| `ids()` | `Future<List<String>>`, sorted by Dart string order without loading record bodies |

Snapshot input at invocation. Skip unchanged writes. Never rewrite the whole
collection for a single update. Refuse to overwrite malformed or future-version
records. An explicit remove may discard a bad record. Atomicity is per record.
No multi-record transactions or query language are required.

**Acceptance tests** — Exercise CRUD, detached nested values, sorted enumeration,
invalid input, failed replacement and recovery. Seed a corrupt record alongside
a valid one. Verify enumeration and unrelated reads and writes still work,
and the bad bytes survive a rejected update. Verify a single update leaves
other files untouched.

## Phase 3 — InkCache

Open with `await InkCache.open(Directory directory, maxBytes: ..., maxEntries: ...)`.
Require positive limits. Count raw payload bytes and entries, including empty
payloads. Expose synchronous committed `sizeBytes` and `entryCount` getters.

| Method | Result |
| --- | --- |
| `get(String key)` | `Future<Uint8List?>`, null on a miss |
| `put(String key, Uint8List bytes)` | `Future<void>`, copy input immediately and reject oversized entries with `ArgumentError` before eviction |
| `remove(String key)` | `Future<void>`, missing is a no-op |
| `clear()` | `Future<void>`, delete only owned cache entries |

Rebuild metadata from file stats on open, oldest modification time first,
breaking ties by key. Enforce both limits before returning. Within a session
use least-recently-used eviction. Successful reads and puts mark an entry
most recent in memory. Avoid disk writes on hits. Document that read recency
resets on restart. Keep only bounded metadata resident after open. Check size
before reading a payload. Treat vanished files as misses and fix counters.
Propagate other I/O failures. Account for replacements without double counting.
Allow temporary staging space during writes. After partial eviction failures
reconcile counters with disk and surface the error. Cache contents are disposable.

**Acceptance tests** — Verify byte-exact reopen, input and output isolation,
hit-driven eviction, both limits independently and together, zero-byte entries,
replacement with larger and smaller values, oversized rejection without data
loss, smaller budgets on reopen, deterministic ties, external deletion, failed
I/O, clear and unrelated-file preservation. Check counters against actual files.

## Integration and handoff

Extend the runnable example to use all three layers in separate locations
under one temporary root. Save a preference, a synthetic reading position and
thumbnail bytes. Reopen all three, verify the data, evict the thumbnail and
prove the durable data remains intact. Include this isolation scenario in the
test suite. Document each API, storage layout, limits, error behavior and
single-owner assumption. Keep app models in the example only. Review the
combined implementation against these criteria before reporting completion.

## Completion checks

Run from the checkout root. Format only affected Dart files. Verify the root
test run discovers the new suite and inspect the final working tree, including
untracked files. Report actual results, pre-existing failures and any untested
device behavior separately. No physical Kindle is required for this goal.

```sh
dart pub get
dart pub workspace list
dart format packages/ink_storage/lib packages/ink_storage/test packages/ink_storage/example
dart test packages/ink_storage/test
dart run packages/ink_storage/example/preferences.dart
dart analyze packages apps benchmarks
dart test
git diff --check
git status --short
```
