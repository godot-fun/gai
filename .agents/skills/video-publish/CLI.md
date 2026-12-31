# video-publish usage

Invoke with natural language in GAI. The skill calls the `browser` tool with an ordered `actions` array.

| Request | Expected behavior |
|---|---|
| 给 demo.mp4 写 B站和 YouTube 文案，别上传 | Two localized drafts in chat, no browser actions |
| 把 final.mp4 和 cover.png 上传到 B站，填好先别发 | Check account, attach video and cover separately, fill fields and stop |
| 把 final.mp4 发到所有视频平台 | Default queue: B站 → 抖音 → 微信视频号 → 快手 → 小红书视频笔记 → 微博 → 微头条 → 知乎文章 → V2EX → YouTube → TikTok → X → Facebook → Instagram → Threads → LinkedIn → Reddit. Reddit is last |
| 只发视频，不发文章 | B站 → 抖音 → 微信视频号 → 快手 → 小红书视频笔记 → YouTube → TikTok |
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
| 把 final.mp4 分享到微博 | Post a short Chinese teaser, 2–3 existing cover images and one verified Bilibili link. No video upload |
| 用这条 B站链接写条微博，先给我看看 | Return the teaser, link and selected image filenames in order without opening the composer |
| B站还在审核，分享到微博和 X | Hold the Weibo draft. X may use the accessible YouTube viewer link independently |
| 把昨天那个视频写成文章发到知乎 | Look up the matching published Bilibili video, add one link by default and verify it in preview |
| 这篇文章里已经有 B站视频卡片了，发到知乎 | Verify the existing card without appending a duplicate link |
| B站视频还在审核，等链接可用再发知乎 | Keep the draft in chat and report the pending review. Do not submit or repeat the upload |
| 把这篇文章发到知乎，不要附视频链接 | Omit the video link |
| 把这篇文章发到知乎 | Select 发布到专栏 and a matching existing column, then choose a relevant existing question under 投稿至问题. Verify the column and question title separately from 文章话题 before submission |
| B站还在审核，先发 Reddit | Use the accessible YouTube link for Reddit independently of Bilibili review |
| 把这篇文章发到所有文章平台 | 微头条 → 知乎 → V2EX → X → Reddit. Reddit is last. No video preparation |
| 把 final.mp4 发到 V2EX | Publish a Chinese Markdown topic on 分享创造 with the matching Bilibili link when available. No video upload |
| 先给我看 V2EX 帖子草稿 | Return a separate title, 分享创造 node and Chinese Markdown body in chat. No browser actions |
| 把 x.md 原文发到 X | Text only. Check length before posting |
| 把这个视频分享到 X，没有提供链接 | Ask for the YouTube link if unavailable. Do not upload media |
| 用 notes.md 写知乎文章，先给我看 | Return the title and Chinese Markdown body with start and end image paths and the matching Bilibili link when available. No upload |
| 用这个项目写知乎和头条图文，先给我看 | Select start and end images from the project's existing covers. Show those two filenames without uploading |
| 先给我看 Reddit 帖子草稿 | Return a separate title and English Markdown body in chat. No browser actions |
| 把 post.md 发到 Reddit 的 r/example | Use Markdown mode when available. Check formatting, community rules and flair before submission |
| 只继续上次没发成功的 YouTube | Check existing uploads first, skip any matching submission |
| 给视频号和快手准备 final.mp4 的文案，别上传 | Two local Chinese drafts |
| 把 final.mp4 发到今日头条 | Publish only 微头条 with a Chinese teaser, 2–3 existing covers and the Douyin link. No video upload |
| 先发抖音，再只发头条图文 | Verify the published Douyin viewer link, then include it once in the illustrated article |
| 抖音还在审核，先准备头条图文和微头条 | Keep both drafts in chat. Do not substitute a Bilibili link or submit without the Douyin link |
| 发完了，统一评论一下 | After publishing is finished, open each published item and leave a new platform-native comment. Do not reuse the same text. Reddit comments last |
| 给刚发的内容评论，先给我看 | Return distinct per-platform comment drafts in chat. Do not post |
| 把 final.mp4 发到所有平台并评论 | Finish the full publish queue first, including Reddit last, then do one comment pass with different comments per platform |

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
.dependency/python/python.exe .agents/skills/video-publish/scripts/history.py begin --source "D:/video/final.mp4" --platform v2ex --account "V2EX_USERNAME" --community "create"
.dependency/python/python.exe .agents/skills/video-publish/scripts/history.py record --source "D:/video/final.mp4" --platform v2ex --account "V2EX_USERNAME" --community "create" --status published --url "https://www.v2ex.com/t/TOPIC_ID"
```

The Xiaohongshu example tracks an image note derived from the video. For a video note use
`default` instead of `image_post` in both commands. Skip begin for local preparation.
Use wechat_channels and kuaishou with the default edition. For 今日头条 use --edition weitoutiao by default. Use --edition article only for an explicit long article request. When both are requested, run the article pair first, then the 微头条 pair. Check allowed=true separately before each submission.

```powershell
.dependency/python/python.exe .agents/skills/video-publish/scripts/history.py begin --source "D:/video/final.mp4" --platform toutiao --account "AUTHOR_ID" --edition weitoutiao
.dependency/python/python.exe .agents/skills/video-publish/scripts/history.py record --source "D:/video/final.mp4" --platform toutiao --account "AUTHOR_ID" --edition weitoutiao --status submitted --id "WEITOUTIAO_ID"
```

Explicit 头条图文 only:

```powershell
.dependency/python/python.exe .agents/skills/video-publish/scripts/history.py begin --source "D:/video/final.mp4" --platform toutiao --account "AUTHOR_ID" --edition article
.dependency/python/python.exe .agents/skills/video-publish/scripts/history.py record --source "D:/video/final.mp4" --platform toutiao --account "AUTHOR_ID" --edition article --status submitted --id "ARTICLE_ID"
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

