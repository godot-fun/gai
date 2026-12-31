"""Prepare shared overseas HEVC uploads or size-limited domestic copies.

Run through default python from .dependency/manifest.json. Never use host python/py.
Usage
    .dependency/python/python.exe .agents/skills/video-publish/scripts/compress.py --video path/to/clip.mp4 --overseas
    .dependency/python/python.exe .agents/skills/video-publish/scripts/compress.py --video path/to/clip.mp4 --cover path/to/cover.png
    .dependency/python/python.exe .agents/skills/video-publish/scripts/compress.py --video path/to/clip.mp4 --max-bytes 1000000000
    .dependency/python/python.exe .agents/skills/video-publish/scripts/compress.py --video path/to/clip.mp4 --cover a.png --cover b.png --cover-max-bytes 2000000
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


def target_dimensions(width, height, rotation=0):
    if rotation % 180 == 90:
        width, height = height, width
    targets = {(3840, 2160): (2560, 1440), (4096, 2160): (2048, 1080)}
    target = targets.get((max(width, height), min(width, height)))
    return target[::-1] if target and width < height else target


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
    rotation = next((s["rotation"] for s in video.get("side_data_list", []) if "rotation" in s), 0)
    return dict(width=video["width"], height=video["height"], duration=duration, rotation=rotation,
                fps=number(video.get("avg_frame_rate")) or number(video.get("r_frame_rate")),
                codec=video["codec_name"],
                audio=[s["codec_name"] for s in audio])


def encode_options(info, limit, encoder):
    # Leave room for audio, muxing and rate-control variation. Verify actual bytes after encoding.
    rate = int(limit * 8 * 0.90 / info["duration"]) - 192_000 * len(info["audio"])
    if rate <= 0:
        raise ValueError("File size limit leaves no room for the 2K video")
    if encoder == "h264_nvenc":
        video = ["-preset", "p5", "-rc", "vbr", "-cq", "19", "-b:v", "0", "-forced-idr", "1"]
    else:
        video = ["-preset", "fast", "-crf", "19"]
    return ["-map", "0:a?", "-c:v", encoder, *video, "-maxrate", str(rate), "-bufsize", str(rate),
            "-fps_mode", "passthrough", "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart"]


def valid_output(ffprobe, path, source, target, limit, *, overseas=False):
    if not path.is_file() or not 0 < path.stat().st_size <= limit:
        return False
    output = probe(ffprobe, path)
    return (output["codec"] == ("hevc" if overseas else "h264") and output["duration"] > 0
            and abs(output["duration"] - source["duration"]) < 0.5
            and (output["fps"] == 60 if overseas else abs(output["fps"] - source["fps"]) < 0.1)
            and (output["width"], output["height"]) == target and output["rotation"] == 0
            and len(output["audio"]) == len(source["audio"]))


def scale_options(size, cover, folder, *, cuda=False):
    if cuda:
        scale = f"format=yuv420p,hwupload_cuda,scale_cuda={size[0]}:{size[1]}:interp_algo=lanczos"
        if cover is not None:
            scale += ",hwdownload,format=yuv420p"
    else:
        scale = f"scale={size[0]}:{size[1]}:flags=lanczos,format=yuv420p"
    if cover is None:
        return ["-map", "0:V:0", "-vf", scale]
    still = Path(folder) / "first.png"
    with Image.open(io.BytesIO(cover)) as image:
        layer = ImageOps.exif_transpose(image).convert("RGBA")
        frame = Image.new("RGB", layer.size, "black")
        frame.paste(layer, mask=layer.getchannel("A"))
        ImageOps.pad(frame, size, method=Image.Resampling.LANCZOS, color="black").save(still)
    # Keep the original timeline and prevent later frames from referencing the cover.
    graph = f"[0:V:0]{scale}[scaled];[scaled][1:v]overlay=enable='eq(n,0)'[video]"
    return ["-i", still, "-filter_complex", graph, "-map", "[video]",
            "-force_key_frames", "expr:eq(n,1)"]


def render_2k(ffmpeg, source, info, target, limit, payload, folder, report):
    # Some builds support NVENC without the CUDA scaling filter. Keep hardware encoding in that case.
    for encoder, cuda in (("h264_nvenc", True), ("h264_nvenc", False), ("libx264", False)):
        scaler = "scale_cuda" if cuda else "scale"
        temp = Path(folder) / f"{encoder}-{scaler}.mp4"
        mapping = scale_options(target, payload, folder, cuda=cuda)
        options = encode_options(info, limit, encoder)
        try:
            subprocess.run([ffmpeg, "-nostdin", "-v", "error", "-i", source, *mapping, *options, temp],
                           check=True, capture_output=True)
        except subprocess.CalledProcessError as exc:
            if encoder == "libx264":
                raise
            report.setdefault("fallbacks", []).append(dict(encoder=encoder, scaler=scaler, error=error_text(exc)))
            temp.unlink(missing_ok=True)
            continue
        report.update(encoder=encoder, scaler=scaler)
        return temp


def render_overseas(ffmpeg, source, target, folder, report):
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
        report.update(encoder=encoder, scaler="scale")
        return temp


def prepare(source, cover=None, *, max_bytes=None, size_rejected=False, overseas=False):
    source = source.resolve(strict=True)
    stat = source.stat()
    size = stat.st_size
    if max_bytes is not None and max_bytes <= 0:
        raise ValueError("--max-bytes must be positive")
    if max_bytes is not None and size_rejected:
        raise ValueError("Use either a known cap or an unquantified rejection")
    if not overseas and not size_rejected and (max_bytes is None or size <= max_bytes):
        return dict(upload_path=str(source), compressed=False, original_size_bytes=size,
                    reason="original" if max_bytes is None else "within_limit")

    # Never offer a known oversized master as the fallback on an error.
    report = dict(upload_path=None, compressed=False, original_size_bytes=size, max_bytes=max_bytes)
    ffmpeg = resolve_ffmpeg(Path(__file__).resolve())
    ffprobe = resolve_ffprobe(ffmpeg)
    info = probe(ffprobe, source)
    target = target_dimensions(info["width"], info["height"], info["rotation"])
    if overseas:
        portrait = info["height"] > info["width"]
        if info["rotation"] % 180 == 90:
            portrait = not portrait
        target = (2160, 3840) if portrait else (3840, 2160)
    elif not target:
        return dict(report, reason="oversized_non_4k")
    if info["duration"] <= 0:
        return dict(report, reason="unknown_duration")
    limit = max_bytes if max_bytes is not None else size - 1
    report["resolution"] = f"{target[0]}x{target[1]}"
    if overseas:
        limit = sys.maxsize
    payload = cover.read_bytes() if cover and not overseas else None
    digest = hashlib.sha256(payload).hexdigest() if payload is not None else None
    suffix = f".cover-{digest[:16]}.mp4" if digest else ".mp4"
    profile = "4k60-hevc-25m" if overseas else "2k"
    output = source.parent / "video-publish" / (source.stem + "." + profile + suffix)
    cache = output.with_suffix(".mp4.json")
    key = [profile + "-v1", str(source), size, stat.st_mtime_ns, list(target), digest]
    try:
        output.parent.mkdir(exist_ok=True)
        if output.is_symlink() or cache.is_symlink():
            return dict(report, reason="output_conflict")
        if output.exists() or cache.exists():
            # Do not replace an unrelated file, even if the basename matches.
            if not cache.is_file():
                return dict(report, reason="output_conflict")
            saved = json.loads(cache.read_text(encoding="utf-8"))
            if not isinstance(saved, dict) or saved.get("source") != str(source):
                return dict(report, reason="output_conflict")
            if output.exists():
                current = output.stat()
                if saved.get("output") != [current.st_size, current.st_mtime_ns]:
                    return dict(report, reason="output_modified")
                if saved.get("key") == key and valid_output(ffprobe, output, info, target, limit, overseas=overseas):
                    return dict(report, compressed=True, reason="cached", upload_path=str(output), output_size_bytes=current.st_size,
                                encoder=saved.get("encoder", "libx264"), scaler=saved.get("scaler", "scale"))

        with tempfile.TemporaryDirectory(dir=output.parent) as folder:
            if overseas:
                temp = render_overseas(ffmpeg, source, target, folder, report)
            else:
                temp = render_2k(ffmpeg, source, info, target, limit, payload, folder, report)
            if temp.stat().st_size > limit:
                return dict(report, reason="oversized_2k", output_size_bytes=temp.stat().st_size)
            if not valid_output(ffprobe, temp, info, target, limit, overseas=overseas):
                return dict(report, reason="invalid_overseas" if overseas else "invalid_2k")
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
    orientations = {cover_orientation(path) for path in candidates}
    if len(orientations) > 1:
        raise ValueError("Cover candidates must share one orientation")
    return random.choice(candidates) if len(candidates) > 1 else candidates[0]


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
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--video", required=True)
    parser.add_argument("--cover", type=Path, action="append", help="Repeat to choose one random video cover of the same orientation")
    parser.add_argument("--cover-max-bytes", type=int, default=COVER_LIMIT, help="Separate thumbnail byte limit")
    limits = parser.add_mutually_exclusive_group()
    limits.add_argument("--overseas", action="store_true", help="Shared YouTube and TikTok 4K60 HEVC VBR upload")
    limits.add_argument("--max-bytes", type=int, help="Confirmed maximum file size for this destination in bytes")
    limits.add_argument("--size-rejected", action="store_true", help="Site rejected the original for size without stating a cap")
    args = parser.parse_args()
    source = resolve_video_file(args.video)
    if source is None:
        return 1
    try:
        selected = choose_cover(args.cover) if args.cover else None
        cover = prepare_cover(selected, args.cover_max_bytes) if selected else None
        report = prepare(source, selected,
                         max_bytes=args.max_bytes, size_rejected=args.size_rejected, overseas=args.overseas)
        report["first_frame_replaced"] = bool(cover and report["compressed"] and not args.overseas)
        if cover:
            report["cover"] = cover
    except (Image.DecompressionBombError, ValueError, OSError, subprocess.CalledProcessError) as exc:
        print(error_text(exc), file=sys.stderr)
        return 1
    print(json.dumps(report, ensure_ascii=False))
    return 0 if report["upload_path"] else 1


if __name__ == "__main__":
    sys.exit(main())
