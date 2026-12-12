"""Prepare timed speech and mix a silent video using default python from .dependency/manifest.json.
Never use host python/py.

Usage
-----
.dependency/python/python.exe .agents/skills/storyboard-to-video/scripts/story.py prepare Storyboard_Chinese.yaml voice.wav
.dependency/python/python.exe .agents/skills/storyboard-to-video/scripts/story.py finish Storyboard_Chinese/timeline.json Storyboard_Chinese/video.mp4
"""
import argparse
import json
import shutil
import subprocess
import sys
import wave
from fractions import Fraction
from pathlib import Path

SKILLS = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(SKILLS))
sys.path.insert(0, str(SKILLS / "storyboard-lines/scripts"))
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
    emotion_args = []
    if row["emotion"] != "calm" and row["weight"] > 0:
        vector = ",".join(str(int(e == row["emotion"])) for e in EMOTIONS)
        # Keep full narrative weights in the timeline and use only 10% for speech.
        emotion_args = ["--emotion-vector", vector, "--emotion-weight", str(row["weight"] / 10)]
    run(MANIFEST["index-tts"]["bin"], SKILLS / "ai-text-to-speech/scripts/tts.py",
        "--voice", voice, "--text-file", script, *emotion_args, "--output", wav)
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


def check_video(video, duration):
    streams = json.loads(subprocess.check_output([PROBE, "-v", "error",
        "-show_streams", "-of", "json", video]))["streams"]
    v = next((s for s in streams if s["codec_type"] == "video" and not s["disposition"]["attached_pic"]), None)
    if v is None:
        raise ValueError(f"Missing video stream: {video}")
    if abs(float(v["duration"]) - duration) > 1 / float(Fraction(v["avg_frame_rate"])) + .000001:
        raise ValueError(f"Video differs from timeline by more than one frame: {video}")
    return [s for s in streams if s["codec_type"] == "audio"]


def finish(timeline, video):
    folder = timeline.parent
    duration = json.loads(timeline.read_text(encoding="utf8"))["total_duration"]
    if check_video(video, duration):
        raise ValueError("Expected a silent video without audio streams. Use video-remove-audio first.")
    score = folder / "score.wav"
    if not score.is_file() or score.is_symlink() or score.stat().st_nlink != 1:
        raise ValueError(f"Generate a new original score for this run at {score}")
    work = folder / "video-bgm"
    index = 1
    while work.exists():
        index += 1
        work = folder / f"video-bgm-{index}"
    work.mkdir()
    # video-bgm reads every track in its input directory. Isolate this run's score.
    tracks = work / "score"
    tracks.mkdir()
    shutil.copyfile(score, tracks / score.name)
    bed = work / "music.mp4"
    run(PYTHON, SKILLS / "video-bgm/scripts/add_bgm.py", "--video", video,
        "--audio", tracks, "-o", bed)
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
    args = parser.parse_args()
    if args.stage == "prepare":
        prepare(args.source, args.voice)
    else:
        finish(args.timeline, args.video)
