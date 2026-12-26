import { publicNames } from "./symbols";
import { readFileSync } from "node:fs";
import { resolve, posix } from "node:path";
import { pages as starter } from "./content";

export type Section = {
  title: string;
  text: string;
  code?: string;
  id?: string;
  names?: string[];
};
export type Guide = {
  slug: string;
  name: string;
  group: string;
  title: string;
  intro: string;
  sections: Section[];
  source?: string;
  version?: string;
  links?: string[];
};
export function anchor(s: Section, i: number) {
  return s.id ?? "part-" + i;
}
function read(source: string) {
  return readFileSync(resolve(process.cwd(), "..", source), "utf8").trim();
}
function id(title: string) {
  return title
    .toLowerCase()
    .replace(/[^a-z0-9 _-]/g, "")
    .replace(/ /g, "-");
}

// Only publish the curated files and heading ranges below. Never resolve a request path on disk.
function guide(
  group: string,
  slug: string,
  name: string,
  intro: string,
  source: string,
  from?: string,
  until?: string,
): Guide {
  const raw = read(source);
  const lines = raw.split("\n");
  function heading(title: string) {
    const index = lines.findIndex(
      (l) => l.replace(/^#{2,3} /, "") === title && l.startsWith("##"),
    );
    if (index < 0) throw Error("Missing heading " + title + " in " + source);
    return index;
  }
  const body = lines.slice(
    from ? heading(from) : 1,
    until ? heading(until) : undefined,
  );
  const sections: Section[] = [];
  let current: Section = { title: "Overview", id: "overview", text: "" };
  let fenced = false;
  for (const line of body) {
    if (line.startsWith("```")) fenced = !fenced;
    const match = !fenced && line.match(/^#{2,3} (.+)$/);
    if (match) {
      if (current.text.trim()) sections.push(current);
      current = { title: match[1], id: id(match[1]), text: "" };
    } else current.text += line + "\n";
  }
  if (current.text.trim()) sections.push(current);
  if (!sections.length || fenced) throw Error("Invalid guide " + source);
  return { slug, name, group, title: name, intro, source, sections };
}
const packageInfo = [
  [
    "ink_ui",
    "Compose grayscale screens with Dart widgets, handle taps and control what gets repainted.",
  ],
  [
    "ink_device",
    "Inspect battery and display state, adjust the frontlight and handle sleep and button events.",
  ],
  [
    "ink_storage",
    "Save settings, reading positions and a bounded cache of disposable files.",
  ],
  [
    "ink_documents",
    "Open a reading session, render a page and check which optional features a book supports.",
  ],
  [
    "ink_cre",
    "Read illustrated EPUBs with CREngine. Search, follow links and restore highlights after reflow.",
  ],
  [
    "ink_mupdf",
    "Render PDFs with MuPDF. Control zoom, crop regions and restore fixed-layout positions.",
  ],
];
const packages = packageInfo.map(([name, intro]) => {
  const source = "packages/" + name + "/README.md";
  const page = guide("Packages", name, name, intro, source);
  const library = name === "ink_ui" ? "ink" : name;
  const version = read("packages/" + name + "/pubspec.yaml").match(
    /^version: (.+)$/m,
  )?.[1];
  if (!version) throw Error("Missing package version for " + name);
  page.version = version;
  const imports = ["import 'package:" + name + "/" + library + ".dart';"];
  if (name === "ink_device")
    imports.push("import 'package:ink_device/kindle.dart';");
  const needsDocuments = ["ink_cre", "ink_mupdf"].includes(name);
  if (needsDocuments)
    imports.unshift("import 'package:ink_documents/ink_documents.dart';");
  const deps = needsDocuments ? ["ink_documents", name] : [name];
  page.sections.unshift(
    {
      title: "Add the dependency",
      id: "dependency",
      text:
        "For a standalone app, merge these entries into `pubspec.yaml`. Replace `../ink-sdk` with the relative path to your checkout, then run `dart pub get` in the app. These packages are local to the workspace." +
        (needsDocuments
          ? " Build the native bridge below before opening a book."
          : ""),
      code:
        "dependencies:\n" +
        deps
          .map((dep) => "  " + dep + ":\n    path: ../ink-sdk/packages/" + dep)
          .join("\n"),
    },
    {
      title: "Import",
      id: "import",
      text:
        name === "ink_device"
          ? "Keep the Kindle backend import at the application boundary."
          : "Use the public library in your Dart entry point.",
      code: imports.join("\n"),
    },
  );
  page.sections.push({
    title: "Public names",
    id: "public-names",
    text: "Public types and explicit exports from this package.",
    names: publicNames(name, library),
  });
  return page;
});
const tools = "tooling/README.md",
  sim = "tooling/simulator/README.md";
const toolsPages: Guide[] = [
  {
    group: "Tools",
    slug: "cli",
    name: "Command line",
    title: "Command line",
    intro:
      "Install the global inku command on an Apple Silicon Mac with Homebrew. VS Code users can skip this step.",
    source: tools,
    sections: [
      {
        title: "Install with Homebrew",
        text: "Use macOS 14 or later. The first command adds the Inku repository as a Homebrew tap. The SDK comes with Dart and a prebuilt simulator.",
        code: "brew tap sadreactonly/inku https://github.com/sadreactonly/inku.git\nbrew install --cask sadreactonly/inku/inku\ninku doctor",
      },
      {
        title: "Create and run",
        text: "Choose a new directory name with up to 40 lowercase letters, digits and underscores, starting with a letter. Inku fetches packages for you. Edit `bin/main.dart` and save to restart.",
        code: "inku create my_reader\ncd my_reader\ninku run",
      },
      {
        title: "Choose a target",
        text: "The local simulator is the default. Use `inku devices` to list targets. Only use `inku run -d inklab` or `inku install` when you want to modify a configured InkLab guest. Legacy `./ink run` also targets InkLab.",
        code: "inku devices\ninku run --example gallery",
      },
      {
        title: "Build a Kindle ZIP",
        text: "For Kindle packaging only, install Git, Docker, FreeType headers and ZIP utilities. Start Docker and run this from the app folder. Look in `build/` for the ZIP.",
        code: "inku build kindle",
      },
      {
        title: "Update the SDK",
        text: "For Homebrew installations, use the command below. Keep the SDK in place because generated projects reference its location.",
        code: "inku upgrade",
      },
    ],
    links: ["build", "inklab", "ide"],
  },
  {
    ...starter.find((p) => p.slug === "simulator")!,
    group: "Tools",
    source: sim,
    sections: [
      ...starter.find((p) => p.slug === "simulator")!.sections,
      ...guide(
        "Tools",
        "simulator",
        "Simulator",
        "",
        sim,
        undefined,
        "ARM Linux counter",
      ).sections,
    ],
    links: ["emulator", "rendering"],
  },
  guide(
    "Tools",
    "build",
    "Build targets",
    "Choose a sample, package it for ARM and check the output archive.",
    tools,
    "Choose a build target",
    "Standalone apps",
  ),
  guide(
    "Tools",
    "emulator",
    "ARM emulator",
    "Test an ARM package in an ephemeral guest and inspect simulated refresh behavior.",
    sim,
    "ARM Linux counter",
    "Paperwhite 6 firmware window on macOS",
  ),
  guide(
    "Tools",
    "inklab",
    "InkLab",
    "Set up a persistent guest. Installing apps and provisioning handlers modify its disk.",
    sim,
    "Paperwhite 6 firmware window on macOS",
    "Create an ink_ui project",
  ),
  guide(
    "Tools",
    "ide",
    "IDE setup",
    "Create and run apps in VS Code or Android Studio.",
    "tooling/ide/README.md",
  ),
  guide(
    "Tools",
    "agents",
    "Coding agents",
    "Connect the local MCP server and use the project skills for framework and app development.",
    tools,
    "Coding agents",
    "Choose a build target",
  ),
  guide(
    "Tools",
    "profiling",
    "Profiling",
    "Measure startup, tap latency, rendering and memory on hardware.",
    tools,
    "Profiling on Kindle",
  ),
  guide(
    "Tools",
    "widget-reports",
    "Widget reports",
    "Compare Flutter widget names and inspect dependencies before porting a widget.",
    "docs/INK_UI.md",
    "Flutter widget coverage",
  ),
];
const apps = [
  guide(
    "Apps",
    "ink-reader",
    "InkReader",
    "Reader scaffold and runnable bookshelf and pre-paginated prototypes.",
    "apps/ink_reader/README.md",
  ),
  guide(
    "Apps",
    "ink-codex",
    "InkCodex",
    "Read and reply to existing Codex conversations through Kindle Finder.",
    "apps/ink_codex/README.md",
  ),
];
const benchmarks = [
  guide(
    "Benchmarks",
    "quick-latest",
    "Rendering and idle",
    "Compare counter rendering, reader frames and idle input.",
    "benchmarks/quick_latest/README.md",
  ),
  guide(
    "Benchmarks",
    "bookshelf",
    "Bookshelf",
    "Compare library paging and page restoration on a repeatable workload.",
    "benchmarks/bookshelf/README.md",
  ),
  guide(
    "Benchmarks",
    "pressure",
    "Cover cache",
    "Measure JPEG decoding and cache pressure with a fixed memory workload.",
    "benchmarks/pressure/README.md",
  ),
];
function index(
  slug: string,
  name: string,
  intro: string,
  items: Guide[],
): Guide {
  return {
    slug,
    name,
    title: name,
    group: name,
    intro,
    sections: [],
    links: items.map((p) => p.slug),
  };
}
const framework = guide(
  "Framework",
  "framework",
  "Building screens",
  "Learn layout, navigation, selection, annotations and the event-driven runtime.",
  "docs/INK_UI.md",
  undefined,
  "Flutter widget coverage",
);
export const pages: Guide[] = [
  ...starter.filter((p) => p.group === "Get started"),
  framework,
  { ...starter.find((p) => p.slug === "rendering")!, group: "Framework" },
  ...starter.filter((p) => p.group === "Reference"),
  index(
    "packages",
    "Packages",
    "Start with ink_ui. Add hardware, storage or document support only when your app needs it.",
    packages,
  ),
  ...packages,
  index(
    "tools",
    "Tools",
    "Create an app, preview on macOS, then package and test the ARM build.",
    toolsPages,
  ),
  ...toolsPages,
  ...apps,
  ...benchmarks,
];
export const bySlug = new Map(pages.map((p) => [p.slug, p]));
function links(slug: string, ...targets: string[]) {
  bySlug.get(slug)!.links = targets;
}
links(
  "docs",
  "installation",
  "first-app",
  "framework",
  "packages",
  "tools",
  "examples",
);
links("framework", "ink_ui", "widgets", "examples", "widget-reports");
links("ink_ui", "framework", "widgets", "rendering");
links("ink_storage", "ink-reader", "pressure");
links("ink_device", "build", "simulator");
links("ink_documents", "ink_cre", "ink_mupdf", "ink-reader");
for (const slug of ["ink_cre", "ink_mupdf"])
  links(slug, "ink_documents", "ink_storage");
links("profiling", "quick-latest", "bookshelf", "pressure");
links("inklab", "cli", "ide");
links("api", ...packages.map((p) => p.slug));
links("installation", "first-app", "cli", "ide");
links("first-app", "simulator", "examples", "framework");
links("examples", "ink-reader", "ink-codex", "build");
links("widgets", "framework", "widget-reports");
links(
  "tools",
  ...toolsPages.map((p) => p.slug),
  "quick-latest",
  "bookshelf",
  "pressure",
);

export function resolveLink(source: string, href: string) {
  if (href.startsWith("/") && bySlug.has(href.slice(1).split("#")[0]))
    return { url: href };
  if (href.startsWith("https://") || href.startsWith("#")) return { url: href };
  const [path, hash] = href.split("#");
  const file = posix
    .normalize(posix.join(posix.dirname(source), path))
    .replace(/\/$/, "");
  const candidates = pages.filter(
    (p) => p.source === file || p.source === file + "/README.md",
  );
  if (file === "docs/INK_UI.md" && !hash) return { url: "/framework" };
  if (file === tools && !hash) return { url: "/tools" };
  if (file === sim && !hash) return { url: "/simulator" };
  const target = hash
    ? candidates.find((p) => p.sections.some((s) => s.id === hash))
    : candidates[0];
  if (target) return { url: "/" + target.slug + (hash ? "#" + hash : "") };
  return { file };
}
export const entries = pages.flatMap((p) => [
  {
    label: p.title,
    href: "/" + p.slug,
    keywords: p.group + " " + p.intro,
    group: p.group,
  },
  ...p.sections.map((s, i) => ({
    label: p.name + " / " + s.title,
    href: "/" + p.slug + "#" + anchor(s, i),
    keywords: s.text + " " + (s.code ?? "") + " " + (s.names?.join(" ") ?? ""),
    group: p.group,
  })),
]);
