"""Test leak detection with default python from .dependency/manifest.json.
Never use host python/py.

Usage
-----
    .dependency/python/python.exe .agents/skills/godot-warning-fix/scripts/test_leaks.py
"""
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from leaks import analyze


class LeakTest(unittest.TestCase):
    def test_shutdown(self):
        for line in ("ERROR: 3 RID allocations of type 'Texture' were leaked at exit.",
                     "WARNING: 2 ObjectDB instances were leaked at exit",
                     "Leaked instance: Button:123", "123 - Stray Node: (Type: Button)", "Resource still in use: res://icon.svg",
                     "ERROR: 1 resources still in use at exit."):
            with self.subTest(line=line):
                result = analyze(line, 0)
                self.assertFalse(result["ok"])
                self.assertEqual(result["leaks"], [line])

    def test_counts(self):
        result = analyze("ERROR: 3 RID allocations of type Texture were leaked at exit.\n"
                         "Leaked instance: Button:123\nWARNING: 1 ObjectDB instance was leaked at exit.", 0)
        self.assertEqual(result["rid_allocations"], 3)
        self.assertEqual(result["listed_instances"], 1)

    def test_failure_is_not_a_leak(self):
        for text, code in [("SCRIPT ERROR: Assertion failed.", 0), ("Parse Error", 0), ("", None), ("", 1)]:
            result = analyze(text, code)
            self.assertFalse(result["ok"])
            self.assertFalse(result["leaks"])
        self.assertTrue(analyze("PASS | leak_detection_test", 0)["ok"])

    def test_two_scenes(self):
        with tempfile.TemporaryDirectory(prefix="godot leak test ") as tmp:
            root = Path(tmp)
            (root / "project.godot").write_text('config_version=5\n[application]\nconfig/name="Leak test"\n')
            for name, body in [("leak", "Label.new()"), ("clean", "Label.new().free()")]:
                (root / (name + ".gd")).write_text(f"extends Node\nfunc _ready() -> void:\n\t{body}\n\tget_tree().quit()\n\tpass\n")
                (root / (name + ".tscn")).write_text(f'[gd_scene format=3]\n[ext_resource type="Script" path="res://{name}.gd" id="1"]\n[node name="Test" type="Node"]\nscript = ExtResource("1")\n')
            result = subprocess.run([sys.executable, Path(__file__).with_name("leaks.py"), "--project", root,
                                     "--output", root / "out", "leak.tscn", "res://clean.tscn"], timeout=60)
            self.assertEqual(result.returncode, 1)
            leak, clean = json.loads((root / "out/report.json").read_text(encoding="utf8"))
            self.assertTrue(any("Label:" in line for line in leak["leaks"]))
            self.assertTrue(clean["ok"], clean)


if __name__ == "__main__":
    unittest.main()
