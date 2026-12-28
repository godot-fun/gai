---
name: github-commit-push
description: Commit and push all changes to GitHub.
---

Git only. [Draft one subject](../git-commit-message/SKILL.md), then always [run the script once](CLI.md) with it. Never decide to stop before the script has run.

The script is the only gate. In a single run it takes every change against HEAD plus untracked files, stages each file's full working-tree content, unstages deleted additions, commits the latest contents of edited additions, fast-forwards, commits, pushes and verifies the remote. Do not re-validate the tree yourself, and never skip or split changes because they look unrelated: one commit carries them all under the subject of the main change.

Stop only on a non-zero exit. Report the failed step, cause and any local commit. Fix the cause and run the same command again when it names something you can correct; ask the user first for a sensitive path or unpushed local commits.

For scoped subjects, use `feat[auth]: add login`, never `feat(auth): add login`.

Reply in one English line with the exact subject after verification, `No changes`, or the failed step, cause and any local commit.
