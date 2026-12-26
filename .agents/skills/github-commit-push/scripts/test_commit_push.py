"""Exercise the complete workflow with two clones and a local bare remote.

Run through default python from .dependency/manifest.json.
Never use host python/py.

Usage
-----
    .dependency/python/python.exe .agents/skills/github-commit-push/scripts/test_commit_push.py
"""

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().with_name("commit_push.py")


class WorkflowTest(unittest.TestCase):
    def git(self, *args, cwd=None):
        return subprocess.check_output(["git", *args], cwd=cwd or self.repo, encoding="utf-8").strip()

    def setUp(self):
        root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.repo, self.remote, self.other = root / "repo", root / "remote", root / "other"
        self.git("init", "-q", "--bare", "-b", "main", self.remote, cwd=root)
        self.git("init", "-q", "-b", "main", self.repo, cwd=root)
        self.git("remote", "add", "origin", self.remote.as_posix())
        for cwd in (self.repo, self.other):
            if cwd == self.other:
                self.git("clone", "-q", self.remote, cwd, cwd=root)
            for key, value in [("user.name", "Test"), ("user.email", "test@example.org"),
                               ("commit.gpgsign", "false"), ("core.autocrlf", "false"),
                               ("core.hooksPath", (cwd / ".git/hooks").as_posix())]:
                self.git("config", key, value, cwd=cwd)
            if cwd == self.repo:
                self.file = cwd / "a"
                self.file.write_text("initial\n", newline="\n")
                self.git("add", "a")
                self.git("commit", "-qm", "initial")
                self.git("push", "-qu", "origin", "main")
        self.base = self.git("rev-parse", "HEAD")
        self.file.write_text("local\n", newline="\n")

    def publish(self, *, success=True, cwd=None, message="fix[ui]: handle input"):
        result = subprocess.run([sys.executable, SCRIPT, "--message", message], cwd=cwd or self.repo,
                                capture_output=True, encoding="utf-8", errors="replace", timeout=30)
        self.assertEqual(result.returncode, 0 if success else 1, result.stdout + result.stderr)
        return result.stdout + result.stderr

    def advance(self, name):
        (self.other / name).write_text("remote\n", newline="\n")
        self.git("add", name, cwd=self.other)
        self.git("commit", "-qm", "remote", cwd=self.other)
        self.git("push", "-q", cwd=self.other)

    def test_fast_forward_and_push(self):
        self.advance("b")
        self.assertIn("Verified push", self.publish())
        self.assertEqual(self.git("rev-parse", "HEAD"), self.git("rev-parse", "main", cwd=self.remote))
        self.assertEqual(self.git("show", "HEAD:b"), "remote")
        self.assertEqual(self.git("log", "-1", "--format=%s"), "fix[ui]: handle input")

    def test_staged_deletion_only(self):
        self.git("rm", "-f", "a")
        self.assertIn("Verified push", self.publish())
        self.assertEqual(self.git("ls-tree", "--name-only", "main", cwd=self.remote), "")

    def test_staged_rename_with_untracked_file(self):
        self.git("restore", "a")
        self.git("mv", "a", "b")
        (self.repo / "c").write_bytes(b"new\n")
        self.publish()
        self.assertEqual(self.git("ls-tree", "--name-only", "main", cwd=self.remote), "b\nc")

    def test_recreated_staged_deletion(self):
        self.git("rm", "--cached", "a")
        self.publish()
        self.assertEqual(self.git("show", "main:a", cwd=self.remote), "local")

    def test_default_coauthor(self):
        self.publish()
        self.assertEqual(self.git("log", "-1", "--format=%b", cwd=self.remote),
                         "Co-authored-by: gai-agent[bot] <369401521+gai-agent[bot]@users.noreply.github.com>")

    def test_legacy_coauthor_config_is_ignored(self):
        self.git("config", "--local", "gai.coauthorEmail", "123+example@users.noreply.github.com")
        self.publish()
        self.assertEqual(self.git("log", "-1", "--format=%an|%cn", cwd=self.remote), "Test|Test")
        self.assertEqual(self.git("log", "-1", "--format=%B", cwd=self.remote),
                         "fix[ui]: handle input\n\nCo-authored-by: gai-agent[bot] <369401521+gai-agent[bot]@users.noreply.github.com>")

    def test_overlap_stops_before_commit(self):
        self.advance("a")
        self.git("config", "merge.autoStash", "true")
        self.publish(success=False)
        self.assertEqual(self.git("rev-parse", "HEAD"), self.base)
        self.assertEqual(self.file.read_text(), "local\n")
        self.assertFalse(self.git("stash", "list"))

    def test_open_workspace_includes_new_and_staged_files(self):
        self.git("add", "a")
        (self.repo / "file [1]").write_text("new\n", newline="\n")
        folder = self.repo / "subdir"
        folder.mkdir()
        (self.repo / ".gitignore").write_bytes(b"ignored\n")
        (self.repo / "ignored").write_bytes(b"ignore")
        self.publish(cwd=folder)
        self.assertNotIn("ignored", self.git("ls-files").splitlines())
        self.assertEqual(self.git("show", "HEAD:a"), "local")
        self.assertEqual(self.git("show", ":a"), "local")
        self.assertEqual(self.git("show", "HEAD:file [1]"), "new")

    def test_deleted_and_edited_additions(self):
        old, new = self.repo / "old", self.repo / "new"
        old.write_bytes(b"old")
        new.write_bytes(b"draft")
        self.git("add", "old", "new")
        old.unlink()
        new.write_bytes(b"final")
        self.publish()
        self.assertEqual(self.git("show", "main:new", cwd=self.remote), "final")
        self.assertNotIn("old", self.git("ls-tree", "--name-only", "main", cwd=self.remote).splitlines())
        self.assertFalse(self.git("status", "--porcelain"))

    def test_only_deleted_addition(self):
        self.git("restore", "a")
        old = self.repo / "old"
        old.write_bytes(b"draft")
        self.git("add", "old")
        old.unlink()
        self.assertIn("No changes", self.publish())
        self.assertEqual(self.git("rev-parse", "HEAD"), self.base)
        self.assertFalse(self.git("status", "--porcelain"))

    def test_partial_and_sensitive(self):
        self.git("add", "a")
        self.file.write_text("more\n", newline="\n")
        self.assertIn("Partially staged", self.publish(success=False))
        (self.repo / ".env").write_text("private", newline="\n")
        self.assertIn("sensitive", self.publish(success=False))

    def test_push_failure_keeps_commit(self):
        hook = self.remote / "hooks/pre-receive"
        hook.write_bytes(b"#!/bin/sh\nexit 1\n")
        hook.chmod(0o755)
        self.assertIn("Local commit", self.publish(success=False))
        self.assertNotEqual(self.git("rev-parse", "HEAD"), self.base)
        self.assertEqual(self.git("rev-parse", "main", cwd=self.remote), self.base)
        self.file.write_text("other\n", newline="\n")
        self.assertIn("Unpushed", self.publish(success=False))

    def test_edit_during_pull(self):
        self.advance("b")
        hook = self.repo / ".git/hooks/post-merge"
        hook.write_bytes(b"#!/bin/sh\necho edited > a\n")
        hook.chmod(0o755)
        self.assertIn("Changes differ", self.publish(success=False))
        self.assertEqual(self.git("rev-parse", "HEAD"), self.git("rev-parse", "HEAD", cwd=self.other))
        self.assertEqual(self.file.read_text(), "edited\n")

    def test_push_preserves_trailing_whitespace(self):
        self.file.write_bytes(b"text  \n")
        expected = self.git("hash-object", "a")
        self.publish()
        self.assertEqual(self.git("rev-parse", "main:a", cwd=self.remote), expected)

    def test_first_push(self):
        self.git("switch", "-qc", "topic")
        self.publish()
        self.assertEqual(self.git("rev-parse", "--abbrev-ref", "@{u}"), "origin/topic")

    def test_only_message_option(self):
        for extra in ["--remote", "--branch", "--new-branch", "a", "--mess", "-m"]:
            result = subprocess.run([sys.executable, SCRIPT, "--message", "fix: handle input", extra, "x"],
                                    cwd=self.repo, capture_output=True)
            self.assertEqual(result.returncode, 2)

    def test_empty_and_validation(self):
        self.git("restore", "a")
        self.assertIn("No changes", self.publish(message="docs: " + "a" * 72))
        for message in ["bad: add x", "fix(ui): add x", "fix: Add x", "fix: add x.",
                        "fix: add x\nbody", "fix: " + "a" * 73]:
            self.publish(message=message, success=False)


if __name__ == "__main__":
    unittest.main()
