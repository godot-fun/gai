# GitHub commit and push

From the open workspace, run once after reviewing all changes. This command commits and pushes all tracked modifications, deletions and non-ignored new files in the current repository.

```powershell
.dependency/python/python.exe .agents/skills/github-commit-push/scripts/commit_push.py --message "docs: update setup instructions"
```

The script discovers the repository from its working directory. It uses the current branch’s upstream, falling back to the same branch on origin. If that fallback branch does not exist, the first push creates it and sets upstream tracking.

Existing branches use fast-forward-only pull with autostash disabled. Conflicts, divergent history or existing outgoing commits stop the run. A successful pull or staging step may remain after failure. A rejected push leaves the local commit intact.

## Optional GAI co-author

For repositories where GAI contributes to the changes, set `gai.coauthorEmail` once in local Git config. The example uses the godot-fun GitHub App bot user ID.

```powershell
git config --local gai.coauthorEmail "369401521+gai-agent[bot]@users.noreply.github.com"
```

The script appends a GAI co-author trailer after the single-line subject. The Git author, committer and push credentials stay unchanged. Disable with `git config --local --unset gai.coauthorEmail`.

## Tests

```powershell
.dependency/python/python.exe .agents/skills/github-commit-push/scripts/test_commit_push.py
```
