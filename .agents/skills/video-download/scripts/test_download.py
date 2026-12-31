"""Offline tests for video-download.

Run through default python from .dependency/manifest.json. Never use host python/py.

Usage
-----
    .dependency/python/python.exe .agents/skills/video-download/scripts/test_download.py
"""

import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import download


class DownloadTests(unittest.TestCase):
    def test_poll_one_task(self):
        replies = [{"taskId": "a", "status": status} for status in ("pending", "downloading", "completed")]
        with patch.object(download, "post", side_effect=replies) as post, patch.object(download.time, "sleep"):
            self.assertEqual(download.download("url", Path.cwd()), replies[-1])
        self.assertEqual([call.args[1] for call in post.call_args_list], [
            "/video/download", "/video/download/status", "/video/download/status",
        ])
        self.assertEqual(post.call_args.args[2], {"taskId": "a"})

    @staticmethod
    def single(url, folder):
        source = folder / "video.mp4"
        source.write_bytes(b"original")
        return {"videoPath": str(source), "title": "Example"}

    def test_single_mp4_preserves_existing_files(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(download, "download", self.single):
            existing = Path(tmp) / "Example.mp4"
            existing.write_bytes(b"existing")
            saved = download.run("url", tmp)
            self.assertEqual(saved.name, "Example (1).mp4")
            self.assertEqual(saved.read_bytes(), b"original")
            self.assertEqual(existing.read_bytes(), b"existing")

    def test_mux_uses_both_tracks(self):
        def split(url, folder):
            result = {}
            for kind in ("video", "audio"):
                path = folder / (kind + ".m4s")
                path.write_bytes(kind.encode())
                result[kind + "Path"] = str(path)
            return result

        def mux(args, check):
            self.assertTrue(check)
            self.assertIn("0:v:0", args)
            self.assertIn("1:a:0", args)
            self.assertEqual(args[args.index("-c") + 1], "copy")
            Path(args[-1]).write_bytes(b"merged")

        with tempfile.TemporaryDirectory() as tmp, patch.object(download, "download", split):
            target = Path(tmp) / "result.mp4"
            with patch.object(download, "resolve_ffmpeg", return_value="ffmpeg"), patch.object(download.subprocess, "run", mux):
                self.assertEqual(download.run("url", str(target)), target)
            self.assertEqual(target.read_bytes(), b"merged")
            self.assertEqual(list(Path(tmp).iterdir()), [target])


if __name__ == "__main__":
    unittest.main()
