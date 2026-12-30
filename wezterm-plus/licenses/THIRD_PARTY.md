# Third-party components

WezTerm Plus is an unofficial distribution. It does not modify WezTerm, Clink, Git, or the listed plugins.

| Component | Version | License | Source |
|---|---|---|---|
| WezTerm | 20240203-110809-5046fc22 | MIT | https://github.com/wezterm/wezterm |
| Clink | 1.9.38 | GPL-3.0 | https://github.com/chrisant996/clink |
| clink-completions | f8fc3d5c44da2d51ebd50e17607e3aff3a73b458 | MIT | https://github.com/vladimir-kotikov/clink-completions |
| Git for Windows PortableGit | 2.56.1.windows.2 | GPL-2.0 | https://github.com/git-for-windows/git |
| Git (macOS relocatable build) | 2.98.0 | GPL-2.0 | https://www.kernel.org/pub/software/scm/git/ |
| zsh-autosuggestions | v0.7.1 | MIT | https://github.com/zsh-users/zsh-autosuggestions |
| zsh-syntax-highlighting | 0.8.0 | BSD-3-Clause | https://github.com/zsh-users/zsh-syntax-highlighting |
| JetBrains Mono | bundled with WezTerm | OFL-1.1 | shipped inside the official WezTerm package |

## Corresponding source

On Windows, GPL components are downloaded on demand from their upstream releases. On macOS, Git is redistributed as a binary built from the locked official source tarball. Corresponding source is available from the URLs above and from `dependencies.lock.json`.

This file is a packaging checklist, not a substitute for license review.
