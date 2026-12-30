# 知乎 · zhihu

## Markdown article format

Write and preview Zhihu articles in Chinese Markdown by default. Keep the title separate.
Use `##` and `###` for sections, lists for steps, fenced code blocks with a language tag for
code, and descriptive Markdown links. In local drafts use relative paths for the start and end illustrations.

## Include the Bilibili video by default

For a video-related article, even when only 知乎 is named:

1. Check the supplied article and links, then the original video's `.publish.json` history for
   a matching `bilibili` entry with `status=published`. Confirm the correct video and part.
   Verify viewer access before publishing. For local drafts use supplied or saved links without
   browsing and flag unverified access outside the article.
2. Reuse an existing matching link or video card. Otherwise add one clickable link after the
   relevant demonstration or near the conclusion, for example “在 B 站观看完整演示”. Use the
   editor's link control if pasted Markdown stays literal. Respect verbatim and no-link requests.
3. In preview, check that the link or card appears once and opens the intended Bilibili video.
   If the editor strips the link, restore it and check again. Never substitute a creator page,
   YouTube link or placeholder. Report whether the link was included.

If the related upload is pending or an explicitly required link is unavailable, keep the draft
in chat and explain what is missing. A standalone article needs no video. Never initiate a
Bilibili upload from an article request.

## Write and publish

Follow the [article illustration rules](../SKILL.md#article-illustrations). Put one image at the
start of the body and one at the end. Do not insert images in the middle of the article.

Use https://zhuanlan.zhihu.com/write or 写文章 on https://www.zhihu.com/. Confirm the author and intended column. Create an article, not a question or answer.

For new writing, aim for 1500–3500 Chinese characters when supported by the material. Open with a specific question or result. Explain context, approach, concrete examples, tradeoffs and takeaways under descriptive headings. Use only shareable excerpts from the user's actual code. Avoid padding thin sources.

Enter the title once. Use Markdown import or Markdown mode if available. If the editor shows
literal markup, apply formatting with editor controls. In the rich editor, paste the start and
end images with Ctrl+V. Before 发布, verify rendered headings, lists, code indentation, links,
images and paragraph breaks in preview. Confirm no image sits in the middle of the article.
Never publish raw local paths.

## 发布设置 → 专栏收录 and 投稿至问题

1. Set a landscape cover and 文章话题. Do not use a portrait still as the article cover.
   Under 专栏收录, select 发布到专栏. Do not leave 不发布到专栏. Use the user's specified
   column if provided. Otherwise choose the existing column that matches the article; for GAI
   and AI articles, use 人工智能 when it is listed. Verify the radio is 发布到专栏 and the
   chosen column name is shown. If 专栏收录 is missing, no matching column exists, or the
   selection does not persist, keep the draft and report what is missing. Never create a new
   column. Leave 定时发布 off unless the user asked for a schedule.
2. Separately open 投稿至问题. Use the user's specified question if provided. Otherwise choose
   one existing question the article directly answers from the suggestions. If needed, search
   using keywords from the title and main point.
3. Before the shared begin check, verify the selected question title appears in place of 未选择.
   If no relevant question is available or the selection does not persist, keep the draft and
   report what is missing. Never create a new question or post a separate answer.
4. After authorized publication, verify the article or management entry. Report the selected
   column, question title and the observed publication or review status.
