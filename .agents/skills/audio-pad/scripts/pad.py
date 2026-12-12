#!/usr/bin/env python3
"""
Add digital silence before and/or after a single audio file using FFmpeg adelay/apad.

Run through default python from .dependency/manifest.json.
Never use host python/py.

Usage
-----
    .dependency/python/python .agents/skills/audio-pad/scripts/pad.py --audio path/to/audio.wav
    .dependency/python/python .agents/skills/audio-pad/scripts/pad.py --audio audio/sfx.wav -p 0.2
    .dependency/python/python .agents/skills/audio-pad/scripts/pad.py --audio audio/voice.wav -pi 0.1 -po 0
"""

from __future__ import annotations

import argparse
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

from common.audio_utils import audio_output_name, get_duration, resolve_audio_file  # noqa: E402
from common.cli_tools import resolve_ffmpeg, resolve_ffprobe  # noqa: E402
from common.output_utils import configure_utf8_stdio, format_default_output_help, resolve_output_path  # noqa: E402


DEFAULT_OUTPUT_SUBDIR = "audio-pad"
DEFAULT_PAD = 0.5


def pad_ms(pad_seconds: float) -> int:
    """Convert seconds to adelay milliseconds, never rounding a pad down to zero."""
    return max(1, int(round(pad_seconds * 1000)))


def validate_pads(pad_in: float, pad_out: float) -> None:
    if pad_in < 0 or pad_out < 0:
        raise ValueError("Pad durations must be 0 or greater.")
    if pad_in <= 0 and pad_out <= 0:
        raise ValueError(
            "At least one side must be padded: set -pi / -po (or -p) greater than 0."
        )


def build_filter(pad_in: float, pad_out: float) -> str:
    """Build the FFmpeg filter chain; 0 disables a side."""
    parts: list[str] = []
    if pad_in > 0:
        parts.append(f"adelay=delays={pad_ms(pad_in)}:all=1")
    if pad_out > 0:
        parts.append(f"apad=pad_dur={pad_out:.6f}")
    if not parts:
        raise ValueError(
            "At least one side must be padded: set -pi / -po (or -p) greater than 0."
        )
    return ",".join(parts)


def pad_file(
    ffmpeg: Path, file_path: Path, out_path: Path, filter_str: str
) -> None:
    out_path.parent.mkdir(parents=True, exist_ok=True)
    result = subprocess.run(
        [
            str(ffmpeg),
            "-hide_banner",
            "-nostats",
            "-y",
            "-i",
            str(file_path),
            "-af",
            filter_str,
            str(out_path),
        ],
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    if result.returncode != 0:
        detail = result.stderr.strip() or result.stdout.strip()
        raise RuntimeError(
            f"FFmpeg pad failed for: {file_path}"
            + (f"\n{detail}" if detail else "")
        )


def resolve_pads(args: argparse.Namespace) -> tuple[float, float]:
    """Apply -p/--pad as a shortcut that overrides both side durations."""
    if args.pad is not None:
        return args.pad, args.pad
    return args.pad_in, args.pad_out


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Add silence before and/or after a single audio file."
    )
    parser.add_argument(
        "--audio",
        required=True,
        help="Path to a single audio file",
    )
    parser.add_argument(
        "-p",
        "--pad",
        type=float,
        default=None,
        help=f"Silence seconds for both sides, overrides -pi/-po (default: {DEFAULT_PAD})",
    )
    parser.add_argument(
        "-pi",
        "--pad-in",
        type=float,
        default=DEFAULT_PAD,
        help=f"Leading silence seconds; 0 disables (default: {DEFAULT_PAD})",
    )
    parser.add_argument(
        "-po",
        "--pad-out",
        type=float,
        default=DEFAULT_PAD,
        help=f"Trailing silence seconds; 0 disables (default: {DEFAULT_PAD})",
    )
    parser.add_argument(
        "-o",
        "--output",
        default="",
        help=(
            "Output file or directory. "
            f"Default: {format_default_output_help(DEFAULT_OUTPUT_SUBDIR)}"
        ),
    )
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    configure_utf8_stdio()
    args = parse_args(argv)
    ffmpeg = resolve_ffmpeg(Path(__file__))
    ffprobe = resolve_ffprobe(ffmpeg)

    pad_in, pad_out = resolve_pads(args)
    try:
        validate_pads(pad_in, pad_out)
        filter_str = build_filter(pad_in, pad_out)
    except ValueError as exc:
        print(exc, file=sys.stderr)
        return 1

    audio_path = resolve_audio_file(args.audio)
    if audio_path is None:
        return 1

    out_path = resolve_output_path(
        args.output,
        audio_path,
        DEFAULT_OUTPUT_SUBDIR,
        audio_output_name(audio_path),
    )

    sides = [f"in {pad_in}s", f"out {pad_out}s"]
    print(f"Audio:  {audio_path}")
    print(f"Pad:    {', '.join(sides)}")
    print(f"Filter: {filter_str}")
    print(f"Output: {out_path}")
    print()

    try:
        duration = get_duration(ffprobe, audio_path)
    except RuntimeError as exc:
        print(f"[fail] {audio_path.name}")
        print(exc)
        return 1

    try:
        print(
            f"[run]  {audio_path.name} ({duration:.3f}s -> "
            f"{duration + pad_in + pad_out:.3f}s)"
        )
        pad_file(ffmpeg, audio_path, out_path, filter_str)
    except RuntimeError as exc:
        print(f"[fail] {audio_path.name}")
        print(exc)
        return 1

    print()
    print(f"Done. wrote {out_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
