# /// script
# requires-python = ">=3.12"
# dependencies = ["mcp==1.30.0"]
# ///
"""Read-only Ink workspace tools over MCP stdio."""

import json
import re
from pathlib import Path

from mcp.server.fastmcp import FastMCP
from mcp.types import ToolAnnotations

ROOT = Path(__file__).resolve().parents[2]
UI = ROOT / "packages/ink_ui"
server = FastMCP("ink")
READ_ONLY = ToolAnnotations(readOnlyHint=True, openWorldHint=False)


def exports():
    source = (UI / "lib/ink.dart").read_text(encoding="utf-8")
    # The public barrel uses explicit Dart show lists for every export.
    return {
        name.strip()
        for group in re.findall(r"\bshow\s+([^;]+);", source)
        for name in group.split(",")
        if name.strip()
    }


def identifier(value):
    if not re.fullmatch(r"[a-zA-Z_]\w{0,99}", value):
        raise ValueError("Supply one Dart identifier, such as PagedList.")
    return value


@server.tool(annotations=READ_ONLY)
def search_ink_api(query: str = "") -> list[str]:
    """List current ink_ui public symbols matching a case-insensitive substring."""
    query = query.strip().casefold()
    return sorted(name for name in exports() if query in name.casefold())


@server.tool(annotations=READ_ONLY)
def find_ink_references(name: str) -> dict[str, object]:
    """Find exact Dart symbol mentions in Ink source, examples and tests (one per file, up to 10 files per area)."""
    pattern = re.compile(rf"\b{identifier(name)}\b")
    result = {"exported": name in exports()}
    for area in ("lib/src", "example", "test"):
        matches = []
        for path in sorted((UI / area).rglob("*.dart")):
            if not path.resolve().is_relative_to(UI):
                continue
            with path.open(encoding="utf-8") as lines:
                for number, line in enumerate(lines, 1):
                    if pattern.search(line):
                        matches.append(f"{path.relative_to(ROOT)}:{number}: {line.strip()[:180]}")
                        break
            if len(matches) == 10:
                break
        result[area] = matches
    return result


@server.tool(annotations=READ_ONLY)
def flutter_widget_report(name: str) -> dict[str, object]:
    """Look up a Flutter widget by exact name in Ink's generated porting report. Name matches do not guarantee parity."""
    identifier(name)
    try:
        report = json.loads((ROOT / "docs/widget_dependencies.json").read_text(encoding="utf-8"))
        row = next((r for r in report["rows"] if r["name"] == name), None)
        return {"flutterVersion": report["version"], "revision": report["revision"],
                "exported": name in exports(), "report": row}
    except (OSError, ValueError, KeyError, TypeError) as exc:
        raise ValueError("Check the public barrel and regenerate the report per docs/INK_UI.md.") from exc


if __name__ == "__main__":
    server.run(transport="stdio")