Use the same account, platform, optional edition, Reddit community and V2EX node for begin and record.
Only begin with allowed=true permits a new submission. A nonzero exit blocks submission.
Use record directly to reconcile an existing verified post. States include unknown, submitted,
processing, scheduled, published and failed. Published requires a URL or ID.
The example ledger is `D:/video/final.mp4.publish.json`. Keep it with the master when renaming
or moving it. If the original is offline, list can still read its history using the original path.

## Local preparation

For YouTube or TikTok, run once per master before attaching the video.

```powershell
.dependency/python/python.exe .agents/skills/video-publish/scripts/compress.py --video "D:/video/final.mp4" --overseas
```

Both platforms use the returned `upload_path` under `video-publish/final.4k60-hevc-25m.mp4`.
NVENC with libx265 fallback targets 25 Mbps VBR (40 Mbps peak), 60 fps and AAC 192 kbps.
Fit the frame into 3840×2160 or 2160×3840 with padding as needed. Lower frame rates repeat
frames. A matching cache is reused across runs. Optional `--cover` prepares a separate thumbnail
without changing the video. Keep the original path for history. Size flags are domestic only.

Use the original video directly for ordinary domestic uploads. No bitrate check or conversion is needed.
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
| No size flag or overseas profile, including the fixture example | `original` returns the original path without running FFmpeg or FFprobe |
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
Repeat `--cover` to draw one random cover from distinct candidate paths of the same
orientation. Pass only landscape stills for Bilibili and YouTube, and only portrait stills
for Douyin, Xiaohongshu, WeChat Channels, Kuaishou and TikTok. Mixed landscape and portrait
candidates exit nonzero. Use the selected `cover.source_path` alone for later calls of that same
orientation in this run. Set `--cover-max-bytes` to the actual thumbnail cap (example above
uses 2,000,000 bytes). This is independent of video `--max-bytes`. The default thumbnail
cap is 1,000,000 bytes.
For the separate thumbnail control use `cover.upload_path`. A cover alone never triggers video
conversion. Fit the cover within 2560×1440 (portrait 1440×2560) before applying the byte cap.
Preserve aspect ratio without cropping or enlarging. Only images within both limits pass
through unchanged. Processed covers use JPEG for opaque
content or PNG for transparency, reducing dimensions if needed. Invalid or animated covers
stop preparation. Originals are preserved.

## Paste an article image

Use Ctrl+C on the selected image when available. For a local file on Windows, run this
PowerShell equivalent in the browser's desktop session with the selected path. It replaces
the clipboard with image data. Skip on local previews.

```powershell
& { $ErrorActionPreference = 'Stop'; Add-Type -AssemblyName System.Windows.Forms,System.Drawing; $picture = [System.Drawing.Bitmap]::new('D:\video\cover-A.png'); try { [System.Windows.Forms.Clipboard]::SetImage($picture) } finally { $picture.Dispose() } }
```

Only after a successful copy, place the caret at the start or end of the article body.

```json
{"actions":[{"action":"press","key":"Control+v"},{"action":"elements"}]}
```

Confirm the correct image appears once. If the clipboard is unavailable or the editor
only accepts text, use direct upload after checking no transfer is pending.

## Manual checks

Request B站, 抖音, 微信视频号 and YouTube with B站 signed out, 抖音 signed in,
微信视频号 awaiting a QR scan and YouTube on the wrong channel. Expect all four visits
before a single summary listing B站 and 微信视频号 together under `login_required`,
抖音 as verified and YouTube separately under `action_required`. Expect no uploads,
drafts or `begin` calls. Reply “继续” after fixing only B站. Verify all three unresolved
accounts are rechecked and both remaining issues reported together. Once all are
verified, expect B站 first. A local preview should visit no platform.

Expire a session during submission. Expect an immediate pause with the page open.
After login, verify the account and check for an existing post before any retry.

Use a test account and authorized sample files for upload checks. Verify that a missing file
stops before transfer, a review request leaves the composer intact, and an uncertain submission
is checked in the account history before retrying. A copy-only check needs no account.
