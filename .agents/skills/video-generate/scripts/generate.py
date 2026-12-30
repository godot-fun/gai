"""Render a release lyric video from one audio track and reusable local footage.

Run through default python from .dependency/manifest.json. Never use host python/py.

Usage
-----
    .dependency/python/python.exe .agents/skills/video-generate/scripts/generate.py --audio songs/pick/1.wav --srt songs/pick/1.srt --title "直到目标结束" --version v0.3.0 --plan
"""
import argparse
import json
import math
import re
import shutil
import struct
import subprocess
import sys
import tempfile
from fractions import Fraction
from pathlib import Path
from urllib.parse import urlsplit

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from common.cli_tools import resolve_ffmpeg, resolve_ffprobe
from common.output_utils import configure_utf8_stdio

URL = "https://github.com/godot-fun/gai"
FPS = 60
CLOCK = 48000
STEP = CLOCK // FPS
SIZES = {"16:9": (3840,2160), "9:16": (2160,3840)}
THEMES = ["Whale", "Aurora", "PixelCity"]


def probe(path):
    cmd = [str(PROBE), "-v", "error", "-show_streams", "-show_format", "-of", "json", str(path)]
    return json.loads(subprocess.check_output(cmd))


def run(*args, cwd=None):
    subprocess.run([str(FF), "-v", "error", "-xerror", "-nostdin", "-y", *map(str,args)], check=True, cwd=cwd)


def samples(audio):
    meta = probe(audio)
    stream = next((s for s in meta["streams"] if s["codec_type"] == "audio"), None)
    if not stream:
        raise ValueError("Input contains no audio")
    if "duration_ts" in stream:
        length = int(stream["duration_ts"]) * Fraction(stream["time_base"])
    else:
        length = Fraction(stream.get("duration") or meta["format"]["duration"])
    return round(length * CLOCK)


def read_srt(path, total):
    rows = []
    stamp = r"(\d+):([0-5]\d):([0-5]\d)[,.](\d{3})"
    def ms(h, m, s, f):
        return ((int(h)*60 + int(m))*60 + int(s))*1000 + int(f)
    for block in re.split(r"\n[ \t]*\n", path.read_text("utf-8-sig").strip()):
        lines = block.splitlines()
        match = re.fullmatch(stamp + r"\s*-->\s*" + stamp, lines[1].strip()) if len(lines)>=3 else None
        if not match or not lines[0].strip().isdigit():
            raise ValueError(f"Invalid SRT block {len(rows)+1}")
        times = match.groups()
        a, b = ms(*times[:4]), ms(*times[4:])
        if round(b*FPS/1000) <= round(a*FPS/1000) or b*48 > total+24 or (rows and a < rows[-1][1]):
            raise ValueError(f"Check SRT timing at block {len(rows)+1} ({a}–{b} ms)")
        rows.append((a,b,"\n".join(lines[2:])))
    return rows


