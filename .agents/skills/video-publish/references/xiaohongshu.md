# 小红书 (Xiaohongshu / REDnote)

Prepare locally. The user reviews, uploads and publishes in the [creator center](https://creator.xiaohongshu.com/).
Do not operate the composer, save remote drafts or automate interactions.

1. Use a video note for a supplied video unless the user requests 图文. Use an image note
   for an ordered set of photos. Clarify ambiguous selections. Prepare both only if requested.
2. Run history list against the original video for either format derived from it. For standalone
   images use the original article or a stable local Markdown file listing the images in order.
   Reuse that file for retries. Match the stable 小红书号 and edition (video `default`,
   image `image_post`). Flag existing records and resolve uncertain status before another post.
3. Return a Chinese title, body and relevant #话题 based on supplied material. Preserve the
   author's voice and avoid invented personal experiences. Omit automatic cross-platform links.
   For video, list the local video and optional separate cover. For requested file preparation
   use the shared compression workflow. For images, check files, show their order with the first
   image as cover and flag missing assets. Skip video compression for image notes.
4. Report `ready` for a complete local preview or `action_required` for missing material.
   Ask the author to check account, visibility, current limits and applicable AI disclosures.
   Never run begin for a preview or mark a handoff as published.
5. If coordinating a manual submission, run begin only when the user confirms the account
   and is about to submit. If blocked, show the existing entry. After the user supplies the
   outcome, record it with the same edition. For an already published note, record directly.
   Use a verified clean viewer URL under `/explore/` or `/discovery/item/`. If a short link
   or signed link cannot be verified without parameters, use the confirmed note ID alone.
