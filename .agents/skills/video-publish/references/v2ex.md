# V2EX · v2ex

Write and preview a Chinese Markdown topic. Keep the title separate from the body.
Default node is 分享创造 (`create`). Use another node only when the user names it.
Never upload video. A V2EX request alone does not authorize a Bilibili or YouTube upload.

For a video-related topic, even when only V2EX is named:

1. Check the supplied text and links, then the original video's `.publish.json` history for
   a matching `bilibili` entry with `status=published`. Confirm the correct video and part.
   Verify viewer access before publishing. For local drafts use supplied or saved links without
   browsing and flag unverified access outside the topic.
2. Include the GitHub or project URL from the materials when present. Add one Bilibili playback
   link after the relevant demonstration or near the end. Respect verbatim and no-link requests.
   Never substitute a creator page, YouTube Studio URL or placeholder.
3. If the related upload is pending or an explicitly required link is unavailable, keep the draft
   in chat and explain what is missing.

Open https://www.v2ex.com/go/create unless the user named another node. If signed out,
[end the turn for login](../SKILL.md#stop-the-entire-run-for-login). Verify the username.
Use 创建新主题 or https://www.v2ex.com/new. Select the intended node and Markdown.
Use `--community` with the node short name, default `create`. Use the default edition.

Write what was built, why, how it works, current limits, and how to try it. Prefer process and
concrete details over ad copy. For original writing aim for a self-contained post when the
materials support it. Use only shareable excerpts from the user's actual code. Close with a
specific question for replies. Avoid 推广 unless the user asked for that node.

Enter the title once. Paste the Markdown body once. If images are used, put one at the start
and one at the end; do not insert images in the middle. Use 预览主题 and check headings, lists,
code, links and paragraph breaks. Never publish local file paths. If the account cannot post
in the selected node, keep the draft and report the site message. Do not switch nodes to bypass
the restriction.

Before 发布 follow the shared begin check. After publication open the topic and verify title,
node and body. Record the clean permalink `https://www.v2ex.com/t/TOPIC_ID` or the verified
topic ID. Never save `/new`, `/write`, `/go/…` or a URL with query parameters.
