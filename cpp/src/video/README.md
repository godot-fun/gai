# Video playback

[Native extension](../../README.md) · [Quick start](#quick-start) · [Build the SDK](#build-the-playback-sdk) · [Upgrade FFmpeg](#updating-ffmpeg) · [Tests](#testing) · [Troubleshooting](#troubleshooting)

## Supported files

GAI registers video classes in [the same GDExtension](../register_types.cpp) as the other native APIs. Windows users can run the checked-in binaries. Rebuilding `gai_cpp` requires the FFmpeg SDK.

| Input | Playback | Cover | Seek in the viewer |
| --- | --- | --- | --- |
| Local MP4, M4V, MOV | FFmpeg MOV demuxer, H.264 video, optional AAC audio | First displayable frame | Yes, with a known duration |
| OGV | Godot Theora | No | Disabled |
| Other recognized video extensions | File handling depends on the host | No | No |

An extension identifies a container. A MOV file with an unsupported video codec can still fail to open. FFmpeg reads through Godot `FileAccess`. Absolute paths work without import. Include embedded clips as raw files in the exported PCK. The playback SDK has networking disabled.

## Quick start

```gdscript
func open_preview(path: String) -> VideoPreviewWindow:
	return await VideoPreviewWindow.show_window(path)

func play_in_panel(viewer: VideoViewer, path: String) -> bool:
	var stream := await VideoHelper.async_create_stream(path)
	return is_instance_valid(viewer) and viewer.show_video(stream)
```

Call these from the main thread. A failed open returns `null` from the factory. The preview window shows an alert on failure. The embedded viewer returns `false`. Call `clear_video()` to release a stream while retaining its controls. A host that reuses a view must also reject stale results after the await.

## Architecture

```mermaid
flowchart TD
    MarkdownHelper --> VideoPreviewWindow
    VideoPreviewWindow --> VideoViewer
    EditorVideoView --> VideoViewer
    VideoPreviewWindow --> VideoHelper
    EditorVideoView --> VideoHelper
    VideoHelper --> FFmpegVideoStream
    VideoHelper --> VideoStreamTheora
    VideoViewer --> VideoStreamPlayer
    VideoStreamPlayer -->|instantiate stream| FFmpegVideoStream
    VideoStreamPlayer --> VideoStreamTheora
    FFmpegVideoStream --> FFmpegVideoStreamPlayback
    FFmpegVideoStreamPlayback --> VideoDecoder
    MarkdownRender --> VideoThumbnailCache
    VideoThumbnailCache -->|cache miss| FirstFrame["VideoHelper.read_first_frame"]
    FirstFrame -->|FFmpegVideoStream.get_first_frame| VideoDecoder
    VideoDecoder --> FFmpeg
```

### Where to make a change

| Task | Start here |
| --- | --- |
| Change the native API or prepared decoder handoff | [ffmpeg_video_stream.h](ffmpeg_video_stream.h) and [registration](../register_types.cpp) |
| Fix the playback clock, frame selection, audio submission or GPU resources | [ffmpeg_video_stream.cpp](ffmpeg_video_stream.cpp) |
| Change queue ownership, stream discovery, timestamps or seek behavior | [video_decoder.h](video_decoder.h) and [video_decoder.cpp](video_decoder.cpp) |
| Change the compute shader or plane bindings | [yuv_to_rgb.glsl](yuv_to_rgb.glsl) and `YUVGPUConverter` |
| Change supported paths or asynchronous preparation | [VideoHelper](../../../zfoo/resource/VideoHelper.gd) |
| Change controls, fullscreen, window dismissal or tab restoration | [VideoViewer](../../../agent/ui/feedback/VideoViewer.gd), [VideoPreviewWindow](../../../agent/ui/feedback/VideoPreviewWindow.gd), [EditorVideoView](../../../agent/app/editor/view/EditorVideoView.gd) |
| Change inline links, covers or click handling | [MarkdownParser](../../../agent/markdown/MarkdownParser.gd), [MarkdownRender](../../../agent/markdown/MarkdownRender.gd), [MarkdownHelper](../../../agent/markdown/MarkdownHelper.gd) |
| Change disk storage or eviction | [VideoThumbnailCache](../../../agent/manager/cache/VideoThumbnailCache.gd) and [CacheManager](../../../agent/manager/cache/CacheManager.gd) |

## Playback lifecycle

```mermaid
sequenceDiagram
    participant Host as Editor or preview
    participant Helper as VideoHelper
    participant Pool as WorkerThreadPool
    participant Player as VideoStreamPlayer
    participant Decoder as VideoDecoder
    Host->>Helper: async_create_stream(path)
    Helper->>Pool: Run stream.prepare()
    Pool->>Decoder: open() and initialize codecs
    Pool-->>Helper: Error code
    Helper-->>Host: Prepared stream on success
    Host->>Player: Assign stream through VideoViewer
    Player->>Player: Instantiate playback and create texture
    Host->>Player: play()
    Player->>Decoder: First seek starts decoder thread
    loop While playing
        Player->>Decoder: Take available batches
        Player->>Player: Present due frame and submit audio
    end
```

`FFmpegVideoStream` is a shareable resource. Its first playback takes ownership of the prepared decoder if `prepared_path` still matches `file`. The resource then drops that reference. A second player, a changed path or a directly constructed stream can trigger synchronous preparation. Request a fresh stream through the helper for each asynchronous open. Finish preparation before publishing the resource to a player.

`FFmpegVideoStreamPlayback` owns the per-player clock, texture and local queues. Stopping clears queued playback data and polling. Replay seeks to zero. Releasing the player stream lets the decoder shut down once its final reference is gone.

## Threading model

| Execution context | Responsibility |
| --- | --- |
| Godot main thread | Start preparation, attach the stream, select the rendering path, update UI and submit audio through `mix_audio`. |
| WorkerThreadPool | Run `prepare()` for FFmpeg. Opening and probing can involve substantial I/O. |
| Decoder thread | Own FFmpeg reads, codec flushing, packet decoding and image conversion after playback starts. |
| Rendering thread | Create, update and release RenderingDevice resources. Queued work retains the converter and snapshots its input data. |
| Serial executor | Load or write cover PNGs and decode a single frame on a miss. |

The decoder moves batches into the player's local lists under `queue_mutex`. The consumer can then upload frames and mix samples outside the lock. The same mutex protects pending seeks and shutdown. The worker waits when either queue reaches its threshold or input ends. Taking a batch, seeking or shutting down wakes it. The destructor requests abort and joins before freeing the file and codec contexts.

## Audio and video synchronization

All playback positions, lengths and seek requests use seconds. Convert stream timestamps using the track time base and subtract the common container origin. Subtracting each track's own start would erase an intentional delay. The playback clock advances by Godot's delta while playing.

| Two-second tracks | Expected behavior |
| --- | --- |
| Audio starts 0.5 s late | Silence at the beginning, final picture held through the audio tail, total 2.5 s |
| Video starts 0.5 s late | Audio plays before the first picture, total 2.5 s |
| No audio | The video alone determines the known duration |

Duration uses the later known track end, falling back to container duration when neither end is available. A late update may skip intermediate pictures. Audio keeps a per-packet offset when Godot accepts only part of a buffer. The offset counts sample frames, while the packed array interleaves channels.

## Seeking and end of stream

1. The viewer pauses during a drag and remembers whether playback should resume. A seek clears both local queues and the decoder queues. Only the newest pending target survives.
2. The worker flushes the codecs and seeks backward. In an audio lead-in it seeks on the audio track. In an audio-only tail it caps the video target just before the video end.
3. Keep the picture whose display interval contains the target. Trim samples before the requested audio time, including a partial AAC packet.
4. While paused, Godot suspends playback updates. A temporary `process_frame` callback presents the requested picture without advancing the clock or mixing audio. During the lead-in the surface stays clear.
5. Input EOF can leave decoded data in both layers. Finish only after the decoder reports EOF with no pending seek, both layers have drained and the clock has reached the duration.

## Rendering

| Path | Frame conversion |
| --- | --- |
| Compatibility or an unsuitable planar input | CPU swscale produces RGBA for an `ImageTexture`. |
| RenderingDevice with YUV420P or YUVA420P | Upload R8 planes and dispatch the compute shader into an RGBA8 texture. |

Both paths decode on the CPU. The GPU path converts colors. Edit [yuv_to_rgb.glsl](yuv_to_rgb.glsl) and rebuild. SCons generates `yuv_to_rgb.glsl.gen.h`. Keep descriptor sets and the four-byte alpha flag consistent with the converter. Release dependent uniform sets before their textures.

## Application integration

- **Editor:** Workspace rows open read-only tabs. On deactivation the view saves position and playback state, releases the stream and retains volume on the viewer. `load_id` distinguishes an earlier open even if the same tab has already re-entered the tree.
- **Preview:** Local Markdown clicks open a transient preview. File messages follow the configured editor preference. Asset reports open supported files in the built-in editor.
- **Controls:** Space toggles playback, F11 toggles fullscreen and Escape leaves fullscreen. Controls overlay the full video area. A separate window displays the existing texture above a black backdrop. Only the toolbar changes parent. The original player keeps its clock and audio. Windows uses a borderless monitor-sized child to avoid a transparent or blank native fullscreen surface.

## Thumbnail extraction and cache

The parser puts eligible local links and image-style embeds into the inline image sequence. Each label shares a texture per URL. Automatic loading resolves direct paths only. A click can search the workspace by filename without reading candidate videos as text.

The serial executor reads a PNG keyed by the SHA-256 of the normalized path under `Workspace.get_shared_data_dir("cache/video_covers")`. A missing or unreadable PNG triggers a one-shot decode with a 512-iteration limit. The longest edge is capped at `ControlSize.IMAGE_XL` (640 pixels). The main thread blends the play badge onto the display copy and uploads it.

Cache cleanup targets 128 MiB. A hit skips source metadata checks, so overwriting a video in place can leave an old cover. Remove its cached PNG and reload the label to refresh it. An unresolved path gets a play icon. A failed decode gets the broken-image fallback. Remote videos and OGV links stay text links.

## Build the playback SDK

The checked-in Windows DLLs run without an SDK. To rebuild the extension, first run
`bash cpp/build_ffmpeg.sh` from the repository root. The script downloads its pinned
FFmpeg release, verifies the SHA-256 checksum and installs a shared
SDK under `.dependency/ffmpeg-dev/<version>/<platform>/<arch>`. The command-line
ffmpeg installed for agent tools is independent. No extra godot-cpp checkout is required.

Use Bash, curl, GNU Make, Python 3.12+ and NASM on x86. Set `JOBS` for parallel builds.
On Windows start Git Bash or MSYS2 from an x64 Visual Studio Developer shell with
`cl`, MSYS GNU Make and NASM on PATH. The script uses the repository Python on Windows.

| Target | SDK build from root | SCons options from `cpp/` |
| --- | --- | --- |
| Windows x86_64 | `bash cpp/build_ffmpeg.sh windows` | `platform=windows arch=x86_64` |
| Linux x86_64 | `bash cpp/build_ffmpeg.sh linux` with patchelf | `platform=linux arch=x86_64` |
| macOS native | `bash cpp/build_ffmpeg.sh macos` with Xcode tools | `platform=macos arch=arm64` or `arch=x86_64` matching the host |
| Android arm64 | `bash cpp/build_ffmpeg.sh android` with ANDROID_NDK_ROOT on Linux | `platform=android arch=arm64` with the same NDK |

Use one architecture per platform output directory. A universal Mac export needs
universal builds of both the extension and every dylib. Linux uses `$ORIGIN` and
macOS uses `@loader_path`. The manifest lists export dependencies for each platform.
Only Windows has a project export preset. Validate each target on its own OS.

Every `gai_cpp` build uses the SDK installed by `build_ffmpeg.sh` for the
pinned FFmpeg version, target platform and architecture.
SCons builds the video sources and stages all five shared libraries alongside
`gai_cpp`. Distribute them together so Godot can load the extension.

### Build inputs

[build_ffmpeg.sh](../../build_ffmpeg.sh) selects the source and configure flags. [video_build.py](../../video_build.py) reads the version, adds include and library paths, generates the shader header and stages runtime files. [SConstruct](../../SConstruct) links the resulting objects into the same extension as NativeOS.

| Library | Used for |
| --- | --- |
| `avformat` | Custom file I/O, stream selection, demuxing and seeking |
| `avcodec` | Compressed packets and decoded video and audio frames |
| `avutil` | Timestamp math, memory and image layout |
| `swscale` | RGBA conversion and cover resizing |
| `swresample` | Conversion to interleaved float samples for Godot |

To support another container or codec, check the demuxer, decoder and parser flags together. Review the [helper](../../../zfoo/resource/VideoHelper.gd) separately for file recognition, playback and cover eligibility. Test a real sample with each new codec, including an unsupported audio track.

## Updating FFmpeg

Follow this checklist in order. Run the SDK command from the repository root and both [extension builds](../../README.md#build) from `cpp/`.

1. Verify the upstream release and update `FFMPEG_VERSION` and `FFMPEG_SHA256` in [build_ffmpeg.sh](../../build_ffmpeg.sh). Keep `FFMPEG_VERSION` unquoted so SCons can read it directly.
2. Rebuild the SDK. Update the five filenames per target in the [manifest](../../gai_cpp.gdextension) when ABI majors change. SCons and the Windows packaging scripts read this list.
3. Adapt [video_decoder.cpp](video_decoder.cpp) to the new FFmpeg API and [ffmpeg_video_stream.cpp](ffmpeg_video_stream.cpp) for Godot API changes. The code targets the pinned release directly.
4. Rebuild debug and release. Replace the versioned Windows runtime files, remove obsolete ABI files, review the third-party notices in [LICENSE](../../../LICENSE) and run the tests below.
5. The SDK build copies `COPYING.LGPLv2.1` from the FFmpeg source tree to [bin/LICENSE.LGPL](../../bin/LICENSE.LGPL). Commit this file with the runtime libraries. `export.ps1` includes both in the Windows archive.
6. Publish the matching `.dependency/ffmpeg-dev/ffmpeg-<version>.tar.xz` as a separate asset on the same release page as the Windows application. Link to the archive and the release tag's [build script](../../build_ffmpeg.sh) in the release notes.

## Testing

Run the relevant scenes from the repository root. Require exit code zero and check the log for script errors.

```sh
godot --headless --path . res://test/cpp/CppTest.tscn
godot --headless --path . res://test/resource/ResourceTest.tscn
godot --headless --path . res://agent/test/editor/EditorTest.tscn
godot --headless --path . res://agent/test/ui/UiTest.tscn
godot --headless --path . res://agent/test/views/UiTest.tscn
godot --headless --path . res://agent/test/markdown/MarkdownTest.tscn
```

[VideoStreamTest](../../../test/cpp/VideoStreamTest.gd) uses two-second 96×64 H.264 clips at 15 fps. The filename `视频 sample.mp4` exercises both Unicode and spaces with stereo AAC. `silent.mp4` has no audio. `delayed_audio.mp4` and `delayed_video.mp4` shift opposite tracks by half a second. Preserve those offsets when replacing fixtures.

The resource tests cover path rules and preparation failures. The editor and UI suites exercise tab restoration, dragging, replay and fullscreen. Chat and Markdown tests cover cache behavior, inline order, search and clicks.

With a display, run both rendering paths where supported. Headless runs skip texture readback. Also run the editor suite with a display for native window checks.

```sh
godot --path . --audio-driver Dummy --rendering-method gl_compatibility res://test/cpp/CppTest.tscn
godot --path . --audio-driver Dummy --rendering-method forward_plus --rendering-driver vulkan res://test/cpp/CppTest.tscn
godot --path . --audio-driver Dummy res://agent/test/editor/EditorTest.tscn
```

After an SDK or manifest change, [build both targets](../../README.md#build) and [verify the Windows archive](../../README.md#export-and-distribution). Check the extracted app on the target platform.

## Troubleshooting

| Symptom | Where to look first |
| --- | --- |
| All native classes are missing | Check the selected extension binary and its shared libraries using the [loader guide](../../README.md#loading-the-extension). |
| One MP4 fails while others play | Check the actual codecs and whether `FileAccess` can open the path. For a PCK, verify raw file inclusion. |
| Opening a tab stalls the UI | Check for direct stream assignment before preparation or reuse of an already consumed prepared resource. |
| A paused seek freezes | Check `waiting_for_frame`, the temporary poll connection and whether the target precedes the video start. |
| The last frame disappears | Compare the video end with the audio end, then inspect both queue layers and pending seeks. |
| Only the GPU path is blank | Compare the shader bindings, output size and alpha flag with `YUVGPUConverter`. Rebuild after editing GLSL. |
| An old cover survives a file replacement | Check the path-derived PNG and the label's current texture. |

## Design decisions

| Constraint | Reason |
| --- | --- |
| Keep playback in `gai_cpp` and link FFmpeg on every build | GDScript can instantiate the native class directly. The SDK and runtime manifest each have one owner. |
| Prepare once and consume once per player | A shared resource must allow independent seeking and playback clocks. |
| Keep the player in its original viewport | A fullscreen transition can reuse the running decoder without changing the editor window mode. |
| Render covers through Markdown | Inline media follows source order and uses existing image layout without coupling chat bubbles to video decoding. |
| Keep cover caching disk-only and path-based | Repeated loads avoid source metadata reads. The tradeoff is explicit refresh after overwriting a file. |
