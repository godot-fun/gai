"""Keep domestic originals and prepare one 4K60 HEVC upload for YouTube and TikTok.

Run through default python from .dependency/manifest.json. Never use host python/py.
Usage
    .dependency/python/python.exe .agents/skills/video-publish/scripts/compress.py --video path/to/clip.mp4 --overseas
    .dependency/python/python.exe .agents/skills/video-publish/scripts/compress.py --cover a.png --cover b.png --cover-max-bytes 2000000
"""

import argparse
import hashlib
import io
import json
import random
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
    duration = number(data["format"].get("duration")) or number(video.get("duration"))
    rotation = next((s["rotation"] for s in video.get("side_data_list", []) if "rotation" in s), 0)
    return dict(width=video["width"], height=video["height"], duration=duration, rotation=rotation,
                fps=number(video.get("avg_frame_rate")) or number(video.get("r_frame_rate")),
                codec=video["codec_name"], audio=[s["codec_name"] for s in streams if s["codec_type"] == "audio"])


def valid_output(ffprobe, path, source, target):
    if not path.is_file() or path.stat().st_size == 0:
        return False
    output = probe(ffprobe, path)
    return (output["codec"] == "hevc" and output["duration"] > 0
            and abs(output["duration"] - source["duration"]) < 0.5
            and output["fps"] == 60
            and (output["width"], output["height"]) == target and output["rotation"] == 0
            and len(output["audio"]) == len(source["audio"]))


def render_4k(ffmpeg, source, target, folder, report):
    width, height = target
    filters = (f"scale={width}:{height}:force_original_aspect_ratio=decrease:force_divisible_by=2:reset_sar=1,"
               f"pad={width}:{height}:(ow-iw)/2:(oh-ih)/2,setsar=1,fps=60")
    for encoder, options in (("hevc_nvenc", ["-preset", "p5", "-rc", "vbr"]), ("libx265", ["-preset", "fast"])):
        temp = Path(folder) / f"{encoder}.mp4"
        try:
            subprocess.run([ffmpeg, "-nostdin", "-v", "error", "-i", source, "-map", "0:V:0", "-map", "0:a?",
                            "-vf", filters, "-pix_fmt", "yuv420p", "-c:v", encoder, *options, "-b:v", "25M",
                            "-maxrate", "40M", "-bufsize", "50M", "-g", "120", "-tag:v", "hvc1",
                            "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", temp],
                           check=True, capture_output=True)
        except subprocess.CalledProcessError as exc:
            if encoder == "libx265":
                raise
            report.setdefault("fallbacks", []).append(dict(encoder=encoder, error=error_text(exc)))
            continue
        report["encoder"] = encoder
        return temp


def prepare(source, *, overseas=False):
    source = source.resolve(strict=True)
    stat = source.stat()
    size = stat.st_size
    if not overseas:
        return dict(upload_path=str(source), compressed=False, original_size_bytes=size, reason="original")
    report = dict(upload_path=None, compressed=False, original_size_bytes=size)
    ffmpeg = resolve_ffmpeg(Path(__file__).resolve())
    ffprobe = resolve_ffprobe(ffmpeg)
    info = probe(ffprobe, source)
    width, height = info["width"], info["height"]
    if info["rotation"] % 180 == 90:
        width, height = height, width
    target = (2160, 3840) if height > width else (3840, 2160)
    if info["duration"] <= 0:
        return dict(report, reason="unknown_duration")
    report.update(resolution=f"{target[0]}x{target[1]}", scaler="scale")
    profile = "4k60-hevc-25m"
    output = source.parent / "video-publish" / f"{source.stem}.YouTube-TikTok.{profile}.mp4"
    cache = output.with_suffix(".mp4.json")
    # Preserve existing 4K cache keys, including the empty cover slot.
    key = [profile + "-v1", str(source), size, stat.st_mtime_ns, list(target), None]
    try:
        output.parent.mkdir(exist_ok=True)
        if output.is_symlink() or cache.is_symlink():
            return dict(report, reason="output_conflict")
        saved = {}
        if cache.exists():
            # Do not replace an unrelated file, even if the basename matches.
            saved = json.loads(cache.read_text(encoding="utf-8"))
            if not isinstance(saved, dict) or saved.get("source") != str(source):
                return dict(report, reason="output_conflict")
        if output.exists():
            if not saved:
                return dict(report, reason="output_conflict")
            current = output.stat()
            if saved.get("output") != [current.st_size, current.st_mtime_ns]:
                return dict(report, reason="output_modified")
            if saved.get("key") == key and valid_output(ffprobe, output, info, target):
                return dict(report, compressed=True, reason="cached", upload_path=str(output),
                            output_size_bytes=current.st_size, encoder=saved.get("encoder"))

        with tempfile.TemporaryDirectory(dir=output.parent) as folder:
            temp = render_4k(ffmpeg, source, target, folder, report)
            if not valid_output(ffprobe, temp, info, target):
                return dict(report, reason="invalid_4k")
            if source.stat().st_mtime_ns != stat.st_mtime_ns:
                raise ValueError("Source changed during encoding")
            temp.replace(output)
            current = output.stat()
            metadata = dict(source=str(source), key=key, output=[current.st_size, current.st_mtime_ns],
                            encoder=report["encoder"], scaler=report["scaler"])
            cache.write_text(json.dumps(metadata), encoding="utf-8")
        return dict(report, compressed=True, reason="encoded", upload_path=str(output), output_size_bytes=current.st_size)
    except (OSError, subprocess.CalledProcessError, json.JSONDecodeError) as exc:
        return dict(report, reason="conversion_failed", warning=error_text(exc))


