#!/usr/bin/env python3
"""Tests for pad.py."""

from __future__ import annotations

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

import pad  # noqa: E402
from common.audio_utils import get_duration  # noqa: E402
from common.dependency_utils import find_repo_root, resolve_tool_bin  # noqa: E402

REPO_ROOT = find_repo_root(Path(__file__))
assert REPO_ROOT is not None
PYTHON_BIN = resolve_tool_bin(REPO_ROOT, "python")
FFMPEG_BIN = resolve_tool_bin(REPO_ROOT, "ffmpeg")
FFPROBE_BIN = FFMPEG_BIN.parent / ("ffprobe.exe" if sys.platform == "win32" else "ffprobe")
PAD_SCRIPT = SCRIPT_DIR / "pad.py"
SAMPLE_AUDIO = REPO_ROOT / ".agents/skills/fixtures/audio/han.wav"


class PadFilterTest(unittest.TestCase):
    def test_builds_both_sides(self) -> None:
        self.assertEqual(
            pad.build_filter(0.5, 0.5),
            "adelay=delays=500:all=1,apad=pad_dur=0.500000",
        )

    def test_builds_leading_only(self) -> None:
        self.assertEqual(
            pad.build_filter(0.1, 0),
            "adelay=delays=100:all=1",
        )

    def test_builds_trailing_only(self) -> None:
        self.assertEqual(
            pad.build_filter(0, 1.0),
            "apad=pad_dur=1.000000",
        )

    def test_rounds_milliseconds(self) -> None:
        self.assertEqual(pad.build_filter(0.1234, 0), "adelay=delays=123:all=1")

    def test_keeps_tiny_lead_non_zero(self) -> None:
        self.assertEqual(pad.build_filter(0.0002, 0), "adelay=delays=1:all=1")

    def test_rejects_both_sides_disabled(self) -> None:
        with self.assertRaises(ValueError):
            pad.build_filter(0, 0)

    def test_rejects_negative(self) -> None:
        with self.assertRaises(ValueError):
            pad.validate_pads(-0.1, 0)
        with self.assertRaises(ValueError):
            pad.validate_pads(0, -1)

    def test_accepts_single_side(self) -> None:
        pad.validate_pads(0.2, 0)
        pad.validate_pads(0, 0.2)


class PadCliTest(unittest.TestCase):
    def run_cli(self, *args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [str(PYTHON_BIN), str(PAD_SCRIPT), *args],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            cwd=str(REPO_ROOT),
        )

    def test_help(self) -> None:
        result = self.run_cli("--help")
        self.assertEqual(result.returncode, 0)
        self.assertIn("--audio", result.stdout)
        self.assertIn("--pad-in", result.stdout)
        self.assertIn("--pad-out", result.stdout)

    def test_missing_audio(self) -> None:
        result = self.run_cli()
        self.assertNotEqual(result.returncode, 0)

    def test_audio_not_found(self) -> None:
        result = self.run_cli("--audio", "missing-no-such.wav")
        self.assertEqual(result.returncode, 1)
        self.assertIn("Audio file not found", result.stderr)

    def test_rejects_directory(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            result = self.run_cli("--audio", tmp)
            self.assertEqual(result.returncode, 1)
            self.assertIn("directories are not supported", result.stderr)

    def test_rejects_zero_pads(self) -> None:
        result = self.run_cli("--audio", str(SAMPLE_AUDIO), "-p", "0")
        self.assertEqual(result.returncode, 1)
        self.assertIn("At least one side must be padded", result.stderr)

    def test_rejects_negative_pad(self) -> None:
        result = self.run_cli("--audio", str(SAMPLE_AUDIO), "-pi", "-1")
        self.assertEqual(result.returncode, 1)
        self.assertIn("0 or greater", result.stderr)

    def test_writes_padded_wav(self) -> None:
        if not SAMPLE_AUDIO.is_file():
            self.skipTest("sample audio missing")

        with tempfile.TemporaryDirectory() as tmp:
            out_file = Path(tmp) / "test.wav"
            result = self.run_cli(
                "--audio", str(SAMPLE_AUDIO), "--output", str(out_file)
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertTrue(out_file.is_file())

            source_duration = get_duration(FFPROBE_BIN, SAMPLE_AUDIO)
            padded_duration = get_duration(FFPROBE_BIN, out_file)
            self.assertAlmostEqual(padded_duration, source_duration + 1.0, delta=0.05)

    def test_pads_one_side_only(self) -> None:
        if not SAMPLE_AUDIO.is_file():
            self.skipTest("sample audio missing")

        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            out_file = root / "head.wav"
            result = self.run_cli(
                "--audio", str(SAMPLE_AUDIO), "-pi", "0.25", "-po", "0", "-o", str(out_file)
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            source_duration = get_duration(FFPROBE_BIN, SAMPLE_AUDIO)
            self.assertAlmostEqual(
                get_duration(FFPROBE_BIN, out_file), source_duration + 0.25, delta=0.05
            )

    def test_default_output_path(self) -> None:
        if not SAMPLE_AUDIO.is_file():
            self.skipTest("sample audio missing")

        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            wav = root / SAMPLE_AUDIO.name
            wav.write_bytes(SAMPLE_AUDIO.read_bytes())
            result = self.run_cli("--audio", str(wav), "-p", "0.2")
            self.assertEqual(result.returncode, 0, result.stderr)
            out_file = root / "audio-pad" / SAMPLE_AUDIO.name
            self.assertTrue(out_file.is_file())


if __name__ == "__main__":
    raise SystemExit(unittest.main())
