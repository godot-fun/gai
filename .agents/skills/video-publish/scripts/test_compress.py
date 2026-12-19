"""Test automatic upload preparation, including optional local NVENC checks.

Run through default python from .dependency/manifest.json. Never use host python/py.
Usage
    .dependency/python/python.exe .agents/skills/video-publish/scripts/test_compress.py
"""

import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import compress


class UploadTests(unittest.TestCase):
    def test_dimensions(self):
        for w, h in [(1920, 1080), (1440, 2560), (7680, 4320), (3840, 1600)]:
            self.assertEqual(compress.target_mbps(w, h, 60, 100_000_000), (0, "not_4k"))
        for w, h in [(2160, 3840), (3840, 2160), (4096, 2160), (2160, 4096)]:
            self.assertEqual(compress.target_mbps(w, h, 60, 100_000_000)[0], 25)

    def test_rates(self):
        for fps, limit, target in [(29.97, 20, 15), (30, 20, 15), (59.94, 30, 25), (60, 30, 25)]:
            self.assertEqual(compress.target_mbps(3840, 2160, fps, limit * 10**6)[0], 0)
            self.assertEqual(compress.target_mbps(3840, 2160, fps, limit * 10**6 + 1)[0], target)
        self.assertEqual(compress.target_mbps(3840, 2160, 0, 99_000_000)[0], 0)
        self.assertEqual(compress.number("0/0"), 0)

    def test_fallback(self):
        info = dict(width=3840, height=2160, fps=60, bitrate=80_000_000, pixel="yuv420p", audio=[], duration=240)
        with tempfile.TemporaryDirectory() as folder, patch.object(compress, "probe", return_value=info):
            source = Path(folder) / "clip.mp4"
            source.write_bytes(b"original")
            with patch.object(subprocess, "run", side_effect=subprocess.CalledProcessError(1, "ffmpeg")):
                report = compress.prepare(source)
                self.assertEqual(report["reason"], "compression_failed")
                self.assertEqual(report["upload_path"], str(source))
            other = source.parent / "video-publish" / source.name
            other.write_bytes(b"unrelated")
            self.assertEqual(compress.prepare(source)["reason"], "output_conflict")
            self.assertEqual(other.read_bytes(), b"unrelated")

    def test_nvenc(self):
        ffmpeg = compress.resolve_ffmpeg(Path(__file__).resolve())
        base = [ffmpeg, "-v", "error", "-f", "lavfi", "-i"]
        check = subprocess.run([*base, "color=s=256x256", "-frames:v", "1", "-c:v", "hevc_nvenc", "-f", "null", "-"], capture_output=True)
        if check.returncode:
            self.skipTest("No working HEVC NVENC")
        with tempfile.TemporaryDirectory() as folder:
            for fps in (30, 60):
                source = Path(folder) / f"样片 {fps}.mp4"
                subprocess.run([*base, f"testsrc2=size=3840x2160:rate={fps}", "-f", "lavfi", "-i", "sine",
                                "-t", "1", "-pix_fmt", "p010le", "-c:v", "hevc_nvenc", "-qp", "8", "-c:a", "aac", source], check=True)
                before = source.stat()
                result = compress.prepare(source)
                self.assertEqual(result["reason"], "encoded", result)
                self.assertLess(result["output_size_bytes"], before.st_size)
                self.assertEqual(compress.prepare(source)["reason"], "cached")
                self.assertEqual(source.stat().st_mtime_ns, before.st_mtime_ns)
                self.assertEqual(source.stat().st_size, before.st_size)
                source.touch()
                self.assertEqual(compress.prepare(source)["reason"], "encoded")
                Path(result["upload_path"]).write_bytes(b"edited")
                self.assertEqual(compress.prepare(source)["reason"], "output_modified")


if __name__ == "__main__":
    unittest.main()
