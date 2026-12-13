---
name: github-release-notes
description: Draft English GitHub release notes from commits since the previous published release. Use for release notes, version changelogs, or summaries of changes since the last release.
---

# GitHub Release Notes

Write the release notes in English by default, even when the request, commit messages, or previous release notes are in another language. Switch languages only when explicitly requested.

## Identify the repository and target commit

- Use the supplied GitHub URL or `owner/repo`. Otherwise, parse `git remote get-url origin` in the current project. Accept HTTPS and SSH URLs and strip the trailing `.git`. If origin is absent, use the sole GitHub remote. Ask for the repository URL if the choice remains unclear.
- For a matching checkout, pin the target with `git rev-parse --verify HEAD`. Include unpushed commits and exclude staged and unstaged changes. Resolve a specific branch or commit instead when requested.
- For another repository, use its own checkout or a temporary clone. If only the remote is available, use the tip of its default branch unless the user specified a target. Disclose that choice.

## Resolve the previous release

1. List releases via `GET https://api.github.com/repos/{owner}/{repo}/releases?per_page=100` and follow pagination links. Exclude drafts and entries without `published_at`. Include prereleases unless the user requests stable releases only. Select the most recent entry by publication time and retain its `tag_name`, `html_url`, `published_at`, and `prerelease` flag. The latest-release endpoint can miss prereleases.
2. Check the tag with `git ls-remote origin "refs/tags/<tag>" "refs/tags/<tag>^{}"`, substituting the correct remote. Prefer the peeled SHA for annotated tags and use the direct SHA for lightweight tags. Verify it with `git rev-parse --verify "<sha>^{commit}"`. Fetch missing objects without overwriting a local tag. Avoid using `target_commitish` as the base because it can name a moving branch.
3. Ensure a shallow checkout has sufficient history, then run `git merge-base --is-ancestor <base> <head>`. If the latest release is unreachable from the target, explain the divergence and suggest the most recent reachable release for confirmation before switching bases.
4. If the query succeeds and no releases qualify, use all history reachable from the target. Distinguish a first stable release from a first release. Report API failures, access problems, or missing tags separately.

## Review changes and draft the notes

Replace placeholders with resolved SHAs. The range excludes the previous release commit and includes the target.

```sh
git rev-list --count <base>..<head>
git log --reverse --format="%H %s%n%b" <base>..<head>
git diff --stat <base> <head>
```

For a first release, use the target SHA alone for the count and log, and replace the diff with `git ls-tree -r --name-only <head>`. If the count is zero, report that there are no new commits and stop.

- Return Markdown ready to paste into GitHub. Follow the previous release's style where useful. Open with the main changes, then group relevant items under New Features, Improvements, Bug Fixes, or Migration Notes. Omit empty sections and leave the version unspecified unless supplied.
- Combine related commits into user-visible outcomes. Avoid counting a merged PR twice. Check ambiguous changes, reversions, and superseded work with `git show <sha>` and the final diff. Distinguish documentation updates from shipped behavior. Include compatibility warnings, upgrade steps, and PR numbers only when supported by evidence.
- Outside the draft, list the repository, previous release link and type, short commit SHAs, and commit count. Include `https://github.com/{owner}/{repo}/compare/{base}...{head}` only when both commits are accessible on GitHub. By default, return the draft without tagging, pushing, or publishing.
