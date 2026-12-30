# WezTerm Plus Zsh config. Loaded because ZDOTDIR points at the distribution
# profile directory. This file never sources ~/.zshrc or Oh My Zsh.

emulate -L zsh
setopt NO_GLOBAL_RCS

# History
HISTFILE="${ZDOTDIR:-$HOME}/.zsh_history"
HISTSIZE=20000
SAVEHIST=20000
setopt APPEND_HISTORY
setopt INC_APPEND_HISTORY
setopt HIST_IGNORE_DUPS
setopt HIST_IGNORE_SPACE
setopt HIST_REDUCE_BLANKS
setopt SHARE_HISTORY
setopt EXTENDED_HISTORY

# Completion with a persistent dump. Do not skip the security check.
autoload -Uz compinit
_wtp_zcompdump="${ZDOTDIR:-$HOME}/.zcompdump"
if [[ -f $_wtp_zcompdump ]]; then
  compinit -d "$_wtp_zcompdump"
else
  compinit -d "$_wtp_zcompdump"
fi
unset _wtp_zcompdump

zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}'
zstyle ':completion:*' menu select
zstyle ':completion:*' group-name ''

# Common developer PATH entries, without running brew/git/network commands.
_wtp_prepend_path() {
  [[ -d $1 ]] || return 0
  case ":$PATH:" in
    *":$1:"*) ;;
    *) PATH="$1:$PATH" ;;
  esac
}
_wtp_prepend_path "$HOME/.volta/bin"
_wtp_prepend_path "$HOME/.cargo/bin"
_wtp_prepend_path "$HOME/.local/bin"
_wtp_prepend_path "$HOME/bin"
_wtp_prepend_path "/opt/homebrew/bin"
_wtp_prepend_path "/usr/local/bin"
if [[ -n ${PNPM_HOME:-} ]]; then
  _wtp_prepend_path "$PNPM_HOME"
fi
export PATH
unfunction _wtp_prepend_path

# Prompt + OSC 7 cwd reporting
if [[ -r ${WEZTERM_PLUS_FAST_GIT:-} ]]; then
  source "$WEZTERM_PLUS_FAST_GIT"
elif [[ -r ${0:A:h}/fast-git.zsh ]]; then
  source "${0:A:h}/fast-git.zsh"
fi

# Autosuggestions
if [[ -r ${WEZTERM_PLUS_AUTOSUGGEST:-} ]]; then
  source "$WEZTERM_PLUS_AUTOSUGGEST"
  ZSH_AUTOSUGGEST_STRATEGY=(history completion)
  ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg=#6c7086'
  ZSH_AUTOSUGGEST_USE_ASYNC=1
  ZSH_AUTOSUGGEST_MANUAL_REBIND=1
  bindkey '^[[C' forward-char
  bindkey '^[OC' forward-char
  bindkey '^[[F' end-of-line
  bindkey '^[[4~' end-of-line
fi

# User extensions must load before syntax highlighting.
if [[ -r ${ZDOTDIR:-$HOME}/local.zsh ]]; then
  source "${ZDOTDIR:-$HOME}/local.zsh"
fi

# Syntax highlighting last, after widgets exist.
if [[ -r ${WEZTERM_PLUS_SYNTAX:-} ]]; then
  source "$WEZTERM_PLUS_SYNTAX"
fi
