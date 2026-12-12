#!/usr/bin/env python3
"""
Batch-synthesize storyboard VO (Chinese + English) with IndexTTS2.

Not default python. Run through the index-tts manifest bin
(Python 3.11 venv at .dependency/index-tts/.venv/).
Never use default python or host python/py.

Loads the model once, then writes <Language>/<shot-id>.wav
under <storyboard-dir>/<voice-stem>/. Each WAV is padded in place (default 0.4 s
leading/trailing silence) via pad.py unless --no-pad.

Usage
-----
    .dependency/index-tts/.venv/Scripts/python.exe .agents/skills/storyboard-to-video/scripts/synthesize.py --storyboard path/to/Storyboard_Chinese.yaml --voice path/to/ref.wav --fp16 --report
    .dependency/index-tts/.venv/Scripts/python.exe .agents/skills/storyboard-to-video/scripts/synthesize.py --storyboard path/to/Storyboard_Chinese.yaml --voice path/to/ref.wav --fp16 --limit 1
"""

from __future__ import annotations

import argparse
import importlib.util
import sys
from dataclasses import dataclass
from pathlib import Path
from types import SimpleNamespace

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

from common.output_utils import configure_utf8_stdio  # noqa: E402

TOOL_NAME = "index-tts"
SCRIPT_DIR = Path(__file__).resolve().parent


def load_module(name: str, path: Path):
    spec = importlib.util.spec_from_file_location(name, path)
    if spec is None or spec.loader is None:
        raise ImportError(f"Cannot load module from {path}")
    mod = importlib.util.module_from_spec(spec)
    sys.modules[name] = mod
    spec.loader.exec_module(mod)
    return mod


def load_tts_helpers(repo_root: Path):
    tts_path = repo_root / ".agents" / "skills" / "ai-text-to-speech" / "scripts" / "tts.py"
    if not tts_path.is_file():
        print(f"ai-text-to-speech tts.py not found: {tts_path}", file=sys.stderr)
        sys.exit(1)
    return load_module("ai_tts_single", tts_path)


def load_duration_report():
    return load_module("duration_report", SCRIPT_DIR / "duration_report.py")


def load_write_subtitles():
    return load_module("write_subtitles", SCRIPT_DIR / "write_subtitles.py")


def load_pad():
    pad_path = SCRIPT_DIR / "pad.py"
    if not pad_path.is_file():
        print(f"storyboard-to-video pad.py not found: {pad_path}", file=sys.stderr)
        sys.exit(1)
    return load_module("storyboard_to_video_pad", pad_path)


@dataclass
class Job:
    shot_id: str
    lang: str  # "zh" | "en"
    text: str
    voice: Path
    output: Path
    emotion: str
    weight: float


def build_jobs(data: dict, audio_dir: Path, voice: Path) -> list[Job]:
    language = data["language"]
    return [
        Job(shot["id"], language, shot["text"], voice,
            audio_dir / language / f"{shot['id']}.wav", shot["emotion"], shot["weight"])
        for shot in data["shots"]
    ]


