#!/usr/bin/env python3
"""Check official upstream releases and propose lockfile updates. Never publishes."""

from __future__ import annotations

import argparse
import json
import os
import ssl
import sys
import urllib.request
from pathlib import Path
from typing import Any, Dict, List, Optional

sys.path.insert(0, str(Path(__file__).resolve().parent))

from wtp_lib import EXIT_OK, USER_AGENT, BuildError, load_lock, log

GITHUB_API = "https://api.github.com"


def gh_get(url: str) -> Any:
    req = urllib.request.Request(
        url,
        headers={"User-Agent": USER_AGENT, "Accept": "application/vnd.github+json"},
    )
    token = os.environ.get("GITHUB_TOKEN")
    if token:
        req.add_unredirected_header("Authorization", f"Bearer {token}")
    ctx = ssl.create_default_context()
    with urllib.request.urlopen(req, context=ctx, timeout=60) as resp:
        return json.load(resp)


def latest_release(repo: str) -> Dict[str, Any]:
    data = gh_get(f"{GITHUB_API}/repos/{repo}/releases/latest")
    if data.get("prerelease") or data.get("draft"):
        raise BuildError(f"{repo} latest release is not a stable release", 2)
    tag = str(data.get("tag_name", ""))
    if "nightly" in tag.lower():
        raise BuildError(f"{repo} latest tag looks like nightly: {tag}", 2)
    return data


def match_asset(assets: List[Dict[str, Any]], pattern: str) -> Dict[str, Any]:
    hits = [a for a in assets if a.get("name") == pattern or pattern in str(a.get("name"))]
    exact = [a for a in assets if a.get("name") == pattern]
    chosen = exact or hits
    if len(chosen) != 1:
        names = [a.get("name") for a in assets]
        raise BuildError(
            f"expected exactly one asset matching {pattern!r}, got {len(chosen)}; assets={names}",
            2,
        )
    name = chosen[0]["name"].lower()
    if "nightly" in name or "arm64" in name and "windows" in name:
        raise BuildError(f"refusing asset {chosen[0]['name']}", 2)
    return chosen[0]


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--report", default="-")
    parser.add_argument("--version", action="store_true")
    args = parser.parse_args()
    if args.version:
        print("upgrade-dependencies.py 0.1.0")
        return EXIT_OK

    lock = load_lock()
    report = {"current": {}, "candidates": {}, "notes": []}
    mapping = {
        "wezterm": "wezterm/wezterm",
        "clink": "chrisant996/clink",
        "git-for-windows": "git-for-windows/git",
    }
    for dep in lock["dependencies"]:
        report["current"][dep["name"]] = dep.get("version")

    for key, repo in mapping.items():
        try:
            rel = latest_release(repo)
            report["candidates"][key] = {
                "tag": rel.get("tag_name"),
                "html_url": rel.get("html_url"),
                "assets": [a.get("name") for a in rel.get("assets", [])],
            }
            log(f"{repo} latest stable: {rel.get('tag_name')}")
        except Exception as exc:  # noqa: BLE001
            report["notes"].append(f"{repo}: {exc}")
            log(f"{repo} check failed: {exc}")

    report["notes"].append(
        "This script only reports candidates. Maintainers must re-hash, review licenses, rebuild, and approve before changing the lock file."
    )
    text = json.dumps(report, indent=2, ensure_ascii=False) + "\n"
    if args.report == "-":
        sys.stdout.write(text)
    else:
        with open(args.report, "w", encoding="utf-8") as f:
            f.write(text)
    return EXIT_OK


if __name__ == "__main__":
    try:
        sys.exit(main())
    except BuildError as exc:
        print(f"error: {exc}", file=sys.stderr)
        sys.exit(exc.code)
