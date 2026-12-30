#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ZSHRC="$ROOT/config/macos/.zshrc"
PROMPT="$ROOT/config/macos/fast-git.zsh"

zsh -n "$ZSHRC"
zsh -n "$PROMPT"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
export ZDOTDIR="$TMP"
export WEZTERM_PLUS_FAST_GIT="$PROMPT"
# Plugins may be absent in source-only check; zshrc sources them only if present.
zsh -c 'source "$ZDOTDIR/.zshrc"' 2>/dev/null || {
  cp "$ZSHRC" "$TMP/.zshrc"
  zsh -c 'source "$ZDOTDIR/.zshrc"'
}
echo "zsh config syntax ok"
