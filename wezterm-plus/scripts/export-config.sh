#!/usr/bin/env bash
set -euo pipefail
DEST="${1:-./wezterm-plus-config-$(date +%Y%m%d-%H%M%S)}"
INCLUDE_HISTORY="${INCLUDE_HISTORY:-0}"
USER_DATA="${HOME}/Library/Application Support/WezTermPlus"
if [[ ! -d "$USER_DATA" ]]; then
  echo "No WezTerm Plus user data found at $USER_DATA" >&2
  exit 1
fi
mkdir -p "$DEST"
[[ -f "$USER_DATA/wezterm.lua" ]] && cp "$USER_DATA/wezterm.lua" "$DEST/"
[[ -f "$USER_DATA/wezterm.lua.example" ]] && cp "$USER_DATA/wezterm.lua.example" "$DEST/"
if [[ -d "$USER_DATA/zdotdir" ]]; then
  mkdir -p "$DEST/zdotdir"
  [[ -f "$USER_DATA/zdotdir/local.zsh" ]] && cp "$USER_DATA/zdotdir/local.zsh" "$DEST/zdotdir/"
  if [[ "$INCLUDE_HISTORY" == "1" ]]; then
    echo "History export may contain secrets or command arguments. Review the files before sharing." >&2
    [[ -f "$USER_DATA/zdotdir/.zsh_history" ]] && cp "$USER_DATA/zdotdir/.zsh_history" "$DEST/zdotdir/"
  fi
fi
echo "Exported shared configuration to $DEST"
echo "Git identity, SSH keys, and credentials are not exported."
