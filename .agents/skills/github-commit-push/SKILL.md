---
name: github-commit-push
description: Commit project changes and push them to GitHub using git-commit-message to write the commit message. Use when the user requests a commit and push to GitHub. Skip requests for just a message or a local commit.
---

# Commit and push the open workspace

1. Run Git in the currently open workspace. Check `git status -sb -uall`, `git branch -vv` and the remote URLs. Confirm the current branch tracks the intended GitHub destination. Without an upstream, check the same branch on origin and review outgoing history before a first push.
2. Review all tracked changes and all non-ignored new files. Stop if anything is sensitive, unrelated or outside the request. The script commits the whole repository.
3. Use [git-commit-message](../git-commit-message/SKILL.md) to draft one English line covering all changes. Run relevant tests and check that the reviewed changes still match. Stop on failure or an empty change set.
4. Run [commit_push.py](scripts/commit_push.py) once with only `--message` as shown in [CLI.md](CLI.md). Keep the open workspace as the working directory even when using a bundled script from the app directory.
5. Report the local commit and remote verification separately. Include branch, message, GitHub commit link when available, tests and remaining changes. On failure inspect Git state before retrying. Never force-push or resolve conflicts automatically.
