export const pages = [
  {
    slug: "docs",
    name: "Overview",
    group: "Get started",
    title: "Welcome to Inku",
    intro:
      "Build apps for E Ink displays with Dart. The Mac simulator lets you try your first screen before you set up a Kindle.",
    sections: [],
  },
  {
    slug: "installation",
    name: "Install Inku",
    group: "Get started",
    title: "Install Inku",
    intro:
      "Start with VS Code on an Apple Silicon Mac running macOS 14 or later. The SDK includes Dart and the simulator.",
    sections: [
      {
        title: "Install the VS Code extension",
        text: "[Download Inku for VS Code](https://github.com/sadreactonly/inku/releases/latest/download/ink-ui-wizard-vscode.vsix) · VSIX preview\n\nOpen **Extensions** in VS Code. Choose **… → Install from VSIX…** and select the downloaded file.",
      },
      {
        title: "Get the SDK",
        text: "Press **⇧⌘P** and choose **Inku: Download SDK**. VS Code downloads the SDK once, checks the file and saves it for future projects. Keep your internet connection available for the first project.",
      },
      {
        title: "Create a project",
        text: "Choose **Inku: New Project**, enter `my_reader` and pick a parent folder. When VS Code opens your new project, trust the folder you just created and press **F5**. You should see a counter.",
      },
      {
        title: "Other ways to install",
        text: "Prefer Android Studio? Follow the [editor setup guide](/ide#android-studio). For a global `inku` command, use the [Homebrew instructions](/cli). The editor download is private to VS Code.",
      },
    ],
  },
  {
    slug: "first-app",
    name: "First app",
    group: "Get started",
    title: "Your first app",
    intro:
      "Turn the starter counter into a greeting, then change it while the simulator is running.",
    sections: [
      {
        title: "Open the counter",
        text: "After [installing Inku](/installation), open your project and press **F5** in VS Code. In Android Studio, choose **Run → Run Inku Simulator**. Tap **+** to check that the counter responds.",
      },
      {
        title: "Write a greeting",
        text: "Replace the contents of `bin/main.dart` with this screen. `Scaffold` adds the title bar and `Center` positions the greeting.",
        code: "import 'package:ink_ui/ink.dart';\n\nvoid main() => runApp(const Scaffold(\n  title: 'Inku',\n  body: Center(child: Text('Hello, Inku!')),\n));",
      },
      {
        title: "Save and see the change",
        text: "Save the file. The simulator restarts the app and shows **Hello, Inku!**. Change the greeting and save again. Each restart resets app state. If the screen stays blank, open **View → Output** and select **Inku** in VS Code.",
      },
    ],
  },
  {
    slug: "rendering",
    name: "Partial refresh",
    group: "E Ink",
    title: "Partial refresh",
    intro:
      "A tap can change one number while the rest of the page stays still.",
    sections: [
      {
        title: "Inspect the counter",
        text: "Start the counter and enable Show refresh in the simulator. Press + to see the rectangle submitted for repainting. Tap an empty area and check that no new update is needed.",
        code: "inku run --example counter",
      },
      {
        title: "Test on hardware",
        text: "The overlay shows the requested region. Check ghosting, settling time and touch latency on the physical display.",
      },
    ],
  },
  {
    slug: "simulator",
    name: "Simulator",
    group: "E Ink",
    title: "The macOS simulator",
    intro:
      "Inspect the grayscale output of the same Dart widget tree used on Kindle.",
    sections: [
      {
        title: "Try the book catalog",
        text: "Search by title or author and try the saved filter. Click to tap. Resize the window to scale the 1272 × 1696 page.",
        code: "inku run --example catalog",
      },
      {
        title: "Build your app for Kindle",
        text: "From a standalone project, use the optional Kindle build tools to create a ZIP. The Mac simulator works without them.",
        code: "inku build kindle",
      },
    ],
  },
  {
    slug: "widgets",
    name: "Widgets",
    group: "Reference",
    title: "Widget catalog",
    intro: "Six building blocks for a Kindle screen.",
    sections: [
      {
        title: "Scaffold",
        text: "Give the screen a title and a body.",
        code: "Scaffold(title: 'Library', body: Text('Books'))",
      },
      {
        title: "Center",
        text: "Place a single child in the middle of the available space.",
        code: "Center(child: Text('Hello'))",
      },
      {
        title: "Column",
        text: "Stack widgets vertically with space between them.",
        code: "Column(spacing: 24, children: [Text('Title'), Text('Author')])",
      },
      {
        title: "Row",
        text: "Arrange children side by side.",
        code: "Row(spacing: 32, children: [Text('A'), Text('B')])",
      },
      {
        title: "Text",
        text: "Display a string at a positive font size.",
        code: "Text('Chapter one', fontSize: 56)",
      },
      {
        title: "Button",
        text: "Give a tap an action. This example uses the counter state.",
        code: "Button(onPressed: () => setState(() => count++), child: const Text('+'))",
      },
    ],
  },
  {
    slug: "examples",
    name: "Examples",
    group: "Reference",
    title: "Examples",
    intro:
      "Try the counter here. With the Inku command line installed, run any example from your terminal.",
    sections: [
      {
        title: "Counter",
        text: "Change the count and toggle the refresh outline. The browser illustrates which part of the screen changes.",
        code: "inku run --example counter",
      },
      {
        title: "Library",
        text: "Browse a paged list and open a chapter.",
        code: "inku run --example gallery",
      },
      {
        title: "Reading preferences",
        text: "Adjust the type size and alignment, then reset your settings.",
        code: "inku run --example selection",
      },
      ...[
        [
          "Book catalog",
          "catalog",
          "Search by title or author and filter saved books.",
        ],
        [
          "Bookshelf",
          "bookshelf",
          "Browse the sample library with synthetic book data.",
        ],
        ["Reading checklist", "reading", "Track completion in a reading list."],
        [
          "Notebook",
          "navigation",
          "Switch tabs and move through pages with a page controller.",
        ],
        [
          "Reading desk",
          "actions",
          "Choose a sort order with a dialog and filter unread items.",
        ],
        [
          "Field notes",
          "field_notes",
          "Open a journal entry and try its bookmark dialog.",
        ],
        [
          "Reading note",
          "reading_note",
          "Edit a note and validate the form before saving.",
        ],
        [
          "Reading journal",
          "passages",
          "Select passages and work with annotations.",
        ],
      ].map(([title, file, text]) => ({
        title,
        text,
        code: "inku run --example " + file,
      })),
    ],
  },
  {
    slug: "api",
    name: "API",
    group: "Reference",
    title: "API reference",
    intro:
      "Find public types and exports by package, or check the Button and Text constructors below.",
    sections: [
      {
        title: "Import",
        text: "Use the public library for widgets and app startup.",
        code: "import 'package:ink_ui/ink.dart';",
      },
      {
        title: "Button",
        text: "Both the child and the callback are required. The callback takes no arguments.",
        code: "const Button({\n  required this.child,\n  required this.onPressed,\n  this.filled = false,\n  super.key,\n});",
      },
      {
        title: "Text",
        text: "The default font size is 48 when no size or style overrides it.",
        code: "const Text(\n  this.data, {\n  int? fontSize,\n  this.style,\n  this.textAlign = TextAlign.center,\n  super.key,\n})",
      },
    ],
  },
];
export const nav = {
  docs: "Docs",
  packages: "Packages",
  tools: "Tools",
  widgets: "Widgets",
  examples: "Examples",
  api: "API",
};
