#!/usr/bin/env python3
"""
Turn a song or other audio recording into a timed SRT lyric/subtitle file.

Uses the local SenseVoice Small GGUF runtime with FSMN-VAD segmentation (the same runtime and
models as audio-to-text). Non-PCM16 inputs are converted to a temporary PCM16 WAV with FFmpeg
first. Prefers the Vulkan GPU runtime and automatically falls back to CPU.

Optionally pass a canonical lyrics file (--lyrics): the raw recognition text is used only for
timing, and each lyric line is aligned to the audio and written with the exact lyric wording.

Run through default python from .dependency/manifest.json.
Never use host python/py.

Usage
-----
    .dependency/python/python.exe .agents/skills/ai-music-to-srt/scripts/music_to_srt.py --audio path/to/song.wav
    .dependency/python/python.exe .agents/skills/ai-music-to-srt/scripts/music_to_srt.py --audio path/to/song.mp3 --output path/to/song.srt
    .dependency/python/python.exe .agents/skills/ai-music-to-srt/scripts/music_to_srt.py --audio path/to/song.wav --lyrics path/to/lyrics.txt
    .dependency/python/python.exe .agents/skills/ai-music-to-srt/scripts/music_to_srt.py --audio path/to/song.wav --lyrics path/to/lyrics.md
"""

from __future__ import annotations

import argparse
import math
import re
import subprocess
import sys
import tempfile
import wave
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

from common.audio_utils import resolve_audio_file  # noqa: E402
from common.cli_tools import resolve_ffmpeg  # noqa: E402
from common.dependency_utils import find_repo_root, resolve_tool_bin, resolve_tool_model_dir  # noqa: E402
from common.output_utils import configure_utf8_stdio, format_default_output_help, resolve_output_path  # noqa: E402
from common.wav_utils import run_pcm_wav_ffmpeg  # noqa: E402

CPU_RUNTIME_TOOL = "funasr-llamacpp-cpu"
GPU_RUNTIME_TOOL = "funasr-llamacpp-gpu"
GPU_PROBE_TOOL = "llama-cpp-gpu"
MODEL_TOOL = "sensevoice-small-gguf"
MODEL_NAME = "sensevoice-small-f16.gguf"
VAD_MODEL_NAME = "fsmn-vad.gguf"
DEFAULT_OUTPUT_SUBDIR = "ai-music-to-srt"
SRT_TIME_RE = re.compile(r"(\d{2}:\d{2}:\d{2},\d{3})\s*-->\s*(\d{2}:\d{2}:\d{2},\d{3})")
WORD_RE = re.compile(r"\w")
LYRICS_HEADING_RE = re.compile(r"^#{1,6}\s+lyrics\s*$", re.IGNORECASE)
LYRICS_SUBTITLE_RE = re.compile(r"^\*{1,2}[^*]+\*{1,2}$")
LYRICS_EXTENSIONS = {".txt", ".md", ".markdown"}
ALIGN_MAX_SEG_MS = 3000
MIN_LINE_MS = 600
LINE_GAP_FILL_MS = 500
ANCHOR_MIN_RATIO = 0.45
MIN_CHAR_MS = 90
DEFAULT_CHAR_MS = 240
MAX_CHAR_MS = 600
MAX_LINE_STRETCH = 1.6


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Transcribe one audio file into a timed SRT subtitle file."
    )
    parser.add_argument(
        "--audio",
        required=True,
        help="Path to a single audio file (wav / mp3 / flac / ogg / ...)",
    )
    parser.add_argument(
        "-o",
        "--output",
        default="",
        help=(
            "Output SRT file or directory. "
            f"Default: {format_default_output_help(DEFAULT_OUTPUT_SUBDIR, output_name_label='source.srt')}"
        ),
    )
    parser.add_argument(
        "--lyrics",
        default="",
        help=(
            "Canonical lyrics file (.txt one line per lyric, or .md with a '## lyrics' section). "
            "When given, recognition only provides timing and every output line uses the lyric text"
        ),
    )
    parser.add_argument(
        "--max-seg-ms",
        type=int,
        default=0,
        help=(
            "Maximum VAD segment length in milliseconds "
            f"(default: {ALIGN_MAX_SEG_MS} with --lyrics, runtime default 30000 otherwise)"
        ),
    )
    parser.add_argument(
        "--cpu",
        action="store_true",
        help="Skip Vulkan and run the CPU runtime directly",
    )
    return parser.parse_args(argv)


