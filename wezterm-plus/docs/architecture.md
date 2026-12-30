# Architecture

WezTerm Plus is a packaging distribution.

1. CI or a local build reads the lock file and downloads official binaries.
2. Artifacts are extracted into an isolated staging directory.
3. Distribution config, launcher, licenses, and `manifest.json` are copied in.
4. Platform packages are produced: Windows EXE/ZIP, macOS APP/DMG.
5. The installed launcher creates missing user directories and starts the bundled WezTerm with `--config-file`.

Runtime never updates itself. The only download on a user's machine is the one-time fetch of missing Git or Clink on Windows, described below.

## Windows process model

`WezTermPlus.exe` -> `wezterm-gui.exe --config-file ...` -> `cmd.exe /d /k <abs>\clink\clink_x64.exe inject --quiet`

The installer registers an Explorer context menu entry under `Software\Classes` (`Directory`, `Directory\Background`, `Drive`) that runs `WezTermPlus.exe --cwd <dir>`. The launcher forwards an existing directory to `wezterm-gui start --cwd` and otherwise starts in the home directory.

The launcher restores default Ctrl+C handling before starting WezTerm. Detached parents can inherit an ignore-Ctrl+C attribute, and ConPTY children keep it, which would make `ping` and Node ignore interrupt.

### Installed Git and Clink, and on-demand download

`launcher/windows/ToolDetection.cs` looks for Git 2.23+ and Clink 1.9.5+ in PATH, the registry, CMD AutoRun, and the default Git for Windows, Clink, Scoop, Chocolatey, and Cmder (`CMDER_ROOT`) locations. Copies that belong to a WezTerm Plus tree are ignored. Cygwin Git is ignored.

Neither Windows package contains Git or Clink. The build compiles the pinned URLs and SHA256 values from `dependencies.lock.json` into the launcher and the installer.

The installer runs `WezTermPlus.exe --detect-tools` and decides each tool separately. A missing tool is downloaded from its official release and verified before any file is installed; a failed download can be retried or cancels setup. The verified package is unpacked into `<app>\git` or `<app>\clink`, and the decision is recorded in `<app>\tools.ini`. Reinstalling reuses a copy that matches the pinned hash. `setup.exe /DOWNLOADALL` downloads both even when installed copies exist.

The launcher follows `tools.ini`. When a tool is unavailable at launch, as on the first portable start or after a reused tool was uninstalled, it asks before downloading. Declining Clink stops startup. Declining Git starts without it and is remembered in `skip-git-download` in the user data directory. If `<app>` is read-only, downloads go to `<user data>\tools`. `--use-private` or `WEZTERM_PLUS_USE_PRIVATE=1` ignores installed copies.

`WEZTERM_PLUS_DOWNLOAD_MIRROR` can name an HTTPS base URL that serves the same file names. The pinned SHA256 is still enforced.

A reused Clink still runs with the WezTerm Plus profile, settings, prompt, and completions. `default_settings` and `default_inputrc` shipped in that Clink's own directory also apply. The distribution templates carry the same enhanced defaults for the downloaded Clink.

`/d` disables CMD AutoRun. PATH, `CLINK_PROFILE`, `CLINK_SETTINGS`, `CLINK_PATH`, and `CLINK_CUSTOMPROMPT` are set only for this process tree. `CLINK_SETTINGS` is the profile directory; Clink appends `clink_settings`. Readline bindings are copied to `profile\.inputrc` and refreshed on upgrade while unmodified. Right and End insert the Clink inline suggestion; they do not execute it.

Clink 1.9.38 cannot load `clink_dll_x64.dll` from a non-ASCII install path. When the install or portable directory contains non-ASCII characters, the launcher copies Clink into an ASCII runtime directory under the user data or LocalAppData tree and points the shell at that copy. Completions use an 8.3 short path or the same runtime copy when needed.

## macOS process model

`WezTermPlus.app` launcher sets `ZDOTDIR` and optional bundled Git paths, then starts the nested official `WezTerm.app` binary with `--config-file`.

The official signed WezTerm binaries are not modified.

## Git prompt

Both prompts read repository metadata locally. Windows uses `git.getbranch(..., true)` and shows a detached HEAD as its short hash. Only when a repository exists and that read fails, as with reftable, does it run `git branch --show-current` in the background. macOS walks parents and reads `.git/HEAD`. Non-repo directories show the path only.
