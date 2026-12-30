"""Shared WezTerm Plus build helpers. Used by local scripts and CI."""

from __future__ import annotations

import hashlib
import json
import os
import platform
import shutil
import ssl
import stat
import subprocess
import sys
import tarfile
import time
import urllib.error
import urllib.request
import zipfile
from pathlib import Path
from typing import Any, Dict, Iterable, List, Optional

ROOT = Path(__file__).resolve().parent.parent
LOCK_PATH = ROOT / "dependencies.lock.json"
VERSION_PATH = ROOT / "version.json"
CACHE_DIR = ROOT / "cache" / "downloads"
USER_AGENT = "WezTermPlus-build/0.1"

EXIT_OK = 0
EXIT_USAGE = 1
EXIT_LOCK = 2
EXIT_DOWNLOAD = 3
EXIT_ARCH = 4
EXIT_EXTRACT = 5
EXIT_VERIFY = 6
EXIT_BUILD = 7


class BuildError(Exception):
    def __init__(self, message: str, code: int = EXIT_BUILD):
        super().__init__(message)
        self.code = code


def log(msg: str) -> None:
    print(msg, flush=True)


def load_json(path: Path) -> Any:
    with path.open("r", encoding="utf-8") as f:
        return json.load(f)


def dump_json(path: Path, data: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8", newline="\n") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
        f.write("\n")


def load_lock() -> Dict[str, Any]:
    if not LOCK_PATH.exists():
        raise BuildError(f"missing lock file: {LOCK_PATH}", EXIT_LOCK)
    data = load_json(LOCK_PATH)
    if "dependencies" not in data:
        raise BuildError("lock file missing 'dependencies'", EXIT_LOCK)
    return data


def load_version() -> Dict[str, Any]:
    return load_json(VERSION_PATH)


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def detect_os() -> str:
    sysname = platform.system().lower()
    if sysname.startswith("win"):
        return "windows"
    if sysname == "darwin":
        return "macos"
    return sysname


def detect_arch() -> str:
    machine = platform.machine().lower()
    if machine in ("amd64", "x86_64", "x64"):
        return "x86_64"
    if machine in ("arm64", "aarch64"):
        return "arm64"
    raise BuildError(f"unsupported CPU architecture: {platform.machine()}", EXIT_ARCH)


def ensure_https(url: str) -> None:
    if not url.startswith("https://"):
        raise BuildError(f"refusing non-HTTPS download: {url}", EXIT_DOWNLOAD)
    blocked = ("nightly", "mirror", "ghproxy", "gitmirror")
    lowered = url.lower()
    if "wezterm-windows-nightly" in lowered or "/nightly/" in lowered:
        raise BuildError(f"refusing nightly asset: {url}", EXIT_DOWNLOAD)
    for token in ("arm64", "aarch64"):
        if detect_os() == "windows" and token in lowered and "windows" in lowered:
            raise BuildError(f"refusing Windows ARM asset for this x64 build: {url}", EXIT_ARCH)


def download(url: str, dest: Path, expected_sha256: str, offline: bool = False) -> Path:
    ensure_https(url)
    dest.parent.mkdir(parents=True, exist_ok=True)
    if dest.exists():
        actual = sha256_file(dest)
        if actual == expected_sha256.lower():
            log(f"cache hit {dest.name}")
            return dest
        if offline:
            raise BuildError(
                f"offline cache hash mismatch for {dest.name}: {actual} != {expected_sha256}",
                EXIT_LOCK,
            )
        log(f"cache stale {dest.name}, re-downloading")
        dest.unlink()
    if offline:
        raise BuildError(f"offline mode missing cached file: {dest}", EXIT_DOWNLOAD)

    tmp = dest.with_suffix(dest.suffix + ".partial")
    if tmp.exists():
        tmp.unlink()
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    ctx = ssl.create_default_context()
    try:
        with urllib.request.urlopen(req, context=ctx, timeout=300) as resp, tmp.open("wb") as out:
            shutil.copyfileobj(resp, out, length=1024 * 256)
    except (urllib.error.URLError, TimeoutError, OSError) as exc:
        if tmp.exists():
            tmp.unlink()
        raise BuildError(f"download failed for {url}: {exc}", EXIT_DOWNLOAD) from exc

    actual = sha256_file(tmp)
    if actual != expected_sha256.lower():
        tmp.unlink()
        raise BuildError(
            f"SHA256 mismatch for {dest.name}: got {actual}, expected {expected_sha256}",
            EXIT_LOCK,
        )
    tmp.replace(dest)
    log(f"downloaded {dest.name}")
    return dest


def _is_within(base: Path, target: Path) -> bool:
    try:
        target.resolve().relative_to(base.resolve())
        return True
    except ValueError:
        return False


def safe_extract_zip(archive: Path, dest: Path) -> None:
    dest.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(archive) as zf:
        for info in zf.infolist():
            name = info.filename.replace("\\", "/")
            if name.startswith("/") or name.startswith("../") or "/../" in f"/{name}/":
                raise BuildError(f"path traversal in zip: {name}", EXIT_EXTRACT)
            target = dest / name
            if not _is_within(dest, target.parent if name.endswith("/") else target):
                raise BuildError(f"path escape in zip: {name}", EXIT_EXTRACT)
            if info.is_dir() or name.endswith("/"):
                target.mkdir(parents=True, exist_ok=True)
                continue
            target.parent.mkdir(parents=True, exist_ok=True)
            with zf.open(info) as src, target.open("wb") as out:
                shutil.copyfileobj(src, out)
            mode = info.external_attr >> 16
            if mode:
                try:
                    os.chmod(target, mode)
                except OSError:
                    pass


def safe_extract_tar(archive: Path, dest: Path) -> None:
    dest.mkdir(parents=True, exist_ok=True)
    with tarfile.open(archive) as tf:
        for member in tf.getmembers():
            name = member.name.replace("\\", "/")
            if name.startswith("/") or name.startswith("../") or "/../" in f"/{name}/":
                raise BuildError(f"path traversal in tar: {name}", EXIT_EXTRACT)
            target = dest / name
            if not _is_within(dest, target):
                raise BuildError(f"path escape in tar: {name}", EXIT_EXTRACT)
            if member.issym() or member.islnk():
                link_target = (target.parent / member.linkname).resolve()
                if not _is_within(dest, link_target):
                    raise BuildError(f"symlink escape in tar: {name} -> {member.linkname}", EXIT_EXTRACT)
        tf.extractall(dest)


def rmtree(path: Path) -> None:
    if path.exists():
        shutil.rmtree(path)


def copytree(src: Path, dst: Path) -> None:
    if dst.exists():
        shutil.rmtree(dst)
    shutil.copytree(src, dst)


def copy_file(src: Path, dst: Path) -> None:
    dst.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(src, dst)


def find_single(root: Path, name: str) -> Path:
    matches = list(root.rglob(name))
    files = [p for p in matches if p.is_file()]
    if len(files) != 1:
        raise BuildError(f"expected one {name} under {root}, found {len(files)}", EXIT_VERIFY)
    return files[0]


def git_commit() -> str:
    try:
        out = subprocess.check_output(
            ["git", "rev-parse", "HEAD"],
            cwd=str(ROOT),
            stderr=subprocess.DEVNULL,
            text=True,
        )
        return out.strip()
    except (subprocess.CalledProcessError, FileNotFoundError):
        return "unknown"


def write_manifest(path: Path, payload: Dict[str, Any]) -> None:
    dump_json(path, payload)


def hash_tree(root: Path) -> Dict[str, str]:
    result = {}
    for file in sorted(p for p in root.rglob("*") if p.is_file()):
        rel = file.relative_to(root).as_posix()
        result[rel] = sha256_file(file)
    return result


def write_sha256sums(files: Iterable[Path], dest: Path) -> None:
    lines = []
    for file in files:
        lines.append(f"{sha256_file(file)}  {file.name}")
    dest.write_text("\n".join(lines) + "\n", encoding="utf-8")


def run(cmd: List[str], cwd: Optional[Path] = None, env: Optional[Dict[str, str]] = None, check: bool = True) -> subprocess.CompletedProcess:
    log("+ " + " ".join(cmd))
    return subprocess.run(cmd, cwd=str(cwd) if cwd else None, env=env, check=check, text=True, capture_output=False)


def utc_now() -> str:
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
