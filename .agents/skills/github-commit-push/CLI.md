# Push all changes, including non-ignored new files

```powershell
.dependency/python/python.exe .agents/skills/github-commit-push/scripts/commit_push.py --message "docs: update setup instructions"
```

Uses upstream or the same branch on origin, creating it if absent. Pulls fast-forward only. Check local state before retrying a failed push.

## Optional GAI co-author

```powershell
git config --local gai.coauthorEmail "369401521+gai-agent[bot]@users.noreply.github.com"
```

Disable with `git config --local --unset gai.coauthorEmail`.

## Script tests (manual)

```powershell
.dependency/python/python.exe .agents/skills/github-commit-push/scripts/test_commit_push.py
```
