import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


class ValidationTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        root = Path(tmp.name)
        self.first = root / "Storyboard_Chinese.yaml"
        self.second = root / "Storyboard_Japanese.yaml"
        self.row = '- id: 1\n  emotion: calm\n  text: "Hello"\n'
        self.first.write_text(self.row, encoding="utf-8")

    def check_files(self, *paths, error=None):
        result = subprocess.run(
            [sys.executable, str(Path(__file__).with_name("validate_storyboard.py")), *map(str, paths)],
            capture_output=True, text=True, errors="replace",
        )
        self.assertEqual(result.returncode, 1 if error else 0, result.stderr)
        if error:
            self.assertIn(error, result.stderr)
            self.assertNotIn("Traceback", result.stderr)

    def test_single_and_aligned(self):
        self.check_files(self.first)
        self.second.write_text(self.row.replace("Hello", "Hi") + "  weight: 0.6\n", encoding="utf-8")
        self.check_files(self.first, self.second)

    def test_missing_or_repeated_language(self):
        self.check_files(self.first, self.second, error=self.second.name)
        self.check_files(self.first, self.first, error="duplicate language")

    def test_emotion_allowlist(self):
        names = "happy angry sad afraid disgusted melancholic surprised calm".split()
        rows = [self.row.replace("id: 1", f"id: {i}").replace("calm", name)
                for i, name in enumerate(names, 1)]
        self.first.write_text("".join(rows), encoding="utf-8")
        self.check_files(self.first)
        for value in ("neutral", "Happy", "null", "1", "[happy]", "{happy: 1}"):
            with self.subTest(value=value):
                self.first.write_text(self.row.replace("calm", value), encoding="utf-8")
                self.check_files(self.first, error="shot 1: invalid emotion")

    def test_invalid_fields(self):
        for text, expected in [
            (self.row + "  emotion: angry", "duplicate"),
            (self.row + "  weight: 1.1", "weight"),
            (self.row.replace("Hello", " "), "non-empty text"),
            (self.row.replace("calm", "neutral"), "emotion"),
            (self.row + self.row, "id 2"),
            ("[", self.second.name),
        ]:
            with self.subTest(text=text):
                self.second.write_text(text, encoding="utf-8")
                self.check_files(self.second, error=expected)

    def test_mismatches(self):
        for text, expected in [
            (self.row + self.row.replace("id: 1", "id: 2"), "2 shots"),
            (self.row.replace("calm", "angry"), "shot 01: emotion"),
            (self.row + "  weight: 0", "shot 01: weight"),
        ]:
            with self.subTest(text=text):
                self.second.write_text(text, encoding="utf-8")
                self.check_files(self.first, self.second, error=expected)


if __name__ == "__main__":
    unittest.main()
