"""Test automatic upload preparation, including optional local NVENC checks.

Run through default python from .dependency/manifest.json. Never use host python/py.
Usage
    .dependency/python/python.exe .agents/skills/video-publish/scripts/test_compress.py
"""

import io
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from PIL import Image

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

    def test_cover_with_non_4k_video(self):
        with tempfile.TemporaryDirectory() as folder:
            source = Path(folder) / "封面 test.png"
            Image.new("RGB", (1200, 600), "blue").save(source, compress_level=0)
            original = source.read_bytes()
            fixture = Path(__file__).resolve().parents[2] / "fixtures/video/opening.mp4"
            result = subprocess.check_output([sys.executable, compress.__file__, "--video", fixture, "--cover", source])
            report = json.loads(result)
            self.assertEqual(report["reason"], "not_4k")
            self.assertFalse(report["first_frame_replaced"])
            cover = report["cover"]
            self.assertTrue(cover["compressed"])
            self.assertLessEqual(cover["output_size_bytes"], compress.COVER_LIMIT)
            with Image.open(cover["upload_path"]) as image:
                self.assertEqual(image.format, "JPEG")
                self.assertEqual(image.size, (1200, 600))
            self.assertEqual(compress.prepare_cover(source)["reason"], "reused")
            self.assertEqual(source.read_bytes(), original)

    def test_transparent_cover(self):
        with tempfile.TemporaryDirectory() as folder:
            source = Path(folder) / "cover.png"
            Image.new("RGBA", (80, 40), (0, 0, 255, 100)).save(source)
            self.assertEqual(compress.prepare_cover(source)["upload_path"], str(source.resolve()))
            noise = Image.effect_noise((1600, 800), 60).convert("RGBA")
            noise.putalpha(128)
            noise.save(source, compress_level=0)
            result = compress.prepare_cover(source)
            self.assertLessEqual(result["output_size_bytes"], compress.COVER_LIMIT)
            with Image.open(result["upload_path"]) as image:
                self.assertEqual(image.format, "PNG")
                self.assertEqual(image.getpixel((0, 0))[3], 128)
                self.assertLess(image.width, 1600)
                self.assertAlmostEqual(image.width / image.height, 2, places=2)

    def test_only_frame_zero_changes(self):
        ffmpeg = compress.resolve_ffmpeg(Path(__file__).resolve())
        with tempfile.TemporaryDirectory() as folder:
            cover = io.BytesIO()
            Image.new("RGB", (80, 40), "white").save(cover, "PNG")
            for pixel in ("yuv420p", "yuv420p10le"):
                info = dict(width=64, height=64, rotation=0, pixel=pixel)
                options = compress.first_frame_options(info, cover.getvalue(), folder)
                base = [ffmpeg, "-v", "error", "-f", "lavfi", "-i",
                        f"testsrc2=s=64x64:r=60:d=0.2,format={pixel}"]
                def frames(mapping):
                    return subprocess.check_output([*base, *mapping, "-c:v", "rawvideo",
                                                    "-f", "framemd5", "-"]).splitlines()[-12:]
                original = frames([])
                changed = frames(options)
                self.assertNotEqual(original[0], changed[0])
                self.assertEqual(original[1:], changed[1:])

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
                cover = Path(folder) / "cover.png"
                Image.new("RGB", (160, 90), "white").save(cover)
                covered = compress.prepare(source, cover)
                self.assertEqual(covered["reason"], "encoded", covered)
                self.assertNotEqual(covered["upload_path"], result["upload_path"])
                self.assertEqual(compress.prepare(source, cover)["reason"], "cached")
                self.assertEqual(compress.prepare(source)["reason"], "cached")
                self.assertEqual(source.stat().st_mtime_ns, before.st_mtime_ns)
                self.assertEqual(source.stat().st_size, before.st_size)
                source.touch()
                self.assertEqual(compress.prepare(source)["reason"], "encoded")
                Path(result["upload_path"]).write_bytes(b"edited")
                self.assertEqual(compress.prepare(source)["reason"], "output_modified")


if __name__ == "__main__":
    unittest.main()
