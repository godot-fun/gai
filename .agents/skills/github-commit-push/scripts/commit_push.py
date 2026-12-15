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

TYPES = "feat fix refactor docs test chore perf ci build style revert".split()


def validate(message: str) -> str:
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
    return message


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
    partial = names("diff", "--cached", "--no-renames", "--name-only", "-z") & names("diff", "--no-renames", "--name-only", "-z")
    if partial & selected:
        raise ValueError("Partially staged files require separate review.")
    return sorted(selected)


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


def commit_text(subject: str) -> str:
    email = git("config", "--local", "--default", "", "--get", "gai.coauthorEmail")
    if not email:
        return subject
    match = re.fullmatch(r"(?:(\d+)\+)?([a-zA-Z0-9-]+)(\[bot\])?@users\.noreply\.github\.com", email)
    if not match or (match[3] and not match[1]):
        raise ValueError("Set gai.coauthorEmail to the GAI account's GitHub noreply address.")
    name = f"{match[2]}[bot]" if match[3] else "GAI"
    return f"{subject}\n\nCo-authored-by: {name} <{email}>"


def run(message: str) -> None:
    validate(message)
    os.chdir(git("rev-parse", "--show-toplevel"))
    branch = check_state()
    message = commit_text(message)
    paths = selected_paths()
    if not paths:
        print("No changes to commit.")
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
    git("add", "-A", "--", *paths)
    git("diff", "--cached", "--check", "--", *paths)
    expected = patch("--cached", paths=paths)
    if (not expected or git("diff", "--name-only", "--", *paths)
            or git("rev-parse", "HEAD") != base or check_state() != branch):
        raise ValueError("Empty or changed selection. Review before committing.")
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
    print(f"Verified push: {commit}\n{message}")
    print(git("status", "-sb", "-uall"))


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
