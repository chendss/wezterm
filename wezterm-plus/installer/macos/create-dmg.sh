#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 2 ]]; then
  echo "usage: create-dmg.sh <WezTermPlus.app> <output.dmg>" >&2
  exit 1
fi

APP="$1"
DMG="$2"
VOL="WezTerm Plus"
STAGE="$(mktemp -d "${TMPDIR:-/tmp}/weztermplus-dmg.XXXXXX")"
cleanup() { rm -rf "$STAGE"; }
trap cleanup EXIT

cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"

rm -f "$DMG"
hdiutil create -volname "$VOL" -srcfolder "$STAGE" -ov -format UDZO "$DMG"
echo "created $DMG"
