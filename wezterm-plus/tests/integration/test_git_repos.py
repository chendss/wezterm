import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts"))
from git_head import parse_head  # noqa: E402

BUNDLED_GIT = ROOT / "build" / "windows" / "deps" / "git" / "cmd" / "git.exe"
GIT = str(BUNDLED_GIT) if BUNDLED_GIT.exists() else (shutil.which("git") or "git")


def git(cwd, *args):
    subprocess.check_call([GIT, *args], cwd=str(cwd), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


@unittest.skipUnless(BUNDLED_GIT.exists() or shutil.which("git"), "git is required")
class IntegrationGitRepos(unittest.TestCase):
    def test_branch_worktree_detached_and_spaces(self):
        with tempfile.TemporaryDirectory() as td:
            base = Path(td) / "repo with space 中文"
            base.mkdir()
            git(base, "init")
            git(base, "config", "user.email", "dev@example.test")
            git(base, "config", "user.name", "WezTerm Plus Test")
            (base / "README").write_text("x\n", encoding="utf-8")
            git(base, "add", "README")
            git(base, "commit", "-m", "init")
            git(base, "branch", "feat/demo")
            info = parse_head(base)
            self.assertIsNotNone(info.branch)

            git(base, "switch", "feat/demo")
            self.assertEqual(parse_head(base).branch, "feat/demo")

            nested = base / "src"
            nested.mkdir()
            self.assertEqual(parse_head(nested).branch, "feat/demo")

            wt = Path(td) / "worktree dir"
            git(base, "worktree", "add", str(wt), "-b", "wt-branch")
            self.assertEqual(parse_head(wt).branch, "wt-branch")

            git(base, "switch", "--detach")
            detached = parse_head(base)
            self.assertTrue(detached.detached)

            outside = Path(td) / "not-a-repo"
            outside.mkdir()
            self.assertIsNone(parse_head(outside))


if __name__ == "__main__":
    unittest.main()
