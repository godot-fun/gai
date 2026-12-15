---
name: github-commit-push
description: Commit and push the open workspace to GitHub when both actions are requested.
---

Keep this workflow Git-only. Skip tests, builds, linting and formatting unless explicitly requested.

1. Check the destination and use [git-commit-message](../git-commit-message/SKILL.md) to draft the message. The script commits the whole repository, so stop for sensitive or unrelated changes.
2. From the open workspace, run [commit_push.py](scripts/commit_push.py) once with `--message` as shown in [CLI.md](CLI.md).
3. Report the commit link and push result, or stop and report the error.
