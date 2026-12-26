# InkReader

**Status** — Workspace manifest only. The app depends on [ink_ui](../../packages/ink_ui)
and has no executable entry point yet.

InkReader will own the bookshelf, reading controls, bookmarks and saved reading
positions. The app will select document adapters through
[ink_documents](../../packages/ink_documents) and use [ink_storage](../../packages/ink_storage)
for persistence.

## Available prototypes

From the checkout root, run `./simulate.sh packages/ink_ui/example/bookshelf.dart`
to explore the sample library. The data is synthetic.

The command `sh build.sh reader` packages the [reader benchmark](../../benchmarks/reader/ink.dart)
as `build/InkReader.zip`. Its [pagination script](../../benchmarks/reader/paginate.py)
prepares pages on the host. The benchmark cannot open arbitrary EPUBs.
