"""Prepare timed speech and mix a silent video using default python from .dependency/manifest.json.
Never use host python/py.

Usage
-----
.dependency/python/python.exe .agents/skills/storyboard-to-video/scripts/story.py prepare Storyboard_Chinese.yaml voice.wav
.dependency/python/python.exe .agents/skills/storyboard-to-video/scripts/story.py finish Storyboard_Chinese/timeline.json Storyboard_Chinese/video.mp4 --bgm theme.wav
"""
import argparse
import json
import shutil
import subprocess
import sys
import wave
from fractions import Fraction
from pathlib import Path

import numpy as np

SKILLS = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(SKILLS))
sys.path.insert(0, str(SKILLS / "storyboard-lines/scripts"))
from common.audio_utils import AUDIO_EXTENSIONS
from common.cli_tools import resolve_ffmpeg, resolve_ffprobe
from validate_storyboard import EMOTIONS, load_storyboard

MANIFEST = json.loads(Path(".dependency/manifest.json").read_text(encoding="utf8"))
PYTHON = MANIFEST["python"]["bin"]
FF = resolve_ffmpeg(Path(__file__))
PROBE = resolve_ffprobe(FF)


def run(*args):
    subprocess.run(args, check=True)


def speech(row, voice, folder):
    wav = folder / (row["id"] + ".wav")
    script = wav.with_suffix(".txt")
    script.write_text(row["text"], encoding="utf8")
    vector = ",".join(str(int(e == row["emotion"])) for e in EMOTIONS)
    run(MANIFEST["index-tts"]["bin"], SKILLS / "ai-text-to-speech/scripts/tts.py",
        "--voice", voice, "--text-file", script, "--emotion-vector", vector,
        "--emotion-weight", str(row["weight"]), "--output", wav)
    run(PYTHON, SKILLS / "audio-trim/scripts/trim.py", "--audio", wav)
    trimmed = folder / "audio-trim" / wav.name
    run(PYTHON, SKILLS / "audio-pad/scripts/pad.py", "--audio", trimmed, "-p", "0.25")
    return trimmed.parent / "audio-pad" / wav.name


def create_run_folder(source):
    project = source.with_suffix("")
    project.mkdir(exist_ok=True)
    if not any(project.iterdir()):
        return project
    index = 2
    while (project / f"run-{index}").exists():
        index += 1
    folder = project / f"run-{index}"
    folder.mkdir()
    return folder


def prepare(source, voice):
    data = load_storyboard(source)
    if not voice.is_file():
        raise FileNotFoundError(voice)
    folder = create_run_folder(source)
    raw = folder / "ai-text-to-speech"
    raw.mkdir()
    cursor = 0
    with wave.open(str(folder / "voice.wav"), "wb") as out:
        for row in data["shots"]:
            path = speech(row, voice, raw)
            with wave.open(str(path)) as clip:
                params = clip.getparams()[:3]
                if cursor == 0:
                    fmt = params
                    rate = fmt[2]
                    out.setparams(clip.getparams())
                count = clip.getnframes()
                pcm = clip.readframes(count)
                if params != fmt or len(pcm) != count * fmt[0] * fmt[1] or count <= rate / 2 or not any(pcm):
                    raise ValueError(f"Invalid or inconsistent padded speech: {path}")
                out.writeframesraw(pcm)
            end = cursor + count
            row.update(id=int(row["id"]), audio=path.relative_to(folder).as_posix(),
                       start=cursor/rate, end=end/rate, duration=count/rate,
                       speech_start=cursor/rate + .25, speech_end=end/rate - .25)
            cursor = end
    data.update(sample_rate=rate, samples=cursor, total_duration=cursor/rate)
    timeline = folder / "timeline.json"
    timeline.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf8")
    print(timeline)


def music(folder):
    folder.mkdir()
    t = np.arange(48000) / 24000
    envelope = (1 - np.exp(-12*t)) * np.exp(-1.6*t) * np.minimum(1, (2-t)*10)
    with wave.open(str(folder / "bed.wav"), "wb") as out:
        out.setparams((1, 2, 24000, 0, "NONE", ""))
        for chord in [(48,55,64,71), (45,52,60,67), (41,48,57,64), (43,50,57,62)]:
            tones = sum(np.sin(2*np.pi*440*2**((n-69)/12)*t) for n in chord)
            out.writeframes((tones*envelope*6200).astype("<i2").tobytes())
    return folder


def music_directory(bgm, work):
    """Give video-bgm a folder containing only the selected music."""
    if bgm is None:
        return music(work / "score")
    if bgm.is_dir():
        return bgm
    if not bgm.is_file():
        raise FileNotFoundError(bgm)
    if bgm.suffix.lower() not in AUDIO_EXTENSIONS:
        raise ValueError(f"Unsupported music file: {bgm}")
    score = work / "score"
    score.mkdir()
    shutil.copyfile(bgm, score / bgm.name)
    return score


def check_video(video, duration):
    streams = json.loads(subprocess.check_output([PROBE, "-v", "error",
        "-show_streams", "-of", "json", video]))["streams"]
    v = next((s for s in streams if s["codec_type"] == "video" and not s["disposition"]["attached_pic"]), None)
    if v is None:
        raise ValueError(f"Missing video stream: {video}")
    if abs(float(v["duration"]) - duration) > 1 / float(Fraction(v["avg_frame_rate"])) + .000001:
        raise ValueError(f"Video differs from timeline by more than one frame: {video}")
    return [s for s in streams if s["codec_type"] == "audio"]


def finish(timeline, video, bgm):
    folder = timeline.parent
    duration = json.loads(timeline.read_text(encoding="utf8"))["total_duration"]
    if check_video(video, duration):
        raise ValueError("Expected a silent video without audio streams. Use video-remove-audio first.")
    work = folder / "video-bgm"
    index = 1
    while work.exists():
        index += 1
        work = folder / f"video-bgm-{index}"
    work.mkdir()
    bed = work / "music.mp4"
    run(PYTHON, SKILLS / "video-bgm/scripts/add_bgm.py", "--video", video,
        "--audio", music_directory(bgm, work), "-o", bed)
    final = work / "final.mp4"
    run(FF, "-v", "error", "-n", "-i", bed, "-i", folder / "voice.wav",
        "-filter_complex", "[1:a][0:a]amix=inputs=2:duration=first:normalize=0,alimiter=limit=0.95:level=0:latency=1[a]",
        "-map", "0:v:0", "-map", "[a]", "-c:v", "copy", "-c:a", "aac", "-b:a", "192k", final)
    audio = check_video(final, duration)
    if len(audio) != 1 or abs(float(audio[0]["duration"]) - duration) > .05:
        raise ValueError("Check final audio duration")
    print(final)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    commands = parser.add_subparsers(required=True, dest="stage")
    first = commands.add_parser("prepare")
    first.add_argument("source", type=Path)
    first.add_argument("voice", type=Path)
    last = commands.add_parser("finish")
    last.add_argument("timeline", type=Path)
    last.add_argument("video", type=Path, help="Silent MP4 matching the timeline duration")
    last.add_argument("--bgm", type=Path, help="Selected track or playlist folder. Omit for a fallback chord loop.")
    args = parser.parse_args()
    if args.stage == "prepare":
        prepare(args.source, args.voice)
    else:
        finish(args.timeline, args.video, args.bgm)
