"""Prepare a smaller 4K upload when the video bitrate is high.

Run through default python from .dependency/manifest.json. Never use host python/py.
Usage
    .dependency/python/python.exe .agents/skills/video-publish/scripts/compress.py --video path/to/clip.mp4 --cover path/to/cover.png
"""

import argparse
import hashlib
import io
import json
import subprocess
import sys
import tempfile
from fractions import Fraction
from pathlib import Path

from PIL import Image, ImageOps

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

from common.cli_tools import resolve_ffmpeg, resolve_ffprobe
from common.output_utils import configure_utf8_stdio
from common.video_utils import resolve_video_file


def target_mbps(width, height, fps, bitrate):
    if sorted((width, height)) not in ([2160, 3840], [2160, 4096]):
        return 0, "not_4k"
    if fps <= 0 or bitrate <= 0:
        return 0, "unknown_rate"
    threshold, target = (20, 15) if fps <= 30 else (30, 25)
    if bitrate <= threshold * 1_000_000:
        return 0, "within_limit"
    return target, "high_bitrate"


def number(value):
    try:
        return float(Fraction(str(value)))
    except (ValueError, ZeroDivisionError):
        return 0.0


def probe(ffprobe, path):
    result = subprocess.run([ffprobe, "-v", "error", "-show_streams", "-show_format", "-of", "json", path],
                            capture_output=True, check=True)
    data = json.loads(result.stdout)
    streams = data["streams"]
    video = next((s for s in streams if s["codec_type"] == "video" and not s.get("disposition", {}).get("attached_pic")), None)
    if video is None:
        raise ValueError(f"No video stream in {path}")
    audio = [s for s in streams if s["codec_type"] == "audio"]
    duration = number(data["format"].get("duration")) or number(video.get("duration"))
    bitrate = number(video.get("bit_rate"))
    # Estimate only when other tracks can be accounted for.
    others = [s for s in streams if s is not video]
    if not bitrate and duration and all(number(s.get("bit_rate")) for s in others):
        bitrate = path.stat().st_size * 8 / duration - sum(number(s["bit_rate"]) for s in others)
    rotation = next((s["rotation"] for s in video.get("side_data_list", []) if "rotation" in s), 0)
    return dict(width=video["width"], height=video["height"], duration=duration, rotation=rotation,
                fps=number(video.get("avg_frame_rate")) or number(video.get("r_frame_rate")),
                bitrate=round(bitrate), codec=video["codec_name"], pixel=video.get("pix_fmt", ""),
                audio=[s["codec_name"] for s in audio])


def encode_options(info, target):
    pixel = "p010le" if "10" in info["pixel"] else "nv12"
    audio = "copy" if all(c in ("aac", "mp3", "ac3", "eac3", "alac") for c in info["audio"]) else "aac"
    return ["-map", "0:a?", "-c:v", "hevc_nvenc", "-preset", "p6",
            "-rc", "vbr", "-b:v", f"{target}M", "-maxrate", f"{2 * target}M", "-pix_fmt", pixel,
            "-fps_mode", "passthrough", "-tag:v", "hvc1", "-c:a", audio, "-movflags", "+faststart"]


def valid_output(ffprobe, path, source, size):
    if not path.is_file() or not 0 < path.stat().st_size < size:
        return False
    output = probe(ffprobe, path)
    return (output["codec"] == "hevc" and output["duration"] > 0
            and abs(output["duration"] - source["duration"]) < 0.5
            and abs(output["fps"] - source["fps"]) < 0.1
            and sorted((output["width"], output["height"])) == sorted((source["width"], source["height"]))
            and len(output["audio"]) == len(source["audio"])
            and ("10" not in source["pixel"] or "10" in output["pixel"]))


def first_frame_options(info, cover, folder):
    size = (info["width"], info["height"])
    if info["rotation"] % 180 == 90:
        size = size[::-1]
    still = Path(folder) / "first.png"
    with Image.open(io.BytesIO(cover)) as image:
        layer = ImageOps.exif_transpose(image).convert("RGBA")
        frame = Image.new("RGB", layer.size, "black")
        frame.paste(layer, mask=layer.getchannel("A"))
        ImageOps.pad(frame, size, method=Image.Resampling.LANCZOS, color="black").save(still)
    # Keep the original timeline and prevent later frames from referencing the cover.
    fmt = "yuv420p10" if "10" in info["pixel"] else "yuv420"
    graph = f"[0:V:0][1:v]overlay=format={fmt}:enable='eq(n,0)'[video]"
    return ["-i", still, "-filter_complex", graph, "-map", "[video]",
            "-force_key_frames", "expr:eq(n,1)", "-forced-idr", "1"]


