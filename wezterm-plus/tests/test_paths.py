import os
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))

from wtp_lib import safe_extract_zip, sha256_file  # noqa: E402
import zipfile


class PathTests(unittest.TestCase):
    def test_config_entry_exists(self):
        self.assertTrue((ROOT / "config" / "wezterm.lua").is_file())
        self.assertTrue((ROOT / "config" / "windows" / "fast-git.clinkprompt").is_file())
        self.assertTrue((ROOT / "config" / "macos" / ".zshrc").is_file())

    def test_zip_path_traversal_rejected(self):
        with tempfile.TemporaryDirectory() as td:
            archive = Path(td) / "bad.zip"
            dest = Path(td) / "out"
            with zipfile.ZipFile(archive, "w") as zf:
                zf.writestr("../escape.txt", "nope")
            with self.assertRaises(Exception):
                safe_extract_zip(archive, dest)
            self.assertFalse((Path(td) / "escape.txt").exists())

    def test_unicode_and_space_paths_roundtrip(self):
        with tempfile.TemporaryDirectory() as td:
            folder = Path(td) / "中文 路径"
            folder.mkdir()
            target = folder / "file.txt"
            target.write_text("ok", encoding="utf-8")
            self.assertEqual(target.read_text(encoding="utf-8"), "ok")
            self.assertEqual(len(sha256_file(target)), 64)


if __name__ == "__main__":
    unittest.main()
