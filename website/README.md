# Inku website

Use the full Ink checkout and Node 24. From `website/`, run `npm ci` and
`npm run dev`. Open the local URL printed by Next.js.

## Updating the documentation

- Edit package and tool Markdown in the owning directories. The allowlist in
  `lib/guides.ts` determines which guides and section ranges become public.
  Review the contents before adding a file. Keep credentials and machine-specific
  configuration out of the published sources.
- Edit the introductory lessons, browser examples and navigation in
  `lib/content.ts`. The interactive examples use React. Test actual repaint
  bounds in the macOS simulator.
- Package versions come from the workspace manifests. `lib/symbols.ts` lists
  explicit Dart exports and public type declarations, including part files.
  It does not generate method-level Dartdoc.
- Rebuild after changing the workspace guides. Restart the dev server after
  changes outside this directory. The search index is generated with the pages.

Run `npm run typecheck`, `npm run build` and `npm run check:docs` to check the
production output. Run `npm start` to preview it locally.
