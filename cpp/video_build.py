"""Build the video sources into gai_cpp and stage the required FFmpeg libraries."""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent
LIBRARIES = ["avcodec", "avformat", "avutil", "swresample", "swscale"]


def ffmpeg_version():
    script = (ROOT / "build_ffmpeg.sh").read_text(encoding="utf-8")
    pin = re.search(r"^FFMPEG_VERSION=(\S+)", script, re.MULTILINE)
    if not pin:
        raise RuntimeError("Invalid FFMPEG_VERSION in cpp/build_ffmpeg.sh")
    return pin.group(1)


def runtime_files(platform):
    manifest = (ROOT / "gai_cpp.gdextension").read_text(encoding="utf-8")
    dependencies = manifest.partition("[dependencies]")[2]
    return re.findall(rf'^\s*"res://cpp/bin/{re.escape(platform)}/([^"/]+)"\s*:', dependencies, re.MULTILINE)


def shader_header(target, source, env):
    code = Path(source[0].abspath).read_text(encoding="utf-8-sig")
    Path(target[0].abspath).write_text(
        'static constexpr char yuv_to_rgb_shader_glsl[] = R"GLSL(' + code + ')GLSL";\n',
        encoding="utf-8", newline="\n",
    )


def add_video(env):
    platform, arch = env["platform"], env["arch"]
    sdk = ROOT.parent / ".dependency/ffmpeg-dev" / ffmpeg_version() / platform / arch
    runtime = sdk / ("bin" if platform == "windows" else "lib")

    env.Append(CPPPATH=[str(sdk / "include")], LIBS=LIBRARIES)
    env.PrependUnique(LIBPATH=[str(sdk / "lib"), str(runtime)])
    if platform == "linux":
        env.Append(RPATH=[r"\$$ORIGIN"])

    # SCons tracks this generated header through the stream's #include.
    env.Command("src/video/yuv_to_rgb.glsl.gen.h", "src/video/yuv_to_rgb.glsl", shader_header)
    objects = env.SharedObject(env.Glob("src/video/*.cpp"))

    # Copy the actual shared objects even when their SONAMEs are symlinks.
    staged = [
        env.InstallAs(f"bin/{platform}/{name}", str((runtime / name).resolve()))
        for name in runtime_files(platform)
    ]
    return objects, staged
