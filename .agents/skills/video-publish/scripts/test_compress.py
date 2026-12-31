"""Test original-first uploads and size-limited 2K copies.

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
    def test_overseas_shared_encode(self):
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
                info = compress.probe(ffprobe, first["upload_path"])
                self.assertEqual((info["width"], info["height"]), target)
                self.assertEqual((info["codec"], info["fps"], info["audio"]), ("hevc", 60, ["aac"]))
                cover = Path(folder) / "cover.png"
                Image.new("RGB", (160, 90)).save(cover)
                second = json.loads(subprocess.check_output([*args, "--cover", cover]))
                self.assertEqual(second["reason"], "cached")
                self.assertEqual(second["upload_path"], first["upload_path"])
                self.assertFalse(second["first_frame_replaced"])
                self.assertEqual(compress.prepare(source)["upload_path"], str(source.resolve()))

    def test_dimensions(self):
        for w, h in [(1920, 1080), (1440, 2560), (7680, 4320), (3840, 1600)]:
            self.assertIsNone(compress.target_dimensions(w, h))
        for width, target in [(3840, (2560, 1440)), (4096, (2048, 1080))]:
            self.assertEqual(compress.target_dimensions(width, 2160), target)
            self.assertEqual(compress.target_dimensions(2160, width), target[::-1])
            self.assertEqual(compress.target_dimensions(width, 2160, -90), target[::-1])

    def test_original_without_probing(self):
        with tempfile.TemporaryDirectory() as folder, patch.object(compress, "resolve_ffmpeg") as resolve:
            source = Path(folder) / "4K.mp4"
            source.write_bytes(b"original")
            for cap in (None, 8, 9):
                report = compress.prepare(source, max_bytes=cap)
                self.assertEqual(report["upload_path"], str(source.resolve()))
                self.assertFalse(report["compressed"])
            with self.assertRaises(ValueError):
                compress.prepare(source, max_bytes=0)
            resolve.assert_not_called()
            self.assertFalse((source.parent / "video-publish").exists())

    def test_gpu_preference_and_fallback_order(self):
        info = dict(duration=1, audio=[])
        paths = [("h264_nvenc", "scale_cuda"), ("h264_nvenc", "scale"), ("libx264", "scale")]
        for failures, expected in enumerate(paths):
            with self.subTest(expected=expected), tempfile.TemporaryDirectory() as folder:
                attempts = []
                def render(cmd, **kwargs):
                    encoder = cmd[cmd.index("-c:v") + 1]
                    scaler = "scale_cuda" if "scale_cuda" in cmd[cmd.index("-vf") + 1] else "scale"
                    attempts.append((encoder, scaler))
                    if len(attempts) <= failures:
                        cmd[-1].write_bytes(b"partial")
                        raise subprocess.CalledProcessError(1, cmd, stderr=b"unavailable")
                    cmd[-1].write_bytes(b"complete")

                report = {}
                with patch.object(subprocess, "run", side_effect=render):
                    result = compress.render_2k("ffmpeg", "master.mp4", info, (2560, 1440), 500000, None, folder, report)
                self.assertEqual(attempts, paths[:failures + 1])
                self.assertEqual((report["encoder"], report["scaler"]), expected)
                self.assertEqual(len(report.get("fallbacks", [])), failures)
                self.assertEqual(list(Path(folder).iterdir()), [result])

    def test_no_oversized_fallback(self):
        info = dict(width=3840, height=2160, rotation=0, audio=[], duration=1)
        with tempfile.TemporaryDirectory() as folder, patch.object(compress, "probe", return_value=info):
            source = Path(folder) / "clip.mp4"
            source.write_bytes(b"x" * 50000)
            with patch.object(subprocess, "run", side_effect=subprocess.CalledProcessError(1, "ffmpeg")):
                report = compress.prepare(source, max_bytes=40000)
                self.assertEqual(report["reason"], "conversion_failed")
                self.assertIsNone(report["upload_path"])
            def oversize(cmd, **kwargs):
                cmd[-1].write_bytes(b"x" * 40001)
            with patch.object(subprocess, "run", side_effect=oversize):
                report = compress.prepare(source, max_bytes=40000)
                self.assertEqual(report["reason"], "oversized_2k")
                self.assertIsNone(report["upload_path"])
            other = source.parent / "video-publish" / "clip.2k.mp4"
            other.write_bytes(b"unrelated")
            self.assertEqual(compress.prepare(source, size_rejected=True)["reason"], "output_conflict")
            self.assertEqual(other.read_bytes(), b"unrelated")

    def test_oversized_non_4k(self):
        fixture = Path(__file__).resolve().parents[2] / "fixtures/video/opening.mp4"
        result = subprocess.run([sys.executable, compress.__file__, "--video", fixture, "--max-bytes", "1"], capture_output=True)
        self.assertEqual(result.returncode, 1)
        report = json.loads(result.stdout)
        self.assertIsNone(report["upload_path"])
        self.assertEqual(report["reason"], "oversized_non_4k")

    def test_cover_with_non_4k_video(self):
        with tempfile.TemporaryDirectory() as folder:
            source = Path(folder) / "封面 test.png"
            Image.new("RGB", (1200, 600), "blue").save(source, compress_level=0)
            original = source.read_bytes()
            fixture = Path(__file__).resolve().parents[2] / "fixtures/video/opening.mp4"
            result = subprocess.check_output([sys.executable, compress.__file__, "--video", fixture, "--cover", source])
            report = json.loads(result)
            self.assertEqual(report["reason"], "original")
            self.assertFalse(report["first_frame_replaced"])
            cover = report["cover"]
            self.assertTrue(cover["compressed"])
            self.assertLessEqual(cover["output_size_bytes"], compress.COVER_LIMIT)
            with Image.open(cover["upload_path"]) as image:
                self.assertEqual(image.format, "JPEG")
                self.assertEqual(image.size, (1200, 600))
            self.assertEqual(compress.prepare_cover(source)["reason"], "reused")
            self.assertEqual(source.read_bytes(), original)

    def test_random_cover_and_platform_limit(self):
        fixture = Path(__file__).resolve().parents[2] / "fixtures/video/opening.mp4"
        with tempfile.TemporaryDirectory() as folder:
            a, b = (Path(folder) / name for name in ("a.png", "b.png"))
            for path, color in [(a, "red"), (b, "blue")]:
                Image.new("RGB", (3840, 2160), color).save(path, compress_level=0)
            with patch.object(compress.random, "choice", return_value=b.resolve()) as choose:
                self.assertEqual(compress.choose_cover([a, b, a]), b.resolve())
                choose.assert_called_once_with([a.resolve(), b.resolve()])
            args = [sys.executable, compress.__file__, "--video", fixture, "--cover", a, "--cover", b]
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
            result = subprocess.run([sys.executable, compress.__file__, "--video", fixture, "--cover", landscape, "--cover", portrait], capture_output=True)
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

    def test_only_frame_zero_changes(self):
        ffmpeg = compress.resolve_ffmpeg(Path(__file__).resolve())
        with tempfile.TemporaryDirectory() as folder:
            cover = io.BytesIO()
            Image.new("RGB", (80, 40), "white").save(cover, "PNG")
            for pixel in ("yuv420p", "yuv420p10le"):
                base = [ffmpeg, "-v", "error", "-f", "lavfi", "-i",
                        f"testsrc2=s=128x128:r=60:d=0.2,format={pixel}"]
                def frames(still):
                    mapping = compress.scale_options((64, 64), still, folder)
                    return subprocess.check_output([*base, *mapping, "-c:v", "rawvideo",
                                                    "-f", "framemd5", "-"]).splitlines()[-12:]
                original = frames(None)
                changed = frames(cover.getvalue())
                self.assertNotEqual(original[0], changed[0])
                self.assertEqual(original[1:], changed[1:])

    def test_4k_to_2k_per_destination(self):
        ffmpeg = compress.resolve_ffmpeg(Path(__file__).resolve())
        ffprobe = compress.resolve_ffprobe(ffmpeg)
        with tempfile.TemporaryDirectory() as folder:
            cover = Path(folder) / "cover.png"
            Image.new("RGB", (160, 90), "white").save(cover)
            for width, height, fps in [(3840, 2160, 30), (2160, 3840, 60), (4096, 2160, 24)]:
                source = Path(folder) / f"样片 {fps}.mp4"
                subprocess.run([ffmpeg, "-v", "error", "-f", "lavfi", "-i", f"testsrc2=s={width}x{height}:r={fps}",
                                "-f", "lavfi", "-i", "sine", "-t", "0.4", "-c:v", "libx264", "-preset", "ultrafast",
                                "-crf", "8", "-c:a", "aac", source], check=True)
                original = source.read_bytes()
                cap = len(original) // 2
                args = [sys.executable, compress.__file__, "--video", source]
                if fps == 60:
                    args.extend(["--cover", cover])
                raw = json.loads(subprocess.check_output(args))
                self.assertEqual(raw["upload_path"], str(source.resolve()))
                self.assertFalse(raw["first_frame_replaced"])
                result = json.loads(subprocess.check_output([*args, "--max-bytes", str(cap)]))
                self.assertEqual(result["reason"], "encoded", result)
                print(f'{width}x{height} {fps}fps: {result["scaler"]} + {result["encoder"]}')
                self.assertIn(result["encoder"], ("h264_nvenc", "libx264"))
                self.assertEqual(result["first_frame_replaced"], fps == 60)
                output = Path(result["upload_path"])
                self.assertIn(".2k.", output.name)
                self.assertLessEqual(output.stat().st_size, cap)
                info = compress.probe(ffprobe, output)
                self.assertEqual((info["width"], info["height"]), compress.target_dimensions(width, height))
                self.assertEqual(info["fps"], fps)
                self.assertEqual(info["audio"], ["aac"])
                cached = json.loads(subprocess.check_output([*args, "--size-rejected"]))
                self.assertEqual(cached["reason"], "cached")
                self.assertEqual(cached["encoder"], result["encoder"])
                self.assertEqual(cached["scaler"], result["scaler"])
                self.assertEqual(cached["upload_path"], str(output))
                self.assertEqual(compress.prepare(source, max_bytes=len(original))["upload_path"], str(source.resolve()))
                self.assertEqual(source.read_bytes(), original)
                output.write_bytes(b"edited")
                report = compress.prepare(source, cover if fps == 60 else None, max_bytes=cap)
                self.assertEqual(report["reason"], "output_modified")
                self.assertIsNone(report["upload_path"])

    def test_real_cpu_encode_without_nvenc(self):
        ffmpeg = compress.resolve_ffmpeg(Path(__file__).resolve())
        run = subprocess.run

        def without_nvenc(cmd, **kwargs):
            if "h264_nvenc" in cmd:
                raise subprocess.CalledProcessError(1, cmd, stderr=b"No NVENC device")
            return run(cmd, **kwargs)

        with tempfile.TemporaryDirectory() as folder:
            source = Path(folder) / "master.mp4"
            run([ffmpeg, "-v", "error", "-f", "lavfi", "-i", "testsrc2=s=3840x2160:r=30:d=0.4",
                 "-c:v", "libx264", "-preset", "ultrafast", "-crf", "8", source], check=True)
            with patch.object(subprocess, "run", side_effect=without_nvenc):
                result = compress.prepare(source, max_bytes=source.stat().st_size // 2)
            self.assertEqual(result["reason"], "encoded", result)
            self.assertEqual(result["encoder"], "libx264")
            self.assertEqual(result["scaler"], "scale")
            self.assertLessEqual(result["output_size_bytes"], result["max_bytes"])


if __name__ == "__main__":
    unittest.main()