def parse_emotion_args(args: argparse.Namespace, job: Job) -> SimpleNamespace:
    from parse_storyboard import EMOTIONS

    vector = args.emotion_vector
    if not (args.emotion_audio or vector or args.emotion_text or args.emotion_from_text):
        if job.emotion not in EMOTIONS:
            raise ValueError(f"Unknown emotion: {job.emotion}")
        vector = ",".join("1" if name == job.emotion else "0" for name in EMOTIONS)
    weight = args.emotion_weight
    if weight is None:
        weight = job.weight
    return SimpleNamespace(
        emotion_audio=args.emotion_audio,
        emotion_vector=vector,
        emotion_text=args.emotion_text,
        emotion_from_text=args.emotion_from_text,
        emotion_weight=weight,
        random=args.random,
        verbose=args.verbose,
    )


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Batch storyboard TTS (Chinese/English) with one model load.",
    )
    parser.add_argument("--storyboard", required=True, type=Path)
    parser.add_argument("--voice", required=True, type=Path)
    parser.add_argument("--audio-dir", help="Output root (default: <storyboard-dir>/<voice-stem>/)")
    parser.add_argument(
        "--limit",
        type=int,
        default=0,
        help="Only process the first N jobs (0 = all; use 1 for a trial line)",
    )
    parser.add_argument(
        "--force",
        action="store_true",
        help="Overwrite existing WAV files",
    )
    parser.add_argument(
        "--report",
        action="store_true",
        help="Write speech-timeline_<Language>.md and language SRT subtitles after synthesis",
    )
    parser.add_argument(
        "--report-out",
        help="Timeline path (default: <audio-dir>/speech-timeline_<Language>.md)",
    )
    parser.add_argument(
        "--no-subtitles",
        action="store_true",
        help="With --report, skip Chinese.srt / English.srt",
    )
    parser.add_argument(
        "--write-text",
        action="store_true",
        help="Also save line text under <audio-dir>/_text/ (debug)",
    )
    parser.add_argument(
        "--no-pad",
        action="store_true",
        help="Skip in-place edge silence padding after synthesis",
    )
    parser.add_argument(
        "--pad-duration",
        type=float,
        default=0.4,
        help="Target leading/trailing silence in seconds (default: 0.4)",
    )
    parser.add_argument(
        "--pad-threshold",
        type=float,
        default=-50.0,
        help="Silence threshold in dB for padding (default: -50)",
    )
    parser.add_argument(
        "--model-dir",
        default=None,
        help="IndexTTS-2 checkpoints dir (default: <index-tts>/checkpoints)",
    )
    parser.add_argument("--fp16", action="store_true", help="FP16 inference")
    parser.add_argument("--device", default=None, help="cpu, cuda, cuda:0, mps, …")
    parser.add_argument("--emotion-audio", help="Emotion reference audio")
    parser.add_argument("--emotion-text", help="Natural-language emotion description")
    parser.add_argument(
        "--emotion-from-text",
        action="store_true",
        help="Infer emotion from synthesis text",
    )
    parser.add_argument("--emotion-vector", help="8-float emotion vector")
    parser.add_argument(
        "--emotion-weight",
        type=float,
        default=None,
        help="Override shot weight in [0, 1]",
    )
    parser.add_argument(
        "--random",
        action="store_true",
        help="Stochastic sampling (may reduce clone fidelity)",
    )
    parser.add_argument("--verbose", action="store_true")
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    configure_utf8_stdio()
    args = parse_args(argv)

    if args.emotion_weight is not None and not (0.0 <= args.emotion_weight <= 1.0):
        print("--emotion-weight must be between 0.0 and 1.0", file=sys.stderr)
        return 1

    # Find repo root without tts helpers first
    repo_root = None
    for parent in [SCRIPT_DIR, *SCRIPT_DIR.parents]:
        if (parent / ".dependency" / "manifest.json").is_file():
            repo_root = parent
            break
    if repo_root is None:
        print(
            "Could not find repo root (.dependency/manifest.json).",
            file=sys.stderr,
        )
        return 1

    tts_lib = load_tts_helpers(repo_root)
    # Validate index-tts is registered
    python_bin = tts_lib.resolve_tool_bin(repo_root, TOOL_NAME)
    index_tts_root = tts_lib.resolve_index_tts_root(repo_root, python_bin)

    from parse_storyboard import load_storyboard

    storyboard_path = args.storyboard.expanduser()
    data = load_storyboard(storyboard_path)
    voice = args.voice.expanduser()
    if not voice.is_file():
        raise SystemExit(f"Voice not found: {voice}")
    audio_dir = Path(args.audio_dir).expanduser() if args.audio_dir else storyboard_path.parent / voice.stem
    (audio_dir / data["language"]).mkdir(parents=True, exist_ok=True)
    jobs = build_jobs(data, audio_dir, voice)

    pad_mod = None
    ffmpeg = None
    ffprobe = None
    if not args.no_pad:
        if args.pad_duration <= 0:
            print("--pad-duration must be greater than 0.", file=sys.stderr)
            return 1
        pad_mod = load_pad()
        ffmpeg = pad_mod.resolve_ffmpeg()
        ffprobe = pad_mod.resolve_ffprobe(ffmpeg)
        print(
            f"Pad:     {args.pad_duration} s each edge "
            f"(threshold {args.pad_threshold} dB)"
        )

    pending: list[Job] = []
    skipped_jobs: list[Job] = []
    for job in jobs:
        if job.output.is_file() and not args.force:
            skipped_jobs.append(job)
            print(f"[skip exists] {job.lang} {job.shot_id} -> {job.output.name}")
            continue
        pending.append(job)
    skipped = len(skipped_jobs)

    if args.limit and args.limit > 0:
        pending = pending[: args.limit]
        print(f"Limit: processing {len(pending)} job(s)")

    pad_failed: list[str] = []
    if pad_mod is not None and skipped_jobs:
        print(f"Padding {len(skipped_jobs)} existing WAV(s)…")
        for job in skipped_jobs:
            if not apply_padding(
                pad_mod,
                ffmpeg,
                ffprobe,
                job,
                args.pad_duration,
                args.pad_threshold,
            ):
                pad_failed.append(f"{job.shot_id}.{job.lang}")

    if not pending:
        print(f"Nothing to synthesize (skipped={skipped}, total={len(jobs)}).")
        if args.report:
            report_rc = write_report(args, data, audio_dir)
            return 1 if pad_failed else report_rc
        return 1 if pad_failed else 0

    model_dir = (
        Path(args.model_dir).expanduser()
        if args.model_dir
        else (index_tts_root / "checkpoints")
    )
    cfg_path = model_dir / "config.yaml"
    if not cfg_path.is_file():
        print(
            f"Missing model config: {cfg_path}. "
            "Download IndexTTS-2 checkpoints (see ai-text-to-speech Setup).",
            file=sys.stderr,
        )
        return 1

    if str(index_tts_root) not in sys.path:
        sys.path.insert(0, str(index_tts_root))

    try:
        from indextts.infer_v2 import IndexTTS2
    except ImportError as exc:
        print(
            f"Failed to import IndexTTS2 from {index_tts_root}: {exc}\n"
            "Run this script with the index-tts interpreter, after uv sync.",
            file=sys.stderr,
        )
        return 1

    init_kwargs: dict = {
        "cfg_path": str(cfg_path),
        "model_dir": str(model_dir),
        "use_fp16": bool(args.fp16),
        "use_cuda_kernel": False,
        "use_deepspeed": False,
    }
    if args.device:
        init_kwargs["device"] = args.device

    print(f"Model:   {model_dir}")
    print(f"Audio:   {audio_dir}")
    print(f"Jobs:    {len(pending)} pending / {len(jobs)} total / {skipped} skipped")
    print("Loading IndexTTS2 once…")

    try:
        try:
            tts = IndexTTS2(**init_kwargs)
        except TypeError:
            init_kwargs.pop("device", None)
            tts = IndexTTS2(**init_kwargs)
    except Exception as exc:
        print(f"Failed to load IndexTTS2: {exc}", file=sys.stderr)
        return 1

    text_dir = audio_dir / "_text"
    if args.write_text:
        text_dir.mkdir(parents=True, exist_ok=True)

    failed: list[str] = []
    ok = 0
    for i, job in enumerate(pending, 1):
        label = f"{job.shot_id}.{job.lang}"
        print(f"\n=== [{i}/{len(pending)}] {label} ===")
        print(f"Voice:  {job.voice}")
        print(f"Output: {job.output}")
        print(f"Text:   {job.text[:80]}{'…' if len(job.text) > 80 else ''}")

        if args.write_text:
            (text_dir / f"{job.shot_id}.{job.lang}.txt").write_text(
                job.text,
                encoding="utf-8",
            )

        job.output.parent.mkdir(parents=True, exist_ok=True)
        try:
            emo_ns = parse_emotion_args(args, job)
            kwargs = tts_lib.build_infer_kwargs(emo_ns, job.text, job.voice, job.output)
            tts.infer(**kwargs)
        except Exception as exc:
            print(f"FAILED {label}: {exc}", file=sys.stderr)
            failed.append(label)
            continue

        if not job.output.is_file():
            print(f"FAILED {label}: output missing after infer", file=sys.stderr)
            failed.append(label)
            continue

        print(f"Wrote {job.output}")
        if pad_mod is not None:
            if not apply_padding(
                pad_mod,
                ffmpeg,
                ffprobe,
                job,
                args.pad_duration,
                args.pad_threshold,
            ):
                pad_failed.append(label)
                failed.append(label)
                continue
        ok += 1

    print(f"\nDone. ok={ok} failed={len(failed)} skipped={skipped}")
    if failed:
        print(f"Failed jobs: {', '.join(failed)}", file=sys.stderr)
    if pad_failed:
        print(f"Failed padding: {', '.join(pad_failed)}", file=sys.stderr)

    report_rc = 0
    if args.report:
        report_rc = write_report(args, data, audio_dir)

    return 1 if failed or pad_failed else report_rc


def apply_padding(
    pad_mod,
    ffmpeg: Path,
    ffprobe: Path,
    job: Job,
    duration: float,
    threshold: float,
) -> bool:
    try:
        start_pad, end_pad = pad_mod.ensure_padded(
            job.output,
            duration=duration,
            threshold=threshold,
            ffmpeg=ffmpeg,
            ffprobe=ffprobe,
        )
    except Exception as exc:
        print(f"FAILED pad {job.shot_id}.{job.lang}: {exc}", file=sys.stderr)
        return False
    if start_pad > 0 or end_pad > 0:
        print(
            f"Padded {job.output.name} "
            f"start={start_pad:.3f}s end={end_pad:.3f}s"
        )
    else:
        print(f"Pad ok (enough silence) {job.output.name}")
    return True


def write_report(args: argparse.Namespace, data: dict, audio_dir: Path) -> int:
    report_mod = load_duration_report()
    default = audio_dir / f"speech-timeline_{data['language']}.md"
    output = Path(args.report_out).expanduser() if args.report_out else default
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(report_mod.build_report(data, audio_dir), encoding="utf-8")
    print(f"Wrote {output}")
    if not args.no_subtitles and not load_write_subtitles().write_subtitles(data, audio_dir):
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
