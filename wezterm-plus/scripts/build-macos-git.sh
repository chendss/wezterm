#!/usr/bin/env bash
# Build a relocatable Git CLI from official source. Does not build WezTerm.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CACHE="${CACHE_DIR:-$ROOT/cache/downloads}"
PREFIX="${1:-$ROOT/build/macos/git-prefix}"
ARCH="$(uname -m)"
LOCK="$ROOT/dependencies.lock.json"

if [[ "$ARCH" != "arm64" && "$ARCH" != "x86_64" ]]; then
  echo "unsupported macOS architecture: $ARCH" >&2
  exit 4
fi

python3 - "$LOCK" "$CACHE" <<'PY'
import json, sys, hashlib
from pathlib import Path
lock = json.loads(Path(sys.argv[1]).read_text())
cache = Path(sys.argv[2])
dep = next(d for d in lock["dependencies"] if d["name"] == "git-source")
archive = cache / dep["filename"]
h = hashlib.sha256(archive.read_bytes()).hexdigest()
if h != dep["sha256"]:
    raise SystemExit(f"git source hash mismatch: {h}")
print(archive)
PY

ARCHIVE="$CACHE/$(python3 -c "import json; print(next(d['filename'] for d in json.load(open('$LOCK'))['dependencies'] if d['name']=='git-source'))")"
WORKDIR="$ROOT/build/macos/git-src"
rm -rf "$WORKDIR" "$PREFIX"
mkdir -p "$WORKDIR" "$PREFIX"
tar -xJf "$ARCHIVE" -C "$WORKDIR"
SRC="$(find "$WORKDIR" -maxdepth 1 -type d -name 'git-*' | head -n 1)"
if [[ -z "$SRC" ]]; then
  echo "git source extract failed" >&2
  exit 5
fi

# Relocatable, no GUI, no gettext. HTTPS uses the Apple CommonCrypto/curl stack
# provided by the macOS SDK; runtime still needs the matching Git helpers.
make -C "$SRC" -j"$(sysctl -n hw.ncpu)" \
  prefix="$PREFIX" \
  CFLAGS="-arch ${ARCH} -O2" \
  NO_TCLTK=Yes \
  NO_GETTEXT=Yes \
  NO_INSTALL_HARDLINKS=Yes \
  NEEDS_CRYPTO_WITH_SSL=Yes \
  all

make -C "$SRC" \
  prefix="$PREFIX" \
  NO_TCLTK=Yes \
  NO_GETTEXT=Yes \
  NO_INSTALL_HARDLINKS=Yes \
  install

if [[ ! -x "$PREFIX/bin/git" ]]; then
  echo "relocatable git build did not produce bin/git" >&2
  exit 7
fi

echo "installed relocatable git to $PREFIX"
"$PREFIX/bin/git" --version
"$PREFIX/bin/git" --exec-path
