# video-publish usage

Invoke with natural language in GAI. The skill calls the `browser` tool with an ordered `actions` array.

| Request | Expected behavior |
|---|---|
| 给 demo.mp4 写 B站和 YouTube 文案，别上传 | Two localized drafts in chat, no browser actions |
| 把 final.mp4 和 cover.png 上传到 B站，填好先别发 | Check account, attach video and cover separately, fill fields and stop |
| 把 final.mp4 发到所有视频平台 | YouTube first, then Bilibili, Douyin and TikTok. Prepare a local Xiaohongshu preview |
| 把 final.mp4 和 cover.png 发到小红书 | Publish a Chinese video note with title, body, #话题 and separate cover |
| 给这组图写小红书图文笔记 | Preview ordered images, title, body and topics locally |
| 先发 YouTube，再把链接发到推特 | Upload once to YouTube, verify viewer access, post the URL alone on X |
| 视频发 B站和 YouTube，再写知乎和 Reddit 文章 | Link Zhihu to Bilibili and Reddit to YouTube when community rules permit |
| 用已有的 B站链接写知乎文章 | Reuse the supplied playback URL once without uploading |
| B站还在审核，先发 Reddit | Use the accessible YouTube link for Reddit independently of Bilibili review |
| 把这篇文章发到所有文章平台 | Zhihu, Reddit and X. No video preparation |
| 把 x.md 原文发到 X | Text only. Check length before posting |
| 把这个视频分享到 X，没有提供链接 | Ask for the YouTube link if unavailable. Do not upload media |
| 用 notes.md 写知乎文章，先给我看 | Local Chinese preview |
| 把 post.md 发到 Reddit 的 r/example | Check community rules and flair before submission |
| 只继续上次没发成功的 YouTube | Check existing uploads first, skip any matching submission |

## Publication history

Run from the repository root. Replace example values with the original path, observed account,
status and actual permalink. Each write updates only the matching destination. These commands
operate on local records only.

```powershell
.dependency/python/python.exe .agents/skills/video-publish/scripts/test_history.py
.dependency/python/python.exe .agents/skills/video-publish/scripts/history.py list --source "D:/video/final.mp4"
.dependency/python/python.exe .agents/skills/video-publish/scripts/history.py begin --source "D:/video/final.mp4" --platform xiaohongshu --account "XHS_ID" --edition image_post
.dependency/python/python.exe .agents/skills/video-publish/scripts/history.py record --source "D:/video/final.mp4" --platform xiaohongshu --account "XHS_ID" --edition image_post --status published --id "NOTE_ID"
.dependency/python/python.exe .agents/skills/video-publish/scripts/history.py begin --source "D:/video/final.mp4" --platform youtube --account "CHANNEL_ID"
.dependency/python/python.exe .agents/skills/video-publish/scripts/history.py record --source "D:/video/final.mp4" --platform youtube --account "CHANNEL_ID" --status published --url "https://www.youtube.com/watch?v=VIDEO_ID"
.dependency/python/python.exe .agents/skills/video-publish/scripts/history.py record --source "D:/video/final.mp4" --platform bilibili --account "UID" --status submitted --id "BV_ID"
.dependency/python/python.exe .agents/skills/video-publish/scripts/history.py record --source "D:/video/final.mp4" --platform reddit --account "HANDLE" --community "example" --status published --url "https://www.reddit.com/r/example/comments/POST_ID/"
```

The Xiaohongshu example tracks an image note derived from the video. For a video note use
`default` instead of `image_post` in both commands. Skip begin for local preparation.
Use the same account, platform, optional edition and Reddit community for begin and record.
Only begin with allowed=true permits a new submission. A nonzero exit blocks submission.
Use record directly to reconcile an existing verified post. States include unknown, submitted,
processing, scheduled, published and failed. Published requires a URL or ID.
The example ledger is `D:/video/final.mp4.publish.json`. Keep it with the master when renaming
or moving it. If the original is offline, list can still read its history using the original path.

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

With `--cover`, compression replaces frame 0 with the original still, fitting it proportionally
on black. Frame 1 onward uses the original timeline. No frames are inserted or removed.
The result is `video-publish/<stem>.cover-<hash>.mp4` so different covers can coexist.
`first_frame_replaced` is true only for a compressed or cached video with the cover applied.
Pass-through and fallback videos keep their original opening.

The fixture returns `not_4k`. Without a cover eligible inputs produce `video-publish/<stem>.mp4`
and a JSON cache record beside the source, reusing the result when source path, size, modification
time, encoding options and output metadata match. Inspect `reason` and `upload_path` in stdout.
Only `encoded` and `cached` select the smaller file. Missing NVENC or unsuccessful compression
returns the original path. The script never publishes anything.

## Manual checks

Use a test account and authorized sample files for upload checks. Verify that a missing file
stops before transfer, a review request leaves the composer intact, and an uncertain submission
is checked in the account history before retrying. A copy-only check needs no account.
