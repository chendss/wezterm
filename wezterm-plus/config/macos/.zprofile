# WezTerm Plus login profile. Keep this short; interactive setup lives in .zshrc.
# Do not source ~/.zprofile or ~/.zshrc.

if [[ -r ${ZDOTDIR:-}/local.zprofile ]]; then
  source "${ZDOTDIR}/local.zprofile"
fi
