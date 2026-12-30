#!/usr/bin/env python3
"""Download and verify locked upstream artifacts."""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from wtp_lib import (
    CACHE_DIR,
    EXIT_OK,
    BuildError,
    detect_arch,
    detect_os,
    download,
    load_lock,
    log,
)


def wanted(dep: dict, os_name: str, arch: str) -> bool:
    platforms = dep.get("platforms") or []
    arches = dep.get("arches") or ["any"]
    if platforms and os_name not in platforms and "any" not in platforms:
        return False
    if "any" in arches:
        return True
    return arch in arches


def main() -> int:
    parser = argparse.ArgumentParser(description="Resolve WezTerm Plus dependencies from the lock file")
    parser.add_argument("--offline", action="store_true")
    parser.add_argument("--os", dest="os_name", default=None)
    parser.add_argument("--arch", default=None)
    parser.add_argument("--cache-dir", default=str(CACHE_DIR))
    parser.add_argument("--version", action="store_true")
    args = parser.parse_args()
    if args.version:
        print("resolve-dependencies.py 0.1.0")
        return EXIT_OK

    os_name = args.os_name or detect_os()
    arch = args.arch or detect_arch()
    cache = Path(args.cache_dir)
    lock = load_lock()
    log(f"resolving dependencies for {os_name}/{arch}")
    selected = 0
    for dep in lock["dependencies"]:
        if not wanted(dep, os_name, arch):
            continue
        selected += 1
        filename = dep["filename"]
        url = dep["url"]
        sha = dep["sha256"]
        if not sha or sha == "TODO":
            raise BuildError(f"lock entry {dep['name']} has no sha256", 2)
        download(url, cache / filename, sha, offline=args.offline)
        log(f"verified {dep['name']} {dep.get('version', '')} -> {filename}")
    if selected == 0:
        raise BuildError(f"no lock entries matched {os_name}/{arch}", 2)
    log(f"resolved {selected} artifacts")
    return EXIT_OK


if __name__ == "__main__":
    try:
        sys.exit(main())
    except BuildError as exc:
        print(f"error: {exc}", file=sys.stderr)
        sys.exit(exc.code)
