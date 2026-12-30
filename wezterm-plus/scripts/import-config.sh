#!/usr/bin/env bash
set -euo pipefail
SRC="${1:?usage: import-config.sh <export-dir>}"
USER_DATA="${HOME}/Library/Application Support/WezTermPlus"
mkdir -p "$USER_DATA/zdotdir"
[[ -f "$SRC/wezterm.lua" ]] && cp "$SRC/wezterm.lua" "$USER_DATA/wezterm.lua"
[[ -f "$SRC/zdotdir/local.zsh" ]] && cp "$SRC/zdotdir/local.zsh" "$USER_DATA/zdotdir/local.zsh"
echo "Imported configuration into $USER_DATA"
echo "Existing command history was left unchanged unless you copied history files yourself."
