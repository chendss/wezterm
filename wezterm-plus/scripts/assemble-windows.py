#!/usr/bin/env python3
"""Assemble a Windows x64 WezTerm Plus staging directory from locked artifacts."""

from __future__ import annotations

import argparse
import os
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from exe_icon import extract_icon
from wtp_lib import (
    CACHE_DIR,
    EXIT_OK,
    ROOT,
    BuildError,
    copy_file,
    copytree,
    detect_arch,
    detect_os,
    dump_json,
    ensure_https,
    git_commit,
    load_lock,
    load_version,
    log,
    rmtree,
    safe_extract_zip,
    sha256_file,
    utc_now,
)


def dep_by_name(lock, name):
    for dep in lock["dependencies"]:
        if dep["name"] == name:
            return dep
    raise BuildError(f"lock file missing {name}")


def extract_wezterm(archive: Path, dest: Path) -> None:
    tmp = dest.parent / "wezterm-extract"
    rmtree(tmp)
    safe_extract_zip(archive, tmp)
    children = [p for p in tmp.iterdir()]
    src = tmp
    if len(children) == 1 and children[0].is_dir():
        src = children[0]
    copytree(src, dest)
    rmtree(tmp)


def extract_completions(archive: Path, dest: Path) -> None:
    tmp = dest.parent / "completions-extract"
    rmtree(tmp)
    rmtree(dest)
    safe_extract_zip(archive, tmp)
    children = [p for p in tmp.iterdir()]
    src = children[0] if len(children) == 1 and children[0].is_dir() else tmp
    copytree(src, dest)
    rmtree(tmp)
    if not (dest / "git.lua").exists():
        raise BuildError("clink-completions is missing git.lua")
    if not (dest / "modules").exists():
        raise BuildError("clink-completions is missing modules/")


# Components fetched on the user's machine only when they are missing.
ON_DEMAND = (("git", "Git", "portablegit-windows-x64"), ("clink", "Clink", "clink-windows-x64"))


def on_demand_packages(cache: Path) -> list:
    lock = load_lock()
    packages = []
    for kind, name, dep_name in ON_DEMAND:
        dep = dep_by_name(lock, dep_name)
        ensure_https(dep["url"])
        for key in ("version", "filename", "url", "sha256"):
            if not re.fullmatch(r"[A-Za-z0-9._~:/+-]+", dep[key]):
                raise BuildError(f"unsafe characters in {dep_name}.{key}")
        archive = cache / dep["filename"]
        packages.append({
            "kind": kind,
            "name": name,
            "dep": dep_name,
            "version": dep["version"],
            "filename": dep["filename"],
            "url": dep["url"],
            "sha256": dep["sha256"].lower(),
            "size": archive.stat().st_size if archive.exists() else 0,
        })
    return packages


def pins_csharp(packages: list) -> str:
    lines = ["internal static class ToolPins", "{"]
    for p in packages:
        lines.append(
            f'    public static readonly ToolPackage {p["name"]} = new ToolPackage {{ '
            f'Kind = "{p["kind"]}", Name = "{p["name"]}", Version = "{p["version"]}", '
            f'FileName = "{p["filename"]}", Url = "{p["url"]}", Sha256 = "{p["sha256"]}", Size = {p["size"]}L }};'
        )
    lines.append("}")
    return "\n".join(lines) + "\n"


def pins_inno(packages: list) -> str:
    lines = []
    for p in packages:
        for key in ("version", "filename", "url", "sha256"):
            lines.append(f'#define {p["name"]}{key.capitalize()} "{p[key]}"')
        lines.append(f'#define {p["name"]}MB "{max(1, p["size"] // 1048576)}"')
    return "\n".join(lines) + "\n"


def prepare_test_deps(launcher: Path, deps: Path, cache: Path) -> None:
    """Unpack the pinned packages through the launcher, for the test suite."""
    deps.mkdir(parents=True, exist_ok=True)
    for p in on_demand_packages(cache):
        stamp = deps / p["kind"] / ".wtp-sha256"
        if stamp.exists() and stamp.read_text().strip() == p["sha256"]:
            continue
        log(f"unpacking {p['filename']} for tests")
        proc = subprocess.run(
            [str(launcher), "--install-tool", p["kind"], str(cache / p["filename"]), str(deps)],
            capture_output=True, text=True, errors="replace",
        )
        if proc.returncode != 0:
            raise BuildError(f"could not unpack {p['filename']}: {proc.stderr}")


def copy_licenses(stage: Path) -> None:
    licenses = stage / "licenses"
    licenses.mkdir(parents=True, exist_ok=True)
    src = ROOT / "licenses"
    if src.exists():
        for item in src.iterdir():
            target = licenses / item.name
            if item.is_dir():
                copytree(item, target)
            else:
                copy_file(item, target)
    copy_file(ROOT / "LICENSE", licenses / "WezTermPlus-LICENSE.txt")


