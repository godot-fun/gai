#!/usr/bin/env python3
"""
Generate a complete vocal song from style tags and section-tagged lyrics with YuE2 (yue2.cpp server, 48 kHz stereo).

Run through default python from .dependency/manifest.json.
Never use host python/py.

Usage
-----
    .dependency/python/python.exe .agents/skills/ai-text-to-music/scripts/run_song.py doctor
    .dependency/python/python.exe .agents/skills/ai-text-to-music/scripts/run_song.py generate --style "English, warm piano pop, expressive female voice, 88 BPM" --lyrics "[Verse]\nNeon fades\n\n[Chorus]\nLet the day come"
    .dependency/python/python.exe .agents/skills/ai-text-to-music/scripts/run_song.py generate --style "English, pop" --lyrics "[Verse]\nhello" -o tmp/song --variations 2
    .dependency/python/python.exe .agents/skills/ai-text-to-music/scripts/run_song.py generate --style "English, pop" --lyrics "[Verse]\nhello" -o tmp/songs --count 10
    .dependency/python/python.exe .agents/skills/ai-text-to-music/scripts/run_song.py generate --style "English, pop" --lyrics songs/anthem/lyrics.txt --count 3
    .dependency/python/python.exe .agents/skills/ai-text-to-music/scripts/run_song.py stop
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import signal
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from email.parser import BytesHeaderParser
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

from common.dependency_utils import find_repo_root, resolve_tool_bin, resolve_tool_model_dir  # noqa: E402
from common.output_utils import configure_utf8_stdio, format_default_output_dir_help, resolve_output_dir  # noqa: E402


SKILL_NAME = "ai-text-to-music"
TOOL_NAME = "yue2-studio"
HOST = "127.0.0.1"
DEFAULT_PORT = 18099
DEFAULT_SEED = -1
DEFAULT_STEPS = 32
DEFAULT_COT = "full"
DEFAULT_OUTPUT_FORMAT = "mp3"
DEFAULT_MP3_BITRATE = 320
OUTPUT_FORMATS = ("mp3", "wav16", "wav24", "wav32")
# MPEG-1 Layer III bitrate index and sample-rate bits for YuE2's 48 kHz output.
MP3_HEADERS = {0x94: 128, 0xB4: 192, 0xD4: 256, 0xE4: 320}
MP3_BITRATES = tuple(MP3_HEADERS.values())
DEFAULT_VARIATIONS = 1
MAX_VARIATIONS = 9
DEFAULT_COUNT = 1
BACKBONE_FILE = "YuE2-3B-BF16.gguf"
VAE_FILE = "YuE2-Vae-F32.gguf"
HEALTH_TIMEOUT_S = 180.0
RESULT_TIMEOUT_S = 3600.0
POLL_INTERVAL_S = 3.0
PROGRESS_EVERY_S = 15.0
MULTIPART_BOUNDARY_FALLBACK = "yue2-batch-boundary"
PID_FILENAME = "yue-server.pid"
LOG_FILENAME = "yue-server.log"


def normalize_lyrics(text: str) -> str:
    """Normalize newlines and convert literal backslash-n sequences to real newlines."""
    value = text.replace("\r\n", "\n").replace("\r", "\n").replace("\\n", "\n")
    return value.strip("\n").strip()


def build_request(
    style: str,
    lyrics: str,
    variations: int = DEFAULT_VARIATIONS,
    *,
    seed: int = DEFAULT_SEED,
    steps: int = DEFAULT_STEPS,
    cot: str = DEFAULT_COT,
    output_format: str = DEFAULT_OUTPUT_FORMAT,
    mp3_bitrate: int | None = None,
) -> dict:
    """Build the Yue2Request payload sent to POST /synth."""
    style_value = style.strip()
    lyrics_value = normalize_lyrics(lyrics)
    if not style_value:
        raise ValueError("style must not be empty")
    if not lyrics_value:
        raise ValueError("lyrics must not be empty")
    if not isinstance(variations, int) or not 1 <= variations <= MAX_VARIATIONS:
        raise ValueError(f"variations must be an integer in 1..{MAX_VARIATIONS}")
    if output_format not in OUTPUT_FORMATS:
        raise ValueError(f"Unsupported audio format: {output_format}")
    if mp3_bitrate is not None:
        if output_format != "mp3":
            raise ValueError("--mp3-bitrate requires --output-format mp3")
        if mp3_bitrate not in MP3_BITRATES:
            raise ValueError(f"Unsupported MP3 bitrate: {mp3_bitrate}")
    request = {
        "style": style_value,
        "lyrics": lyrics_value,
        "cot": cot,
        "lm_seed": seed,
        "seed": seed,
        "lm_batch_size": 1,
        "synth_batch_size": variations,
        "steps": steps,
        "output_format": output_format,
    }
    if output_format == "mp3":
        request["mp3_bitrate"] = mp3_bitrate or DEFAULT_MP3_BITRATE
    return request


def read_lyrics_file(path: Path) -> str:
    """Read lyrics from a .txt or .md file; a `## lyrics` heading in Markdown selects that section."""
    text = path.read_text(encoding="utf-8-sig")
    if path.suffix.lower() == ".md":
        section: list[str] = []
        in_lyrics = False
        for line in text.splitlines():
            if line.lstrip().startswith("#"):
                in_lyrics = line.strip().lstrip("#").strip().lower() == "lyrics"
                continue
            if in_lyrics:
                section.append(line)
        if any(line.strip() for line in section):
            text = "\n".join(section)
    return normalize_lyrics(text)


def resolve_lyrics_input(value: str) -> tuple[str, Path] | None:
    """Return the lyrics and the default output root: a .txt/.md path is read, anything else is lyrics text.

    Returns None when the value looks like a lyrics file path that does not exist.
    """
    path = Path(value).expanduser()
    if path.is_file():
        resolved = path.resolve()
        return read_lyrics_file(resolved), resolved.parent
    if path.suffix.lower() in (".txt", ".md"):
        return None
    return value, Path.cwd()


def resolve_out_dir(output: str, input_root: Path) -> Path:
    """Resolve -o/--output to a concrete output directory (default: <input-root>/ai-text-to-music/)."""
    return resolve_output_dir(output, input_root, output_subdir=SKILL_NAME)


def check_output_available(out_dir: Path) -> None:
    """Refuse to overwrite an earlier take in the same directory."""
    if out_dir.exists() and any(path.suffix.lower() in {".wav", ".mp3"} for path in out_dir.glob("track*")):
        raise FileExistsError(
            f"Output already holds MP3 or WAV tracks: {out_dir}. Pass -o <new dir> to keep the earlier take."
        )


def plan_requests(
    style: str,
    lyrics: str,
    variations: int = DEFAULT_VARIATIONS,
    *,
    seed: int = DEFAULT_SEED,
    count: int = DEFAULT_COUNT,
    output_format: str = DEFAULT_OUTPUT_FORMAT,
    mp3_bitrate: int | None = None,
) -> list[dict]:
    """Build one request per song.

    An explicit seed gives song i the seed `seed + i`; a negative seed sends -1 so the engine draws a
    fresh random seed for every song.
    """
    if count < 1:
        raise ValueError("count must be a positive integer")
    template = build_request(style, lyrics, variations, output_format=output_format, mp3_bitrate=mp3_bitrate)
    seeds = range(seed, seed + count) if seed >= 0 else [-1] * count
    return [dict(template, seed=value, lm_seed=value) for value in seeds]


def server_url(port: int, path: str) -> str:
    """Build a local server URL."""
    return f"http://{HOST}:{port}{path}"


def http_request(url: str, payload: dict | None = None, timeout: float = 60.0) -> tuple[str, bytes]:
    """Send an optional JSON POST and return (content_type, body)."""
    data = None
    headers: dict[str, str] = {}
    if payload is not None:
        data = json.dumps(payload, ensure_ascii=False).encode("utf-8")
        headers["Content-Type"] = "application/json"
    request = urllib.request.Request(url, data=data, headers=headers)
    try:
        with urllib.request.urlopen(request, timeout=timeout) as response:
            return response.headers.get("Content-Type", ""), response.read()
    except urllib.error.HTTPError as exc:
        raise RuntimeError(f"HTTP {exc.code} from {url}: {http_error_text(exc)}") from exc


def http_error_text(exc: urllib.error.HTTPError) -> str:
    """Read the JSON error message of a failed HTTP call."""
    try:
        body = exc.read().decode("utf-8", "replace")
    except OSError:
        return str(exc)
    try:
        data = json.loads(body)
    except ValueError:
        return body or str(exc)
    if isinstance(data, dict):
        return str(data.get("error") or data)
    return body or str(exc)


def is_server_up(port: int) -> bool:
    """Return True when GET /health answers ok."""
    try:
        _, body = http_request(server_url(port, "/health"), timeout=5.0)
        return json.loads(body).get("status") == "ok"
    except (OSError, RuntimeError, ValueError, AttributeError):
        return False


def get_props(port: int) -> dict:
    """Read GET /props."""
    _, body = http_request(server_url(port, "/props"), timeout=30.0)
    return json.loads(body)


def runtime_dir() -> Path:
    """Directory holding the pid file and the engine log of this skill."""
    repo_root = find_repo_root(Path(__file__))
    if repo_root is None:
        raise FileNotFoundError("Repository root with .dependency/manifest.json not found")
    return repo_root / ".dependency" / TOOL_NAME / "run"


def read_pid() -> int | None:
    """Read the pid recorded for the server this skill started."""
    path = runtime_dir() / PID_FILENAME
    if not path.is_file():
        return None
    try:
        return int(path.read_text(encoding="utf-8").strip())
    except ValueError:
        return None


def backend_working_dir(engine_bin: Path) -> Path:
    """Pick the working directory that lets ggml find a compiled CUDA backend, else the engine directory.

    ggml_backend_load_all() scans the executable directory and the working directory. The studio packs
    the CUDA backend in cuda13/ and cuda12/ beside the executable, so running from there selects CUDA.
    """
    engine_dir = engine_bin.parent
    if os.name == "nt":
        driver_dll = Path(os.environ.get("SystemRoot", r"C:\Windows")) / "System32" / "nvcuda.dll"
        if not driver_dll.is_file():
            return engine_dir
    for name in ("cuda13", "cuda12"):
        candidate = engine_dir / name
        if (candidate / "ggml-cuda.dll").is_file():
            return candidate
    return engine_dir


def start_server(engine_bin: Path, model_dir: Path, port: int) -> int | None:
    """Start yue-server detached when it is not already running; returns the pid when started here."""
    if is_server_up(port):
        return None
    backbone = model_dir / BACKBONE_FILE
    vae = model_dir / VAE_FILE
    if not backbone.is_file():
        raise FileNotFoundError(f"Missing backbone weights: {backbone}. See SKILL.md Setup step 3.")
    if not vae.is_file():
        raise FileNotFoundError(f"Missing VAE weights: {vae}. See SKILL.md Setup step 3.")
    run_dir = runtime_dir()
    run_dir.mkdir(parents=True, exist_ok=True)
    log_path = run_dir / LOG_FILENAME
    command = [
        str(engine_bin),
        "--model", str(backbone),
        "--vae", str(vae),
        "--host", HOST,
        "--port", str(port),
        "--keep-loaded",
    ]
    log = log_path.open("ab")
    options: dict = {
        "cwd": str(backend_working_dir(engine_bin)),
        "stdin": subprocess.DEVNULL,
        "stdout": log,
        "stderr": subprocess.STDOUT,
    }
    if os.name == "nt":
        options["creationflags"] = subprocess.DETACHED_PROCESS | subprocess.CREATE_NEW_PROCESS_GROUP
    else:
        options["start_new_session"] = True
    try:
        proc = subprocess.Popen(command, **options)
    finally:
        log.close()
    (run_dir / PID_FILENAME).write_text(str(proc.pid), encoding="utf-8")
    deadline = time.monotonic() + HEALTH_TIMEOUT_S
    while time.monotonic() < deadline:
        if proc.poll() is not None:
            raise RuntimeError(f"yue-server exited with code {proc.returncode}. See {log_path}")
        if is_server_up(port):
            return proc.pid
        time.sleep(0.5)
    raise TimeoutError(f"yue-server did not become healthy on {HOST}:{port}. See {log_path}")


def stop_server(port: int) -> int:
    """Stop the yue-server started by this skill."""
    pid = read_pid()
    if pid is None:
        if is_server_up(port):
            print(f"yue-server answers on {HOST}:{port} but was not started by this skill; nothing to stop.")
        else:
            print("yue-server is not running.")
        return 0
    try:
        if os.name == "nt":
            subprocess.run(["taskkill", "/PID", str(pid), "/T", "/F"], capture_output=True, check=False)
        else:
            os.kill(pid, signal.SIGTERM)
    except (OSError, ProcessLookupError):
        pass
    (runtime_dir() / PID_FILENAME).unlink(missing_ok=True)
    print(f"Stopped yue-server (pid {pid}).")
    return 0


def submit_job(port: int, request: dict) -> str:
    """POST /synth and return the job id."""
    _, body = http_request(server_url(port, "/synth"), payload=request, timeout=60.0)
    data = json.loads(body)
    job_id = data.get("id")
    if not job_id:
        raise RuntimeError(f"Server returned no job id: {body[:200]!r}")
    return str(job_id)


def wait_job(port: int, job_id: str, timeout: float = RESULT_TIMEOUT_S, poll: float = POLL_INTERVAL_S) -> float:
    """Poll GET /job until the job is done; returns elapsed seconds."""
    started = time.monotonic()
    last_report = 0.0
    while True:
        _, body = http_request(server_url(port, f"/job?id={urllib.parse.quote(job_id)}"), timeout=30.0)
        info = json.loads(body)
        status = info.get("status")
        if status == "done":
            return time.monotonic() - started
        if status in ("failed", "cancelled"):
            raise RuntimeError(f"Job {job_id} {status}: {info.get('error', '')}")
        elapsed = time.monotonic() - started
        if elapsed > timeout:
            raise TimeoutError(f"Job {job_id} still {status} after {timeout:.0f} s")
        if elapsed - last_report >= PROGRESS_EVERY_S:
            print(f"  ... {status} ({elapsed:.0f} s)", flush=True)
            last_report = elapsed
        time.sleep(poll)


def fetch_result(port: int, job_id: str) -> tuple[str, bytes]:
    """GET /job?id=N&result=1 and return (content_type, multipart body)."""
    return http_request(server_url(port, f"/job?id={urllib.parse.quote(job_id)}&result=1"), timeout=600.0)


def boundary_from_content_type(content_type: str) -> str:
    """Extract the multipart boundary from a Content-Type header."""
    headers = BytesHeaderParser().parsebytes(f"Content-Type: {content_type}".encode("ascii"))
    return headers.get_boundary() or MULTIPART_BOUNDARY_FALLBACK


def parse_multipart(data: bytes, boundary: str) -> list[tuple[str, bytes]]:
    """Parse headers only, keeping binary audio and latent data untouched."""
    parts = []
    parser = BytesHeaderParser()
    for chunk in data.split(b"--" + boundary.encode("ascii"))[1:]:
        if chunk.startswith(b"--"):
            break
        headers, separator, body = chunk.removeprefix(b"\r\n").partition(b"\r\n\r\n")
        if separator:
            mime = parser.parsebytes(headers).get_content_type()
            parts.append((mime, body.removesuffix(b"\r\n")))
    return parts


def wav_duration_seconds(data: bytes) -> float | None:
    """Return the duration of a RIFF/WAVE payload, or None when it cannot be read."""
    if len(data) < 44 or data[0:4] != b"RIFF" or data[8:12] != b"WAVE":
        return None
    position = 12
    byte_rate = 0
    while position + 8 <= len(data):
        chunk_id = data[position:position + 4]
        chunk_size = int.from_bytes(data[position + 4:position + 8], "little")
        if chunk_id == b"fmt " and position + 20 <= len(data):
            byte_rate = int.from_bytes(data[position + 16:position + 20], "little")
        elif chunk_id == b"data" and byte_rate:
            return chunk_size / byte_rate
        position += 8 + chunk_size + (chunk_size & 1)
    return None


def sha256_file(path: Path) -> str:
    """Return the hex sha256 of a file."""
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def inspect_audio(data: bytes) -> dict:
    """Inspect YuE2 PCM WAV or 48 kHz MPEG-1 Layer III frames without an external decoder."""
    info = {"audio_bytes": len(data)}
    if data.startswith(b"RIFF"):
        duration = wav_duration_seconds(data)
        if not duration:
            raise ValueError("Invalid WAV payload")
        return dict(info, audio_format="wav", audio_seconds=round(duration, 3))

    offset = 0
    if data.startswith(b"ID3") and len(data) >= 10:
        # ID3v2 stores its length as four seven-bit bytes.
        for byte in data[6:10]:
            offset = (offset << 7) | byte
        offset += 10
    # YuE2 emits constant-rate 48 kHz frames (1152 samples = 24 ms).
    end = -128 if data[-128:-125] == b"TAG" else None
    audio = memoryview(data)[offset:end]
    if len(audio) < 4:
        raise ValueError("Missing MP3 frames")
    header = audio[2] & 0xFE
    kbps = MP3_HEADERS.get(header)
    if not kbps:
        raise ValueError("Unsupported MP3 bitrate or sample rate")
    frame_bytes = kbps * 3  # 24 ms at 1 kbps = 3 bytes
    frames, remainder = divmod(len(audio), frame_bytes)
    if remainder:
        raise ValueError("Truncated MP3 frame")
    for pos in range(0, len(audio), frame_bytes):
        if audio[pos] != 0xFF or audio[pos + 1] & 0xFE != 0xFA or audio[pos + 2] & 0xFE != header:
            raise ValueError("Expected constant-rate 48 kHz MPEG-1 Layer III audio")
    return dict(info, audio_format="mp3", audio_seconds=frames * 24 / 1000, bitrate_kbps=kbps)


def genre_slug(style: str) -> str:
    """Use the genre after the language tag, or a standalone genre."""
    tags = re.split(r"[,，]", style, maxsplit=2)
    genre = tags[1] if len(tags) > 1 else tags[0]
    return re.sub(r"[^\w&-]+", "-", genre)[:64].strip("-_") or "unknown"


def save_result(out_dir: Path, content_type: str, body: bytes, first_track: int, style: str) -> list[dict]:
    """Write the multipart tracks of one job into out_dir as track<first_track>.. and return their records."""
    boundary = boundary_from_content_type(content_type)
    parts = parse_multipart(body, boundary)
    if not parts:
        raise RuntimeError("Result payload holds no multipart parts")
    genre = genre_slug(style)
    tracks: list[dict] = []
    for base, part in parts:
        if base == "application/json" or not tracks:
            tracks.append({})
        current = tracks[-1]
        stem = f"track{first_track + len(tracks) - 1:02d}_{genre}"
        if base == "application/json":
            replay_name = f"{stem}.replay.json"
            (out_dir / replay_name).write_bytes(part)
            payload = json.loads(part)
            current["replay"] = replay_name
            current["lm_seed"] = payload.get("lm_seed")
            current["seed"] = payload.get("seed")
            current["semantic_tokens"] = len(payload.get("semantic_tokens") or "")
            abc = payload.get("abc") or ""
            if abc.strip():
                score_name = f"{stem}.score.abc"
                (out_dir / score_name).write_text(abc, encoding="utf-8")
                current["score"] = score_name
        elif base.startswith("audio/"):
            current.update(inspect_audio(part))
            name = f"{stem}.{current['audio_format']}"
            with (out_dir / name).open("xb") as audio:
                audio.write(part)
            current["audio"] = name
        else:
            name = f"{stem}.latent.f32"
            (out_dir / name).write_bytes(part)
            current["latents"] = name
    return tracks


def generate_song(port: int, request: dict, out_dir: Path, first_track: int) -> dict | None:
    """Run one job into out_dir as track<first_track>..; returns the song record, None when the job failed."""
    try:
        job_id = submit_job(port, request)
        seeds_label = "random" if request["lm_seed"] < 0 else str(request["lm_seed"])
        print(f"Job {job_id} submitted; {request['synth_batch_size']} track(s) requested, seed {seeds_label}.")
        elapsed = wait_job(port, job_id)
        content_type, body = fetch_result(port, job_id)
        out_dir.mkdir(parents=True, exist_ok=True)
        tracks = save_result(out_dir, content_type, body, first_track, request["style"])
        if len(tracks) != request["synth_batch_size"]:
            raise ValueError("Unexpected number of result tracks")
        for track in tracks:
            if track.get("audio_format") != request["output_format"][:3]:
                raise ValueError("Missing audio or unexpected audio format")
            if track.get("bitrate_kbps") != request.get("mp3_bitrate"):
                raise ValueError(f"Unexpected MP3 bitrate: {track.get('bitrate_kbps')} kbps")
    except (ValueError, OSError, RuntimeError) as exc:
        print(f"Song generation failed: {exc}", file=sys.stderr)
        return None
    return {
        "job_id": job_id,
        "elapsed_seconds": round(elapsed, 2),
        "request": request,
        "tracks": tracks,
    }


def run_generate(args: argparse.Namespace) -> int:
    """Run one generate command."""
    count = args.count
    lyrics_input = resolve_lyrics_input(args.lyrics)
    if lyrics_input is None:
        print(f"Lyrics file not found: {args.lyrics}", file=sys.stderr)
        return 1
    lyrics, input_root = lyrics_input
    try:
        requests = plan_requests(
            args.style, lyrics, args.variations, seed=args.seed, count=count,
            output_format=args.output_format, mp3_bitrate=args.mp3_bitrate,
        )
    except ValueError as exc:
        print(f"Invalid input: {exc}", file=sys.stderr)
        return 2
    out_dir = resolve_out_dir(args.output, input_root)
    try:
        check_output_available(out_dir)
    except FileExistsError as exc:
        print(str(exc), file=sys.stderr)
        return 1
    repo_root = find_repo_root(Path(__file__))
    if repo_root is None:
        print("Repository root with .dependency/manifest.json not found", file=sys.stderr)
        return 1
    engine_bin = resolve_tool_bin(repo_root, TOOL_NAME)
    model_dir = resolve_tool_model_dir(repo_root, TOOL_NAME)
    try:
        pid = start_server(engine_bin, model_dir, DEFAULT_PORT)
    except (FileNotFoundError, RuntimeError, TimeoutError) as exc:
        print(str(exc), file=sys.stderr)
        return 1
    if pid is not None:
        print(f"Started yue-server (pid {pid}) on {HOST}:{DEFAULT_PORT}")
    songs: list[dict] = []
    next_track = 0
    for index, request in enumerate(requests):
        if count > 1:
            print(f"Song {index + 1}/{count}")
        song = generate_song(DEFAULT_PORT, request, out_dir, next_track)
        if song is None:
            break
        songs.append(song)
        next_track += len(song["tracks"])
    if songs:
        files = {path.name: sha256_file(path) for path in sorted(out_dir.iterdir()) if path.is_file()}
        report = {
            "skill": SKILL_NAME,
            "status": "complete" if len(songs) == count else "incomplete",
            "engine": "yue2.cpp (yue-server)",
            "songs": songs,
            "files": files,
        }
        (out_dir / "report.json").write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        total_seconds = sum(track.get("audio_seconds", 0.0) for song in songs for track in song["tracks"])
        print(f"{len(songs)} song(s), {next_track} track(s), {total_seconds:.1f} s of audio")
        print(f"Output: {out_dir}")
        for song in songs:
            for track in song["tracks"]:
                audio = track.get("audio", "-")
                seconds = track.get("audio_seconds")
                suffix = f"  {seconds:.1f} s" if seconds is not None else ""
                suffix += f"  {track['audio_bytes'] / 1_000_000:.2f} MB"
                if "bitrate_kbps" in track:
                    suffix += f"  {track['bitrate_kbps']} kbps"
                score = track.get("score", "no score")
                seed = track.get("lm_seed")
                seed_note = f"  seed {seed}" if seed is not None else ""
                print(f"  {audio}{suffix}  |  {score}{seed_note}")
        resolved_seeds = [str(track["lm_seed"]) for song in songs for track in song["tracks"] if track.get("lm_seed") is not None]
        if resolved_seeds:
            print(f"Seeds: {', '.join(resolved_seeds)} (pass --seed <n> to reproduce a song)")
    return 0 if len(songs) == count else 1


def run_doctor() -> int:
    """Check the engine, its DLLs, the weights and a running server."""
    repo_root = find_repo_root(Path(__file__))
    if repo_root is None:
        print("Repository root with .dependency/manifest.json not found", file=sys.stderr)
        return 1
    engine_bin = resolve_tool_bin(repo_root, TOOL_NAME)
    model_dir = resolve_tool_model_dir(repo_root, TOOL_NAME)
    ready = True
    print(f"Engine: {engine_bin}")
    print(f"  backend dir: {backend_working_dir(engine_bin)}")
    result = subprocess.run([str(engine_bin), "--help"], capture_output=True, text=True, timeout=60)
    usage_text = (result.stdout or "") + (result.stderr or "")
    usage_text = usage_text.replace("\r", "")
    first_line = usage_text.splitlines()[:1]
    print(f"  version: {first_line[0] if first_line else 'unknown'}")
    if "yue-server" not in usage_text and "yue2.cpp" not in usage_text:
        print("  ERROR: yue-server --help failed")
        ready = False
    engine_dir = engine_bin.parent
    for pattern, label in (
        ("ggml.dll", "ggml core"),
        ("ggml-base.dll", "ggml base"),
        ("ggml-cuda*.dll", "CUDA backend"),
        ("cuda12/ggml-cuda*.dll", "CUDA 12 backend"),
        ("cuda13/ggml-cuda*.dll", "CUDA 13 backend"),
        ("ggml-vulkan*.dll", "Vulkan backend"),
        ("ggml-cpu-*.dll", "CPU backend"),
        ("cublas64_*.dll", "cuBLAS"),
        ("cublasLt64_*.dll", "cuBLASLt"),
    ):
        found = sorted(p for p in engine_dir.rglob(pattern) if p.is_file())
        state = ", ".join(str(p.relative_to(engine_dir)) for p in found) if found else "missing"
        print(f"  {label}: {state}")
    if not list(engine_dir.rglob("ggml.dll")):
        ready = False
        print("  ERROR: ggml.dll missing beside the engine; re-extract the studio archive (Setup step 2)")
    for filename, label in ((BACKBONE_FILE, "backbone"), (VAE_FILE, "VAE")):
        path = model_dir / filename
        if path.is_file():
            print(f"  {label}: {filename} ({path.stat().st_size / 1e9:.2f} GB)")
        else:
            ready = False
            print(f"  {label}: {filename} MISSING in {model_dir} (Setup step 3)")
    if is_server_up(DEFAULT_PORT):
        props = get_props(DEFAULT_PORT)
        print(f"Server on {HOST}:{DEFAULT_PORT}: up, version {props.get('version', 'unknown')}")
    else:
        print(f"Server on {HOST}:{DEFAULT_PORT}: not running")
    print("Ready." if ready else "Not ready: fix the items above (see SKILL.md Setup).")
    return 0 if ready else 1


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    """Parse command line arguments."""
    parser = argparse.ArgumentParser(
        prog="run_song.py",
        description="Generate a complete vocal song from style tags and lyrics with YuE2 (48 kHz stereo).",
    )
    subparsers = parser.add_subparsers(dest="command", required=True)

    subparsers.add_parser("doctor", help="Check the engine, its DLLs, the weights and a running server")

    generate = subparsers.add_parser("generate", help="Generate a song with the default settings")
    generate.add_argument("--style", required=True, help="Style tags, comma separated (language first, genre second for filenames)")
    generate.add_argument(
        "--lyrics",
        required=True,
        help=(
            "Lyrics with [Verse]/[Chorus] section tags (a literal \\n becomes a newline), or a path to a "
            ".txt / .md lyrics file (its directory becomes the default output root)"
        ),
    )
    generate.add_argument(
        "-o",
        "--output",
        default="",
        help=(
            "Output directory. "
            f"Default: {format_default_output_dir_help(SKILL_NAME, input_root_label='lyrics-file-dir')} "
            "for a lyrics file, "
            f"{format_default_output_dir_help(SKILL_NAME, input_root_label='current-dir')} for lyrics text"
        ),
    )
    generate.add_argument("--output-format", choices=OUTPUT_FORMATS, default=DEFAULT_OUTPUT_FORMAT,
                          help="Native YuE2 audio format (default: %(default)s)")
    generate.add_argument("--mp3-bitrate", type=int, choices=MP3_BITRATES,
                          help=f"MP3 only, in kbps (default: {DEFAULT_MP3_BITRATE})")
    generate.add_argument(
        "--variations",
        type=int,
        default=DEFAULT_VARIATIONS,
        help=f"Acoustic variations of the same song, 1-{MAX_VARIATIONS} (default: {DEFAULT_VARIATIONS})",
    )
    generate.add_argument(
        "--count",
        type=int,
        default=DEFAULT_COUNT,
        help=(
            "Number of different songs, 1 or more (default: "
            f"{DEFAULT_COUNT}). Every song lands in the output directory as track<NN>_<genre>, with its own seed"
        ),
    )
    generate.add_argument(
        "--seed",
        type=int,
        default=DEFAULT_SEED,
        help=(
            f"Base seed for lm_seed and seed (default: {DEFAULT_SEED} = random per song, drawn by the engine). "
            "With an explicit N, song i uses N + i; the resolved seeds are printed and saved in report.json"
        ),
    )

    subparsers.add_parser("stop", help="Stop the yue-server started by this skill")
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    """Entry point."""
    configure_utf8_stdio()
    args = parse_args(argv)
    if args.command == "doctor":
        return run_doctor()
    if args.command == "generate":
        return run_generate(args)
    return stop_server(DEFAULT_PORT)


if __name__ == "__main__":
    raise SystemExit(main())
