"""Pull, commit reviewed files and verify the push.

Run through default python from .dependency/manifest.json.
Never use host python/py.

Usage
-----
    .dependency/python/python.exe .agents/skills/github-commit-push/scripts/commit_push.py --message "docs: update setup instructions"
"""

import argparse
import hashlib
import os
import re
import subprocess
import sys
from pathlib import Path

CO_AUTHOR = "gai-agent[bot] <369401521+gai-agent[bot]@users.noreply.github.com>"
TYPES = "feat fix refactor docs test chore perf ci build style revert".split()


def validate(message: str) -> None:
    if not message.isprintable():
        raise ValueError("Use one printable line without a body.")
    match = re.fullmatch(r"([a-z]+)(?:\[([^\s\[\]]+)\])?: (.+)", message)
    if not match:
        raise ValueError("Expected 'type[scope]: subject' or 'type: subject'.")
    kind, _, subject = match.groups()
    if kind not in TYPES:
        raise ValueError("Choose a type from " + ", ".join(TYPES))
    if subject != subject.strip() or not subject[0].islower():
        raise ValueError("Start the subject with a lowercase verb and remove extra outer spaces.")
    if subject.endswith(".") or len(subject) > 72:
        raise ValueError("Use at most 72 subject characters and omit the final period.")


def git(*args: str) -> str:
    output = subprocess.check_output(["git", "--literal-pathspecs", *args])
    return output.decode("utf-8", "surrogateescape").rstrip("\n")


def names(*args: str) -> set[str]:
    return set(git(*args).split("\0")) - {""}


def check_state() -> str:
    for marker in ("MERGE_HEAD", "rebase-apply", "rebase-merge", "CHERRY_PICK_HEAD", "REVERT_HEAD", "sequencer"):
        if Path(git("rev-parse", "--git-path", marker)).exists():
            raise ValueError(f"Unfinished Git operation: {marker}")
    if git("ls-files", "-u"):
        raise ValueError("Resolve existing conflicts first.")
    return git("symbolic-ref", "--short", "HEAD")


def destination(branch: str) -> tuple[str, str, bool]:
    upstream = git("for-each-ref", "--format=%(upstream:remotename)%00%(upstream:remoteref)", f"refs/heads/{branch}")
    name, ref = upstream.split("\0")
    remote = name or "origin"
    target = ref or "refs/heads/" + branch
    git("check-ref-format", target)
    if remote.startswith("-") or remote not in git("remote").splitlines() or not target.startswith("refs/heads/"):
        raise ValueError("Invalid remote or branch.")
    url = git("remote", "get-url", "--all", remote)
    if "\n" in url or url != git("remote", "get-url", "--push", "--all", remote):
        raise ValueError("Expected one matching fetch and push URL.")
    if not re.fullmatch(r"(?:https://github\.com/|git@github\.com:|ssh://git@github\.com/)[\w.-]+/[\w.-]+/?", url, re.I) and not Path(url).is_dir():
        raise ValueError("Expected a GitHub remote or local test repository.")
    return remote, target, not name


def selected_paths() -> list[str]:
    tracked = names("diff", "HEAD", "--no-renames", "--name-only", "-z")
    new = names("ls-files", "--others", "--exclude-standard", "-z")
    selected = tracked | new
    for path in selected:
        if re.search(r"(^|/)(\.env(?:\..*)?|id_rsa|id_ed25519|credentials(?:\..*)?|.*\.(pem|p12|key))$", path, re.I):
            raise ValueError(f"Review sensitive path separately: {path}")
        if Path(path).is_dir():
            raise ValueError(f"Directories and submodules are unsupported: {path}")
    staged_existing = names("diff", "--cached", "--diff-filter=a", "--no-renames", "--name-only", "-z")
    partial = staged_existing & names("diff", "--no-renames", "--name-only", "-z")
    if partial & selected:
        raise ValueError("Partially staged files require separate review.")
    return sorted(selected)


