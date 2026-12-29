# video-publish usage

Invoke with natural language in GAI. The skill calls the `browser` tool with an ordered `actions` array.

| Request | Expected behavior |
|---|---|
| 给 demo.mp4 写 B站和 YouTube 文案，别上传 | Two localized drafts in chat, no browser actions |
| 把 final.mp4 和 cover.png 上传到 B站，填好先别发 | Check account, attach video and cover separately, fill fields and stop |
| 把 final.mp4 发到所有视频平台 | B站 → 抖音 → 微信视频号 → 快手 → 今日头条视频 → 小红书视频笔记 → YouTube → TikTok |
| 视频投稿到 YouTube 和 B站，X 和微博发引流文案 | B站 → 微博 → YouTube → X when links are available |
| 分享到 LinkedIn、微博、Threads 和知乎 | 微博 → 知乎 → Threads → LinkedIn using existing video links |
| 把 final.mp4 和 cover.png 发到小红书 | Publish a Chinese video note with title, body, #话题 and separate cover |
| 给这组图写小红书图文笔记 | Preview ordered images, title, body and topics locally |
| 先发 YouTube，再把链接发到推特 | Upload once to YouTube, verify viewer access, then post a concise teaser and the URL on X |
| YouTube 已经发了，把链接分享到 Facebook 和 Instagram | Facebook Feed teaser and URL first, then Instagram Story text and a Link sticker if available without media. No uploads |
| 把 final.mp4 分享到 FB 和 IG | Look up the published YouTube link in the original ledger. If missing, request the link. Skip compression and upload |
| 只给我准备 Instagram 和 Facebook 的分享内容 | Return Story text with the sticker target and a Feed teaser with the viewer URL in chat. Do not open a composer |
| 分享到 Facebook、Instagram、X 和 Threads，文案用中文 | Write short Chinese teasers and include the verified YouTube link once per destination. No media uploads |
| 分享到 X 和 Facebook，只发链接 | Omit the teaser on both destinations. Reuse the same history keys |
| 把 final.mp4 分享到 Threads | Use the published YouTube link with a short English teaser. No video preparation or upload |
| 把 final.mp4 分享到领英 | Post a short English teaser and the existing YouTube viewer URL once. No media preparation or upload |
| 先给我看看 LinkedIn 文案 | Return the English teaser and matching YouTube link locally. No browser actions |
| 先给我看 Threads 中文文案 | Draft a Chinese teaser and include the matching YouTube URL once if available. No browser actions |
| 把 YouTube 链接分享到 Threads，只发链接 | Omit the teaser. Use the same history entry as a captioned share |
| 视频发 B站和 YouTube，再写知乎和 Reddit 文章 | Link Zhihu to Bilibili and Reddit to YouTube when community rules permit |
| 用已有的 B站链接写知乎文章 | Reuse the supplied playback URL once without uploading |
| 把 final.mp4 分享到微博 | Use the published Bilibili link once with a short Chinese teaser. No compression, video or cover upload |
| 用这条 B站链接写条微博，先给我看看 | Return the teaser and link in chat without opening the composer |
| B站还在审核，分享到微博和 X | Hold the Weibo draft. X may use the accessible YouTube viewer link independently |
| 把昨天那个视频写成文章发到知乎 | Look up the matching published Bilibili video, add one link by default and verify it in preview |
| 这篇文章里已经有 B站视频卡片了，发到知乎 | Verify the existing card without appending a duplicate link |
| B站视频还在审核，等链接可用再发知乎 | Keep the draft in chat and report the pending review. Do not submit or repeat the upload |
| 把这篇文章发到知乎，不要附视频链接 | Omit the video link |
| B站还在审核，先发 Reddit | Use the accessible YouTube link for Reddit independently of Bilibili review |
| 把这篇文章发到所有文章平台 | 今日头条文章 → 知乎 → X → Reddit. No video preparation or 微头条 |
| 把 x.md 原文发到 X | Text only. Check length before posting |
| 把这个视频分享到 X，没有提供链接 | Ask for the YouTube link if unavailable. Do not upload media |
| 用 notes.md 写知乎文章，先给我看 | Local Chinese preview |
| 把 post.md 发到 Reddit 的 r/example | Check community rules and flair before submission |
| 只继续上次没发成功的 YouTube | Check existing uploads first, skip any matching submission |
| 给视频号和快手准备 final.mp4 的文案，别上传 | Two local Chinese drafts |
| 把 final.mp4 发到头条，再发一篇相关文章和一条微头条 | Three independent entries. Include the matching Bilibili link once in each text post only |
| 把昨天的视频写成微头条 | Reuse the published Bilibili URL at the end of the draft. No video upload |
| 头条文章已经有 B站视频卡片了 | Verify the existing card in preview without adding a duplicate URL |
| B站还在审核，先准备头条文章和微头条 | Keep both drafts in chat until the video is accessible. Do not submit |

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
Use wechat_channels and kuaishou with the default edition. For toutiao use default for video,
article for 文章 and weitoutiao for 微头条.

