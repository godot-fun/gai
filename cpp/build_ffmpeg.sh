#!/usr/bin/env bash
# Build the local playback SDK from an unmodified FFmpeg release. Run with bash.
set -euo pipefail

# video_build.py reads FFMPEG_VERSION directly.
FFMPEG_VERSION=9.1
FFMPEG_SHA256=1a4d394ae63d190a526cd052eb4415c156b5c5e2df37efab41a7de0b8fde2433

archive="ffmpeg-$FFMPEG_VERSION.tar.xz"
cpp_dir="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$cpp_dir/.." && pwd)/.dependency/ffmpeg-dev"
mkdir -p "$root"
cd "$root"
if [[ ! -f "$archive" ]]; then
    curl --fail --location --retry 2 "https://ffmpeg.org/releases/$archive" -o "$archive.part"
    mv "$archive.part" "$archive"
fi
# Check cached archives too. The version and digest must describe the same release.
if command -v sha256sum >/dev/null; then
    echo "$FFMPEG_SHA256  $archive" | sha256sum -c -
else
    echo "$FFMPEG_SHA256  $archive" | shasum -a 256 -c -
fi

# Keep platform and architecture names aligned with SCons SDK lookup.
# Android selects a cross toolchain. Desktop builds use the host toolchain.
options=()
arch="$(uname -m)"
case "$arch" in aarch64) arch=arm64 ;; esac
case "${1:-$(uname -s)}" in
    MINGW*|MSYS*|windows)
        platform=windows
        arch=x86_64
        options+=(--toolchain=msvc)
        command -v cl >/dev/null || { echo "Start bash from an x64 VS Developer shell." >&2; exit 1; }
        ;;
    Linux|linux)
        platform=linux
        command -v patchelf >/dev/null || { echo "Install patchelf first." >&2; exit 1; }
        ;;
    Darwin|macos)
        platform=macos
        options+=(--install-name-dir=@loader_path)
        ;;
    android)
        platform=android
        arch=arm64
        tools="${ANDROID_NDK_ROOT:?Set ANDROID_NDK_ROOT}/toolchains/llvm/prebuilt/${NDK_HOST:-linux-x86_64}/bin"
        options+=(--target-os=android --arch=aarch64 --enable-cross-compile
            "--cc=$tools/aarch64-linux-android${ANDROID_API:-24}-clang" "--ar=$tools/llvm-ar"
            "--nm=$tools/llvm-nm" "--ranlib=$tools/llvm-ranlib" "--strip=$tools/llvm-strip")
        ;;
    *) echo "Unsupported platform" >&2; exit 1 ;;
esac
# Keep installed headers and libraries separate from each target's source tree.
prefix="$root/$FFMPEG_VERSION/$platform/$arch"
build="$root/build-$FFMPEG_VERSION-$platform-$arch"
mkdir -p "$build"
# Python 3.12+ also works on Windows installations without GNU tar/xz.
python_bin="${PYTHON:-python3}"
if [[ "$platform" == windows && -f "$root/../python/python.exe" ]]; then
    python_bin="$root/../python/python.exe"
fi
"$python_bin" -c 'import sys,tarfile
with tarfile.open(sys.argv[1]) as src:
    src.extractall(sys.argv[2],filter="data")' "$archive" "$build"
cd "$build/ffmpeg-$FFMPEG_VERSION"
# Start with an explicit feature set so host packages cannot change the runtime.
# The player uses local MOV-family input, H.264 video and optional AAC audio.
# Shared builds supply the libraries listed in gai_cpp.gdextension. Keep the
# matching source archive for release alongside the application.
./configure "${options[@]}" --prefix="$prefix" \
    --disable-autodetect --disable-everything --disable-programs --disable-doc \
    --disable-debug --disable-network --disable-avdevice --disable-avfilter \
    --disable-static --enable-shared --enable-protocol=file --enable-demuxer=mov \
    --enable-decoder=h264,aac --enable-parser=h264,aac
make -j"${JOBS:-8}"
make install
# Each Linux library must resolve its own dependencies beside the extension.
if [[ "$platform" == linux ]]; then
    for lib in "$prefix"/lib/lib*.so; do
        patchelf --set-rpath '$ORIGIN' "$(readlink -f "$lib")"
    done
fi
mkdir -p "$cpp_dir/bin"
# Package the license from the same source tree as the installed runtime.
cp COPYING.LGPLv2.1 "$cpp_dir/bin/LICENSE.LGPL"
echo "Installed $prefix"