def compile_launcher(csc: str, out_exe: Path, portable: bool, icon: Path = None) -> None:
    src_dir = ROOT / "launcher" / "windows"
    defines = "/define:PORTABLE" if portable else ""
    cmd = [
        csc,
        "/nologo",
        "/target:winexe",
        "/optimize+",
        "/codepage:65001",
        "/r:System.Windows.Forms.dll",
        "/r:System.Drawing.dll",
        "/r:System.IO.Compression.dll",
        "/r:System.IO.Compression.FileSystem.dll",
        f"/out:{out_exe}",
    ]
    if icon:
        cmd.append(f"/win32icon:{icon}")
    if defines:
        cmd.append(defines)
    cmd.extend(str(src) for src in sorted(src_dir.glob("*.cs")))
    with tempfile.TemporaryDirectory() as td:
        pins = Path(td) / "ToolPins.cs"
        pins.write_text(pins_csharp(on_demand_packages(CACHE_DIR)), encoding="utf-8")
        cmd.append(str(pins))
        log("+ " + " ".join(cmd))
        proc = subprocess.run(cmd, check=False, capture_output=True, text=True, errors="replace")
    if proc.returncode != 0:
        raise BuildError(f"launcher compile failed:\n{proc.stdout}\n{proc.stderr}")


def find_csc() -> str:
    candidates = [
        Path(os.environ.get("WINDIR", r"C:\Windows")) / "Microsoft.NET" / "Framework64" / "v4.0.30319" / "csc.exe",
        Path(os.environ.get("WINDIR", r"C:\Windows")) / "Microsoft.NET" / "Framework" / "v4.0.30319" / "csc.exe",
    ]
    for c in candidates:
        if c.exists():
            return str(c)
    raise BuildError("csc.exe not found; .NET Framework 4.x is required to compile the launcher")


def write_stage_manifest(stage: Path, extra: dict) -> None:
    version = load_version()
    lock = load_lock()
    payload = {
        "name": version["name"],
        "version": version["version"],
        "channel": version.get("channel", "dev"),
        "unofficial": True,
        "platform": "windows",
        "arch": "x86_64",
        "git_commit": git_commit(),
        "built_at": utc_now(),
        "components": {},
        **extra,
    }
    for dep in lock["dependencies"]:
        if "windows" in dep.get("platforms", []) or "any" in dep.get("platforms", []):
            payload["components"][dep["name"]] = {
                "version": dep.get("version"),
                "sha256": dep.get("sha256"),
                "license": dep.get("license"),
            }
            if any(dep["name"] == name for _, _, name in ON_DEMAND):
                payload["components"][dep["name"]]["delivery"] = "on-demand"
                payload["components"][dep["name"]]["url"] = dep["url"]
    dump_json(stage / "manifest.json", payload)


def assemble(stage: Path, portable: bool, cache: Path) -> None:
    if detect_os() != "windows":
        raise BuildError("Windows assembly must run on Windows")
    if detect_arch() != "x86_64":
        raise BuildError("This first release supports Windows x64 only")

    lock = load_lock()
    rmtree(stage)
    stage.mkdir(parents=True)

    wez = dep_by_name(lock, "wezterm-windows-x64")
    completions = dep_by_name(lock, "clink-completions")

    extract_wezterm(cache / wez["filename"], stage / "wezterm")
    extract_completions(cache / completions["filename"], stage / "clink-completions")

    copytree(ROOT / "config", stage / "config")
    copy_licenses(stage)
    # Keep upstream license texts next to the distribution notices.
    for src, name in (
        (stage / "clink-completions" / "LICENSE", "clink-completions-LICENSE.txt"),
        (stage / "wezterm" / "LICENSE.md", "WezTerm-LICENSE.md"),
    ):
        if src.exists():
            copy_file(src, stage / "licenses" / name)

    csc = find_csc()
    # Shortcuts and the installer take their icon from the launcher.
    icon = stage.parent / "wezterm.ico"
    try:
        extract_icon(stage / "wezterm" / "wezterm-gui.exe", icon)
    except (OSError, ValueError) as exc:
        raise BuildError(f"cannot read the WezTerm icon: {exc}") from exc
    compile_launcher(csc, stage / "WezTermPlus.exe", portable=False, icon=icon)
    if portable:
        compile_launcher(csc, stage / "WezTermPlusPortable.exe", portable=True, icon=icon)
        (stage / "portable.flag").write_text("portable\n", encoding="utf-8")
        # Portable entry point is the portable launcher.
        shutil.copy2(stage / "WezTermPlusPortable.exe", stage / "WezTermPlus.exe")

    write_stage_manifest(stage, {"portable": portable})
    if not portable:
        (stage.parent / "downloads.iss").write_text(pins_inno(on_demand_packages(cache)), encoding="utf-8")
        prepare_test_deps(stage / "WezTermPlus.exe", stage.parent / "deps", cache)
    log(f"assembled {'portable' if portable else 'install'} stage at {stage}")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--stage", required=True)
    parser.add_argument("--portable", action="store_true")
    parser.add_argument("--cache-dir", default=str(CACHE_DIR))
    parser.add_argument("--version", action="store_true")
    args = parser.parse_args()
    if args.version:
        print("assemble-windows.py 0.1.0")
        return EXIT_OK
    assemble(Path(args.stage).resolve(), args.portable, Path(args.cache_dir).resolve())
    return EXIT_OK


if __name__ == "__main__":
    try:
        sys.exit(main())
    except BuildError as exc:
        print(f"error: {exc}", file=sys.stderr)
        sys.exit(exc.code)
