---
name: git-commit-message
description: Draft a one-line English commit message.
---

Review `git status -suall`, `git diff HEAD` and new files in scope. Stop on secrets or no changes. Commit only on request.

Use `type[scope]: subject` or `type: subject`. Use literal square brackets, never parentheses. Prefer module scopes from [recent commits](CLI.md). Omit uncertain scopes.

Summarize the main change with a lowercase imperative verb. Limit the subject to 72 characters without a final period.

Types: feat, fix, refactor, docs, test, chore, perf, ci, build, style, revert. [Examples](examples.md)
