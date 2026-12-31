#!/usr/bin/env python3
"""Tests for run_song.py."""

from __future__ import annotations

import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

import run_song  # noqa: E402
from common.dependency_utils import find_repo_root, resolve_tool_bin  # noqa: E402

REPO_ROOT = find_repo_root(Path(__file__))
assert REPO_ROOT is not None
PYTHON_BIN = resolve_tool_bin(REPO_ROOT, "python")
RUN_SONG = SCRIPT_DIR / "run_song.py"


def make_wav(seconds: float, sample_rate: int = 48000, channels: int = 2, bits: int = 24) -> bytes:
    """Build a silent PCM WAV payload of the given length."""
    block_align = channels * bits // 8
    byte_rate = sample_rate * block_align
    data_size = int(seconds * byte_rate)
    fmt = b"fmt " + (16).to_bytes(4, "little") + (1).to_bytes(2, "little")
    fmt += channels.to_bytes(2, "little") + sample_rate.to_bytes(4, "little")
    fmt += byte_rate.to_bytes(4, "little") + block_align.to_bytes(2, "little") + bits.to_bytes(2, "little")
    data = b"data" + data_size.to_bytes(4, "little")
    riff = b"RIFF" + (4 + len(fmt) + len(data) + data_size).to_bytes(4, "little") + b"WAVE"
    return riff + fmt + data + bytes(data_size)


def make_multipart(tracks: list[tuple[dict, bytes, bytes]]) -> tuple[str, bytes]:
    """Build a yue2-batch-boundary multipart body: replay JSON, audio, latents per track."""
    boundary = run_song.MULTIPART_BOUNDARY_FALLBACK
    body = b""
    for replay, audio, latents in tracks:
        for content_type, payload in (
            ("application/json", json.dumps(replay).encode("utf-8")),
            ("audio/wav", audio),
            ("application/octet-stream", latents),
        ):
            body += f"--{boundary}\r\nContent-Type: {content_type}\r\n\r\n".encode("ascii")
            body += payload + b"\r\n"
    body += f"--{boundary}--\r\n".encode("ascii")
    return f'multipart/mixed; boundary="{boundary}"', body


class RequestTest(unittest.TestCase):
    def test_defaults(self) -> None:
        request = run_song.build_request("English, pop", "[Verse]\nhello")
        self.assertEqual(
            request,
            {
                "style": "English, pop",
                "lyrics": "[Verse]\nhello",
                "cot": "full",
                "lm_seed": -1,
                "seed": -1,
                "lm_batch_size": 1,
                "synth_batch_size": 1,
                "steps": 32,
                "output_format": "mp3",
                "mp3_bitrate": 320,
            },
        )

    def test_literal_newlines_and_variations(self) -> None:
        request = run_song.build_request("English, pop", "[Verse]\\nhello\\n\\n[Chorus]\\nworld", 3)
        self.assertEqual(request["lyrics"], "[Verse]\nhello\n\n[Chorus]\nworld")
        self.assertEqual(request["synth_batch_size"], 3)

    def test_rejects_bad_input(self) -> None:
        with self.assertRaises(ValueError):
            run_song.build_request("  ", "hello")
        with self.assertRaises(ValueError):
            run_song.build_request("pop", "  ")
        with self.assertRaises(ValueError):
            run_song.build_request("pop", "hello", 0)
        with self.assertRaises(ValueError):
            run_song.build_request("pop", "hello", 10)


