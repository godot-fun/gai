---
name: git-commit-message
description: Draft a one-line English commit message.
---

Review `git status -suall`, `git diff HEAD` and new files in scope. Stop on secrets or no changes. Check [history](CLI.md) only if style is unclear. Commit only on request.

Summarize the main change as `type[scope]: subject`. Omit uncertain scopes. Start with a lowercase imperative verb. Limit the subject to 72 characters without a final period.

Types: feat, fix, refactor, docs, test, chore, perf, ci, build, style, revert. [Examples](examples.md)