def manifest_paths(root: Path) -> tuple[Path, Path, Path, Path, Path]:
    model_dir = resolve_tool_model_dir(root, MODEL_TOOL)
    return (
        resolve_tool_bin(root, CPU_RUNTIME_TOOL),
        resolve_tool_bin(root, GPU_RUNTIME_TOOL),
        resolve_tool_bin(root, GPU_PROBE_TOOL),
        model_dir / MODEL_NAME,
        model_dir / VAD_MODEL_NAME,
    )


def is_pcm16_wav(path: Path) -> bool:
    """True when the file is already an uncompressed 16-bit PCM WAV."""
    if path.suffix.lower() != ".wav":
        return False
    try:
        with wave.open(str(path), "rb") as wav:
            return wav.getsampwidth() == 2 and wav.getcomptype() == "NONE"
    except (OSError, EOFError, wave.Error):
        return False


def prepare_pcm16_wav(audio: Path, workdir: Path) -> Path:
    """Return a PCM16 WAV for the runtime, converting to a temp file when needed."""
    if is_pcm16_wav(audio):
        return audio
    ffmpeg = resolve_ffmpeg(Path(__file__))
    converted = workdir / f"{audio.stem}.pcm16.wav"
    print(f"[convert] {audio.name} -> temporary PCM16 WAV", file=sys.stderr)
    run_pcm_wav_ffmpeg(ffmpeg, audio, converted, "pcm_s16le", stream_copy=False, action="convert")
    return converted


def probe_vulkan(runtime: Path) -> tuple[bool, str]:
    """Actively ask a GPU runtime whether it exposes a Vulkan device."""
    try:
        result = subprocess.run([str(runtime), "--list-devices"], capture_output=True, text=True,
                                encoding="utf-8", errors="replace", timeout=10)
    except (OSError, subprocess.TimeoutExpired) as exc:
        return False, str(exc)
    output = (result.stdout + "\n" + result.stderr).strip()
    available = result.returncode == 0 and "(none)" not in output.lower() and bool(
        re.search(r"^\s*Vulkan\S*:\s*.+$", output, re.MULTILINE | re.IGNORECASE))
    return available, output or f"device probe exited with code {result.returncode}"


def run_backend(runtime: Path, backend: str, model: Path, vad: Path, audio: Path,
                max_seg_ms: int) -> subprocess.CompletedProcess[str]:
    command = [str(runtime), "-m", str(model), "--vad", str(vad), "-a", str(audio), "--backend", backend, "--srt"]
    if max_seg_ms > 0:
        command.extend(["--vad-maxseg", str(max_seg_ms)])
    return subprocess.run(command, capture_output=True, text=True, encoding="utf-8", errors="replace")


def result_error(result: subprocess.CompletedProcess[str], empty_message: str) -> str:
    if result.returncode != 0:
        detail = (result.stderr or result.stdout).strip()
        return detail or f"process exited with code {result.returncode}"
    return empty_message


def run_inference(cpu_runtime: Path, vulkan_runtime: Path, gpu_probe_runtime: Path, model: Path, vad: Path,
                  audio: Path, max_seg_ms: int, *, use_cpu: bool) -> tuple[str, str]:
    """Run the SenseVoice runtime with --srt. Returns (raw_srt, backend_label)."""
    for required in (cpu_runtime, model, vad):
        if not required.is_file():
            raise FileNotFoundError(f"Required dependency is missing: {required}")
    gpu_error: str | None = None
    if not use_cpu:
        gpu_available, probe_detail = probe_vulkan(gpu_probe_runtime)
        if gpu_available:
            gpu_result = run_backend(vulkan_runtime, "vulkan", model, vad, audio, max_seg_ms)
            srt = gpu_result.stdout.strip() if gpu_result.returncode == 0 else ""
            if srt:
                return srt, "vulkan"
            gpu_error = result_error(gpu_result, "GPU returned no subtitles")
        else:
            gpu_error = f"Vulkan device probe failed: {probe_detail}"
    cpu_result = run_backend(cpu_runtime, "cpu", model, vad, audio, max_seg_ms)
    srt = cpu_result.stdout.strip() if cpu_result.returncode == 0 else ""
    if srt:
        return srt, "cpu"
    cpu_error = result_error(cpu_result, "CPU returned no subtitles")
    if gpu_error is not None:
        raise RuntimeError(f"SenseVoice inference failed (GPU: {gpu_error}; CPU: {cpu_error})")
    raise RuntimeError(f"SenseVoice CPU inference failed: {cpu_error}")