```powershell
.dependency/python/python.exe .agents/skills/video-publish/scripts/history.py begin --source "D:/video/final.mp4" --platform toutiao --account "AUTHOR_ID" --edition weitoutiao
.dependency/python/python.exe .agents/skills/video-publish/scripts/history.py record --source "D:/video/final.mp4" --platform toutiao --account "AUTHOR_ID" --edition weitoutiao --status submitted --id "POST_ID"
```

For Weibo, use the original ledger's published Bilibili link in the text. Record the Weibo post separately.

```powershell
.dependency/python/python.exe .agents/skills/video-publish/scripts/history.py begin --source "D:/video/final.mp4" --platform weibo --account "WEIBO_UID"
.dependency/python/python.exe .agents/skills/video-publish/scripts/history.py record --source "D:/video/final.mp4" --platform weibo --account "WEIBO_UID" --status published --id "WEIBO_POST_ID"
```

For YouTube shares on Facebook, Instagram, X, Threads and LinkedIn, list the original ledger first.
Add a short teaser unless explicitly excluded. Use one viewer link per post, as a sticker on Instagram.
For a URL with no project ledger, use the same local
`youtube-<video-id>.md` source on retries. Run begin only when that platform can submit without
media. Use the destination's own verified ID when a clean permalink is unavailable.

```powershell
.dependency/python/python.exe .agents/skills/video-publish/scripts/history.py begin --source "D:/video/final.mp4" --platform facebook --account "PAGE_ID"
.dependency/python/python.exe .agents/skills/video-publish/scripts/history.py record --source "D:/video/final.mp4" --platform facebook --account "PAGE_ID" --status published --id "FACEBOOK_POST_ID"
.dependency/python/python.exe .agents/skills/video-publish/scripts/history.py begin --source "D:/video/final.mp4" --platform instagram --account "IG_HANDLE"
.dependency/python/python.exe .agents/skills/video-publish/scripts/history.py record --source "D:/video/final.mp4" --platform instagram --account "IG_HANDLE" --status published --id "STORY_ID"
.dependency/python/python.exe .agents/skills/video-publish/scripts/history.py begin --source "D:/video/final.mp4" --platform x --account "X_HANDLE"
.dependency/python/python.exe .agents/skills/video-publish/scripts/history.py record --source "D:/video/final.mp4" --platform x --account "X_HANDLE" --status published --id "X_POST_ID"
.dependency/python/python.exe .agents/skills/video-publish/scripts/history.py begin --source "D:/video/final.mp4" --platform threads --account "THREADS_HANDLE"
.dependency/python/python.exe .agents/skills/video-publish/scripts/history.py record --source "D:/video/final.mp4" --platform threads --account "THREADS_HANDLE" --status published --url "https://www.threads.com/@THREADS_HANDLE/post/POST_CODE"
.dependency/python/python.exe .agents/skills/video-publish/scripts/history.py begin --source "D:/video/final.mp4" --platform linkedin --account "in/demo"
.dependency/python/python.exe .agents/skills/video-publish/scripts/history.py record --source "D:/video/final.mp4" --platform linkedin --account "in/demo" --status published --id "LINKEDIN_POST_ID"
```

Use the same account, platform, optional edition and Reddit community for begin and record.
Only begin with allowed=true permits a new submission. A nonzero exit blocks submission.
Use record directly to reconcile an existing verified post. States include unknown, submitted,
processing, scheduled, published and failed. Published requires a URL or ID.
The example ledger is `D:/video/final.mp4.publish.json`. Keep it with the master when renaming
or moving it. If the original is offline, list can still read its history using the original path.

