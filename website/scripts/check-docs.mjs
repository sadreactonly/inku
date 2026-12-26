import assert from "node:assert/strict";
import { readFileSync, readdirSync } from "node:fs";
const root = ".next/server/app/";
const read = (file) => readFileSync(root + file, "utf8");
const index = JSON.parse(read("search-index.body"));
const routes = new Map([["/", read("index.html")]]);
for (const entry of index) {
  if (!entry.href.includes("#"))
    routes.set(entry.href, read(entry.href.slice(1) + ".html"));
}
function check(href) {
  const [path, fragment] = href.split("#");
  const html = routes.get(path);
  assert.ok(html, "Unknown route " + path);
  if (fragment)
    assert.ok(
      html.includes('id="' + fragment + '"'),
      "Missing section " + href,
    );
}
assert.equal(
  new Set(index.map((e) => e.href)).size,
  index.length,
  "Duplicate search targets",
);
for (const { href } of index) check(href);
for (const [path, html] of routes) {
  for (const [, link] of html.matchAll(/<a\b[^>]*? href="([/#][^"]*)"/g)) {
    check(link.startsWith("#") ? path + link : link);
  }
  if (["/docs", "/installation", "/first-app"].includes(path))
    assert.doesNotMatch(
      html,
      /simulate\.sh|build\.sh|dart pub get|xcode-select/,
    );
  for (const [, example] of html.matchAll(/inku run --example ([a-z_]+)/g))
    assert.ok(
      readdirSync("../packages/ink_ui/example").includes(example + ".dart"),
      example,
    );
  for (const [, example] of html.matchAll(
    /packages\/ink_ui\/example\/([a-z_]+\.dart)/g,
  )) {
    assert.ok(
      readdirSync("../packages/ink_ui/example").includes(example),
      "Missing example " + example,
    );
  }
}
const workspace = readFileSync("../pubspec.yaml", "utf8");
for (const [, name] of workspace.matchAll(/^  - packages\/(\w+)/gm)) {
  check("/" + name + "#public-names");
  assert.ok(
    routes.get("/" + name).includes('class="symbols"'),
    "No symbols in " + name,
  );
}
console.log(
  "Verified " + routes.size + " pages and " + index.length + " search targets.",
);
