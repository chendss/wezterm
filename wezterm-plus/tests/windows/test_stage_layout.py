import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
STAGE = ROOT / "build" / "windows" / "stage"
sys.path.insert(0, str(ROOT / "scripts"))
from exe_icon import extract_icon  # noqa: E402


@unittest.skipUnless(os.name == "nt", "Windows only")
@unittest.skipUnless(STAGE.exists(), "Windows stage has not been built")
class WindowsStageTests(unittest.TestCase):
    def test_required_files(self):
        required = [
            "WezTermPlus.exe",
            "wezterm/wezterm.exe",
            "wezterm/wezterm-gui.exe",
            "clink-completions/git.lua",
            "config/wezterm.lua",
        ]
        for rel in required:
            self.assertTrue((STAGE / rel).exists(), rel)
        for kind in ("git", "clink"):
            self.assertFalse((STAGE / kind).exists(), f"{kind} is downloaded on demand")

    def test_launcher_has_wezterm_icon(self):
        with tempfile.TemporaryDirectory() as td:
            expected, actual = Path(td) / "a.ico", Path(td) / "b.ico"
            extract_icon(STAGE / "wezterm" / "wezterm-gui.exe", expected)
            extract_icon(STAGE / "WezTermPlus.exe", actual)
            self.assertEqual(actual.read_bytes(), expected.read_bytes())

    def test_pinned_git_version(self):
        git = ROOT / "build" / "windows" / "deps" / "git" / "cmd" / "git.exe"
        out = subprocess.check_output([str(git), "--version"], text=True)
        self.assertIn("git version", out.lower())

    def test_wezterm_show_keys(self):
        wezterm = STAGE / "wezterm" / "wezterm.exe"
        config = STAGE / "config" / "wezterm.lua"
        env = os.environ.copy()
        env["WEZTERM_PLUS_ROOT"] = str(STAGE)
        env["WEZTERM_PLUS_USERDATA"] = str(ROOT / "build" / "windows" / "test-userdata")
        proc = subprocess.run(
            [str(wezterm), "--config-file", str(config), "show-keys"],
            capture_output=True,
            text=True,
            env=env,
        )
        combined = (proc.stdout or "") + (proc.stderr or "")
        self.assertEqual(proc.returncode, 0, combined)
        self.assertNotIn("runtime error", combined.lower())
        self.assertNotIn("attempt to index a nil value", combined.lower())
        self.assertRegex(combined, r"CTRL\s+C\s+->\s+EmitEvent")
        self.assertRegex(combined, r"SHIFT \| CTRL\s+[Dd] \(Physical\)\s+->\s+SplitHorizontal")
        self.assertRegex(combined, r"SHIFT \| CTRL\s+[Ee] \(Physical\)\s+->\s+SplitVertical")
        self.assertRegex(combined, r"CTRL\s+W\s+->\s+CloseCurrentTab")
        self.assertRegex(combined, r"button: Right")
        self.assertNotIn("failed to apply", combined.lower())
        self.assertNotIn("error", (proc.stderr or "").lower())
        self.assertRegex(combined, r"CompleteSelectionOrOpenLinkAtMouseCursor\(Clipboard\)")


if __name__ == "__main__":
    unittest.main()
