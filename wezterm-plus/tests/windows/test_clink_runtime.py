import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
STAGE = ROOT / "build" / "windows" / "stage"
DEPS = ROOT / "build" / "windows" / "deps"


def run_cmd(script: str, env: dict, cwd: Path) -> subprocess.CompletedProcess:
    bat = cwd / "run.cmd"
    bat.write_text(script, encoding="ascii")
    return subprocess.run(
        ["cmd.exe", "/d", "/c", str(bat)],
        capture_output=True,
        text=True,
        env=env,
        cwd=str(cwd),
    )


@unittest.skipUnless(os.name == "nt", "Windows only")
@unittest.skipUnless(STAGE.exists(), "Windows stage has not been built")
class ClinkRuntimeTests(unittest.TestCase):
    def _env(self, profile: Path, settings: str) -> dict:
        env = os.environ.copy()
        env["PATH"] = str(DEPS / "clink") + os.pathsep + str(DEPS / "git" / "cmd") + os.pathsep + env.get("PATH", "")
        env["CLINK_PROFILE"] = str(profile)
        env["CLINK_SETTINGS"] = settings
        env["CLINK_PATH"] = str(STAGE / "clink-completions")
        env["CLINK_CUSTOMPROMPT"] = str(STAGE / "config" / "windows" / "fast-git.clinkprompt")
        env["CLINK_NOAUTORUN"] = "1"
        return env

    def test_inject_loads_distribution_profile_and_completions(self):
        clink = DEPS / "clink" / "clink_x64.exe"
        git_exe = DEPS / "git" / "cmd" / "git.exe"
        with tempfile.TemporaryDirectory() as td:
            profile = Path(td).resolve()
            shutil.copy2(STAGE / "config" / "windows" / "clink_settings", profile / "clink_settings")
            shutil.copy2(STAGE / "config" / "windows" / "inputrc", profile / ".inputrc")
            env = self._env(profile, str(profile))
            info = run_cmd(f'"{clink}" inject --quiet\r\nclink info\r\n', env, profile)
            out = (info.stdout or "") + (info.stderr or "")
            self.assertEqual(info.returncode, 0, out)
            self.assertIn(str(profile), out)
            self.assertIn(str(profile / "clink_settings"), out)
            self.assertNotIn("clink_settings\\clink_settings", out.replace("/", "\\"))
            self.assertIn("clink-completions", out)
            self.assertIn(".inputrc", out)
            self.assertIn("(LOAD)", out)

            inline = subprocess.run(
                [str(clink), "set", "autosuggest.inline"],
                capture_output=True,
                text=True,
                env=env,
            )
            auto = subprocess.run(
                [str(clink), "set", "clink.autoupdate"],
                capture_output=True,
                text=True,
                env=env,
            )
            color = subprocess.run(
                [str(clink), "set", "color.suggestion"],
                capture_output=True,
                text=True,
                env=env,
            )
            self.assertRegex(inline.stdout, r"Value:\s+True")
            self.assertRegex(auto.stdout, r"Value:\s+off")
            self.assertRegex(color.stdout, r"(?i)Value:\s+#6c7086")

            git_ver = subprocess.run([str(git_exe), "--version"], capture_output=True, text=True, env=env)
            self.assertIn("git version", git_ver.stdout.lower())

    def test_every_default_setting_takes_effect(self):
        clink = DEPS / "clink" / "clink_x64.exe"
        template = STAGE / "config" / "windows" / "clink_settings"
        expected = {}
        for line in template.read_text(encoding="utf-8").splitlines():
            if "=" in line and not line.startswith("#"):
                key, value = (part.strip() for part in line.split("=", 1))
                expected[key] = value.lower()
        self.assertEqual(expected["color.input"], "sgr 38;5;214")
        self.assertEqual(expected["match.substring"], "true")
        with tempfile.TemporaryDirectory() as td:
            profile = Path(td)
            shutil.copy2(template, profile / "clink_settings")
            out = subprocess.run(
                [str(clink), "set"], capture_output=True, text=True, env=self._env(profile, str(profile))
            ).stdout
        actual = {}
        for line in out.splitlines():
            parts = line.split(None, 1)
            if parts:
                actual[parts[0]] = parts[1].strip().lower() if len(parts) > 1 else ""
        for key, value in expected.items():
            self.assertEqual(actual.get(key), value, key)

    def test_file_clink_settings_is_wrong(self):
        clink = DEPS / "clink" / "clink_x64.exe"
        with tempfile.TemporaryDirectory() as td:
            profile = Path(td)
            shutil.copy2(STAGE / "config" / "windows" / "clink_settings", profile / "clink_settings")
            env = self._env(profile, str(profile / "clink_settings"))
            info = run_cmd(f'"{clink}" inject --quiet\r\nclink info\r\n', env, profile)
            out = ((info.stdout or "") + (info.stderr or "")).replace("/", "\\")
            self.assertIn("clink_settings\\clink_settings", out)


if __name__ == "__main__":
    unittest.main()
