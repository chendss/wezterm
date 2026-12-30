#!/usr/bin/env python3
"""Verify built WezTerm Plus artifacts."""

from __future__ import annotations

import argparse
import json
import sys
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from wtp_lib import EXIT_OK, EXIT_VERIFY, BuildError, load_version, log, sha256_file


REQUIRED_WINDOWS = [
    "WezTermPlus.exe",
    "wezterm/wezterm.exe",
    "wezterm/wezterm-gui.exe",
    "clink-completions/git.lua",
    "config/wezterm.lua",
    "config/common.lua",
    "config/windows.lua",
    "manifest.json",
]


def verify_windows_dir(root: Path) -> None:
    missing = [rel for rel in REQUIRED_WINDOWS if not (root / rel).exists()]
    if missing:
        raise BuildError("missing staged files: " + ", ".join(missing), EXIT_VERIFY)
    for kind in ("git", "clink"):
        if (root / kind).exists():
            raise BuildError(f"{kind}/ must not be packaged; it is downloaded on demand", EXIT_VERIFY)
    components = json.loads((root / "manifest.json").read_text(encoding="utf-8")).get("components", {})
    on_demand = [c for c in components.values() if c.get("delivery") == "on-demand"]
    if len(on_demand) != 2 or not all(c.get("url", "").startswith("https://") and c.get("sha256") for c in on_demand):
        raise BuildError("manifest is missing on-demand Git/Clink pins", EXIT_VERIFY)
    log(f"windows layout ok: {root}")


def verify_zip(path: Path) -> None:
    with zipfile.ZipFile(path) as zf:
        names = set(zf.namelist())
    needed = ["WezTermPlusPortable.exe", "portable.flag"]
    for item in needed:
        if item not in names and not any(n.endswith("/" + item) or n.endswith(item) for n in names):
            raise BuildError(f"{path.name} missing {item}", EXIT_VERIFY)
    log(f"zip ok: {path}")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--windows-dir")
    parser.add_argument("--zip")
    parser.add_argument("--file", action="append", default=[])
    parser.add_argument("--version", action="store_true")
    args = parser.parse_args()
    if args.version:
        print("verify-artifacts.py 0.1.0")
        return EXIT_OK
    if args.windows_dir:
        verify_windows_dir(Path(args.windows_dir))
    if args.zip:
        verify_zip(Path(args.zip))
    for file in args.file:
        p = Path(file)
        if not p.exists():
            raise BuildError(f"missing artifact {p}", EXIT_VERIFY)
        log(f"{sha256_file(p)}  {p.name}")
    version = load_version()
    log(f"verified WezTerm Plus {version['version']}")
    return EXIT_OK


if __name__ == "__main__":
    try:
        sys.exit(main())
    except BuildError as exc:
        print(f"error: {exc}", file=sys.stderr)
        sys.exit(exc.code)