def unstage_deleted_additions() -> None:
    added = names("diff", "--cached", "--diff-filter=A", "--no-renames", "--name-only", "-z")
    if added:
        deleted = names("diff", "--diff-filter=D", "--no-renames", "--name-only", "-z")
        cancelled = sorted(added & deleted)
        if cancelled:
            git("restore", "--staged", "--", *cancelled)
            print("Unstaged deleted additions:", *cancelled, sep="\n")


def patch(*revisions: str, paths: list[str]) -> str:
    return git("diff", "--binary", "--no-renames", "--no-ext-diff", "--no-textconv", *revisions, "--", *paths)


def snapshot(paths: list[str]) -> tuple:
    new = names("ls-files", "--others", "--exclude-standard", "-z", "--", *paths)
    hashes = {}
    for name in new:
        path = Path(name)
        if path.is_symlink():
            raise ValueError(f"Review untracked symlink separately: {name}")
        with path.open("rb") as stream:
            hashes[name] = hashlib.file_digest(stream, "sha256").digest()
    return patch("HEAD", paths=paths), hashes


def run(subject: str) -> None:
    validate(subject)
    os.chdir(git("rev-parse", "--show-toplevel"))
    branch = check_state()
    paths = selected_paths()
    unstage_deleted_additions()
    if not paths:
        print("No changes")
        return
    remote, target, setup = destination(branch)
    print(f"Target: {remote} {target}", flush=True)
    before = snapshot(paths)
    if not setup or git("ls-remote", "--heads", remote, target):
        git("-c", "merge.autoStash=false", "pull", "--no-rebase", "--ff-only", "--no-autostash", remote, target)
        if git("rev-parse", "HEAD") != git("rev-parse", "FETCH_HEAD"):
            raise ValueError("Unpushed local commits detected. Review them separately.")
    base = git("rev-parse", "HEAD")
    if check_state() != branch or selected_paths() != paths or snapshot(paths) != before:
        raise ValueError("Changes differ after pull. Review and regenerate the message.")
    # Staged deletions (including rename sources) no longer match git add.
    # Keep them in paths for commit --only and patch verification.
    unstaged = names("diff", "--no-renames", "--name-only", "-z")
    untracked = names("ls-files", "--others", "--exclude-standard", "-z")
    to_add = sorted((unstaged | untracked).intersection(paths))
    if to_add:
        git("add", "-A", "--", *to_add)
    expected = patch("--cached", paths=paths)
    if (not expected or git("diff", "--name-only", "--", *paths)
            or git("rev-parse", "HEAD") != base or check_state() != branch):
        raise ValueError("Empty or changed selection. Review before committing.")
    message = f"{subject}\n\nCo-authored-by: {CO_AUTHOR}"
    git("commit", "--only", "-m", message, "--", *paths)
    commit = git("rev-parse", "HEAD")
    print(f"Local commit: {commit}", flush=True)
    if (git("show", "-s", "--format=%P", commit) != base
            or git("show", "-s", "--format=%B", commit) != message
            or patch(base, commit, paths=[]) != expected):
        raise ValueError("Unexpected commit contents. Local commit retained, push skipped.")
    options = ["-u"] if setup else []
    source = f"refs/heads/{branch}" if setup else commit
    if git("rev-parse", source) != commit:
        raise ValueError("Branch moved before push.")
    git("push", "--no-follow-tags", *options, remote, f"{source}:{target}")
    if git("ls-remote", "--heads", remote, target) != f"{commit}\t{target}":
        raise ValueError("Could not verify remote HEAD. Check remote before retrying.")
    print(f"Verified push: {commit}\n{subject}")


def main() -> int:
    parser = argparse.ArgumentParser(allow_abbrev=False, description=__doc__.splitlines()[0])
    parser.add_argument("--message", required=True)
    args = parser.parse_args()
    try:
        run(args.message)
    except subprocess.CalledProcessError as error:
        if error.output:
            print(error.output.decode("utf-8", "replace"), file=sys.stderr)
        print(f"Git failed (exit {error.returncode}). Check local and remote state before retrying.", file=sys.stderr)
        return 1
    except (ValueError, OSError) as error:
        print(error, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    sys.exit(main())
