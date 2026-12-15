---
name: git-commit-message
description: Draft a single-line English commit message from local changes and Git history.
---

Review `git status -suall`, `git diff HEAD` and new files in scope. Use the HEAD diff for tracked changes, never the staged diff. Stop if nothing changed or secrets are present.

Follow `git log --oneline -15` for style. Return one line describing the primary change. Only commit when explicitly requested.

- Format: `type[scope]: subject`. Omit unclear scopes.
- Type: `feat`, `fix`, `refactor`, `docs`, `test`, `chore`, `perf`, `ci`, `build`, `style`, `revert`.
- Subject: start with a lowercase imperative verb, use up to 72 characters and omit the final period.

[Examples](examples.md) · [Commands](CLI.md)
