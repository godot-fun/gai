# video-publish usage

Invoke with natural language in GAI. The skill uses browser_open, browser_observe and browser_act directly.

| Request | Expected behavior |
|---|---|
| 给 demo.mp4 写 B站和 YouTube 文案，别上传 | Two localized drafts in chat, no browser actions |
| 把 final.mp4 和 cover.png 上传到 B站，填好先别发 | Check account, attach video and cover separately, fill fields and stop |
| 把 final.mp4 发到所有视频平台 | Five video destinations, no articles |
| 把 final.mp4 发到抖音、X 和 TikTok，X 用 x.md 原文 | Three submissions with supplied X copy preserved |
| 用 notes.md 写知乎文章，先给我看 | Local Chinese preview |
| 把 post.md 发到 Reddit 的 r/example | Check community rules and flair before submission |
| 只继续上次没发成功的 YouTube | Check existing uploads first, skip any matching submission |

## Local preparation

Run from the repository root with the bundled Python and FFmpeg.

```powershell
.dependency/python/python.exe .agents/skills/video-publish/scripts/test_compress.py
.dependency/python/python.exe .agents/skills/video-publish/scripts/compress.py --video ".agents/skills/fixtures/video/opening.mp4"
.dependency/python/python.exe .agents/skills/video-publish/scripts/compress.py --video "D:/video/final.mp4" --cover "D:/video/cover.png"
```

Omit `--cover` for video alone. With a still cover, read `cover.upload_path` independently of
the video result. Up to 1,000,000 bytes passes through. Larger images use JPEG for opaque
content or PNG for transparency. The script reduces dimensions proportionally only if needed,
keeps the original and reuses identical output under `video-publish/`. Invalid or animated
covers stop preparation. This size target is a local default, not a platform guarantee.

The fixture returns `not_4k`. For eligible inputs the script writes `video-publish/<stem>.mp4`
and a JSON cache record beside the source, reusing the result when source path, size, modification
time, encoding options and output metadata match. Inspect `reason` and `upload_path` in stdout.
Only `encoded` and `cached` select the smaller file. Missing NVENC or unsuccessful compression
returns the original path. The script never publishes anything.

## Manual checks

Use a test account and authorized sample files for upload checks. Verify that a missing file
stops before transfer, a review request leaves the composer intact, and an uncertain submission
is checked in the account history before retrying. A copy-only check needs no account.
