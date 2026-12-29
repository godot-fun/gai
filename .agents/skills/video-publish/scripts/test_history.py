"""Check per-source publication records with isolated local files.

Run through default python from .dependency/manifest.json. Never use host python/py.
Usage
    .dependency/python/python.exe .agents/skills/video-publish/scripts/test_history.py
"""

import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from history import HOSTS, history


class HistoryTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.source = Path(folder.name) / "视频 demo.mp4"
        self.source.write_bytes(b"master")
        self.path = self.source.with_name("视频 demo.mp4.publish.json")

    def test_round_trip(self):
        self.assertEqual(history(self.source)["records"], [])
        self.assertFalse(self.path.exists())
        for platform, hosts in HOSTS.items():
            args = dict(platform=platform, account="demo", community="r/demo" if platform == "reddit" else "")
            self.assertTrue(history(self.source, "begin", **args)["allowed"])
            self.assertFalse(history(self.source, "begin", **args)["allowed"])
            history(self.source, "record", **args, status="submitted", post_id="123")
            url = f"https://www.{hosts[0]}/explore/123"
            history(self.source, "record", **args, status="published", url=url)
            self.assertFalse(history(self.source, "begin", **args)["allowed"])
            row = history(self.source)["records"][-1]
            self.assertEqual((row["url"], row["id"]), (url, "123"))
        self.assertEqual(len(history(self.source)["records"]), len(HOSTS))
        self.assertTrue(self.path.is_file())
        self.assertEqual(self.source.read_bytes(), b"master")
        self.source.unlink()
        self.assertEqual(len(history(self.source)["records"]), len(HOSTS))

    def test_xiaohongshu_notes(self):
        args = dict(platform="xiaohongshu", account="demo")
        for url in ("https://creator.xiaohongshu.com/publish/publish",
                    "https://www.xiaohongshu.com/user/profile/demo",
                    "https://www.xiaohongshu.com/explore/123?xsec_token=private"):
            with self.assertRaises(ValueError):
                history(self.source, "record", **args, status="published", url=url)
        for edition, note in [("default", "123"), ("image_post", "456")]:
            self.assertTrue(history(self.source, "begin", **args, edition=edition)["allowed"])
            history(self.source, "record", **args, edition=edition, status="published", post_id=note)
            self.assertFalse(history(self.source, "begin", **args, edition=edition)["allowed"])
        self.assertEqual([row["id"] for row in history(self.source)["records"]], ["123", "456"])

    def test_scopes(self):
        for account, community in [("a", "demo"), ("b", "demo"), ("b", "other")]:
            self.assertTrue(history(self.source, "begin", "reddit", account, community)["allowed"])
        self.assertFalse(history(self.source, "begin", "reddit", "b", "r/DEMO")["allowed"])
        self.assertTrue(history(self.source, "begin", "reddit", "b", "demo", edition="part2")["allowed"])

    def test_recovery(self):
        history(self.source, "record", "x", "demo", status="failed")
        self.assertTrue(history(self.source, "begin", "x", "demo")["allowed"])
        with patch("history.os.replace", side_effect=OSError):
            with self.assertRaises(OSError):
                history(self.source, "record", "x", "demo", status="published", post_id="123")
        self.assertFalse(history(self.source, "begin", "x", "demo")["allowed"])
        self.path.write_text("broken")
        with self.assertRaises(ValueError):
            history(self.source, "begin", "x", "demo")
        self.assertEqual(self.path.read_text(), "broken")

    def test_protect_links(self):
        for url in ["", "https://studio.youtube.com/video/123", "https://youtube.com.invalid/watch?v=123"]:
            with self.assertRaises(ValueError):
                history(self.source, "record", "youtube", "demo", status="published", url=url)
        history(self.source, "record", "youtube", "demo", status="published", url="https://youtu.be/example")
        with self.assertRaises(ValueError):
            history(self.source, "record", "youtube", "demo", status="failed")
        with self.assertRaises(ValueError):
            history(self.source, "record", "youtube", "demo", status="published", url="https://youtu.be/other")


if __name__ == "__main__":
    unittest.main()
