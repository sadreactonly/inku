# /// script
# requires-python = ">=3.12"
# dependencies = ["mcp==1.30.0"]
# ///
"""Exercise the real stdio transport from outside the checkout."""

import sys
import tempfile
import unittest
from pathlib import Path

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client


class InkServerTest(unittest.IsolatedAsyncioTestCase):
    async def test_workspace_tools(self):
        script = Path(__file__).resolve().with_name("server.py")
        with tempfile.TemporaryDirectory() as cwd:
            params = StdioServerParameters(command=sys.executable, args=[str(script)], cwd=cwd)
            async with stdio_client(params) as streams, ClientSession(*streams) as client:
                await client.initialize()
                tools = (await client.list_tools()).tools
                self.assertEqual({t.name for t in tools}, {
                    "search_ink_api", "find_ink_references", "flutter_widget_report"
                })
                self.assertTrue(all(t.annotations.readOnlyHint for t in tools))

                async def call(tool, **arguments):
                    reply = await client.call_tool(tool, arguments)
                    self.assertFalse(reply.isError, reply.content)
                    return reply.structuredContent

                api = await call("search_ink_api", query="pagedlist")
                self.assertIn("PagedList", api["result"])
                refs = await call("find_ink_references", name="Navigator")
                self.assertTrue(refs["exported"])
                self.assertTrue(any("gallery.dart:" in line for line in refs["example"]))
                report = await call("flutter_widget_report", name="Text")
                self.assertEqual(report["report"]["name"], "Text")
                custom = await call("flutter_widget_report", name="PagedList")
                self.assertTrue(custom["exported"])
                self.assertIsNone(custom["report"])
                invalid = await client.call_tool("find_ink_references", {"name": "../build"})
                self.assertTrue(invalid.isError)


if __name__ == "__main__":
    unittest.main()
