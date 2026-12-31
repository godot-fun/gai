"""Download a video through GAI Web and mux separate tracks into MP4.

Run through default python from .dependency/manifest.json. Never use host python/py.

Usage
-----
    .dependency/python/python.exe .agents/skills/video-download/scripts/download.py --url "https://www.bilibili.com/video/BV1234567890" -o videos/
"""

import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

from common.cli_tools import resolve_ffmpeg
from common.output_utils import configure_utf8_stdio, resolve_output_path


def server_url() -> str:
    web = Path(__file__).resolve().parents[4] / "web"
    settings = {"HOST": "127.0.0.1", "PORT": "3000"}
    for file in (web / ".env.example", web / ".env"):
        if file.is_file():
            for line in file.read_text(encoding="utf-8-sig").splitlines():
                key, _, value = line.partition("=")
                if key.strip() in settings and value.strip():
                    settings[key.strip()] = value.strip().strip("\"'")
    host = settings["HOST"]
    if host in ("0.0.0.0", "::"):
        host = "127.0.0.1"
    return f"http://{host}:{int(settings['PORT'])}"


def post(base: str, endpoint: str, payload: dict) -> dict:
    request = urllib.request.Request(base + endpoint, data=json.dumps(payload).encode(),
                                     headers={"Content-Type": "application/json"})
    try:
        with urllib.request.build_opener(urllib.request.ProxyHandler({})).open(request, timeout=65) as response:
            body = json.load(response)
    except urllib.error.HTTPError as exc:
        body = json.load(exc)
        if not isinstance(body, dict) or not body.get("error"):
            raise
    except urllib.error.URLError as exc:
        raise RuntimeError(f"Cannot reach GAI Web at {base}. Check that the service is running.") from exc
    if not isinstance(body, dict):
        raise RuntimeError("Invalid response from GAI Web")
    if body.get("error"):
        error = body["error"]
        raise RuntimeError(f"{error.get('code', 'ERROR')} {error.get('message', '')}")
    return body


def download(url: str, directory: Path) -> dict:
    base = server_url()
    job = post(base, "/video/download", {"url": url, "outputDir": str(directory)})
    task_id = job["taskId"]
    print(f"Task {task_id}", file=sys.stderr, flush=True)
    deadline = time.monotonic() + 7200
    previous = None
    while time.monotonic() < deadline:
        result = post(base, "/video/download/status", {"taskId": task_id})
        if result["taskId"] != task_id:
            raise RuntimeError("Unexpected task ID")
        status = result["status"]
        if status == "completed":
            return result
        if status not in ("pending", "parsing", "downloading"):
            raise RuntimeError(f"Unexpected task status {status}")
        progress = f"{status} {int(result['progress'])}%" if "progress" in result else status
        if progress != previous:
            print(progress, file=sys.stderr, flush=True)
            previous = progress
        time.sleep(2)
    raise RuntimeError(f"Stopped polling after two hours. Task {task_id} may still be running.")


def local_file(value: str, directory: Path) -> Path:
    path = Path(value).resolve(strict=True)
    if path.parent != directory or not path.is_file() or not path.stat().st_size:
        raise RuntimeError("Invalid media file in download response")
    return path


def prepare_mp4(video: Path, audio: Path | None) -> Path:
    if not audio and video.suffix.lower() == ".mp4":
        return video
    output = video.parent / "merged.mp4"
    args = [str(resolve_ffmpeg(Path(__file__))), "-nostdin", "-v", "error", "-n", "-i", str(video)]
    if audio:
        args.extend(["-i", str(audio), "-map", "0:v:0", "-map", "1:a:0"])
    else:
        args.extend(["-map", "0:v:0", "-map", "0:a?"])
    subprocess.run([*args, "-c", "copy", "-movflags", "+faststart", str(output)], check=True)
    return local_file(str(output), video.parent)


def run(url: str, output: str) -> Path:
    target = resolve_output_path(output, Path.cwd() / "video", "video-download", "video.mp4").absolute()
    if target.suffix.lower() != ".mp4":
        raise ValueError("Use an output directory or a .mp4 file")
    target.parent.mkdir(parents=True, exist_ok=True)
    folder = Path(tempfile.mkdtemp(prefix=".download-", dir=target.parent)).resolve()
    try:
        result = download(url, folder)
        video = local_file(result["videoPath"], folder)
        audio = local_file(result["audioPath"], folder) if result.get("audioPath") else None
        source = prepare_mp4(video, audio)
        if not output or Path(output).expanduser().is_dir():
            title = re.sub(r'[<>:"/\\|?*\x00-\x1f]', "_", result.get("title") or "")[:100].strip(" .")
            if not title or (os.name == "nt" and os.path.isreserved(title)):
                title = "video"
            target = target.with_name(title + ".mp4")
        # Publish without overwriting another concurrent download.
        candidate = target
        index = 0
        while True:
            try:
                os.link(source, candidate)
                break
            except FileExistsError:
                index += 1
                candidate = target.with_stem(f"{target.stem} ({index})")
        for file in {video, audio, source}:
            if file:
                file.unlink()
        return candidate
    finally:
        try:
            folder.rmdir()
        except OSError:
            print(f"Download workspace retained at {folder}", file=sys.stderr)


if __name__ == "__main__":
    configure_utf8_stdio()
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--url", required=True)
    parser.add_argument("-o", "--output", default="", help="Output MP4 or directory (default: ./video-download/)")
    args = parser.parse_args()
    try:
        print(run(args.url, args.output))
    except (OSError, RuntimeError, ValueError, KeyError, subprocess.CalledProcessError) as error:
        sys.exit(f"Download failed: {error}")
