from __future__ import annotations

import argparse
import sys
import wave
from pathlib import Path

_SCRIPT_DIR = Path(__file__).resolve().parent
if str(_SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(_SCRIPT_DIR))
sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

from common.output_utils import configure_utf8_stdio  # noqa: E402
from parse_storyboard import load_storyboard  # noqa: E402


AUDIO_EXTS = (".wav", ".mp3", ".ogg", ".flac", ".m4a")


def wav_duration_seconds(path: Path) -> float | None:
    try:
        with wave.open(str(path), "rb") as wf:
            frames = wf.getnframes()
            rate = wf.getframerate()
            if rate <= 0:
                return None
            return frames / float(rate)
    except wave.Error:
        return None
    except Exception:
        return None


def pcm_duration_fallback(path: Path) -> float | None:
    return None


def audio_duration_seconds(path: Path | None) -> float | None:
    if path is None or not path.is_file():
        return None
    if path.suffix.lower() == ".wav":
        return wav_duration_seconds(path)
    return pcm_duration_fallback(path)


def find_audio(lang_dir: Path, shot_id: str) -> Path | None:
    if not lang_dir.is_dir():
        return None
    for ext in AUDIO_EXTS:
        candidate = lang_dir / f"{shot_id}{ext}"
        if candidate.is_file():
            return candidate
    if shot_id.isdigit():
        bare = str(int(shot_id))
        for ext in AUDIO_EXTS:
            candidate = lang_dir / f"{bare}{ext}"
            if candidate.is_file():
                return candidate
    return None


def fmt_seconds(value: float | None) -> str:
    if value is None:
        return "—"
    return f"{value:.3f}"


def rel_display(path: Path | None, base: Path) -> str:
    if path is None:
        return "—"
    try:
        return path.relative_to(base).as_posix()
    except ValueError:
        return path.as_posix()


def build_report(data: dict, audio_dir: Path) -> str:
    language = data["language"]
    rows = []
    total = 0.0
    for shot in data["shots"]:
        path = find_audio(audio_dir / language, shot["id"])
        duration = audio_duration_seconds(path)
        total += duration or 0
        rows.append(f"| {shot['id']} | {rel_display(path, audio_dir)} | {fmt_seconds(duration)} |")
    return "\n".join([
        f"# {language} speech timeline", "", f"Total: {total:.3f} s", "",
        "| Shot | File | Seconds |", "|---|---|---|", *rows, "",
    ])


if __name__ == "__main__":
    configure_utf8_stdio()
    parser = argparse.ArgumentParser()
    parser.add_argument("--storyboard", required=True, type=Path)
    parser.add_argument("--audio-dir", required=True, type=Path)
    parser.add_argument("-o", "--output", type=Path)
    args = parser.parse_args()
    if not args.audio_dir.is_dir():
        raise SystemExit(f"Audio directory not found: {args.audio_dir}")
    data = load_storyboard(args.storyboard)
    output = args.output or args.audio_dir / f"speech-timeline_{data['language']}.md"
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(build_report(data, args.audio_dir), encoding="utf-8")