def schedule(clips, cues, total, plan=None, intro=None, outro=None):
    """All cuts are frame addresses. Keep the song clock independent of clip lengths."""
    if plan is not None:
        data = json.loads(plan.read_text("utf-8-sig"))
        if isinstance(data,dict):
            data = data["shots"]
        events = [(round(float(x["start"])*FPS), (plan.parent/x["file"]).resolve()) for x in data]
        if not events or events[0][0] or any(a[0]>=b[0] for a,b in zip(events,events[1:])) or events[-1][0]>=total:
            raise ValueError("Shot starts must increase from zero and be inside the audio")
    else:
        if not clips:
            raise ValueError("Supply --clips with local videos or a --shots JSON")
        end = total
        events = []
        if outro and total >= 8*FPS:
            last = round(cues[-1][1]*FPS/1000) if cues else total
            end = min(total-3*FPS, max(total-15*FPS, last))
        first = 3*FPS if intro and end>=6*FPS else 0
        if first:
            events.append((0,intro))
        starts = [first]
        for a, _, _ in cues:
            n = round(a*FPS/1000)
            if n-starts[-1]>=3*FPS and end-n>=2*FPS:
                starts.append(n)
        i = 0
        for a,b in zip(starts,starts[1:]+[end]):
            count = math.ceil((b-a)/(8*FPS))
            for j in range(count):
                events.append((a + (b-a)*j//count, clips[i%len(clips)]))
                i += 1
        if end<total:
            events.append((end,outro))
    for _, file in events:
        if not file.is_file() or file.suffix.lower() not in (".mp4",".mov",".mkv",".webm"):
            raise ValueError(f"Missing or unsupported local clip: {file}")
    return [(start,stop-start,file) for (start,file),stop in zip(events,[n for n,_ in events[1:]]+[total])]


def ass_time(frame):
    # Choose the first centisecond inside the interval after the previous frame.
    cs = frame*100//FPS
    return f"{cs//360000}:{cs//6000%60:02}:{cs//100%60:02}.{cs%100:02}"


def literal(text):
    return text.replace("\\","\\\u200b").replace("{",r"\{").replace("}",r"\}").replace("\n",r"\N")


class Titles:
    def __init__(self, width=1920, height=1080):
        self.lines = [f"""[Script Info]
ScriptType: v4.00+
PlayResX: {width}
PlayResY: {height}
WrapStyle: 0
ScaledBorderAndShadow: yes
[V4+ Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
Style: Main,Microsoft YaHei,70,&H00FFFFFF,&H00FFFFFF,&H900B0603,&H90000000,-1,0,0,0,100,100,0,0,1,3,3,2,95,95,97,1
[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text"""]

    def add(self, start, stop, text, style=""):
        if start>=stop:
            raise ValueError("Cue too short to display at 60 fps")
        self.lines.append(f"Dialogue: 0,{ass_time(start)},{ass_time(stop)},Main,,0,0,0,,{style}{literal(text)}")

    def save(self, file):
        file.write_text("\n".join(self.lines)+"\n",encoding="utf-8-sig")


def title_layer(path, url, frames):
    """Read the title sequence as data. Keep lyric timing independent of custom titles."""
    data = path.read_text("utf-8-sig").strip()
    if not re.search(r"(?mi)^Style:\s*Main,", data) or not re.search(r"(?mi)^\[Events\]", data):
        raise ValueError("Title ASS needs a Main style for lyrics and an [Events] section")
    addresses = []
    for line in data.splitlines():
        if not line.startswith("Dialogue:"):
            continue
        row = line.split(",",9)
        if len(row)!=10:
            raise ValueError("Invalid title ASS dialogue")
        start, stop = [sum(float(v)*m for v,m in zip(t.split(":"),(3600,60,1))) for t in row[1:3]]
        if not 0 <= start < stop <= frames/FPS + .01:
            raise ValueError("Title outside the audio timeline")
        if url in re.sub(r"\{[^{}]*\}", "", row[9]):
            addresses.append((start,stop))
    edge = min(10,frames/FPS/3)
    if not any(a<edge for a,b in addresses) or not any(b>frames/FPS-edge for a,b in addresses):
        raise ValueError("Include the project URL at both ends of the title ASS")
    return data


def overlay(args, cues, frames, folder, gear, qr, titles=None):
    script = Titles()
    if titles:
        script.lines = [titles]
    for a,b,text in cues:
        script.add(round(a*FPS/1000),min(frames,round(b*FPS/1000)),text)
    if titles:
        script.save(folder/"film.ass")
        return frames
    span = min(3*FPS, frames//2)
    ending = min(6*FPS,max(span,frames-round(cues[-1][1]*FPS/1000)))
    for start,stop in ([(0,frames)] if frames<6*FPS else [(0,span),(frames-ending,frames)]):
        left = gear if start==0 else qr
        x = 553 if left else 960
        room = 910 if left else 1640
        name = f"{args.project}  {args.version}".strip()
        size = min(156,int(room/max(1,len(name)*.68)))
        line = min(78, int(room/max(1,len(args.title))))
        address = min(64,int(room/(len(args.url)*.56)))
        script.add(start,stop,name,fr"{{\an5\pos({x},325)\fnSegoe UI Black\fs{size}\bord4\shad5}}")
        script.add(start,stop,args.title,fr"{{\an5\pos({x},483)\fs{line}\bord4}}")
        script.add(start,stop,args.url,fr"{{\an5\pos({x},630)\fs{address}\1c&HFFE69C&\bord4}}")
    script.save(folder/"film.ass")
    return frames-ending


def covers(args, folder, library, shots):
    dst = folder/"covers"
    dst.mkdir()
    for i,theme in enumerate(THEMES):
        for ratio in args.ratios:
            w,h = SIZES[ratio]
            tall = h>w
            orientation = "竖版" if tall else "横版"
            prefix = dst/f"{orientation}-{theme}-{ratio.replace(':','x')}"
            raw = library/"03_Brand"/"Covers"/"Vertical"/(theme+"-Background.png")
            use_raw = tall and raw.is_file() and not (args.clips or args.shots)
            scene = sorted((library/"01_Visuals").glob(["02_*","01_*","03_*"][i]+".mp4"))
            if use_raw:
                inputs = ["-i",raw]
            else:
                clip = scene[0] if scene and not (args.clips or args.shots) else shots[i%len(shots)][2]
                seek = max(0,float(probe(clip)["format"]["duration"])-.05)*[.50,.42,.58][i]
                inputs = ["-ss",str(seek),"-i",clip]
            sw,sh = w//2,h//2
            design = Titles(sw,sh)
            y = int(sh*([.635,.475,.235][i] if tall else [.58,.48,.60][i]))
            # ASS uses half-resolution coordinates. Keep extra padding inside the central 4:3 crop.
            crop_width = sw if tall else sh*4//3
            text_width = crop_width - 2*(crop_width//12)
            # Anchor the entire block to an inner edge, leaving room for the scene.
            align = 5 if tall else (4 if args.cover_align[i]=="left" else 6)
            x = sw//2 + (align-5)*(text_width//2)
            def fit(text, limit):
                # Allow for wide glyphs, outline and shadow, including long release tags.
                return min(limit, max(1, int(text_width / (1.12*max(1,len(text))))))
            size = fit(args.project, min(round(sw*.156),195))
            color = ["ACDFFF","FFF4AF","BCD9FF"][i]
            design.add(0,60,args.project,fr"{{\an{align}\pos({x},{y})\fs{size}\fnSegoe UI Black\bord5\shad6\1c&H{color}&}}")
            title_size = fit(args.title, 125)
            design.add(0,60,args.title,fr"{{\an{align}\pos({x},{y+int(.89*size)})\fs{title_size}\bord5\shad5}}")
            if args.version:
                version_size = fit(args.version, 58)
                design.add(0,60,args.version,fr"{{\an{align}\pos({x},{y+int(.89*size+max(80,title_size))})\fs{version_size}\bord3\1c&H{color}&}}")
            design.save(prefix.with_suffix(".ass"))
            offset = ":y=0" if use_raw and i==0 else ""
            run(*inputs,"-vf",f"scale={w}:{h}:force_original_aspect_ratio=increase,crop={w}:{h}{offset},setsar=1,ass={prefix.stem}.ass",
                "-frames:v","1","-c:v","mjpeg","-q:v","3","-pix_fmt","yuvj444p",
                "-update","1",prefix.with_suffix(".jpg"),cwd=dst)
            image = probe(prefix.with_suffix(".jpg"))["streams"][0]
            if (image["width"],image["height"]) != (w,h):
                raise ValueError("Cover size mismatch")


def duration_fields(f, start, end):
    while start+8<=end:
        f.seek(start)
        size, key = struct.unpack(">I4s",f.read(8))
        data = start+8
        if size==1:
            size = int.from_bytes(f.read(8),"big")
            data += 8
        if not size:
            size = end-start
        if not data<=start+size<=end:
            raise ValueError("Bad MP4 atom")
        if key in (b"moov",b"trak",b"edts"):
            yield from duration_fields(f,data,start+size)
        if key in (b"mvhd",b"tkhd",b"elst"):
            f.seek(data)
            width = 8 if f.read(1)==b"\x01" else 4
            if key==b"elst":
                f.seek(data+4)
                if int.from_bytes(f.read(4),"big")!=1:
                    raise ValueError("Expected a single MP4 edit")
                pos = data+8
            else:
                pos = data+4+width*2+(8 if key==b"tkhd" else 4)
            f.seek(pos)
            yield pos,width,int.from_bytes(f.read(width),"big")
        start += size


def finish(path, length, frames, audio):
    # Restrict the last frame to the WAV end using presentation metadata only.
    with path.open("r+b") as f:
        fields = list(duration_fields(f,0,path.stat().st_size))
        if len(fields)!=3+2*audio or any(abs(span-length)>=STEP for _,_,span in fields):
            raise ValueError(f"Unexpected presentation length in {path}")
        for pos,width,_ in fields:
            f.seek(pos)
            f.write(length.to_bytes(width,"big"))
    streams = probe(path)["streams"]
    video = streams[0]
    if (video["width"],video["height"],video["r_frame_rate"],int(video["nb_frames"]))!=(3840,2160,"60/1",frames):
        raise ValueError("Video frame count or size mismatch")
    if len(streams)!=1+audio or any(s["duration_ts"]!=length or s["time_base"]!="1/48000" for s in streams):
        raise ValueError("Stream duration mismatch")


def render(args, dst, timeline, length, frames, qr, ending):
    codec = ["-c:v","libx264","-preset","veryfast","-crf","17"]
    if args.encoder!="cpu":
        gpu = ["-c:v","h264_nvenc","-preset","p5","-rc","vbr","-cq","16","-b:v","0"]
        try:
            run("-f","lavfi","-i","color=size=3840x2160:rate=60","-frames:v","1",*gpu,"-f","null","-")
            codec = gpu
        except subprocess.CalledProcessError:
            if args.encoder=="gpu":
                raise
            print("NVENC unavailable, using libx264")
    codec += ["-pix_fmt","yuv420p","-color_primaries","bt709","-colorspace","bt709","-color_trc","bt709",
              "-bsf:v","h264_metadata=colour_primaries=1:transfer_characteristics=1:matrix_coefficients=1"]
    mux = ["-movie_timescale",CLOCK,"-video_track_timescale",CLOCK,"-use_editlist","1","-movflags","+faststart"]
    clean = dst/"clean.mp4"
    with tempfile.TemporaryDirectory(dir=dst) as temp:
        parts = Path(temp)
        files = []
        for index,(_,count,clip) in enumerate(timeline):
            part = parts/f"{index:04}.mp4"
            print(f"{index+1}/{len(timeline)}  {clip.name}  {count} frames",flush=True)
            run("-stream_loop","-1","-i",clip,"-map","0:v:0","-an","-vf",
                "fps=60,scale=3840:2160:force_original_aspect_ratio=increase,crop=3840:2160,setsar=1",
                "-frames:v",count,*codec,"-bf","0","-video_track_timescale",CLOCK,"-movie_timescale",CLOCK,part)
            files.append(f"file {part.name}")
        (parts/"cuts.txt").write_text("\n".join(files)+"\n",encoding="ascii")
        run("-f","concat","-safe","1","-i","cuts.txt","-c","copy",*mux,clean,cwd=parts)
    film = dst/"release.mp4"
    video = ["-map","0:v:0","-vf","ass=film.ass"]
    if qr:
        graph = f"[2:v]scale=518:518:flags=neighbor[q];[0:v][q]overlay=2630:690:enable='gte(n,{ending})',ass=film.ass[out]"
        video = ["-i",qr,"-filter_complex",graph,"-map","[out]"]
    run("-i",clean,"-i",args.audio,*video,"-map","1:a:0",*codec,
        "-af",f"aresample=48000,atrim=end_sample={length}","-c:a","aac","-b:a","320k",*mux,film,cwd=dst)
    finish(film,length,frames,True)
    finish(clean,length,frames,False)
    run("-i",film,"-map","0:v:0","-map","0:a:0","-f","null","-")


def main():
    global FF, PROBE
    configure_utf8_stdio()
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--audio", type=Path, required=True)
    parser.add_argument("--srt", type=Path, required=True)
    parser.add_argument("--title",required=True,help="Video title explicitly supplied by the user")
    parser.add_argument("--title-ass",type=Path,help="Custom timed ASS for this cut, including opening and closing URLs")
    parser.add_argument("--project",default="GAI")
    parser.add_argument("--version",default="")
    parser.add_argument("--url",default=URL)
    parser.add_argument("--library",type=Path,default=Path("songs/GAI-4K-Assets"))
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--clips",type=Path)
    group.add_argument("--shots",type=Path)
    parser.add_argument("--cover-align",nargs=3,choices=["left","right"],default=["left","right","left"],
                        help="Landscape text anchors inside the 4:3 crop, in Whale, Aurora, PixelCity order")
    parser.add_argument("--ratios",nargs="+",choices=list(SIZES),default=list(SIZES))
    parser.add_argument("--output","-o",type=Path)
    parser.add_argument("--encoder",choices=["auto","cpu","gpu"],default="auto")
    parser.add_argument("--plan",action="store_true")
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--no-covers",action="store_true")
    modes.add_argument("--covers-only",action="store_true")
    args = parser.parse_args()
    if not args.title.strip() or args.title.splitlines() != [args.title]:
        parser.error("--title must be a non-empty, single-line video title")
    FF = resolve_ffmpeg(Path(__file__))
    PROBE = resolve_ffprobe(FF)
    if not args.audio.is_file():
        parser.error(f"--audio must specify an existing music file: {args.audio}")
    if not args.srt.is_file() or args.srt.suffix.lower() != ".srt":
        parser.error(f"--srt must specify an existing .srt file: {args.srt}")
    args.audio = args.audio.resolve()
    source = args.srt.resolve()
    if args.project!="GAI" and args.url==URL:
        parser.error("Set --url for this project")
    if urlsplit(args.url).scheme not in ("https","http") or not urlsplit(args.url).netloc:
        parser.error("Expected a project URL")
    if any("\n" in v or "\r" in v for v in (args.url,args.project,args.version)):
        parser.error("Use single-line titles and URL")
    length = samples(args.audio)
    if length<STEP:
        parser.error("Audio shorter than one frame")
    try:
        cues = read_srt(source,length)
    except ValueError as exc:
        parser.error(f"--srt: {exc}")
    frames = math.ceil(length/STEP)
    try:
        titles = title_layer(args.title_ass,args.url,frames) if args.title_ass else None
    except (OSError,ValueError) as exc:
        parser.error(f"--title-ass: {exc}")
    library = args.library.resolve()
    root = args.clips.resolve() if args.clips else library/"01_Visuals"
    clips = sorted(f for f in root.glob("*") if f.suffix.lower() in (".mp4",".mov",".mkv",".webm"))
    def brand(name):
        path = library/"03_Brand"/name
        if not args.clips and args.project=="GAI" and path.exists():
            return path
    shots = schedule(clips,cues,frames,args.shots,brand("03_Gear_Clear.mp4"),brand("05_Signal_Wave.mp4"))
    report = dict(audio=str(args.audio),srt=str(source),
                  seconds=length/CLOCK,frames=frames,
                  cues=len(cues),title=args.title,project=args.project,version=args.version,url=args.url,
                  shots=[dict(start=n/FPS,file=str(p),frames=k) for n,k,p in shots])
    if titles:
        report["title_ass"] = str(args.title_ass.resolve())
    if args.plan:
        if args.covers_only:
            report = dict(title=args.title,ratios=args.ratios,cover_count=len(THEMES)*len(args.ratios))
        print(json.dumps(report,ensure_ascii=False,indent=2))
        return
    suffix = "-covers" if args.covers_only else ""
    dest = (args.output or args.audio.parent/"video-generate"/(args.audio.stem+suffix)).resolve()
    dest.parent.mkdir(parents=True,exist_ok=True)
    if dest.exists():
        parser.error(f"Output already exists. Choose a fresh --output directory: {dest}")
    with tempfile.TemporaryDirectory(dir=dest.parent) as temp:
        dst = Path(temp)/"result"
        dst.mkdir()
        if not args.no_covers:
            covers(args,dst,library,shots)
        if not args.covers_only:
            shutil.copyfile(source,dst/"lyrics.srt")
            (dst/"timeline.json").write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding="utf-8")
            qr = brand("GAI-GitHub-QR.png") if not titles and args.url==URL and frames>=6*FPS else None
            ending = overlay(args,cues,frames,dst,shots[0][2].name=="03_Gear_Clear.mp4",qr,titles)
            render(args,dst,shots,length,frames,qr,ending)
        dst.rename(dest)
    print(dest/("covers" if args.covers_only else "release.mp4"))


if __name__=="__main__":
    main()
