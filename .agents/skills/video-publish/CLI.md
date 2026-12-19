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

## Manual checks

Use a test account and authorized sample files for upload checks. Verify that a missing file
stops before transfer, a review request leaves the composer intact, and an uncertain submission
is checked in the account history before retrying. A copy-only check needs no account.
