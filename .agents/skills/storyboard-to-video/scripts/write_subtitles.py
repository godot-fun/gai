from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

_SCRIPT_DIR = Path(__file__).resolve().parent
if str(_SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(_SCRIPT_DIR))
sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

from common.output_utils import configure_utf8_stdio  # noqa: E402
from duration_report import audio_duration_seconds, find_audio  # noqa: E402
from parse_storyboard import load_storyboard  # noqa: E402


_SENTENCE_END_RE = re.compile(
    r".+?(?:"
    r"[。！？；…]+|"
    r"[.!?]+(?=\s|$|[\"'”’」』）\)】])|"
    r"[.!?]+$"
    r")",
    re.DOTALL,
)


def srt_timestamp(seconds: float) -> str:
    if seconds < 0:
        seconds = 0.0
    total_ms = int(round(seconds * 1000.0))
    hours, rem = divmod(total_ms, 3_600_000)
    minutes, rem = divmod(rem, 60_000)
    secs, ms = divmod(rem, 1000)
    return f"{hours:02d}:{minutes:02d}:{secs:02d},{ms:03d}"


def char_weight(text: str) -> int:
    n = len(re.sub(r"\s+", "", text))
    return n if n > 0 else 1


def split_sentences(text: str) -> list[str]:
    text = text.strip()
    if not text:
        return []

    parts: list[str] = []
    pos = 0
    while pos < len(text):
        match = _SENTENCE_END_RE.search(text, pos)
        if match is None:
            tail = text[pos:].strip()
            if tail:
                parts.append(tail)
            break
        if match.start() > pos:
            gap = text[pos : match.start()].strip()
            if gap:
                parts.append(gap)
        piece = match.group(0).strip()
        if piece:
            parts.append(piece)
        pos = match.end()
        while pos < len(text) and text[pos].isspace():
            pos += 1

    return parts if parts else [text]


def allocate_durations(weights: list[int], total: float) -> list[float]:
    if not weights:
        return []
    if total <= 0:
        return [0.0] * len(weights)
    if len(weights) == 1:
        return [total]

    wsum = float(sum(weights))
    durs: list[float] = []
    used = 0.0
    for w in weights[:-1]:
        d = total * (w / wsum)
        durs.append(d)
        used += d
    durs.append(max(total - used, 0.0))
    return durs


def cues_for_shot(text: str, shot_start: float, shot_dur: float) -> list[tuple[float, float, str]]:
    sentences = split_sentences(text)
    weights = [char_weight(s) for s in sentences]
    durs = allocate_durations(weights, shot_dur)
    shot_end = shot_start + shot_dur

    rows: list[tuple[float, float, str]] = []
    cursor = shot_start
    for i, (sentence, dur) in enumerate(zip(sentences, durs)):
        start = cursor
        end = shot_end if i == len(sentences) - 1 else cursor + dur
        if end <= start:
            end = start + 0.001
        rows.append((start, end, sentence))
        cursor = end
    return rows


def build_srt_for_lang(
    shots: list[dict],
    audio_dir: Path,
    lang_dir_name: str,
) -> tuple[str, int, float]:
    lang_dir = audio_dir / lang_dir_name
    cues: list[str] = []
    cursor = 0.0
    index = 0

    for shot in shots:
        text = shot["text"]
        path = find_audio(lang_dir, shot["id"])
        dur = audio_duration_seconds(path)
        if dur is None or dur <= 0:
            print(
                f"[skip subtitle] {lang_dir_name} shot {shot['id']}: missing audio",
                file=sys.stderr,
            )
            continue

        shot_start = cursor
        for start, end, cue_text in cues_for_shot(text, shot_start, dur):
            index += 1
            cues.append(
                "\n".join(
                    [
                        str(index),
                        f"{srt_timestamp(start)} --> {srt_timestamp(end)}",
                        cue_text,
                        "",
                    ]
                )
            )
        cursor = shot_start + dur

    body = "\n".join(cues).rstrip() + ("\n" if cues else "")
    return body, index, cursor


def write_subtitles(data: dict, audio_dir: Path) -> bool:
    language = data["language"]
    body, count, total = build_srt_for_lang(data["shots"], audio_dir, language)
    if not count:
        print(f"No subtitle cues for {language}", file=sys.stderr)
        return False
    out = audio_dir / f"{language}.srt"
    out.write_text(body, encoding="utf-8")
    print(f"Wrote {out} ({count} cues, {total:.3f} s)")
    return True


if __name__ == "__main__":
    configure_utf8_stdio()
    parser = argparse.ArgumentParser()
    parser.add_argument("--storyboard", required=True, type=Path)
    parser.add_argument("--audio-dir", required=True, type=Path)
    args = parser.parse_args()
    if not args.audio_dir.is_dir():
        raise SystemExit(f"Audio directory not found: {args.audio_dir}")
    data = load_storyboard(args.storyboard)
    raise SystemExit(0 if write_subtitles(data, args.audio_dir) else 1)
