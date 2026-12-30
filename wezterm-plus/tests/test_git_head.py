import os
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))

from git_head import parse_head, sanitize_prompt_text  # noqa: E402


def write(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


class GitHeadTests(unittest.TestCase):
    def test_plain_directory_is_not_a_repo(self):
        with tempfile.TemporaryDirectory() as td:
            self.assertIsNone(parse_head(Path(td)))

    def test_normal_branch(self):
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            write(root / ".git" / "HEAD", "ref: refs/heads/feat/rust\n")
            info = parse_head(root)
            self.assertIsNotNone(info)
            self.assertEqual(info.branch, "feat/rust")
            self.assertFalse(info.detached)

    def test_subdirectory_walks_up(self):
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            write(root / ".git" / "HEAD", "ref: refs/heads/main\n")
            sub = root / "src" / "app"
            sub.mkdir(parents=True)
            info = parse_head(sub)
            self.assertEqual(info.branch, "main")

    def test_worktree_gitfile_relative(self):
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            gitdir = root / "main.git" / "worktrees" / "wt1"
            write(gitdir / "HEAD", "ref: refs/heads/work\n")
            wt = root / "wt"
            wt.mkdir()
            write(wt / ".git", "gitdir: ../main.git/worktrees/wt1\n")
            info = parse_head(wt)
            self.assertEqual(info.branch, "work")

    def test_detached_head(self):
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            write(root / ".git" / "HEAD", "0123456789abcdef0123456789abcdef01234567\n")
            info = parse_head(root)
            self.assertTrue(info.detached)
            self.assertEqual(info.branch, "0123456")

    def test_new_repo_without_commit_still_shows_branch(self):
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            write(root / ".git" / "HEAD", "ref: refs/heads/main\n")
            info = parse_head(root)
            self.assertEqual(info.branch, "main")

    def test_sanitize_strips_escape(self):
        self.assertEqual(sanitize_prompt_text("feat/\x1b[31mevil"), "feat/?[31mevil")

    def test_leaving_repo_does_not_keep_previous_branch(self):
        with tempfile.TemporaryDirectory() as td:
            repo = Path(td) / "repo"
            other = Path(td) / "other"
            write(repo / ".git" / "HEAD", "ref: refs/heads/keep\n")
            other.mkdir()
            self.assertEqual(parse_head(repo).branch, "keep")
            self.assertIsNone(parse_head(other))


if __name__ == "__main__":
    unittest.main()
