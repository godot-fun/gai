---
name: video-download
description: Download one video from a webpage through GAI Web and save it as MP4. Use for Bilibili (B站, 哔哩哔哩) BV links, individual parts, bangumi episodes and b23.tv links when users ask to 下载视频, 保存视频 or download and combine audio and video from a URL.
---

# Video download

Read [AGENTS.md](../AGENTS.md). Use the running GAI Web service and its existing browser login. For a local media file use a local conversion or editing skill instead.

Run the bundled script with the user's full quoted URL, including any part number. Use `-o` for a requested output directory or MP4 path. Otherwise omit it.

```powershell
.dependency/python/python.exe .agents/skills/video-download/scripts/download.py --url "https://www.bilibili.com/video/BV1234567890?p=2" -o "videos/"
```

The script submits one download and polls its task ID. It keeps a single MP4 unchanged, remuxes a standalone M4S, and uses FFmpeg stream copy to combine separate video and audio files. Wait for exit code 0 and report the final absolute path printed on stdout. The default is `./video-download/<title>.mp4`. Existing files get numbered siblings.

On failure report the service error and any retained workspace. If the service is unreachable, check GAI Web startup and the host and port in `web/.env`. If login is required, use the built-in browser. Do not resubmit a task that may still be running.

See [CLI.md](CLI.md) for commands.
