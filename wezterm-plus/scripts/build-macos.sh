#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OFFLINE=0
SKIP_GIT=0
OUT_DIR="$ROOT/dist"
VERSION_ONLY=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --offline) OFFLINE=1 ;;
    --without-bundled-git) SKIP_GIT=1 ;;
    --out-dir) OUT_DIR="$2"; shift ;;
    --version) VERSION_ONLY=1 ;;
    *) echo "unknown argument: $1" >&2; exit 1 ;;
  esac
  shift
done

if [[ "$VERSION_ONLY" == "1" ]]; then
  cat "$ROOT/version.json"
  exit 0
fi

ARCH="$(uname -m)"
echo "macOS runner arch: $ARCH"
if [[ "$ARCH" != "arm64" && "$ARCH" != "x86_64" ]]; then
  echo "unsupported architecture: $ARCH" >&2
  exit 4
fi

PYTHON="${PYTHON:-python3}"
RESOLVE=("$PYTHON" "$ROOT/scripts/resolve-dependencies.py" --os macos --arch "$ARCH")
if [[ "$OFFLINE" == "1" ]]; then
  RESOLVE+=(--offline)
fi
"${RESOLVE[@]}"

CACHE="$ROOT/cache/downloads"
BUILD="$ROOT/build/macos"
APP="$BUILD/WezTermPlus.app"
rm -rf "$BUILD"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$OUT_DIR"

LOCK="$ROOT/dependencies.lock.json"
WEZ_FILE="$("$PYTHON" -c "import json; print(next(d['filename'] for d in json.load(open('$LOCK'))['dependencies'] if d['name']=='wezterm-macos'))")"
AUTO_FILE="$("$PYTHON" -c "import json; print(next(d['filename'] for d in json.load(open('$LOCK'))['dependencies'] if d['name']=='zsh-autosuggestions'))")"
SYN_FILE="$("$PYTHON" -c "import json; print(next(d['filename'] for d in json.load(open('$LOCK'))['dependencies'] if d['name']=='zsh-syntax-highlighting'))")"

"$PYTHON" - <<PY
import sys
from pathlib import Path
sys.path.insert(0, r"$ROOT/scripts")
from wtp_lib import safe_extract_zip, safe_extract_tar, rmtree, copytree
from pathlib import Path
cache = Path(r"$CACHE")
build = Path(r"$BUILD")
rmtree(build / "wezterm-extract")
safe_extract_zip(cache / r"$WEZ_FILE", build / "wezterm-extract")
apps = list((build / "wezterm-extract").rglob("WezTerm.app"))
if len(apps) != 1:
    raise SystemExit(f"expected one WezTerm.app, found {len(apps)}")
copytree(apps[0], Path(r"$APP") / "Contents" / "Resources" / "WezTerm.app")

rmtree(build / "auto-extract")
safe_extract_tar(cache / r"$AUTO_FILE", build / "auto-extract")
auto = next((build / "auto-extract").iterdir())
copytree(auto, Path(r"$APP") / "Contents" / "Resources" / "plugins" / "zsh-autosuggestions")

rmtree(build / "syn-extract")
safe_extract_tar(cache / r"$SYN_FILE", build / "syn-extract")
syn = next((build / "syn-extract").iterdir())
copytree(syn, Path(r"$APP") / "Contents" / "Resources" / "plugins" / "zsh-syntax-highlighting")
PY

cp -R "$ROOT/config" "$APP/Contents/Resources/config"
mkdir -p "$APP/Contents/Resources/licenses"
cp -R "$ROOT/licenses/." "$APP/Contents/Resources/licenses/"
cp "$ROOT/LICENSE" "$APP/Contents/Resources/licenses/WezTermPlus-LICENSE.txt"
cp "$ROOT/launcher/macos/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/launcher/macos/WezTermPlus" "$APP/Contents/MacOS/WezTermPlus"
chmod +x "$APP/Contents/MacOS/WezTermPlus"

BUNDLED_GIT=0
if [[ "$SKIP_GIT" != "1" ]]; then
  bash "$ROOT/scripts/build-macos-git.sh" "$APP/Contents/Resources/git"
  BUNDLED_GIT=1
fi

VERSION="$("$PYTHON" -c "import json; print(json.load(open('$ROOT/version.json'))['version'])")"
COMMIT="$(git -C "$ROOT" rev-parse HEAD 2>/dev/null || echo unknown)"
"$PYTHON" - <<PY
import json, time
from pathlib import Path
app = Path(r"$APP")
payload = {
  "name": "WezTerm Plus",
  "version": "$VERSION",
  "platform": "macos",
  "arch": "$ARCH",
  "git_commit": "$COMMIT",
  "bundled_git": bool($BUNDLED_GIT),
  "built_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
}
(app / "Contents" / "Resources" / "manifest.json").write_text(json.dumps(payload, indent=2) + "\n")
PY

# Architecture assertion for nested Mach-O files.
file "$APP/Contents/Resources/WezTerm.app/Contents/MacOS/wezterm" || true
if command -v lipo >/dev/null; then
  lipo -info "$APP/Contents/Resources/WezTerm.app/Contents/MacOS/wezterm" || true
fi

DMG_ARCH="$ARCH"
if [[ "$ARCH" == "x86_64" ]]; then DMG_ARCH="x64"; fi
DMG="$OUT_DIR/WezTermPlus-v${VERSION}-macos-${DMG_ARCH}.dmg"
bash "$ROOT/installer/macos/create-dmg.sh" "$APP" "$DMG"
ZIP="$OUT_DIR/WezTermPlus-v${VERSION}-macos-${DMG_ARCH}.zip"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"

shasum -a 256 "$DMG" "$ZIP" | awk '{print tolower($1) "  " $2}' | sed "s|$OUT_DIR/||" > "$OUT_DIR/SHA256SUMS-macos-${DMG_ARCH}.txt"
echo "macOS build complete: $DMG"
if [[ "$BUNDLED_GIT" != "1" ]]; then
  echo "WARNING: bundled Git was skipped. This is a dependency build, not a complete offline P0 release." >&2
fi
