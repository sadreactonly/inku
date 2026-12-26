import { readFileSync } from "node:fs";
import { resolve } from "node:path";

// The UI and storage entry points use explicit show lists. Other packages
// declare their public types in the entry library and its Dart parts.
export function publicNames(pkg: string, library: string) {
  const dir = resolve(process.cwd(), "..", "packages", pkg, "lib");
  function read(file: string) {
    return readFileSync(resolve(dir, file), "utf8");
  }
  const root =
    read(library + ".dart") +
    (pkg === "ink_device" ? "\n" + read("kindle.dart") : "");
  const names = new Set<string>();
  for (const match of root.matchAll(/^export '[^']+'\s+show\s+([^;]+);/gm)) {
    for (const name of match[1].split(","))
      if (name.trim()) names.add(name.trim());
  }
  const parts = Array.from(
    root.matchAll(/^part '(src\/[\w/]+\.dart)';/gm),
    (m) => read(m[1]),
  );
  for (const file of [root, ...parts]) {
    for (const m of file.matchAll(
      /^(?:(?:abstract|base|final|interface|sealed) )*(?:class|enum|extension|mixin|typedef) ([A-Z]\w*)/gm,
    ))
      names.add(m[1]);
  }
  return [...names].sort();
}