## Local preparation

Use the original video directly for ordinary uploads. No bitrate check or conversion is needed.
For an oversized master, run from the repository root using the destination's actual file-size
cap in bytes. The example uses 1,000,000,000 bytes. Use `--size-rejected` instead only after
an explicit size rejection with no numeric cap. The two flags are mutually exclusive.

```powershell
.dependency/python/python.exe .agents/skills/video-publish/scripts/test_compress.py
.dependency/python/python.exe .agents/skills/video-publish/scripts/compress.py --video ".agents/skills/fixtures/video/opening.mp4"
.dependency/python/python.exe .agents/skills/video-publish/scripts/compress.py --video "D:/video/final.mp4" --max-bytes 1000000000
.dependency/python/python.exe .agents/skills/video-publish/scripts/compress.py --video "D:/video/final.mp4" --size-rejected
.dependency/python/python.exe .agents/skills/video-publish/scripts/compress.py --video "D:/video/final.mp4" --cover "D:/video/cover.png"
.dependency/python/python.exe .agents/skills/video-publish/scripts/compress.py --video "D:/video/final.mp4" --cover "D:/video/cover-A.png" --cover "D:/video/cover-B.png" --cover-max-bytes 2000000
```

| Condition | Result |
|---|---|
| Neither size flag, including the fixture example | `original` returns the original path without running FFmpeg or FFprobe |
| Master size ≤ cap | `within_limit` returns the original even when a 2K copy exists |
| 4K master exceeds the cap or was rejected for size | `encoded` or `cached` selects a smaller 2K copy for this platform |
| Oversized non-4K input, failed conversion, output conflict or excessive output size | Nonzero exit. Do not upload either file |

Check the exit code before using `upload_path`. The script never publishes. It scales UHD
3840×2160 to 2560×1440 and DCI 4096×2160 to 2048×1080, reversing dimensions for portrait.
The H.264/AAC MP4 keeps frame rate and orientation. Verify the site's acceptance when no
numeric limit was available. A cached `video-publish/<stem>.2k.mp4` is reused only for the
same source, cover and settings when the output is intact and fits. Keep the original as
`--source` for all history operations. Do not use older same-resolution compressed exports.

New 2K renders try CUDA scaling with NVIDIA NVENC (`scale_cuda` + `h264_nvenc`) first.
If that fails, the script tries CPU scaling with NVENC, then CPU scaling with `libx264`.
Each attempt reads the original. Check `scaler` and `encoder` for the selected path and
`fallbacks` for any failed attempts. On cache hits these fields identify the saved copy's
scaler and encoder. Original uploads and valid cache hits do not start a new encode.
An oversized result still blocks upload.

Add `--cover` to either size command if needed. Only the 2K render replaces frame zero with
the supplied still, fitted proportionally on black. These copies use
`video-publish/<stem>.2k.cover-<hash>.mp4`. Check `first_frame_replaced`.
Repeat `--cover` to draw one random cover from distinct candidate paths. Use the selected
`cover.source_path` alone for subsequent calls in this run. Set `--cover-max-bytes` to the
actual thumbnail cap (example above uses 2,000,000 bytes). This is independent of video
`--max-bytes`. The default thumbnail cap is 1,000,000 bytes.
For the separate thumbnail control use `cover.upload_path`. A cover alone never triggers video
conversion. Fit the cover within 2560×1440 (portrait 1440×2560) before applying the byte cap.
Preserve aspect ratio without cropping or enlarging. Only images within both limits pass
through unchanged. Processed covers use JPEG for opaque
content or PNG for transparency, reducing dimensions if needed. Invalid or animated covers
stop preparation. Originals are preserved.

## Manual checks

For a multi-platform request, start signed out of the first platform. Expect `login_required`
and an immediate end to the turn with the login page open and no visits to later platforms.
After signing in and replying “已登录，继续”, verify that the same account and any existing
work are checked before continuing. If login interrupted submission, check for the existing
post before any retry.

Use a test account and authorized sample files for upload checks. Verify that a missing file
stops before transfer, a review request leaves the composer intact, and an uncertain submission
is checked in the account history before retrying. A copy-only check needs no account.
