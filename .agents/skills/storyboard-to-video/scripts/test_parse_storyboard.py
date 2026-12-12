"""Run YAML tests with the IndexTTS virtual environment."""
import re
import tempfile
import unittest
from pathlib import Path

import parse_storyboard
import synthesize


class YamlStoryboardTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)

    def load(self, source, lang="English"):
        path = self.root / f"Storyboard_{lang}.yaml"
        path.write_text(source, encoding="utf-8")
        return parse_storyboard.load_storyboard(path)

    def test_examples(self):
        skill = Path(__file__).resolve().parents[2] / "storyboard" / "SKILL.md"
        examples = re.findall(r"### Storyboard_(\w+).yaml\s+```yaml\n(.*?)```", skill.read_text(encoding="utf-8"), re.S)
        self.assertEqual([lang for lang, _ in examples], ["Chinese", "English"])
        for lang, source in examples:
            data = self.load(source, lang)
            jobs = synthesize.build_jobs(data, self.root, Path("voice.wav"))
            self.assertEqual([(j.shot_id, j.emotion, j.weight) for j in jobs],
                             [("01", "afraid", 0.7), ("02", "calm", 0.6)])
            self.assertTrue(all(j.output.parent.name == lang for j in jobs))

    def test_vectors(self):
        args = synthesize.parse_args(["--storyboard", "Storyboard_English.yaml", "--voice", "ref.wav"])
        for i, name in enumerate("happy angry sad afraid disgusted melancholic surprised calm".split()):
            data = self.load(f"- id: 1\n  emotion: {name}\n  text: |-\n    Yes: #1\n    Done.")
            job, = synthesize.build_jobs(data, self.root, Path("ref.wav"))
            self.assertEqual(job.text, "Yes: #1\nDone.")
            opts = synthesize.parse_emotion_args(args, job)
            self.assertEqual(opts.emotion_weight, 0.6)
            self.assertEqual(list(map(int, opts.emotion_vector.split(","))), [int(j == i) for j in range(8)])
        args.emotion_text = "excited"
        args.emotion_weight = 0
        opts = synthesize.parse_emotion_args(args, job)
        self.assertIsNone(opts.emotion_vector)
        self.assertEqual(opts.emotion_weight, 0)

    def test_yaml_only(self):
        for name in ("Storyboard_Chinese.md", "shots.json", "Storyboard_Japanese.yaml"):
            path = self.root / name
            path.write_text("- id: 1\n  emotion: calm\n  text: hello", encoding="utf-8")
            with self.assertRaises(SystemExit):
                parse_storyboard.load_storyboard(path)

    def test_invalid(self):
        for field in ("id: 2", "emotion: neutral", "weight: -1", "weight: 1.1", "weight: true", "text: ''"):
            row = {"id": "1", "emotion": "happy", "weight": "0", "text": "hello"}
            k, v = field.split(": ")
            row[k] = v
            with self.subTest(field=field), self.assertRaises(SystemExit):
                self.load("- " + "\n  ".join(f"{k}: {v}" for k, v in row.items()))


if __name__ == "__main__":
    unittest.main()