def prepare(source, cover=None):
    ffmpeg = resolve_ffmpeg(Path(__file__).resolve())
    ffprobe = resolve_ffprobe(ffmpeg)
    info = probe(ffprobe, source)
    stat = source.stat()
    size = stat.st_size
    target, reason = target_mbps(info["width"], info["height"], info["fps"], info["bitrate"])
    report = dict(upload_path=str(source), compressed=False, reason=reason, original_size_bytes=size,
                  fps=round(info["fps"], 3), duration=info["duration"], resolution=f"{info['width']}x{info['height']}",
                  original_bitrate_mbps=round(info["bitrate"] / 1e6, 3), target_bitrate_mbps=target)
    if not target:
        return report
    if not info["duration"]:
        return dict(report, reason="unknown_duration")

    options = encode_options(info, target)
    payload = cover.read_bytes() if cover else None
    digest = hashlib.sha256(payload).hexdigest() if payload is not None else None
    suffix = f".cover-{digest[:16]}.mp4" if digest else ".mp4"
    output = source.parent / "video-publish" / (source.stem + suffix)
    cache = output.with_suffix(".mp4.json")
    mapping = ["-map", "0:V:0"]
    key = [str(source), size, stat.st_mtime_ns, mapping + options]
    if digest:
        key.append(["first-frame-v1", digest])
    try:
        output.parent.mkdir(exist_ok=True)
        if output.exists() or cache.exists():
            # Do not replace an unrelated file, even if the basename matches.
            if not cache.is_file() or output.is_symlink() or cache.is_symlink():
                return dict(report, reason="output_conflict")
            saved = json.loads(cache.read_text(encoding="utf-8"))
            if not isinstance(saved, dict) or saved.get("source") != str(source):
                return dict(report, reason="output_conflict")
            if output.exists():
                current = output.stat()
                if saved.get("output") != [current.st_size, current.st_mtime_ns]:
                    return dict(report, reason="output_modified")
                if saved.get("key") == key and valid_output(ffprobe, output, info, size):
                    return dict(report, compressed=True, reason="cached", upload_path=str(output), output_size_bytes=current.st_size)

        with tempfile.TemporaryDirectory(dir=output.parent) as folder:
            temp = Path(folder) / "upload.mp4"
            if payload is not None:
                mapping = first_frame_options(info, payload, folder)
            subprocess.run([ffmpeg, "-nostdin", "-v", "error", "-i", source, *mapping, *options, temp], check=True, capture_output=True)
            if not valid_output(ffprobe, temp, info, size):
                return dict(report, reason="invalid_or_not_smaller")
            if source.stat().st_mtime_ns != stat.st_mtime_ns:
                raise ValueError("Source changed during encoding")
            temp.replace(output)
            current = output.stat()
            metadata = dict(source=str(source), key=key, output=[current.st_size, current.st_mtime_ns])
            cache.write_text(json.dumps(metadata), encoding="utf-8")
        return dict(report, compressed=True, reason="encoded", upload_path=str(output), output_size_bytes=current.st_size)
    except (OSError, subprocess.CalledProcessError, json.JSONDecodeError) as exc:
        return dict(report, reason="compression_failed", warning=error_text(exc))


COVER_LIMIT = 1_000_000


def prepare_cover(path):
    source = path.expanduser().resolve(strict=True)
    size = source.stat().st_size
    report = dict(upload_path=str(source), compressed=False, original_size_bytes=size)
    with Image.open(source) as image:
        if getattr(image, "is_animated", False):
            raise ValueError("Use a still image for the cover")
        image.load()
        if size <= COVER_LIMIT:
            return dict(report, reason="within_limit")
        oriented = ImageOps.exif_transpose(image)
        alpha = oriented.has_transparency_data and oriented.convert("RGBA").getchannel("A").getextrema()[0] < 255
        frame = oriented.convert("RGBA" if alpha else "RGB")
    # Preserve actual transparency. Strip source metadata after applying orientation.
    frame.info.clear()
    suffix = "png" if alpha else "jpg"
    while True:
        for quality in ([None] if alpha else [92, 85, 78]):
            buffer = io.BytesIO()
            if alpha:
                frame.save(buffer, "PNG", optimize=True)
            else:
                frame.save(buffer, "JPEG", quality=quality, optimize=True)
            payload = buffer.getvalue()
            if len(payload) <= COVER_LIMIT:
                break
        if len(payload) <= COVER_LIMIT:
            break
        frame.thumbnail(tuple(max(1, int(side * 0.8)) for side in frame.size), Image.Resampling.LANCZOS)

    # Content-based names let multiple covers coexist without replacing user files.
    digest = hashlib.sha256(payload).hexdigest()[:16]
    output = source.parent / "video-publish" / f"{source.stem}.cover-{digest}.{suffix}"
    output.parent.mkdir(exist_ok=True)
    try:
        with output.open("xb") as handle:
            handle.write(payload)
        reason = "encoded"
    except FileExistsError:
        if output.is_symlink() or output.stat().st_size != len(payload) or output.read_bytes() != payload:
            raise ValueError(f"Cover output conflict: {output}")
        reason = "reused"
    return dict(report, upload_path=str(output), compressed=True, reason=reason,
                output_size_bytes=len(payload), resolution=f"{frame.width}x{frame.height}")


def error_text(exc):
    if isinstance(exc, subprocess.CalledProcessError) and exc.stderr:
        return exc.stderr.decode("utf-8", "replace").strip()[-800:]
    return str(exc)


def main():
    configure_utf8_stdio()
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--video", required=True)
    parser.add_argument("--cover", type=Path, help="Optional still image for the video")
    args = parser.parse_args()
    source = resolve_video_file(args.video)
    if source is None:
        return 1
    try:
        cover = prepare_cover(args.cover) if args.cover else None
        report = prepare(source, args.cover.expanduser() if cover else None)
        report["first_frame_replaced"] = bool(cover and report["compressed"])
        if cover:
            report["cover"] = cover
    except (Image.DecompressionBombError, ValueError, OSError, subprocess.CalledProcessError) as exc:
        print(error_text(exc), file=sys.stderr)
        return 1
    print(json.dumps(report, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