def parse_srt(raw_srt: str) -> list[tuple[str, str, str]]:
    """Parse SRT blocks into (start, end, text) tuples, ignoring malformed blocks."""
    entries: list[tuple[str, str, str]] = []
    for block in re.split(r"\r?\n\s*\r?\n", raw_srt.strip()):
        lines = [line.strip() for line in block.splitlines() if line.strip()]
        time_index = next((i for i, line in enumerate(lines) if SRT_TIME_RE.search(line)), -1)
        if time_index < 0:
            continue
        match = SRT_TIME_RE.search(lines[time_index])
        assert match is not None
        text = " ".join(lines[time_index + 1:]).strip()
        entries.append((match.group(1), match.group(2), text))
    return entries


def render_srt(entries: list[tuple[str, str, str]]) -> str:
    """Render entries as numbered SRT blocks."""
    return "\n\n".join(f"{index}\n{start} --> {end}\n{text}" for index, (start, end, text) in enumerate(entries, 1))


def build_srt(entries: list[tuple[str, str, str]]) -> str:
    """Renumber entries and drop ones whose text has no letters or digits (music noise only)."""
    return render_srt([entry for entry in entries if WORD_RE.search(entry[2])])


def srt_time_to_ms(value: str) -> int:
    hours, minutes, rest = value.split(":")
    seconds, milliseconds = rest.split(",")
    return ((int(hours) * 60 + int(minutes)) * 60 + int(seconds)) * 1000 + int(milliseconds)


def format_srt_time(milliseconds: int) -> str:
    milliseconds = max(0, int(milliseconds))
    hours, remainder = divmod(milliseconds, 3_600_000)
    minutes, remainder = divmod(remainder, 60_000)
    seconds, millis = divmod(remainder, 1000)
    return f"{hours:02d}:{minutes:02d}:{seconds:02d},{millis:03d}"


def parse_lyrics_file(path: Path) -> list[str]:
    """Read lyric lines from a .txt (one line per lyric) or .md with a '## lyrics' section."""
    if path.suffix.lower() not in LYRICS_EXTENSIONS:
        raise ValueError(f"Unsupported lyrics file type (expected .txt or .md): {path}")
    lines = path.read_text(encoding="utf-8-sig").splitlines()
    start_index = 0
    if path.suffix.lower() in {".md", ".markdown"}:
        for index, line in enumerate(lines):
            if LYRICS_HEADING_RE.match(line.strip()):
                start_index = index + 1
                break
    lyrics: list[str] = []
    for line in lines[start_index:]:
        stripped = line.strip()
        if not stripped or stripped.startswith(("#", "|", ">", "```")):
            continue
        if stripped in {"---", "***"} or LYRICS_SUBTITLE_RE.match(stripped):
            continue
        if stripped.startswith("[") and stripped.endswith("]"):
            continue
        if not WORD_RE.search(stripped):
            continue
        lyrics.append(stripped)
    return lyrics


def normalize_text(text: str) -> str:
    """Keep only letters, digits, and CJK characters so ASR errors and spacing do not block matching."""
    return "".join(ch for ch in text.lower() if ch.isalnum())


