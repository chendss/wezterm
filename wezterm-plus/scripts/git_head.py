"""Parse Git HEAD / gitdir files without spawning git."""

from __future__ import annotations

import os
import re
from dataclasses import dataclass
from pathlib import Path
from typing import Optional

HEX_RE = re.compile(r"^[0-9a-fA-F]{7,}$")


@dataclass
class GitHead:
    git_dir: Path
    work_tree: Path
    branch: Optional[str]
    detached: bool
    invalid: bool = False


def sanitize_prompt_text(value: str) -> str:
    cleaned = []
    for ch in value:
        o = ord(ch)
        if ch in "\x1b\n\r" or o < 32 or o == 127:
            cleaned.append("?")
        else:
            cleaned.append(ch)
    return "".join(cleaned)


def _read_text(path: Path) -> Optional[str]:
    try:
        return path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return None


def resolve_git_dir(start: Path) -> Optional[tuple[Path, Path]]:
    current = start.resolve()
    while True:
        candidate = current / ".git"
        if candidate.is_file():
            text = _read_text(candidate)
            if not text:
                return None
            line = text.splitlines()[0].strip()
            if not line.lower().startswith("gitdir:"):
                return None
            gitdir = line.split(":", 1)[1].strip()
            git_path = Path(gitdir)
            if not git_path.is_absolute():
                git_path = (current / git_path).resolve()
            return git_path, current
        if candidate.is_dir():
            return candidate, current
        if current.parent == current:
            return None
        current = current.parent


def parse_head(start: Path, git_dir_env: Optional[str] = None) -> Optional[GitHead]:
    if git_dir_env:
        git_dir = Path(git_dir_env)
        if not git_dir.is_absolute():
            git_dir = (start / git_dir).resolve()
        work_tree = start.resolve()
    else:
        found = resolve_git_dir(start)
        if not found:
            return None
        git_dir, work_tree = found

    head_text = _read_text(git_dir / "HEAD")
    if head_text is None:
        return GitHead(git_dir, work_tree, None, False, invalid=True)
    head = head_text.splitlines()[0].strip() if head_text.splitlines() else ""
    if head.startswith("ref:"):
        ref = head.split(":", 1)[1].strip()
        branch = ref[len("refs/heads/") :] if ref.startswith("refs/heads/") else ref
        return GitHead(git_dir, work_tree, branch, False)
    if HEX_RE.match(head):
        return GitHead(git_dir, work_tree, head[:7], True)
    return GitHead(git_dir, work_tree, None, False, invalid=True)
