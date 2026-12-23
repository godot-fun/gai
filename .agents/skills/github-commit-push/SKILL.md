---
name: github-commit-push
description: Commit and push all changes to GitHub.
---

Git only. Verify the target, [draft the subject](../git-commit-message/SKILL.md), then [run once](CLI.md). Stop for sensitive or unrelated changes.

Review the final working tree against HEAD plus untracked files. Allow AD and AM for new files. The script unstages deleted additions and commits the latest contents of edited additions. Stop for partially staged edits to existing files.

For scoped subjects, use `feat[auth]: add login`, never `feat(auth): add login`.

Reply in one English line with the exact subject after verification, `No changes`, or the failed step, cause and any local commit.
