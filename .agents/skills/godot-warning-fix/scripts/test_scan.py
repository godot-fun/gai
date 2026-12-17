"""Exercise the scanner with the manifest editor and isolated Godot projects.

Use default python from .dependency/manifest.json, never host python/py.

Usage
-----
    .dependency/python/python.exe .agents/skills/godot-warning-fix/scripts/test_scan.py
"""

import csv
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).with_name("scan.py")


class ScanTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory(prefix="warning project ")
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.write("project.godot", 'config_version=5\n[application]\nconfig/name="Scan test"\n')

    def write(self, name, content):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content, encoding="utf-8")

    def run_scan(self, *args, expected=0, from_project=False):
        project_args = [] if from_project else ["--project", self.root]
        result = subprocess.run(
            [sys.executable, SCRIPT.resolve(), *project_args, *args],
            cwd=self.root if from_project else None,
            capture_output=True, encoding="utf-8", timeout=30,
        )
        self.assertEqual(result.returncode, expected, result.stdout + result.stderr)
        return result

    def test_autoload_warning_scope_and_clean_rescan(self):
        self.write("project.godot", 'config_version=5\n[autoload]\nEarly="*res://early.gd"\n')
        self.write("early.gd", "extends Node\nvar seed := 4\n")
        self.write("scripts/valid.gd", "extends RefCounted\n")
        self.write(".hidden/bad.gd", "invalid")
        self.write("ignored/.gdignore", "")
        self.write("ignored/bad.gd", "invalid")
        self.write("nested/project.godot", "config_version=5\n")
        self.write("nested/bad.gd", "invalid")
        report = self.root / "before.json"
        self.run_scan("--output", report)
        data = json.loads(report.read_text(encoding="utf-8"))
        self.assertEqual(data["loaded"], 2)
        self.assertEqual(len(data["warnings"]), 1)
        warning = data["warnings"][0]
        self.assertEqual(warning["file"], "res://early.gd")
        self.assertEqual(warning["line"], 2)
        self.assertEqual(warning["code"], "SHADOWED_GLOBAL_IDENTIFIER")
        self.assertIn("seed", warning["message"])
        csv_file = self.root / "checked.csv"
        self.run_scan("early.gd", "res://early.gd", "--check", "-o", csv_file, expected=1)
        with csv_file.open(encoding="utf-8-sig", newline="") as stream:
            self.assertEqual(list(csv.DictReader(stream)), [dict(warning, line="2")])
        self.run_scan("scripts", "--check")
        self.write("early.gd", "extends Node\nvar random_seed := 4\n")
        self.run_scan("--check", "-o", report)
        self.assertEqual(json.loads(report.read_text(encoding="utf-8")), {"loaded": 2, "warnings": []})

    def test_foreign_project_uses_installed_toolchain_and_only_requested_scripts(self):
        self.write("project.godot", 'config_version=5\n[autoload]\nGodotFramework="*res://bootstrap.gd"\n')
        self.write("bootstrap.gd", 'extends Node\nstatic func shutdown() -> void:\n\tpush_error("unrelated API")\n\tpass\n')
        self.write("agent/markdown/MarkdownFrontMatter.gd", "invalid out-of-scope script")
        self.write("src/item.gd", "extends RefCounted\nvar seed := 1\n")
        result = self.run_scan("src", "--check", expected=1, from_project=True)
        self.assertIn("res://src/item.gd:2 [SHADOWED_GLOBAL_IDENTIFIER]", result.stdout)
        self.assertIn("Loaded 1 scripts", result.stdout)

    def test_custom_autoload_receives_close_notification(self):
        self.write("project.godot", 'config_version=5\n[autoload]\nService="*res://service.gd"\n')
        self.write("service.gd", """extends Node

func _ready() -> void:
	get_tree().auto_accept_quit = false
	pass

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		print("service closed")
	pass
""")
        log = self.root / "console.log"
        self.run_scan("--check", "--log-file", log)
        self.assertEqual(log.read_text(encoding="utf-8").count("service closed"), 1)

    def test_invalid_script_is_not_a_clean_scan(self):
        self.write("broken.gd", "extends Node\nfunc broken(\n")
        report = self.root / "result.json"
        log = self.root / "console.log"
        result = self.run_scan("-o", report, "--log-file", log, expected=2)
        self.assertIn("broken.gd", result.stderr)
        self.assertIn("broken.gd", log.read_text(encoding="utf-8"))
        self.assertFalse(report.exists())

    def test_static_error_fails_even_when_loading_returns_a_script(self):
        self.write("fail.gd", 'extends RefCounted\nstatic func _static_init() -> void:\n\tpush_error("failed init")\n\tpass\n')
        result = self.run_scan(expected=2)
        self.assertIn("failed init", result.stderr)

    def test_runtime_warning_is_kept_separate(self):
        self.write("示例/example.gd", 'extends RefCounted\nstatic func _static_init() -> void:\n\tpush_warning("runtime only")\n\tpass\n')
        log = self.root / "console.log"
        result = self.run_scan("--check", "--log-file", log)
        self.assertIn("runtime only", log.read_text(encoding="utf-8"))
        self.assertIn("0 GDScript warnings", result.stdout)

    def test_invalid_scope(self):
        self.run_scan(expected=2)
        self.run_scan("missing.gd", expected=2)
        self.run_scan("..", expected=2)
        self.run_scan("-o", "source.gd", expected=2)


if __name__ == "__main__":
    unittest.main()