def build_char_timeline(asr_entries: list[tuple[str, str, str]]) -> tuple[str, list[tuple[int, int]]]:
    """Expand recognized segments into a normalized character stream with interpolated char times."""
    chars: list[str] = []
    spans: list[tuple[int, int]] = []
    for start, end, text in asr_entries:
        normalized = normalize_text(text)
        if not normalized:
            continue
        start_ms = srt_time_to_ms(start)
        end_ms = max(start_ms + 1, srt_time_to_ms(end))
        count = len(normalized)
        for index, char in enumerate(normalized):
            chars.append(char)
            spans.append((start_ms + (end_ms - start_ms) * index // count,
                          start_ms + (end_ms - start_ms) * (index + 1) // count))
    return "".join(chars), spans


def distribute_unknown(weights: list[int], start_ms: int, end_ms: int) -> list[tuple[int, int]]:
    """Split a time range across consecutive unanchored lines proportional to their text length."""
    total = sum(weights) or 1
    step = max(0, end_ms - start_ms)
    result: list[tuple[int, int]] = []
    position = start_ms
    for weight in weights:
        next_position = position + step * weight // total
        result.append((position, next_position))
        position = next_position
    return result


def global_align_char_pairs(a: str, b: str) -> list[tuple[int, int]]:
    """Needleman-Wunsch character alignment. Returns matching (a_index, b_index) pairs in order."""
    match_score, mismatch_score, gap_score = 3, -2, -2
    rows = [[gap_score * j for j in range(len(b) + 1)]]
    for i in range(1, len(a) + 1):
        previous = rows[i - 1]
        current = [gap_score * i] + [0] * len(b)
        char = a[i - 1]
        for j in range(1, len(b) + 1):
            diagonal = previous[j - 1] + (match_score if char == b[j - 1] else mismatch_score)
            up = previous[j] + gap_score
            left = current[j - 1] + gap_score
            current[j] = max(diagonal, up, left)
        rows.append(current)
    pairs: list[tuple[int, int]] = []
    i, j = len(a), len(b)
    while i > 0 or j > 0:
        if i > 0 and j > 0:
            step = match_score if a[i - 1] == b[j - 1] else mismatch_score
            if rows[i][j] == rows[i - 1][j - 1] + step:
                if a[i - 1] == b[j - 1]:
                    pairs.append((i - 1, j - 1))
                i -= 1
                j -= 1
                continue
        if i > 0 and rows[i][j] == rows[i - 1][j] + gap_score:
            i -= 1
        else:
            j -= 1
    pairs.reverse()
    return pairs


def align_lyrics(lyric_lines: list[str], asr_entries: list[tuple[str, str, str]]) -> list[tuple[int, int]]:
    """Align lyric lines to recognized characters. Returns one (start_ms, end_ms) span per lyric line."""
    asr_text, spans = build_char_timeline(asr_entries)
    if not asr_text or not spans:
        raise RuntimeError("recognition produced no usable text to align lyrics against")

    normalized_lines = [normalize_text(line) for line in lyric_lines]
    offsets: list[int] = []
    owner: list[int] = []
    for line_index, normalized in enumerate(normalized_lines):
        offsets.append(len(owner))
        owner.extend([line_index] * len(normalized))
    query = "".join(normalized_lines)

    hits_by_line: dict[int, list[tuple[int, int]]] = {}
    for query_index, asr_index in global_align_char_pairs(query, asr_text):
        hits_by_line.setdefault(owner[query_index], []).append((query_index, asr_index))

    # Only confidently matched lines anchor the timeline; sparse matches drift too easily.
    matched_lines: dict[int, list[tuple[int, int]]] = {}
    paces: list[float] = []
    for line_index, normalized in enumerate(normalized_lines):
        hits = hits_by_line.get(line_index, [])
        required = max(3, math.ceil(len(normalized) * ANCHOR_MIN_RATIO))
        if len(hits) < required:
            continue
        first_query, first_asr = hits[0]
        last_query, last_asr = hits[-1]
        start_ms, end_ms = spans[first_asr][0], spans[last_asr][1]
        covered = max(1, last_query - first_query + 1)
        paces.append(max(1.0, (end_ms - start_ms) / covered))
        matched_lines[line_index] = hits
    if not matched_lines:
        raise RuntimeError("none of the lyric lines could be matched in the audio")

    paces.sort()
    default_pace = paces[len(paces) // 2] if paces else DEFAULT_CHAR_MS
    default_pace = min(max(default_pace, MIN_CHAR_MS), MAX_CHAR_MS)
    max_line_span = int(default_pace * MAX_LINE_STRETCH)

    estimates: list[tuple[int, int] | None] = [None] * len(lyric_lines)
    for line_index, hits in matched_lines.items():
        normalized = normalized_lines[line_index]
        line_offset = offsets[line_index]
        first_time = spans[hits[0][1]][0]
        plausible_end = first_time + len(normalized) * max_line_span
        hits = [hit for hit in hits if spans[hit[1]][0] <= plausible_end]
        start_ms, end_ms = spans[hits[0][1]][0], spans[hits[-1][1]][1]
        prefix_chars = hits[0][0] - line_offset
        suffix_chars = len(normalized) - (hits[-1][0] - line_offset + 1)
        line_start = max(0, int(start_ms - prefix_chars * default_pace))
        line_end = int(end_ms + suffix_chars * default_pace)
        line_end = min(line_end, line_start + len(normalized) * max_line_span + MIN_LINE_MS)
        estimates[line_index] = (line_start, line_end)

    ordered_known = sorted(matched_lines)
    audio_start, audio_end = spans[0][0], spans[-1][1]

    def weights_of(indices: range) -> list[int]:
        return [max(1, len(normalized_lines[index])) for index in indices]

    first_known = ordered_known[0]
    if first_known > 0:
        filled = distribute_unknown(weights_of(range(first_known)), audio_start, estimates[first_known][0])
        for index, estimate in enumerate(filled):
            estimates[index] = estimate
    for left, right in zip(ordered_known, ordered_known[1:]):
        if right - left > 1:
            left_end = estimates[left][1]
            right_start = max(left_end, estimates[right][0])
            filled = distribute_unknown(weights_of(range(left + 1, right)), left_end, right_start)
            for offset, estimate in enumerate(filled):
                estimates[left + 1 + offset] = estimate
    last_known = ordered_known[-1]
    if last_known < len(lyric_lines) - 1:
        trailing = range(last_known + 1, len(lyric_lines))
        weights = weights_of(trailing)
        trailing_end = min(audio_end, estimates[last_known][1] + int(sum(weights) * default_pace))
        trailing_end = max(estimates[last_known][1], trailing_end)
        filled = distribute_unknown(weights, estimates[last_known][1], trailing_end)
        for offset, estimate in enumerate(filled):
            estimates[last_known + 1 + offset] = estimate

    resolved: list[list[int]] = []
    previous_end = 0
    for estimate, normalized in zip(estimates, normalized_lines):
        assert estimate is not None
        minimum = max(MIN_LINE_MS, len(normalized) * MIN_CHAR_MS)
        start_ms = max(int(estimate[0]), previous_end)
        end_ms = max(int(estimate[1]), start_ms + minimum)
        resolved.append([start_ms, end_ms])
        previous_end = end_ms
    for index in range(len(resolved) - 1):
        next_start = resolved[index + 1][0]
        if resolved[index][1] > next_start:
            resolved[index][1] = max(resolved[index][0] + 1, next_start)
        if next_start - resolved[index][1] <= LINE_GAP_FILL_MS:
            resolved[index][1] = max(resolved[index][1], next_start)
    return [(start_ms, end_ms) for start_ms, end_ms in resolved]


def main(argv: list[str] | None = None) -> int:
    configure_utf8_stdio()
    args = parse_args(argv)
    root = find_repo_root(Path(__file__).parent)
    if root is None:
        print("Could not find .dependency/manifest.json by walking up from this script.", file=sys.stderr)
        return 1
    audio_path = resolve_audio_file(args.audio)
    if audio_path is None:
        return 1
    out_path = resolve_output_path(args.output, audio_path, DEFAULT_OUTPUT_SUBDIR, audio_path.with_suffix(".srt").name)

    lyric_lines: list[str] = []
    if args.lyrics:
        lyrics_path = Path(args.lyrics).expanduser()
        if not lyrics_path.is_file():
            print(f"Lyrics file not found: {args.lyrics}", file=sys.stderr)
            return 1
        try:
            lyric_lines = parse_lyrics_file(lyrics_path)
        except (OSError, UnicodeDecodeError, ValueError) as exc:
            print(f"Error: {exc}", file=sys.stderr)
            return 1
        if not lyric_lines:
            print(f"Error: no lyric lines found in {lyrics_path}", file=sys.stderr)
            return 1
        print(f"Lyrics: {lyrics_path} ({len(lyric_lines)} lines)", file=sys.stderr)

    max_seg_ms = args.max_seg_ms if args.max_seg_ms > 0 else (ALIGN_MAX_SEG_MS if lyric_lines else 0)
    print(f"Audio:  {audio_path}", file=sys.stderr)
    print(f"Output: {out_path}", file=sys.stderr)
    cpu_runtime, vulkan_runtime, gpu_probe_runtime, model, vad = manifest_paths(root)
    try:
        with tempfile.TemporaryDirectory() as tmpdir:
            wav_path = prepare_pcm16_wav(audio_path, Path(tmpdir))
            raw_srt, backend = run_inference(
                cpu_runtime, vulkan_runtime, gpu_probe_runtime, model, vad, wav_path, max_seg_ms,
                use_cpu=args.cpu,
            )
    except (FileNotFoundError, OSError, RuntimeError) as exc:
        print(f"Error: {exc}", file=sys.stderr)
        return 1

    entries = parse_srt(raw_srt)
    if lyric_lines:
        try:
            timed = align_lyrics(lyric_lines, entries)
        except RuntimeError as exc:
            print(f"Error: {exc}", file=sys.stderr)
            return 1
        srt = render_srt([(format_srt_time(start_ms), format_srt_time(end_ms), text)
                          for (start_ms, end_ms), text in zip(timed, lyric_lines)])
    else:
        srt = build_srt(entries)
    if not srt:
        print("Error: no speech-like segments were detected in the audio", file=sys.stderr)
        return 1

    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(srt + "\n", encoding="utf-8")
    print(f"Backend: {backend}", file=sys.stderr)
    print(f"Segments: {len(srt.split('\n\n'))}", file=sys.stderr)
    print(f"Done. wrote {out_path}", file=sys.stderr)
    print(srt)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
