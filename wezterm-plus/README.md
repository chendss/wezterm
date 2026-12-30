# WezTerm Plus

Unofficial cross-platform terminal distribution built on official WezTerm binaries.

This project does **not** fork, modify, or compile the WezTerm Rust core. It downloads official release artifacts, adds Clink/Zsh integration, and produces ready-to-use installers.

WezTerm Plus is not affiliated with Wez Furlong or the upstream WezTerm project.

## What users get

- Windows 10/11 x64: setup EXE and portable ZIP
- macOS: on hold. The scripts exist but are untested and are not part of automated builds or releases
- Catppuccin Mocha, JetBrains Mono, tabs, splits, and distribution-owned shell config
- Windows: CMD + Clink + clink-completions + PortableGit
- macOS: `/bin/zsh` + zsh-autosuggestions + zsh-syntax-highlighting + relocatable Git

End users do not need to install plugins, edit config files, or run init commands.

On Windows, an already installed Git (2.23+) or Clink (1.9.5+) is reused. A missing one is downloaded once from its official release and verified by SHA256, during setup or, for the portable ZIP, after confirmation on first start. Machines that already have both need no network access. See `docs/architecture.md`.

The Windows installer adds an "Open in WezTerm Plus" entry to the Explorer context menu for folders, folder backgrounds, and drives. On Windows 11 it is under "Show more options". The entry can be unchecked during setup and is removed on uninstall. The portable ZIP does not add it; `WezTermPlus.exe --cwd <dir>` opens a given directory.

## Build

Python 3 is required for the shared dependency/resolver scripts. The produced installer does not require Python.

### Windows x64

```powershell
powershell -File scripts/build-windows.ps1
```

Optional flags: `-Offline`, `-SkipInstaller`, `-RequireInstaller`, `-OutDir dist`, `-Version`.

Inno Setup is required only to produce the setup EXE. The portable ZIP can be built without it.

On GitHub, pushing a change builds the Windows packages and a `v*` tag publishes a release. See `docs/release.md`.

### macOS (on hold)

```bash
bash scripts/build-macos.sh
```

`--offline` uses the verified cache. `--without-bundled-git` produces a dependency build and must not be labeled as a complete offline P0 release.

## Layout after install

Windows user data: `%LOCALAPPDATA%\WezTermPlus\`  
Windows portable data: `<portable-dir>\data\`  
macOS user data: `~/Library/Application Support/WezTermPlus/`

The launcher always passes `--config-file` to the bundled WezTerm so an existing `~/.wezterm.lua` is left untouched.

## Configuration override

Copy `config/user-override.example.lua` to the user data directory as `wezterm.lua`.

Windows Shell settings live in the Clink profile. macOS extensions go in `zdotdir/local.zsh`.

## Versioning and rollback

- Distribution version: `version.json`
- Upstream versions and hashes: `dependencies.lock.json`
- Rebuild a historical version by checking out that git commit and running the same build script
- Users roll back by reinstalling the previous setup EXE/DMG; user data is kept

## Current WezTerm pin

The latest tagged stable WezTerm release is `20240203-110809-5046fc22`. Nightly builds are rolling and are rejected by the resolver.

## Status

See `docs/test-report.md` for PASS / FAIL / NOT TESTED results. Desktop GUI, clean-VM, signing, and notarization items are recorded separately from static and local CLI tests.