class CountTest(unittest.TestCase):
    def test_plan_defaults_to_random_seed(self) -> None:
        requests = run_song.plan_requests("English, pop", "[Verse]\nhello")
        self.assertEqual(len(requests), 1)
        self.assertEqual(requests[0]["lm_seed"], -1)
        self.assertEqual(requests[0]["seed"], -1)

    def test_plan_many_songs_asks_the_engine_for_a_random_seed_each(self) -> None:
        requests = run_song.plan_requests("English, pop", "[Verse]\nhello", count=10)
        self.assertEqual([request["lm_seed"] for request in requests], [-1] * 10)
        self.assertEqual([request["seed"] for request in requests], [-1] * 10)

    def test_plan_explicit_seed_steps_per_song(self) -> None:
        requests = run_song.plan_requests("English, pop", "[Verse]\nhello", seed=100, count=10)
        self.assertEqual([request["lm_seed"] for request in requests], list(range(100, 110)))
        self.assertEqual([request["seed"] for request in requests], list(range(100, 110)))
        self.assertEqual({request["lyrics"] for request in requests}, {"[Verse]\nhello"})

    def test_plan_rejects_zero_count(self) -> None:
        with self.assertRaises(ValueError):
            run_song.plan_requests("English, pop", "[Verse]\nhello", count=0)

    def test_plan_negative_seed_is_random_per_song(self) -> None:
        requests = run_song.plan_requests("English, pop", "[Verse]\nhello", seed=-1, count=3)
        self.assertEqual([request["lm_seed"] for request in requests], [-1, -1, -1])


