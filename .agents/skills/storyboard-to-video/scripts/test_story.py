"""Exercise storyboard timing and mixing through default python from .dependency/manifest.json.
Never use host python/py.

Usage
-----
.dependency/python/python.exe .agents/skills/storyboard-to-video/scripts/test_story.py
"""
import json
import shutil
import subprocess
import tempfile
import unittest
import wave
from pathlib import Path
from unittest.mock import patch

import numpy as np

import story


class StoryTest(unittest.TestCase):
    def test_voice_weights(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(story, "run") as run:
            for emotion, weight, expected in [("calm", .9, None), ("sad", 0, None), ("happy", .6, .06), ("afraid", 1, .1)]:
                row = dict(id="01", text="Hello", emotion=emotion, weight=weight)
                run.reset_mock()
                story.speech(row, Path("voice.wav"), Path(tmp))
                args = run.call_args_list[0].args
                self.assertEqual(row["weight"], weight)
                if expected is None:
                    self.assertNotIn("--emotion-vector", args)
                    self.assertNotIn("--emotion-weight", args)
                else:
                    self.assertAlmostEqual(float(args[args.index("--emotion-weight") + 1]), expected)

    def test_project_folders(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            source = root / "Storyboard_Chinese.yaml"
            project = story.create_run_folder(source)
            self.assertEqual(project, root / "Storyboard_Chinese")
            (project / "voice.wav").touch()
            self.assertEqual(story.create_run_folder(source), project / "run-2")
            self.assertEqual(story.create_run_folder(source), project / "run-3")
            self.assertEqual(story.create_run_folder(root / "Storyboard_English.yaml"), root / "Storyboard_English")

    def test_pipeline(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            source = root / "Storyboard_English.yaml"
            source.write_text("- {id: 1, emotion: calm, text: First}\n- {id: 2, emotion: sad, text: Second}")
            clip = root / "opening.mp4"
            shutil.copy(story.SKILLS / "fixtures/video/opening.mp4", clip)
            story.run(story.PYTHON, story.SKILLS / "video-remove-audio/scripts/remove_audio.py", "--video", clip)
            silent = next((root / "video-remove-audio").glob("*.mp4"))
            duration = float(subprocess.check_output([story.PROBE, "-v", "error",
                "-select_streams", "v:0", "-show_entries", "stream=duration", "-of", "csv=p=0", silent]))
            with self.assertRaisesRegex(ValueError, "more than one frame"):
                story.check_video(silent, duration + 1)
            out = root / "Storyboard_English"
            real_run = story.run

            def simulate_tts(*args):
                if args[0] != story.MANIFEST["index-tts"]["bin"]:
                    return real_run(*args)
                # Two lines plus four quarter-second pads fill the fixture video.
                rate = 24000
                t = np.arange(round((duration - 1) * rate / 2)) / rate
                tone = (10000 * np.cos(2 * np.pi * 440 * t)).astype("<i2")
                with wave.open(str(args[-1]), "wb") as wav:
                    wav.setparams((1, 2, rate, 0, "NONE", ""))
                    wav.writeframes(bytes(4800) + tone.tobytes() + bytes(4800))

            with patch.object(story, "run", simulate_tts):
                story.prepare(source, story.SKILLS / "fixtures/audio/han.wav")
            timeline = out / "timeline.json"
            data = json.loads(timeline.read_text())
            a, b = data["shots"]
            self.assertEqual(a["end"], b["start"])
            self.assertAlmostEqual(b["speech_start"] - a["speech_end"], .5)
            self.assertEqual(b["end"], data["total_duration"])
            self.assertAlmostEqual(data["total_duration"], duration, delta=.005)
            with wave.open(str(out / "voice.wav")) as voice:
                self.assertEqual(voice.getnframes(), data["samples"])
                self.assertEqual(voice.readframes(6000), bytes(12000))

            (root / "score.wav").touch()
            (out / "unrelated.wav").touch()
            with self.assertRaisesRegex(ValueError, "Generate a new original score"):
                story.finish(timeline, silent)
            self.assertFalse((out / "video-bgm").exists())
            with wave.open(str(out / "score.wav"), "wb") as score:
                score.setparams((1, 2, 24000, 0, "NONE", ""))
                t = np.arange(round(duration * 24000)) / 24000
                score.writeframes((8000 * np.sin(2 * np.pi * 220 * t)).astype("<i2").tobytes())
            real_run(story.PYTHON, Path(story.__file__), "finish", timeline, silent)
            mix = out / "video-bgm"
            self.assertEqual(list((mix / "score").iterdir()), [mix / "score/score.wav"])
            self.assertTrue((mix / "final.mp4").is_file())
            with self.assertRaisesRegex(ValueError, "without audio streams"):
                story.finish(timeline, mix / "final.mp4")

            story.finish(timeline, silent)
            self.assertTrue((out / "video-bgm-2/score/score.wav").is_file())
            self.assertTrue((out / "video-bgm-2/final.mp4").is_file())


if __name__ == "__main__":
    unittest.main()
