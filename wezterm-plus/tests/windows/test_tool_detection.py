import functools
import http.server
import importlib.util
import os
import shutil
import subprocess
import sys
import tempfile
import threading
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
STAGE = ROOT / "build" / "windows" / "stage"
DEPS = ROOT / "build" / "windows" / "deps"
CACHE = ROOT / "cache" / "downloads"
sys.path.insert(0, str(ROOT / "scripts"))


def read_ini(path: Path) -> dict:
    result = {}
    for line in path.read_text(encoding="utf-16").splitlines():
        if "=" in line:
            key, value = line.split("=", 1)
            result[key] = value
    return result


class QuietHandler(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *args):
        pass


@unittest.skipUnless(os.name == "nt", "Windows only")
@unittest.skipUnless(STAGE.exists() and DEPS.exists(), "Windows stage has not been built")
class ToolDetectionTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        spec = importlib.util.spec_from_file_location("assemble_windows", ROOT / "scripts" / "assemble-windows.py")
        cls.mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(cls.mod)
        cls.packages = {p["kind"]: p for p in cls.mod.on_demand_packages(CACHE)}

        cls.tmp = tempfile.TemporaryDirectory()
        # Expand 8.3 short names such as RUNNER~1, as the launcher does.
        base = Path(cls.tmp.name).resolve()
        cls.base = base
        cls.launcher = base / "probe.exe"
        cls.mod.compile_launcher(cls.mod.find_csc(), cls.launcher, portable=False)

        cls.sys_git = base / "system" / "Git Dir" / "cmd"
        cls.sys_git.mkdir(parents=True)
        shutil.copy2(DEPS / "git" / "cmd" / "git.exe", cls.sys_git / "git.exe")
        cls.sys_clink = base / "system" / "clink"
        cls.sys_clink.mkdir(parents=True)
        for name in ("clink_x64.exe", "clink_dll_x64.dll"):
            shutil.copy2(DEPS / "clink" / name, cls.sys_clink / name)

        cls.empty = base / "empty"
        cls.empty.mkdir()

    @classmethod
    def tearDownClass(cls):
        cls.tmp.cleanup()

    def env(self, search=None, mirror=None):
        env = os.environ.copy()
        for key in ("WEZTERM_PLUS_USE_PRIVATE", "WEZTERM_PLUS_TEST_SEARCH_DIRS", "WEZTERM_PLUS_DOWNLOAD_MIRROR"):
            env.pop(key, None)
        if search is not None:
            env["WEZTERM_PLUS_TEST_SEARCH_DIRS"] = ";".join(str(s) for s in search)
        if mirror is not None:
            env["WEZTERM_PLUS_DOWNLOAD_MIRROR"] = mirror
        return env

    def run_launcher(self, exe, args, search=None, extra=(), mirror=None):
        out = self.base / "out.ini"
        if out.exists():
            out.unlink()
        proc = subprocess.run([str(exe), *args, str(out), *extra], env=self.env(search, mirror), timeout=30)
        self.assertEqual(proc.returncode, 0)
        return read_ini(out)

    def make_app(self, name, private):
        app = self.base / name
        app.mkdir()
        shutil.copy2(self.launcher, app / "WezTermPlus.exe")
        (app / "portable.flag").write_text("portable\n")
        if private:
            (app / "git" / "cmd").mkdir(parents=True)
            (app / "clink").mkdir()
            shutil.copy2(self.sys_git / "git.exe", app / "git" / "cmd" / "git.exe")
            for f in self.sys_clink.iterdir():
                shutil.copy2(f, app / "clink" / f.name)
        return app

    def serve(self, directory):
        handler = functools.partial(QuietHandler, directory=str(directory))
        server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        self.addCleanup(server.server_close)
        self.addCleanup(server.shutdown)
        return f"http://127.0.0.1:{server.server_address[1]}"

    def fetch(self, kind, root, mirror):
        return subprocess.run([str(self.launcher), "--fetch-tool", kind, str(root)],
                              env=self.env(mirror=mirror), capture_output=True, timeout=120).returncode

    def test_detects_installed_tools(self):
        r = self.run_launcher(self.launcher, ["--detect-tools"], [self.sys_git, self.sys_clink])
        self.assertEqual((r["git"], r["clink"]), ("system", "system"))
        self.assertEqual(Path(r["git_dir"]), self.sys_git)
        self.assertEqual(Path(r["clink_dir"]), self.sys_clink)
        self.assertEqual(r["git_url"], self.packages["git"]["url"])
        self.assertEqual(r["clink_url"], self.packages["clink"]["url"])

    def test_missing_tools_need_private_copies(self):
        r = self.run_launcher(self.launcher, ["--detect-tools"], [self.empty])
        self.assertEqual((r["git"], r["clink"]), ("private", "private"))

    def test_tools_are_decided_independently(self):
        r = self.run_launcher(self.launcher, ["--detect-tools"], [self.sys_git])
        self.assertEqual((r["git"], r["clink"]), ("system", "private"))

    def test_broken_or_old_tools_are_rejected(self):
        bad = self.base / "bad"
        bad.mkdir()
        (bad / "git.exe").write_bytes(b"not an exe")
        shutil.copy2(self.sys_clink / "clink_x64.exe", bad / "clink_x64.exe")
        self.assertEqual(self.run_launcher(self.launcher, ["--check-tool", "git", str(bad)])["git"], "private")
        # Clink without its DLL is unusable.
        self.assertEqual(self.run_launcher(self.launcher, ["--check-tool", "clink", str(bad)])["clink"], "private")
        # A binary reporting a version below the minimum.
        old = self.base / "old"
        old.mkdir()
        src = self.base / "old.cs"
        src.write_text(
            '[assembly: System.Reflection.AssemblyFileVersion("1.6.14.0")]\n'
            "class P { static void Main() {} }\n"
        )
        subprocess.run([self.mod.find_csc(), "/nologo", f"/out:{old / 'clink_x64.exe'}", str(src)],
                       check=True, capture_output=True)
        shutil.copy2(old / "clink_x64.exe", old / "clink_dll_x64.dll")
        self.assertEqual(self.run_launcher(self.launcher, ["--check-tool", "clink", str(old)])["clink"], "private")

    def test_plus_owned_copies_are_not_system_tools(self):
        app = self.make_app("other-plus", private=True)
        r = self.run_launcher(self.launcher, ["--detect-tools"], [app / "git" / "cmd", app / "clink"])
        self.assertEqual((r["git"], r["clink"]), ("private", "private"))

    def test_runtime_selection(self):
        app = self.make_app("app-full", private=True)
        exe = app / "WezTermPlus.exe"
        both = [self.sys_git, self.sys_clink]

        r = self.run_launcher(exe, ["--resolve-tools"], both)
        self.assertEqual((r["git"], r["clink"]), ("system", "system"))

        r = self.run_launcher(exe, ["--resolve-tools"], both, extra=["--use-private"])
        self.assertEqual((r["git"], r["clink"]), ("private", "private"))

        r = self.run_launcher(exe, ["--resolve-tools"], [self.empty])
        self.assertEqual((r["git"], r["clink"]), ("private", "private"))

        (app / "tools.ini").write_text("[tools]\ngit=private\nclink=system\n")
        r = self.run_launcher(exe, ["--resolve-tools"], both)
        self.assertEqual((r["git"], r["clink"]), ("private", "system"))

    def test_runtime_when_system_tools_were_removed(self):
        app = self.make_app("app-slim", private=False)
        (app / "tools.ini").write_text("[tools]\ngit=system\nclink=system\n")
        r = self.run_launcher(app / "WezTermPlus.exe", ["--resolve-tools"], [self.empty])
        self.assertEqual((r["git"], r["clink"]), ("missing", "missing"))

    def test_download_verifies_and_installs(self):
        app = self.make_app("app fetch 中文", private=False)
        self.assertEqual(self.fetch("clink", app, self.serve(CACHE)), 0)
        self.assertTrue((app / "clink" / "clink_x64.exe").exists())
        self.assertFalse((app / self.packages["clink"]["filename"]).exists())
        r = self.run_launcher(self.launcher, ["--detect-tools"], [self.empty], extra=[str(app)])
        self.assertEqual((r["clink_current"], r["git_current"]), ("1", "0"))
        r = self.run_launcher(app / "WezTermPlus.exe", ["--resolve-tools"], [self.empty])
        self.assertEqual(r["clink"], "private")

    def test_failed_or_tampered_download_installs_nothing(self):
        app = self.make_app("app-bad-fetch", private=False)
        self.assertNotEqual(self.fetch("clink", app, self.serve(self.empty)), 0)
        tampered = self.base / "tampered"
        tampered.mkdir()
        (tampered / self.packages["clink"]["filename"]).write_bytes(b"tampered")
        self.assertNotEqual(self.fetch("clink", app, self.serve(tampered)), 0)
        self.assertEqual(sorted(p.name for p in app.iterdir()), ["WezTermPlus.exe", "portable.flag"])

    def test_context_menu_cwd(self):
        folder = self.base / "menu dir 中文"
        folder.mkdir()
        drive = folder.anchor

        def resolve(raw):
            out = self.base / "cwd.ini"
            # Pass the raw command line, exactly as Explorer builds it.
            cmd = f'"{self.launcher}" --resolve-cwd "{out}" --cwd "{raw}"'
            self.assertEqual(subprocess.run(cmd, timeout=30).returncode, 0)
            return read_ini(out)["cwd"]

        self.assertEqual(resolve(f"{folder}\\."), str(folder))
        self.assertEqual(resolve(str(folder)), str(folder))
        self.assertEqual(resolve(f"{drive}\\."), drive)
        self.assertEqual(resolve(drive), drive)
        self.assertEqual(resolve(f"{folder / 'gone'}\\."), "")

    def test_plain_http_mirror_is_refused(self):
        app = self.make_app("app-http", private=False)
        self.assertNotEqual(self.fetch("clink", app, "http://example.com/files"), 0)


if __name__ == "__main__":
    unittest.main()