class OutputTest(unittest.TestCase):
    def test_default_output_dir(self) -> None:
        resolved = run_song.resolve_out_dir("", Path("songs/anthem"))
        self.assertEqual(resolved, Path("songs/anthem/ai-text-to-music"))

    def test_explicit_output_dir(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            target = Path(tmp) / "take1"
            self.assertEqual(run_song.resolve_out_dir(str(target), Path(tmp)), target.resolve())

    def test_read_lyrics_txt(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            lyrics = Path(tmp) / "lyrics.txt"
            lyrics.write_text("[Verse]\nhello\n\n[Chorus]\nworld\n", encoding="utf-8")
            self.assertEqual(run_song.read_lyrics_file(lyrics), "[Verse]\nhello\n\n[Chorus]\nworld")

    def test_read_lyrics_md_takes_the_lyrics_section(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            lyrics = Path(tmp) / "歌词.md"
            lyrics.write_text("# 标题\n\n## style\nEnglish, pop\n\n## lyrics\n[Verse]\nhello\n", encoding="utf-8")
            self.assertEqual(run_song.read_lyrics_file(lyrics), "[Verse]\nhello")

    def test_read_lyrics_md_without_heading_reads_the_whole_file(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            lyrics = Path(tmp) / "歌词.md"
            lyrics.write_text("[Verse]\nhello\n", encoding="utf-8")
            self.assertEqual(run_song.read_lyrics_file(lyrics), "[Verse]\nhello")

    def test_lyrics_text_keeps_the_current_dir(self) -> None:
        self.assertEqual(run_song.resolve_lyrics_input("[Verse]\nhello"), ("[Verse]\nhello", Path.cwd()))

    def test_lyrics_file_sets_the_output_root_beside_it(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            lyrics = Path(tmp) / "lyrics.txt"
            lyrics.write_text("[Verse]\nhello\n", encoding="utf-8")
            self.assertEqual(run_song.resolve_lyrics_input(str(lyrics)), ("[Verse]\nhello", lyrics.parent.resolve()))

    def test_missing_lyrics_file_is_not_treated_as_text(self) -> None:
        self.assertIsNone(run_song.resolve_lyrics_input("songs/missing.txt"))
        self.assertIsNone(run_song.resolve_lyrics_input("songs/missing.md"))

    def test_audio_options(self) -> None:
        args = run_song.parse_args(["generate", "--style", "pop", "--lyrics", "hi"])
        self.assertEqual(args.output_format, "mp3")
        for fmt in ("wav16", "wav24", "wav32"):
            request = run_song.plan_requests("pop", "hi", output_format=fmt)[0]
            self.assertEqual(request["output_format"], fmt)
            self.assertNotIn("mp3_bitrate", request)
        for rate in run_song.MP3_BITRATES:
            requests = run_song.plan_requests("pop", "hi", count=2, mp3_bitrate=rate)
            self.assertEqual([r["mp3_bitrate"] for r in requests], [rate, rate])
        with self.assertRaises(ValueError):
            run_song.build_request("pop", "hi", output_format="wav24", mp3_bitrate=192)
        with self.assertRaises(ValueError):
            run_song.build_request("pop", "hi", mp3_bitrate=321)

    def test_mp3_bitrates(self) -> None:
        for header, rate in [(0x94, 128), (0xB4, 192), (0xD4, 256), (0xE4, 320)]:
            frame = bytes([0xff, 0xfb, header, 0]) + bytes(rate * 3 - 4)
            info = run_song.inspect_audio(frame * 5)
            self.assertEqual(info["bitrate_kbps"], rate)
            self.assertEqual(info["audio_seconds"], 0.12)

    def test_mp3_tracks(self) -> None:
        frame = bytes.fromhex("ff fb e4 00") + bytes(956)
        audio = b"ID3" + bytes(7) + frame * 100
        mime, body = make_multipart([({}, audio, b"x")])
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            tracks = run_song.save_result(folder, mime, body.replace(b"audio/wav", b"audio/mpeg"), 2, "Mandarin, city pop, upbeat")
            self.assertEqual((folder / "track02_city-pop.mp3").read_bytes(), audio)
            self.assertEqual(tracks[0]["audio_seconds"], 2.4)
            self.assertEqual(tracks[0]["bitrate_kbps"], 320)
            self.assertEqual(tracks[0]["audio_bytes"], len(audio))
            with self.assertRaises(FileExistsError):
                run_song.check_output_available(folder)
        for invalid in (b"", b"not audio", frame[:-1]):
            with self.assertRaises(ValueError):
                run_song.inspect_audio(invalid)

    def test_refuses_existing_take(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            out_dir = Path(tmp)
            run_song.check_output_available(out_dir)
            (out_dir / "track00.wav").write_bytes(b"wav")
            with self.assertRaises(FileExistsError):
                run_song.check_output_available(out_dir)


class MultipartTest(unittest.TestCase):
    def test_boundary_from_content_type(self) -> None:
        self.assertEqual(
            run_song.boundary_from_content_type('multipart/mixed; boundary="yue2-batch-boundary"'),
            "yue2-batch-boundary",
        )
        self.assertEqual(run_song.boundary_from_content_type("multipart/mixed"), "yue2-batch-boundary")

    def test_parse_multipart_parts(self) -> None:
        content_type, body = make_multipart([({"abc": "X:1"}, make_wav(0.1), b"latents")])
        parts = run_song.parse_multipart(body, run_song.boundary_from_content_type(content_type))
        self.assertEqual([part[0] for part in parts], ["application/json", "audio/wav", "application/octet-stream"])

    def test_wav_duration(self) -> None:
        self.assertAlmostEqual(run_song.wav_duration_seconds(make_wav(2.0)) or 0.0, 2.0, places=3)
        self.assertIsNone(run_song.wav_duration_seconds(b"not a wav"))


class SaveResultTest(unittest.TestCase):
    def test_genre_slug(self) -> None:
        self.assertEqual(run_song.genre_slug("中文，古风，女声"), "古风")
        self.assertEqual(run_song.genre_slug("R&B"), "R&B")
        self.assertEqual(run_song.genre_slug("English, folk/rock: live, drums"), "folk-rock-live")
        self.assertEqual(run_song.genre_slug("English, ..."), "unknown")

    def test_saves_two_tracks_in_song_major_order(self) -> None:
        replay_a = {"abc": "X:1\nT:\nK:C\nC4|", "lm_seed": 831001, "seed": 831001, "semantic_tokens": "1,2,3"}
        replay_b = {"abc": "X:1\nT:\nK:G\nG4|", "lm_seed": 831001, "seed": 831002, "semantic_tokens": "4,5"}
        content_type, body = make_multipart(
            [
                (replay_a, make_wav(1.0), b"latents-a"),
                (replay_b, make_wav(2.0), b"latents-b"),
            ]
        )
        with tempfile.TemporaryDirectory() as tmp:
            out_dir = Path(tmp)
            tracks = run_song.save_result(out_dir, content_type, body, 0, "English, pop")
            self.assertEqual(len(tracks), 2)
            self.assertEqual(tracks[0]["audio"], "track00_pop.wav")
            self.assertEqual(tracks[0]["score"], "track00_pop.score.abc")
            self.assertEqual(tracks[0]["seed"], 831001)
            self.assertEqual(tracks[1]["audio"], "track01_pop.wav")
            self.assertEqual(tracks[1]["seed"], 831002)
            self.assertAlmostEqual(tracks[0]["audio_seconds"], 1.0, places=3)
            self.assertAlmostEqual(tracks[1]["audio_seconds"], 2.0, places=3)
            self.assertEqual((out_dir / "track00_pop.score.abc").read_text(encoding="utf-8"), "X:1\nT:\nK:C\nC4|")
            self.assertEqual((out_dir / "track01_pop.latent.f32").read_bytes(), b"latents-b")
            self.assertEqual(tracks[0]["semantic_tokens"], 5)

    def test_track_without_score(self) -> None:
        content_type, body = make_multipart([({"abc": "", "lm_seed": 1, "seed": 2}, make_wav(0.5), b"x")])
        with tempfile.TemporaryDirectory() as tmp:
            tracks = run_song.save_result(Path(tmp), content_type, body, 0, "English, pop")
            self.assertNotIn("score", tracks[0])
            self.assertEqual(tracks[0]["audio"], "track00_pop.wav")

    def test_second_song_continues_the_track_numbering(self) -> None:
        content_type, body = make_multipart([({"abc": "", "lm_seed": 1, "seed": 2}, make_wav(0.5), b"x")])
        with tempfile.TemporaryDirectory() as tmp:
            out_dir = Path(tmp)
            tracks = run_song.save_result(out_dir, content_type, body, 3, "English, pop")
            self.assertEqual(tracks[0]["audio"], "track03_pop.wav")
            self.assertEqual(tracks[0]["replay"], "track03_pop.replay.json")
            self.assertEqual(tracks[0]["latents"], "track03_pop.latent.f32")
            self.assertTrue((out_dir / "track03_pop.wav").is_file())


class DoctorTest(unittest.TestCase):
    def test_doctor_reports_setup_needs(self) -> None:
        result = subprocess.run(
            [str(PYTHON_BIN), str(RUN_SONG), "doctor"],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            cwd=str(REPO_ROOT),
        )
        output = result.stdout + result.stderr
        self.assertIn("yue2-studio", output)
        self.assertTrue("Ready." in output or "Not ready" in output or "not populated" in output or "not found" in output)


class CliTest(unittest.TestCase):
    def run_cli(self, *args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [str(PYTHON_BIN), str(RUN_SONG), *args],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            cwd=str(REPO_ROOT),
        )

    def test_help(self) -> None:
        result = self.run_cli("--help")
        self.assertEqual(result.returncode, 0)
        self.assertIn("generate", result.stdout)

    def test_generate_requires_style_and_lyrics(self) -> None:
        result = self.run_cli("generate", "--style", "English, pop")
        self.assertNotEqual(result.returncode, 0)
        result = self.run_cli("generate", "--lyrics", "[Verse]\nhello")
        self.assertNotEqual(result.returncode, 0)

    def test_generate_rejects_empty_style(self) -> None:
        result = self.run_cli("generate", "--style", "   ", "--lyrics", "[Verse]\nhello")
        self.assertEqual(result.returncode, 2)
        self.assertIn("Invalid input", result.stderr)

    def test_generate_rejects_bad_count(self) -> None:
        result = self.run_cli("generate", "--style", "English, pop", "--lyrics", "[Verse]\nhello", "--count", "0")
        self.assertEqual(result.returncode, 2)
        self.assertIn("Invalid input", result.stderr)

    def test_parse_args_defaults(self) -> None:
        args = run_song.parse_args(["generate", "--style", "English, pop", "--lyrics", "[Verse]\nhello"])
        self.assertEqual(args.count, 1)
        self.assertEqual(args.seed, run_song.DEFAULT_SEED)
        self.assertEqual(args.variations, 1)

    def test_lyrics_is_required(self) -> None:
        with self.assertRaises(SystemExit):
            run_song.parse_args(["generate", "--style", "English, pop"])

    def test_parse_args_count_and_seed(self) -> None:
        args = run_song.parse_args(
            ["generate", "--style", "English, pop", "--lyrics", "[Verse]\nhello", "--count", "10", "--seed", "42"]
        )
        self.assertEqual(args.count, 10)
        self.assertEqual(args.seed, 42)


if __name__ == "__main__":
    unittest.main()
