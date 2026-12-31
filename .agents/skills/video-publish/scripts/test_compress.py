"""Test shared 4K uploads and independent thumbnails.

Run through default python from .dependency/manifest.json. Never use host python/py.
Usage
    .dependency/python/python.exe .agents/skills/video-publish/scripts/test_compress.py
"""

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
    def test_shared_encode(self):
        ffmpeg = compress.resolve_ffmpeg(Path(__file__).resolve())
        ffprobe = compress.resolve_ffprobe(ffmpeg)
        with tempfile.TemporaryDirectory() as folder:
            for size, target in [("320x180", (3840, 2160)), ("180x320", (2160, 3840))]:
                source = Path(folder) / f"{size}.mp4"
                subprocess.run([ffmpeg, "-v", "error", "-f", "lavfi", "-i", f"testsrc2=s={size}:r=30",
                                "-f", "lavfi", "-i", "sine", "-t", "0.3", "-c:a", "aac", source], check=True)
                args = [sys.executable, compress.__file__, "--video", source, "--overseas"]
                first = json.loads(subprocess.check_output(args))
                self.assertEqual(first["reason"], "encoded")
                self.assertEqual(Path(first["upload_path"]).name, f"{source.stem}.YouTube-TikTok.4k60-hevc-25m.mp4")
                info = compress.probe(ffprobe, first["upload_path"])
                self.assertEqual((info["width"], info["height"]), target)
                self.assertEqual((info["codec"], info["fps"], info["audio"]), ("hevc", 60, ["aac"]))
                cover = Path(folder) / "cover.png"
                Image.new("RGB", (160, 90)).save(cover)
                second = json.loads(subprocess.check_output([*args, "--cover", cover]))
                self.assertEqual(second["reason"], "cached")
                self.assertEqual(second["upload_path"], first["upload_path"])
                self.assertFalse(second["first_frame_replaced"])
                domestic = json.loads(subprocess.check_output(args[:-1]))
                self.assertEqual(domestic["upload_path"], str(source.resolve()))
                self.assertFalse(domestic["compressed"])

    def test_domestic_skips_video_tools(self):
        with tempfile.TemporaryDirectory() as folder, patch.object(compress, "resolve_ffmpeg") as resolve:
            source = Path(folder) / "master.mp4"
            source.write_bytes(b"original")
            self.assertEqual(compress.prepare(source)["reason"], "original")
            resolve.assert_not_called()
            self.assertFalse((source.parent / "video-publish").exists())

    def test_encoder_failure_never_returns_master(self):
        with tempfile.TemporaryDirectory() as folder:
            source = Path(folder) / "master.mp4"
            source.write_bytes(b"original")
            info = dict(width=3840, height=2160, rotation=0, duration=10)
            with patch.object(compress, "probe", return_value=info), patch.object(
                    subprocess, "run", side_effect=subprocess.CalledProcessError(1, "ffmpeg")) as run:
                result = compress.prepare(source, overseas=True)
            self.assertIsNone(result["upload_path"])
            self.assertEqual([c.args[0][c.args[0].index("-c:v") + 1] for c in run.call_args_list], ["hevc_nvenc", "libx265"])
            self.assertEqual(source.read_bytes(), b"original")

    def test_cover_without_video(self):
        with tempfile.TemporaryDirectory() as folder:
            source = Path(folder) / "封面 test.png"
            Image.new("RGB", (1200, 600), "blue").save(source, compress_level=0)
            original = source.read_bytes()
            result = subprocess.check_output([sys.executable, compress.__file__, "--cover", source])
            report = json.loads(result)
            self.assertEqual(report["reason"], "cover_only")
            self.assertFalse(report["first_frame_replaced"])
            cover = report["cover"]
            self.assertTrue(cover["compressed"])
            self.assertLessEqual(cover["output_size_bytes"], compress.COVER_LIMIT)
            with Image.open(cover["upload_path"]) as image:
                self.assertEqual(image.format, "JPEG")
                self.assertEqual(image.size, (1200, 600))
            self.assertEqual(compress.prepare_cover(source)["reason"], "reused")
            self.assertEqual(source.read_bytes(), original)

    def test_overseas_requires_video(self):
        result = subprocess.run([sys.executable, compress.__file__, "--overseas", "--cover", "a.png"], capture_output=True)
        self.assertEqual(result.returncode, 2)
        self.assertIn(b"--overseas requires --video", result.stderr)

    def test_random_cover_and_platform_limit(self):
        fixture = Path(__file__).resolve().parents[2] / "fixtures/video/opening.mp4"
        with tempfile.TemporaryDirectory() as folder:
            a, b = (Path(folder) / name for name in ("a.png", "b.png"))
            for path, color in [(a, "red"), (b, "blue")]:
                Image.new("RGB", (3840, 2160), color).save(path, compress_level=0)
            with patch.object(compress.random, "choice", return_value=b.resolve()) as choose:
                self.assertEqual(compress.choose_cover([a, b, a]), b.resolve())
                choose.assert_called_once_with([a.resolve(), b.resolve()])
            args = [sys.executable, compress.__file__, "--video", fixture, "--cover-only", "--cover", a, "--cover", b]
            result = json.loads(subprocess.check_output([*args, "--cover-max-bytes", "500000"]))
            selected = Path(result["cover"]["source_path"])
            self.assertIn(selected, (a.resolve(), b.resolve()))
            self.assertFalse(result["compressed"])
            self.assertFalse(result["first_frame_replaced"])
            self.assertLessEqual(result["cover"]["output_size_bytes"], 500000)
            with Image.open(result["cover"]["upload_path"]) as image:
                self.assertEqual(image.size, (2560, 1440))
                self.assertEqual(image.getpixel((0, 0))[0] > 128, selected == a.resolve())
            relaxed = compress.prepare_cover(selected, selected.stat().st_size)
            self.assertEqual(relaxed["resolution"], "2560x1440")
            self.assertEqual(relaxed["upload_path"], result["cover"]["upload_path"])
            with Image.open(selected) as image:
                self.assertEqual(image.size, (3840, 2160))
            with self.assertRaises(ValueError):
                compress.prepare_cover(selected, 0)

    def test_mixed_cover_orientations_rejected(self):
        fixture = Path(__file__).resolve().parents[2] / "fixtures/video/opening.mp4"
        with tempfile.TemporaryDirectory() as folder:
            landscape, portrait = (Path(folder) / name for name in ("landscape-16x9.png", "portrait-9x16.png"))
            Image.new("RGB", (160, 90), "red").save(landscape)
            Image.new("RGB", (90, 160), "blue").save(portrait)
            with self.assertRaises(ValueError):
                compress.choose_cover([landscape, portrait])
            result = subprocess.run([sys.executable, compress.__file__, "--video", fixture, "--cover-only", "--cover", landscape, "--cover", portrait], capture_output=True)
            self.assertEqual(result.returncode, 1)
            self.assertIn(b"orientation", result.stderr)

    def test_cover_dimensions_before_byte_limit(self):
        with tempfile.TemporaryDirectory() as folder:
            for original, expected in [((2160, 3840), (1440, 2560)), ((3840, 1600), (2560, 1067)),
                                       ((2560, 1440), (2560, 1440)), ((720, 1280), (720, 1280))]:
                source = Path(folder) / "cover.png"
                Image.new("RGB", original, "blue").save(source)
                self.assertLess(source.stat().st_size, compress.COVER_LIMIT)
                result = compress.prepare_cover(source)
                self.assertEqual(result["upload_path"] == str(source.resolve()), original == expected)
                with Image.open(result["upload_path"]) as image:
                    self.assertEqual(image.size, expected)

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


if __name__ == "__main__":
    unittest.main()
