import os
import subprocess
import tempfile
import unittest
from pathlib import Path

SDK = Path(__file__).resolve().parents[2]


class CreateTest(unittest.TestCase):
    def test_standalone_app_includes_ink_skill(self):
        with tempfile.TemporaryDirectory(prefix="Ink projects ") as directory:
            subprocess.run([SDK / "ink", "create", "my_reader"], cwd=directory, check=True)
            project = Path(directory) / "my_reader"
            skills = Path(".agents/skills")
            self.assertEqual(list((project / skills).iterdir()), [project / skills / "ink"])
            for file in ("SKILL.md", "agents/openai.yaml"):
                source = SDK / "tooling/skills/ink" / file
                relative = skills / "ink" / file
                self.assertEqual((project / relative).read_bytes(), source.read_bytes())
                self.assertFalse((project / relative).samefile(source))

    def test_rejects_invalid_names_and_existing_paths(self):
        with tempfile.TemporaryDirectory() as folder:
            existing = Path(folder) / "my_reader"
            existing.write_text("keep")
            for name in ("BadName", "ink_ui", "my_reader"):
                result = subprocess.run([SDK / "bin/inku", "create", name],
                                        cwd=folder, capture_output=True, text=True)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("inku:", result.stderr)
            self.assertEqual(existing.read_text(), "keep")

    def test_guest_is_opt_in(self):
        with tempfile.TemporaryDirectory() as folder:
            project = Path(folder) / "my_reader"
            subprocess.run([SDK / "bin/inku", "create", project], check=True)
            self.assertTrue((project / ".dart_tool/package_config.json").is_file())
            self.assertIn("simulator", (project / ".vscode/tasks.json").read_text())
            for command in ([project / "ink", "run"], [SDK / "bin/inku", "run", "-d", "inklab"]):
                result = subprocess.run(command, env={**os.environ, "INKLAB_ROOT": folder},
                                        cwd=project, capture_output=True, text=True)
                self.assertEqual(result.returncode, 1)
                self.assertIn("Select a backend", result.stderr)
