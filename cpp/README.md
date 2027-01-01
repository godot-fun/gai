# C++ (godot-cpp)

GAI supports [godot-cpp](https://github.com/godotengine/godot-cpp) GDExtensions for Godot 4.8. Native classes live under `cpp/` and are loaded through `gai_cpp.gdextension`.

## Layout

```
cpp/
├── SConstruct              # Build entry (SCons)
├── video_build.py          # Video compilation and FFmpeg runtime libraries
├── build_ffmpeg.sh         # Build the pinned FFmpeg SDK and copy its license
├── gai_cpp.gdextension     # Godot loader (not under addons/)
├── src/                    # C++ sources (ignored by Godot via .gdignore)
│   ├── video/              # FFmpeg decoding and Godot video streams
│   ├── summator.*
│   ├── global_hotkey.*
│   ├── native_os.*
│   └── register_types.*
└── bin/<platform>/         # Built shared libraries
```

Upstream godot-cpp is cloned to `.dependency/godot-cpp/` (same isolation model as other toolchains under `.dependency/`). That directory is gitignored; each machine clones it locally.

## Key files

These are the pieces that wire godot-cpp into this Godot project. Business classes (`Summator`, `GlobalHotkey`, `NativeOS`) sit under `src/` and are secondary to this bootstrap chain.

| File | Role |
| --- | --- |
| [`.godot/extension_list.cfg`](../.godot/extension_list.cfg) | Tells Godot **which** `.gdextension` files to load at startup. One line: `res://cpp/gai_cpp.gdextension`. Committed so headless/CI work without opening the editor first. |
| [`cpp/gai_cpp.gdextension`](gai_cpp.gdextension) | GDExtension manifest: `entry_symbol`, Godot version, and **per-platform library paths** under `bin/`. Godot reads this; it does not compile anything. |
| [`cpp/SConstruct`](SConstruct) | SCons build entry. Points at `../.dependency/godot-cpp`, sets `api_version=4.8`, compiles `src/*.cpp` and `src/video/*.cpp`, writes `bin/<platform>/gai_cpp.*.dll\|so\|dylib`. |
| [`cpp/src/register_types.cpp`](src/register_types.cpp) | C++ entry matching `entry_symbol` (`gai_cpp_library_init`). Registers classes with `ClassDB`, creates/destroys the `GlobalHotkey` and `NativeOS` Engine singletons on init/terminate. |
| [`.dependency/godot-cpp/`](../.dependency/godot-cpp/) | Upstream bindings (not in git). Headers + static lib your extension links against. Clone once per machine. |
| [`cpp/bin/<platform>/…`](bin/) | Built shared library that `[libraries]` in the `.gdextension` file points to. Without a matching binary, native classes never appear in GDScript. |

Load order at runtime:

```text
extension_list.cfg
  → gai_cpp.gdextension
    → bin/.../gai_cpp.*.dll (entry: gai_cpp_library_init)
      → register_types.cpp registers Summator / GlobalHotkey / NativeOS / FFmpegVideoStream
```

Build order when developing C++:

```text
.dependency/godot-cpp  (+ VS / clang)
  → scons in cpp/ (SConstruct)
    → updates bin/
      → restart Godot (or rely on reloadable) to pick up the new library
```

## Prerequisites

- Godot **4.8+** (matches `compatibility_minimum` and `api_version=4.8`)
- Visual Studio C++ toolset (Windows), or clang / gcc on other platforms
- Default Python at `.dependency/python/` (manifest entry `python`)
- SCons at `.dependency/scons/` — its `.venv` is created from `.dependency/python/`, not host Python
- godot-cpp under `.dependency/godot-cpp/`
- [FFmpeg SDK](#build-the-playback-sdk) matching the pinned release and target architecture

Always invoke the SCons binary under `.dependency/scons/.venv/` (see Build). Do not use a system `scons` or a venv based on host `python` / `py`.

```bash
# If scons is missing: create the venv with default python, then install scons
.dependency\python\python.exe -m venv .dependency\scons\.venv
.dependency\scons\.venv\Scripts\python.exe -m pip install scons

# godot-cpp: master + api_version=4.8 (see Build). Depth-1 clone is enough to compile.
git clone --depth 1 https://github.com/godotengine/godot-cpp.git .dependency/godot-cpp
```

## Local MP4 playback

The native classes live in [src/video](src/video) and register through the same
`gai_cpp_library_init` entry as NativeOS. The default SDK decodes H.264 and optional
AAC in MP4. It uses Godot FileAccess, so a local absolute path works without importing
the clip. A path inside an exported PCK must be included as a raw file.

```gdscript
func play_mp4(player: VideoStreamPlayer, path: String) -> void:
	var stream := await VideoHelper.async_create_stream(path)
	if stream == null:
		return
	player.stream = stream
	player.play()
	pass
```

Each player owns an independent decoder. The helper opens the file and reads FFmpeg metadata
on a worker before the player creates its texture. Decoding runs on a worker with bounded queues and coalesced seeks.
Compatibility uses FFmpeg swscale and ImageTexture. RenderingDevice can upload planar
YUV420 and convert it with a compute shader. Both paths decode video on the CPU.

### Application preview

Use `VideoPreviewWindow.show_window(path)` for a standalone preview, or embed
[`VideoViewer`](../agent/ui/feedback/VideoViewer.gd) in a container. Both use the
same [stream factory](../zfoo/resource/VideoHelper.gd).

```gdscript
func preview_video(path: String) -> void:
	VideoPreviewWindow.show_window(path)
	pass

func play_in_panel(viewer: VideoViewer, path: String) -> bool:
	return viewer.show_video(await VideoHelper.async_create_stream(path))
```

The host connects `fullscreen_requested` and calls `set_fullscreen(enabled)` to
update the button. The preview window handles Space, F11 and Escape. Dragging
the timeline pauses the clock and preserves the previous playback state on
release. Paused seeks present the target frame on the main thread without
mixing audio. Call `clear_video()` to release a stream while keeping the viewer.

The preview accepts local MP4, M4V and MOV files with supported codecs. OGV
uses Godot's Theora player with seeking disabled. Run `test/resource/ResourceTest.tscn`,
`test/cpp/CppTest.tscn` and `agent/test/ui/UiTest.tscn` for coverage. Running
the native tests with a display also verifies frame changes by texture readback.

The workspace tree opens playable videos in a read-only
[`EditorVideoView`](../agent/app/editor/view/EditorVideoView.gd). Switching tabs
releases the decoder and keeps the seek position, playback state and volume in
memory. Fullscreen uses a separate window. Local Markdown video links open
`VideoPreviewWindow`. File messages follow the configured editor preference,
and asset reports open supported files in the built-in editor.
Other formats continue through the previous file handlers. The editor, chat and
link tests run in `agent/test/editor/EditorTest.tscn`, `agent/test/views/UiTest.tscn`
and `agent/test/markdown/MarkdownTest.tscn`.

### Markdown and attachment video thumbnails

[`VideoThumbnailCache`](../agent/manager/cache/VideoThumbnailCache.gd) loads
cached PNGs on a serial worker. For a missing or corrupt PNG it calls
`VideoHelper.read_first_frame(path, max_edge)` on the serial worker. The native
`FFmpegVideoStream.get_first_frame(max_edge)` decodes the first displayable
frame without starting a player, mixing audio or requesting a rendering device.
FFmpeg scales directly to RGBA, preserving the aspect ratio. The main thread
uploads the texture. Local video links and image-style embeds render at their
source positions, sharing the same inline image layout. The play glyph is blended
into the display copy only. File and asset messages open videos from their links.

Each Markdown label shares one texture per URL. Chat stores PNGs with a 640-pixel maximum edge under
`Workspace.get_shared_data_dir("cache/video_covers")`. Cache cleanup targets
128 MiB. The PNG filename uses the SHA-256 hash of the normalized video path.
Cache hits skip source file checks, so replacing a clip at the same path can
leave its old cover visible until the cached PNG is removed and the tile reloads.
Remote links, Theora files and unreadable clips retain their text links.

### Build the playback SDK

The checked-in Windows DLLs run without an SDK. To rebuild the extension, first run
`bash cpp/build_ffmpeg.sh` from the repository root. The script downloads its pinned
FFmpeg release, verifies the SHA-256 checksum and installs a shared
SDK under `.dependency/ffmpeg-dev/<version>/<platform>/<arch>`. The command-line
ffmpeg installed for agent tools is independent. No extra godot-cpp checkout is required.

Use Bash, curl, GNU Make, Python 3.12+ and NASM on x86. Set `JOBS` for parallel builds.
On Windows start Git Bash or MSYS2 from an x64 Visual Studio Developer shell with
`cl`, MSYS GNU Make and NASM on PATH. The script uses the repository Python on Windows.

| Target | SDK build from root | SCons options from cpp/ |
| --- | --- | --- |
| Windows x86_64 | `bash cpp/build_ffmpeg.sh windows` | `platform=windows arch=x86_64` |
| Linux x86_64 | `bash cpp/build_ffmpeg.sh linux` with patchelf | `platform=linux arch=x86_64` |
| macOS native | `bash cpp/build_ffmpeg.sh macos` with Xcode tools | `platform=macos arch=arm64` or `arch=x86_64` matching the host |
| Android arm64 | `bash cpp/build_ffmpeg.sh android` with ANDROID_NDK_ROOT on Linux | `platform=android arch=arm64` with the same NDK |

Use one architecture per platform output directory. A universal Mac export needs
universal builds of both the extension and every dylib. Linux uses $ORIGIN and
macOS uses @loader_path. The manifest lists export dependencies for each platform.
Only Windows has a project export preset. Validate each target on its own OS.

Every `gai_cpp` build uses the SDK installed by `build_ffmpeg.sh` for the
pinned FFmpeg version, target platform and architecture.
SCons builds the video sources and stages all five shared libraries alongside
`gai_cpp`. Distribute them together so Godot can load the extension.

### Updating FFmpeg

1. Verify the upstream release and update `FFMPEG_VERSION` and `FFMPEG_SHA256` in [build_ffmpeg.sh](build_ffmpeg.sh). Keep `FFMPEG_VERSION` unquoted so SCons can read it directly.
2. Rebuild the SDK. Update the five filenames per target in the [manifest](gai_cpp.gdextension) when ABI majors change. SCons and the Windows packaging scripts read this list.
3. Adapt [video_decoder.cpp](src/video/video_decoder.cpp) to the new FFmpeg API and [ffmpeg_video_stream.cpp](src/video/ffmpeg_video_stream.cpp) for Godot API changes. The code targets the pinned release directly.
4. Rebuild debug and release. Replace the versioned Windows runtime files, remove obsolete ABI files, review the third-party notices in [LICENSE](../LICENSE) and run the tests below.
5. The SDK build copies `COPYING.LGPLv2.1` from the FFmpeg source tree to [bin/LICENSE.LGPL](bin/LICENSE.LGPL). Commit this file with the runtime libraries. `export.ps1` includes both in the Windows archive.
6. Publish the matching `.dependency/ffmpeg-dev/ffmpeg-<version>.tar.xz` as a separate asset on the same release page as the Windows application. Link to the archive and the release tag's [build script](build_ffmpeg.sh) in the release notes.

## Build

From `cpp/`, in a Visual Studio Developer shell (or after `vcvars64.bat`):

```bash
cd cpp
..\.dependency\scons\.venv\Scripts\scons.exe api_version=4.8 target=template_debug
```

Release (needed for exported games; debug DLL alone is not enough):

```bash
..\.dependency\scons\.venv\Scripts\scons.exe api_version=4.8 target=template_release
```

The Windows **debug** DLL under `cpp/bin/windows/` is committed so a fresh clone can run/tests without compiling. After changing C++ sources, rebuild and commit the updated DLL when you want others to pick it up without building.

## Loading the extension

`.godot/extension_list.cfg` lists `res://cpp/gai_cpp.gdextension` and **is committed**. Headless runs and CI need that file; opening the project in the editor also regenerates it.

Without a matching binary for the current platform/target, Godot logs a GDExtension load error and native classes are missing.

## Usage

Native types are registered by the extension. `GlobalHotkey` and `NativeOS` are **Engine singletons** (use `GlobalHotkey.method(...)` / `NativeOS.method(...)`, do not `.new()`). `Summator` is a normal `RefCounted` class.

### Summator

```gdscript
var s := Summator.new()
s.add(10)
s.add(20)
print(s.get_total())  # 30
s.reset()
```

### GlobalHotkey (Windows)

OS-level hotkeys that fire even when the Godot window is in the background. Register and cancel at any time:

| Method / signal | Role |
| --- | --- |
| `register_hotkey(id, key, modifiers) -> bool` | Add or **replace** binding for `id` |
| `unregister_hotkey(id) -> bool` | Cancel one binding |
| `unregister_all()` | Cancel every binding |
| `is_registered(id) -> bool` | Query one id |
| `get_registered_ids() -> PackedInt32Array` | All registered ids |
| `is_key_supported(key) -> bool` | Whether `key` maps to a Windows VK |
| `hotkey_pressed(id)` | Signal on the main thread when the combo is pressed |
| `hotkey_released(id)` | Signal when the primary key or a required modifier is released (`GetAsyncKeyState` poll) |
| `is_hotkey_held(id)` | True between pressed and released |

```gdscript
func _ready() -> void:
	GlobalHotkey.hotkey_pressed.connect(on_hotkey_pressed)
	GlobalHotkey.hotkey_released.connect(on_hotkey_released)
	# id, key, modifiers (KEY_MASK_* OR-ed together)
	if not GlobalHotkey.is_key_supported(KEY_Z):
		return
	GlobalHotkey.register_hotkey(1, KEY_Z, KEY_MASK_CTRL | KEY_MASK_ALT)
	pass

func on_hotkey_pressed(id: int) -> void:
	if id == 1:
		print("hold start")
	pass

func on_hotkey_released(id: int) -> void:
	if id == 1:
		print("hold end")
	pass

func _exit_tree() -> void:
	GlobalHotkey.unregister_hotkey(1)
	# or: GlobalHotkey.unregister_all()
	pass
```

Notes:

- `register_hotkey` with an existing `id` replaces that binding.
- Returns `false` if the key has no Windows VK (same gaps as Godot's `KeyMappingWindows::vk_map`, e.g. shifted punctuation like `KEY_EXCLAM`) or the OS rejects the combo (often already taken).
- Auto-repeat is suppressed (`MOD_NOREPEAT`). Press is from `RegisterHotKey`; release is detected each frame with `GetAsyncKeyState` (Win32 has no hotkey key-up message).
- **Linux / macOS:** not implemented yet; `register_hotkey` returns false.

### NativeOS (Windows)

Native OS helpers for the foreground app while Godot is unfocused:

| Method | Role |
| --- | --- |
| `paste_clipboard()` | Synthesize Ctrl+V into the foreground window (after clipboard set) |
| `apply_title_bar_dark_mode(window_id, dark_mode)` | Windows DWM immersive dark title bar; returns `bool` |
| `set_browser_window_visible(process_id, visible, activate = true)` | Hide or show Camoufox windows under the server PID. Showing requests the foreground for one window. The count excludes focus-only changes. |
| `focus_browser_window(process_id)` | Request the foreground for a visible, activatable Camoufox window. Returns false if none is ready or Windows denies activation. |
| `restore_browser_window(process_id)` | Restore one minimized browser window and request the foreground. Returns true once a restore is requested, even if Windows denies activation. |
| `drag_files(paths)` | Start a native OLE `CF_HDROP` file drag and block until drop/cancel; returns whether copied |

```gdscript
DisplayServer.clipboard_set("hello")
NativeOS.paste_clipboard()
```

Notes:

- `paste_clipboard` uses Win32 `SendInput` (Ctrl+V). Put text on the clipboard first (`DisplayServer.clipboard_set`).
- Pass the web server PID to the browser helpers on the main thread. With internal window control, Camoufox restores its own styles and visibility. Godot then calls `focus_browser_window` while it still has focus.
- The native fallback masks new windows with a WinEvent hook while hidden. On show, it skips untitled Firefox helpers and synchronously shows or restores one target before asking Windows for the foreground. Pass `activate = false` for background synchronization.
- **Linux / macOS:** `paste_clipboard` and the browser window helpers are not implemented and return a no-op.

### Desktop automation (Windows)

Rebuild the debug DLL with the repository SCons command above when changing native bindings.

- Godot captures the full monitor under the pointer. Map preview coordinates through the
  captured monitor rectangle, including the desktop offset.
- `send_screen_input(action)` checks focus within a single drag or text input. Pointer positions
  may be anywhere on the captured monitor. Keyboard input goes to the focused external application.
  Always call `release_inputs()` on batch exit.
- Other platforms expose inert methods. The agent only registers `computer` on Windows.

## Test

From the repository root:

```bash
godot --headless --path . res://test/cpp/CppTest.tscn
```

For actual texture readback, also run the scene with a display and `--audio-driver Dummy`
instead of `--headless`. Exercise `--rendering-method gl_compatibility` and
`--rendering-method forward_plus --rendering-driver vulkan`. The fixtures in test/cpp
were generated with FFmpeg testsrc2 at 96x64 and 15 fps for two seconds, with a
440 Hz stereo AAC test tone or no audio. Tests exercise a Unicode external path,
audio capture, playback controls, EOF, replay and independent players.

The suite also covers `Summator`, `GlobalHotkey` registration and key mapping, and `NativeOS` file drag, title bar, and browser window checks. The headless browser tests use invalid or unrelated process IDs and leave desktop windows untouched.
