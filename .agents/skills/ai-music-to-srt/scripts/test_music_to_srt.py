#!/usr/bin/env python3
"""Tests for music_to_srt.py."""

from __future__ import annotations

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT_DIR = Path(__file__).resolve().parent
SKILLS_ROOT = SCRIPT_DIR.parents[1]
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))
if str(SKILLS_ROOT) not in sys.path:
    sys.path.insert(0, str(SKILLS_ROOT))

import music_to_srt  # noqa: E402
from common.cli_tools import resolve_ffmpeg  # noqa: E402
from common.dependency_utils import find_repo_root, resolve_tool_bin  # noqa: E402

REPO_ROOT = find_repo_root(Path(__file__))
assert REPO_ROOT is not None
PYTHON_BIN = resolve_tool_bin(REPO_ROOT, "python")
SCRIPT = SCRIPT_DIR / "music_to_srt.py"
SAMPLE_AUDIO = REPO_ROOT / ".agents/skills/fixtures/audio/han.wav"


class MusicToSrtCliTest(unittest.TestCase):
    def run_cli(self, *args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [str(PYTHON_BIN), str(SCRIPT), *args],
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
        self.assertIn("--output", result.stdout)
        self.assertIn("--max-seg-ms", result.stdout)
        self.assertIn("--cpu", result.stdout)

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

    def test_is_pcm16_wav(self) -> None:
        self.assertEqual(music_to_srt.is_pcm16_wav(Path("anything.mp3")), False)
        if SAMPLE_AUDIO.is_file():
            self.assertEqual(music_to_srt.is_pcm16_wav(SAMPLE_AUDIO), True)

    def test_build_srt_skips_punctuation_and_renumbers(self) -> None:
        entries = [
            ("00:00:00,000", "00:00:01,000", "。"),
            ("00:00:01,000", "00:00:02,500", "hello world"),
            ("00:00:02,500", "00:00:04,000", "  "),
            ("00:00:04,000", "00:00:06,000", "天亮了"),
        ]
        srt = music_to_srt.build_srt(entries)
        self.assertEqual(
            srt,
            "1\n00:00:01,000 --> 00:00:02,500\nhello world\n\n"
            "2\n00:00:04,000 --> 00:00:06,000\n天亮了",
        )

    def test_parse_srt_ignores_malformed_block(self) -> None:
        raw = "1\n00:00:00,000 --> 00:00:06,700\n你好\n\nnot a block\n\n2\n00:00:07,000 --> 00:00:09,000\n世界"
        entries = music_to_srt.parse_srt(raw)
        self.assertEqual(len(entries), 2)
        self.assertEqual(entries[0], ("00:00:00,000", "00:00:06,700", "你好"))
        self.assertEqual(entries[1], ("00:00:07,000", "00:00:09,000", "世界"))

    def test_transcribes_wav_to_srt(self) -> None:
        if not SAMPLE_AUDIO.is_file():
            self.skipTest("sample audio missing")

        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            wav = root / SAMPLE_AUDIO.name
            wav.write_bytes(SAMPLE_AUDIO.read_bytes())
            result = self.run_cli("--audio", str(wav))
            self.assertEqual(result.returncode, 0, result.stderr)
            out = root / music_to_srt.DEFAULT_OUTPUT_SUBDIR / "han.srt"
            self.assertTrue(out.is_file())
            content = out.read_text(encoding="utf-8")
            self.assertIn("-->", content)
            self.assertIn("哪吒", content)
            self.assertEqual(result.stdout.strip(), content.strip())

    def test_parse_lyrics_txt_and_md(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            txt = root / "lyrics.txt"
            txt.write_text("第一行歌词\n\n[Verse 2]\n第二行歌词\n", encoding="utf-8")
            self.assertEqual(music_to_srt.parse_lyrics_file(txt), ["第一行歌词", "第二行歌词"])

            md = root / "lyrics.md"
            md.write_text(
                "# Song\n\n## style\n\n| tag | meaning |\n|---|---|\n\n"
                "## lyrics\n\n**[Verse 1]**\n凌晨三点 我点亮屏幕\n凌晨四点 我还在改\n\n**[Chorus]**\n我就是最靓的仔\n",
                encoding="utf-8",
            )
            self.assertEqual(
                music_to_srt.parse_lyrics_file(md),
                ["凌晨三点 我点亮屏幕", "凌晨四点 我还在改", "我就是最靓的仔"],
            )

    def test_align_lyrics_interpolates_and_keeps_order(self) -> None:
        asr_entries = [
            ("00:00:10,000", "00:00:13,000", "你好世界今天天气很好"),
            ("00:00:19,000", "00:00:22,000", "最后一句结束"),
        ]
        lyric_lines = [
            "你好世界 今天天气很好",
            "中间未识别的一句歌词",
            "最后一句 结束",
        ]
        timed = music_to_srt.align_lyrics(lyric_lines, asr_entries)
        self.assertEqual(len(timed), 3)
        for index, (start_ms, end_ms) in enumerate(timed):
            self.assertGreater(end_ms, start_ms, f"line {index + 1} has non-positive duration")
            if index > 0:
                self.assertGreaterEqual(start_ms, timed[index - 1][1], f"line {index + 1} overlaps the previous one")
        self.assertAlmostEqual(timed[0][0], 10000, delta=500)
        self.assertAlmostEqual(timed[2][0], 19000, delta=500)

    def test_align_lyrics_rejects_unrelated_text(self) -> None:
        asr_entries = [("00:00:10,000", "00:00:13,000", "完全无关的内容")]
        with self.assertRaises(RuntimeError):
            music_to_srt.align_lyrics(["zzzz qqqq wwww"], asr_entries)

    def test_fixes_lyrics_from_file(self) -> None:
        if not SAMPLE_AUDIO.is_file():
            self.skipTest("sample audio missing")

        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            wav = root / SAMPLE_AUDIO.name
            wav.write_bytes(SAMPLE_AUDIO.read_bytes())
            lyrics = root / "lyrics.txt"
            lyrics.write_text("等等 计划里有个漏洞\n我们怎样才能让哪吒走到吊桥上面去呢\n", encoding="utf-8")
            result = self.run_cli("--audio", str(wav), "--lyrics", str(lyrics))
            self.assertEqual(result.returncode, 0, result.stderr)
            out = root / music_to_srt.DEFAULT_OUTPUT_SUBDIR / "han.srt"
            content = out.read_text(encoding="utf-8")
            self.assertEqual(len(content.strip().split("\n\n")), 2)
            self.assertIn("计划里有个漏洞", content)
            self.assertIn("哪吒走到吊桥上面去呢", content)
            self.assertNotIn("哪吒走到吊桥上面去呢？", content)
            self.assertIn("Lyrics:", result.stderr)
            times = [music_to_srt.parse_srt(content)[0], music_to_srt.parse_srt(content)[1]]
            self.assertGreaterEqual(music_to_srt.srt_time_to_ms(times[1][0]), music_to_srt.srt_time_to_ms(times[0][1]))

    def test_lyrics_file_missing_and_unsupported(self) -> None:
        if not SAMPLE_AUDIO.is_file():
            self.skipTest("sample audio missing")

        with tempfile.TemporaryDirectory() as tmp:
            result = self.run_cli("--audio", str(SAMPLE_AUDIO), "--lyrics", str(Path(tmp) / "missing.txt"))
            self.assertEqual(result.returncode, 1)
            self.assertIn("Lyrics file not found", result.stderr)

            bad = Path(tmp) / "lyrics.pdf"
            bad.write_text("x", encoding="utf-8")
            result = self.run_cli("--audio", str(SAMPLE_AUDIO), "--lyrics", str(bad))
            self.assertEqual(result.returncode, 1)
            self.assertIn("Unsupported lyrics file type", result.stderr)

    def test_custom_output_file_and_cpu(self) -> None:
        if not SAMPLE_AUDIO.is_file():
            self.skipTest("sample audio missing")

        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp) / "lyrics.srt"
            result = self.run_cli("--audio", str(SAMPLE_AUDIO), "--output", str(out), "--cpu")
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertTrue(out.is_file())
            self.assertIn("-->", out.read_text(encoding="utf-8"))
            self.assertIn("Backend: cpu", result.stderr)

    def test_converts_non_pcm16_input(self) -> None:
        if not SAMPLE_AUDIO.is_file():
            self.skipTest("sample audio missing")

        ffmpeg = resolve_ffmpeg(SCRIPT)
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            flac = root / "han.flac"
            encode = subprocess.run(
                [str(ffmpeg), "-hide_banner", "-nostats", "-y", "-i", str(SAMPLE_AUDIO), str(flac)],
                capture_output=True,
                text=True,
                encoding="utf-8",
                errors="replace",
            )
            self.assertEqual(encode.returncode, 0, encode.stderr)
            result = self.run_cli("--audio", str(flac))
            self.assertEqual(result.returncode, 0, result.stderr)
            out = root / music_to_srt.DEFAULT_OUTPUT_SUBDIR / "han.srt"
            self.assertTrue(out.is_file())
            self.assertIn("-->", out.read_text(encoding="utf-8"))
            self.assertIn("temporary PCM16 WAV", result.stderr)


if __name__ == "__main__":
    raise SystemExit(unittest.main())