COVER_LIMIT = 1_000_000
COVER_SIZE = (2560, 1440)


def cover_orientation(path):
    with Image.open(path) as image:
        oriented = ImageOps.exif_transpose(image)
        if oriented.width == oriented.height:
            return "square"
        return "landscape" if oriented.width > oriented.height else "portrait"


def choose_cover(paths):
    candidates = list(dict.fromkeys(path.expanduser().resolve(strict=True) for path in paths))
    if len(candidates) == 1:
        return candidates[0]
    if len({cover_orientation(path) for path in candidates}) > 1:
        raise ValueError("Cover candidates must share one orientation")
    return random.choice(candidates)


def prepare_cover(path, max_bytes=COVER_LIMIT):
    if max_bytes <= 0:
        raise ValueError("--cover-max-bytes must be positive")
    source = path.expanduser().resolve(strict=True)
    size = source.stat().st_size
    report = dict(source_path=str(source), upload_path=str(source), compressed=False,
                  original_size_bytes=size, max_bytes=max_bytes)
    with Image.open(source) as image:
        if getattr(image, "is_animated", False):
            raise ValueError("Use a still image for the cover")
        oriented = ImageOps.exif_transpose(image)
        bounds = COVER_SIZE if oriented.width >= oriented.height else COVER_SIZE[::-1]
        if size <= max_bytes and oriented.width <= bounds[0] and oriented.height <= bounds[1]:
            return dict(report, reason="within_limit", resolution=f"{oriented.width}x{oriented.height}")
        alpha = oriented.has_transparency_data and oriented.convert("RGBA").getchannel("A").getextrema()[0] < 255
        frame = oriented.convert("RGBA" if alpha else "RGB")
    # Preserve actual transparency. Strip source metadata after applying orientation.
    frame.info.clear()
    # Downsample once from the original before spending the platform's byte budget.
    frame.thumbnail(bounds, Image.Resampling.LANCZOS)
    suffix = "png" if alpha else "jpg"
    while True:
        for quality in ([None] if alpha else [92, 85, 78]):
            buffer = io.BytesIO()
            if alpha:
                frame.save(buffer, "PNG", optimize=True)
            else:
                frame.save(buffer, "JPEG", quality=quality, optimize=True)
            payload = buffer.getvalue()
            if len(payload) <= max_bytes:
                break
        if len(payload) <= max_bytes:
            break
        if frame.size == (1, 1):
            raise ValueError("Cover size limit is too small")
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
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--video")
    parser.add_argument("--cover", type=Path, action="append", help="Repeat to choose one random video cover of the same orientation")
    parser.add_argument("--cover-max-bytes", type=int, default=COVER_LIMIT, help="Separate thumbnail byte limit")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--overseas", action="store_true", help="Transcode for YouTube and TikTok only")
    mode.add_argument("--cover-only", action="store_true", help="Prepare only a thumbnail without encoding video")
    args = parser.parse_args()
    if args.overseas and not args.video:
        parser.error("--overseas requires --video")
    video = None if args.cover_only else args.video
    if not video and not args.cover:
        parser.error("Provide --video or a cover with --cover")
    source = resolve_video_file(video) if video else None
    if video and source is None:
        return 1
    try:
        cover = prepare_cover(choose_cover(args.cover), args.cover_max_bytes) if args.cover else None
        report = (prepare(source, overseas=args.overseas) if source else
                  dict(upload_path=None, compressed=False, reason="cover_only"))
        report["first_frame_replaced"] = False
        if cover:
            report["cover"] = cover
    except (Image.DecompressionBombError, ValueError, OSError, subprocess.CalledProcessError) as exc:
        print(error_text(exc), file=sys.stderr)
        return 1
    print(json.dumps(report, ensure_ascii=False))
    return 0 if not video or report["upload_path"] else 1


if __name__ == "__main__":
    sys.exit(main())
