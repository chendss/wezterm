# Fast Git branch prompt for WezTerm Plus.
# Normal path: walk parents and read .git/HEAD. No git subprocess.

_wtp_sanitize() {
  local s=$1
  s=${s//$'\e'/?}
  s=${s//$'\n'/?}
  s=${s//$'\r'/?}
  s=${s//\%/%%}
  print -r -- "$s"
}

_wtp_find_git() {
  local dir=$PWD
  _wtp_gitdir=""
  _wtp_worktree=""
  while true; do
    if [[ -e $dir/.git ]]; then
      _wtp_worktree=$dir
      if [[ -f $dir/.git ]]; then
        local line gitdir
        IFS= read -r line < "$dir/.git" || return 1
        gitdir=${line#gitdir: }
        gitdir=${gitdir%%$'\r'}
        if [[ $gitdir != /* ]]; then
          gitdir=$dir/$gitdir
        fi
        _wtp_gitdir=$gitdir
      else
        _wtp_gitdir=$dir/.git
      fi
      return 0
    fi
    [[ $dir == / ]] && return 1
    dir=${dir:h}
  done
}

_wtp_read_head() {
  local gitdir=$1
  local head=""
  _wtp_branch=""
  _wtp_detached=0
  [[ -r $gitdir/HEAD ]] || return 1
  IFS= read -r head < "$gitdir/HEAD" || return 1
  head=${head%%$'\r'}
  if [[ $head == ref:\ * ]]; then
    local ref=${head#ref: }
    _wtp_branch=${ref#refs/heads/}
    return 0
  fi
  if [[ $head =~ ^[0-9a-fA-F]{7,}$ ]]; then
    _wtp_branch=${head[1,7]}
    _wtp_detached=1
    return 0
  fi
  return 1
}

_wtp_git_branch() {
  _wtp_branch=""
  _wtp_detached=0
  if [[ -n ${GIT_DIR:-} ]]; then
    local gd=$GIT_DIR
    [[ $gd != /* ]] && gd=$PWD/$gd
    _wtp_read_head "$gd" && return 0
  fi
  if _wtp_find_git; then
    _wtp_read_head "$_wtp_gitdir" && return 0
  fi
  # reftable or unreadable HEAD: async fallback, never block typing
  if (( $+commands[git] )); then
    _wtp_async_git_branch
  fi
  return 1
}

_wtp_async_git_branch() {
  local cwd=$PWD
  if [[ $_wtp_async_cwd == $cwd && -n $_wtp_async_branch ]]; then
    _wtp_branch=$_wtp_async_branch
    _wtp_detached=${_wtp_async_detached:-0}
    return 0
  fi
  (
    local b d=0
    b=$(git -C "$cwd" symbolic-ref --quiet --short HEAD 2>/dev/null) || {
      b=$(git -C "$cwd" rev-parse --short HEAD 2>/dev/null) || exit 0
      d=1
    }
    print -r -- "$cwd"$'\t'"$b"$'\t'"$d"
  ) |&
  _wtp_async_fd=$!
}

_wtp_async_ready() {
  [[ -n ${_wtp_async_fd:-} ]] || return 0
  local line cwd b d
  if read -t 0 -u $_wtp_async_fd line 2>/dev/null; then
    cwd=${line%%$'\t'*}
    line=${line#*$'\t'}
    b=${line%%$'\t'*}
    d=${line#*$'\t'}
    if [[ $cwd == $PWD ]]; then
      _wtp_async_cwd=$cwd
      _wtp_async_branch=$b
      _wtp_async_detached=$d
      zle && zle reset-prompt
    fi
    _wtp_async_fd=""
  fi
}

_wtp_refresh_status_async() {
  [[ ${WEZTERM_PLUS_GIT_STATUS:-0} == 1 ]] || return 0
  (( $+commands[git] )) || return 0
  local cwd=$PWD
  (
    if git -C "$cwd" --no-optional-locks status --porcelain=v1 -uno 2>/dev/null | grep -vq '^##'; then
      print -r -- "$cwd"$'\t1'
    else
      print -r -- "$cwd"$'\t0'
    fi
  ) |&
  _wtp_status_fd=$!
}

_wtp_status_ready() {
  [[ -n ${_wtp_status_fd:-} ]] || return 0
  local line cwd dirty
  if read -t 0 -u $_wtp_status_fd line 2>/dev/null; then
    cwd=${line%%$'\t'*}
    dirty=${line#*$'\t'}
    if [[ $cwd == $PWD ]]; then
      _wtp_status_cwd=$cwd
      _wtp_status_dirty=$dirty
      zle && zle reset-prompt
    fi
    _wtp_status_fd=""
  fi
}

_wtp_precmd() {
  local cwd_display=${(%):-%~}
  local osc7_path=${PWD// /%20}
  print -n "\e]7;file://${HOST}${osc7_path}\e\\"
  _wtp_async_ready
  _wtp_status_ready
  _wtp_refresh_status_async
  local branch_part=""
  if _wtp_git_branch && [[ -n $_wtp_branch ]]; then
    local label=$(_wtp_sanitize "$_wtp_branch")
    if (( _wtp_detached )); then
      label="detached:$label"
    fi
    if [[ ${WEZTERM_PLUS_GIT_STATUS:-0} == 1 && ${_wtp_status_dirty:-0} == 1 && ${_wtp_status_cwd:-} == $PWD ]]; then
      label="$label *"
    fi
    branch_part=" (%F{#a6e3a1}${label}%f)"
  elif [[ -n ${_wtp_async_branch:-} && ${_wtp_async_cwd:-} == $PWD ]]; then
    branch_part=" (%F{#a6e3a1}$(_wtp_sanitize "$_wtp_async_branch")%f)"
  else
    _wtp_async_cwd=""
    _wtp_async_branch=""
  fi
  PROMPT="%F{#89b4fa}${cwd_display}%f${branch_part}"$'\n'"%F{#cba6f7}λ%f "
}

autoload -Uz add-zsh-hook
add-zsh-hook precmd _wtp_precmd
