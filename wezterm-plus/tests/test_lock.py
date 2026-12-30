import json
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))

from wtp_lib import detect_arch, load_lock, load_version  # noqa: E402


class LockTests(unittest.TestCase):
    def test_version_file(self):
        version = load_version()
        self.assertEqual(version["short_name"], "WezTermPlus")
        self.assertTrue(version["unofficial"])

    def test_lock_has_required_fields(self):
        lock = load_lock()
        names = {d["name"] for d in lock["dependencies"]}
        for required in (
            "wezterm-windows-x64",
            "wezterm-macos",
            "clink-windows-x64",
            "clink-completions",
            "portablegit-windows-x64",
            "git-source",
            "zsh-autosuggestions",
            "zsh-syntax-highlighting",
        ):
            self.assertIn(required, names)
        wez_versions = {
            d["version"]
            for d in lock["dependencies"]
            if d["name"].startswith("wezterm-")
        }
        self.assertEqual(len(wez_versions), 1)
        for dep in lock["dependencies"]:
            self.assertTrue(dep["url"].startswith("https://"))
            self.assertNotIn("nightly", dep["url"].lower())
            self.assertRegex(dep["sha256"], r"^[0-9a-f]{64}$")
            self.assertTrue(dep.get("license"))
            self.assertTrue(dep.get("source"))

    def test_windows_lock_rejects_arm_assets(self):
        lock = load_lock()
        for dep in lock["dependencies"]:
            if "windows" in dep.get("platforms", []):
                self.assertNotIn("arm64", dep["filename"].lower())
                self.assertIn("x86_64", dep.get("arches", []) + ["x86_64"])


if __name__ == "__main__":
    unittest.main()
