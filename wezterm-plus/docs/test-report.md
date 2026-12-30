# WezTerm Plus test report

Date: 2026-12-30  
Distribution: WezTerm Plus 0.1.1 (unofficial)  
Host: Windows 10/11 x64, Git Bash, PowerShell 5.1, Python 3.14  
Pinned WezTerm: `20240203-110809-5046fc22`  
This report distinguishes static checks, local CLI tests, local desktop tests, and items that were not run.

No GitHub remote was created. Nothing was pushed or published. Signing keys were not used.

## Environment notes

- Official WezTerm is already installed at `C:\Program Files\WezTerm` and was left running.
- Git is already installed at `C:\Program Files\Git`. Plus now reuses it by default. Rows below that mention bundled Git or Clink were recorded before reuse and on-demand download were added, when the same pinned versions were packaged and bundled Git was always first on PATH.
- This is **not** a clean VM with no Git/Clink/Cmder.
- macOS hardware and GitHub Actions runners were not available in this session.

## Build artifacts

| File | Size | SHA256 |
|---|---|---|
| `dist/WezTermPlus-v0.1.1-windows-x64-portable.zip` | 68,831,455 bytes (65 MiB) | `e6b7d913cf84a1f6afb712b067eedd519fee61fa55d3c015c7c31bec0bd3606b` |
| `dist/WezTermPlus-v0.1.1-windows-x64-setup.exe` | 45,687,938 bytes (43 MiB) | `c457ccb5390cc3a24b9fa49600fc188fdd5f6a1bf08f2bf477503b4d9cf086a3` |

The setup EXE was about 140 MB when it contained Git and Clink.

Verified versions:

- `wezterm 20240203-110809-5046fc22` (packaged)
- Clink `1.9.38.b2497f` (on demand)
- `git version 2.56.1.windows.2` (on demand)

macOS DMG/ZIP: **NOT TESTED** (no macOS host).

## Automated tests

Command: `python scripts/run-tests.py`

Result: 35 tests, all passed after the latest Windows rebuild.

Covered:

- Git HEAD parser: branch, subdir, worktree, detached, sanitize, leave-repo
- Lockfile required fields, ARM Windows asset rejection
- Path traversal rejection, unicode/space path roundtrip
- Offline hash mismatch and HTTPS requirement
- PortableGit integration repo with spaces/Chinese
- Clink inject + `clink info` settings/scripts/`.inputrc`
- Every setting in the `clink_settings` template takes effect
- The launcher carries the official WezTerm icon
- `--cwd` parsing for folders, drive roots, and missing directories
- Git/Clink detection: installed, missing, broken, outdated Clink, Plus-owned copies, runtime selection and fallback
- On-demand download: verified install, failed or tampered download installs nothing, plain HTTP mirror refused
- Windows packages contain no Git or Clink
- `wezterm --config-file ... show-keys` for Ctrl+C callback, splits, close tab, right-click paste

## Installed Git and Clink reuse, and on-demand download

The Windows packages download missing Git and Clink on demand. This intentionally departs from the spec's offline-install requirement. These rows ran on earlier builds. Later builds changed only license notes, WezTerm defaults, the prompt, and Clink settings.

| Item | Result | Evidence |
|---|---|---|
| Setup reuses installed Git and Clink | PASS | setup log reused Git 2.52.0 and Clink 1.9.38; setup succeeded with an unreachable mirror and downloaded nothing |
| Runtime with reused tools | PASS | system Git and Clink selected; branch prompt and `git switch` completion worked |
| Failed download during setup | PASS | unreachable mirror: silent setup exited 1 and installed nothing |
| Missing tools | PASS (simulated) | with search locations emptied, setup downloaded both from GitHub and unpacked them into `app dir`; branch prompt and `git switch` completion worked |
| Reinstall | PASS | second setup run reused the downloaded copies with an unreachable mirror |
| `/DOWNLOADALL` | PASS | with system tools present, both were downloaded from a local mirror and used |
| Uninstall | PASS | downloaded copies and `tools.ini` removed; system Git and Clink untouched |
| Portable first start | PASS (simulated) | declining the prompt exited 1 and installed nothing; accepting showed progress, installed both from a local mirror, and started the GUI |
| Interactive wizard UI, declining only Git, read-only app dir fallback, Scoop/Chocolatey/Cmder detection, Clink 1.9.5-1.9.37 | NOT TESTED | only silent setup and Clink 1.9.38 were exercised |

## Synced Windows defaults and prompt

| Item | Result | Evidence |
|---|---|---|
| Config loads | PASS | `show-keys` reported no errors and listed the left-click clipboard binding |
| Prompt content | PASS | live GUI showed `C:\Users\Hank`, path only outside a repo, `(feat/x)` in a normal and a reftable repo, and the short hash for a detached HEAD |
| Prompt colors | PASS | `get-text --escapes` showed blue path, green branch with parentheses, purple `λ` |
| Current directory reporting | PASS | `wezterm cli list` reported the pane's current directory |
| Prompt template upgrade | PASS | an unmodified old copy was replaced; an edited copy was kept |
| Enhanced Clink defaults | PASS | with both system and downloaded Clink, input used color 214 and `type uniquen` + Tab completed `prefix_uniquename.txt` |
| Clink template upgrade | PASS | unmodified old `clink_settings` and `.inputrc` were replaced |
| Explorer context menu | PASS | silent setup with a separate AppId registered all three entries; invoking the shell verb opened a folder with spaces, Chinese, and `&`, and `E:\`. Unchecking on reinstall and uninstalling removed the entries |
| Clicking the entry in Explorer, admin-mode install | NOT TESTED | |
| Live left-drag copy, config hot reload, optional dirty status with the new config | NOT TESTED | |

## Windows desktop / package checks

These rows predate the synced defaults. The prompt then abbreviated the home directory as `~`.


| Item | Result | Evidence |
|---|---|---|
| Official WezTerm binary runs | PASS | `--version`, `ls-fonts`, `show-keys` |
| Lua config actually loads | PASS | `show-keys` shows `CTRL C -> EmitEvent`; invalid `copy_on_select` was removed because 20240203 rejects it |
| User override syntax error | PASS | logs error, defaults remain, app config still loads |
| JetBrains Mono + Chinese fallback | PASS | `ls-fonts --text "A中文"` used JetBrains Mono and Microsoft YaHei UI |
| Catppuccin / integrated buttons | PASS | desktop screenshot of the Plus window |
| Clink inject on ASCII path | PASS | `clink info` showed `injected : clink_dll_x64.dll` |
| Clink profile/settings/scripts | PASS | state `%LOCALAPPDATA%\WezTermPlus\profile`, settings file, `clink-completions`, `.inputrc (LOAD)` |
| Default Clink settings | PASS | `autosuggest.inline=True`, `clink.autoupdate=off`, `color.suggestion=#6C7086` |
| Git prompt | PASS | `E:\work\wezterm (main)` with path/branch/λ prompt |
| Tab completion | PASS | `git che` then Tab -> `git checkout`; `git checkout ` + Tab -> `git checkout main` |
| git switch Tab | PASS | `git switch fea` then Tab -> `git switch feat/demo` |
| Inline suggestion | PASS | gray `ckout` appeared after `git che`; history suggestion gray `ND_77` / `EY_55` |
| Right/End insert suggestion | PASS after fix | first `.inputrc` used `clink-accept-suggested-line` and Right/End executed the command. After switching to `clink-insert-suggested-line`, Right and End filled `echo WTP_SUGGEST_END_77` / `echo WTP_SUGGEST_ENDKEY_55` and left the command unexecuted |
| History persist | PASS | after restart, Up recalled `echo WTP_HISTORY_PERSIST_42`; `data\profile\clink_history` contained the command |
| Chinese input/echo | PASS | `echo 中文路径` |
| PortableGit | PASS | `git --version` -> 2.56.1.windows.2 |
| Ctrl+C at prompt | PASS | canceled the current line and returned to the prompt |
| Ctrl+C stops ping | PASS | `ping -t 127.0.0.1` printed statistics, `Control-C`, and returned to `λ` |
| Ctrl+C stops Node | PASS | Node `setInterval` loop printed `^C^C` and returned to the prompt |
| Vim Ctrl+C | PARTIAL | bundled Vim 9.2.1409 started by absolute path. Ctrl+C stayed in Vim and showed `输入 :qa 并按回车键来退出 Vim`. Bare `vim` is not on the Plus PATH because Git `usr\bin` is not prepended |
| SSH Ctrl+C | PASS | `ssh ... 10.255.255.1` stayed connecting; live Ctrl+C returned to `λ` |
| Ctrl+C copies a selection | PASS | selected `WTP_COPY_TOKEN_88`, Ctrl+C left the prompt unchanged, clipboard contained the token |
| Mouse selection copy | PASS | clipboard was set to `WTP_CLIPBOARD_BEFORE`, then a drag copied `λ echo WTP_COPY_TO` |
| Ctrl+V paste | PASS | pasted `WTP_PASTE_OK` at the prompt |
| Right-click paste | PASS | pasted `WTP_PASTE_OK` at the prompt |
| Ctrl+T new tab | PASS | live Ctrl+T created tab 2 |
| Ctrl+T inherits cwd | PASS | after `cd` to `repo space 中文`, new tab cwd was the same repo path |
| Portable copy on another disk | PASS | copied the portable tree to `D:\wtp-plus-portable`; launcher created `data\profile` and showed `~` / `λ` |
| Silent install to path with spaces + Chinese | PASS | Inno `/VERYSILENT /DIR=...Install Path 中文` |
| Clink on Chinese install path | PASS after fix | first launch failed (`Unable to get DLL version`); launcher now copies Clink to `%LOCALAPPDATA%\WezTermPlus\runtime\clink` and inject succeeded |
| Portable ZIP extract to Chinese/space path | PASS | `data\profile` created, Clink inject completed |
| Uninstall keeps user data | PASS | `unins*.exe /VERYSILENT`; marker file in `%LOCALAPPDATA%\WezTermPlus` remained |
| Config export | PASS | `scripts/export-config.ps1` exported `clink_settings` and `.inputrc`, no credentials |
| Offline resolve | PASS | `resolve-dependencies.py --offline` cache hits |
| Upstream check script | PASS | reported current stable WezTerm/Clink/Git-for-Windows tags; lockfile was not rewritten |
| Hash mismatch build | PASS | unit test, exit path via `BuildError` |

## Checklist from the spec (section 12.1)

| Requirement | Result |
|---|---|
| Windows clean user environment, no Cmder/Clink/Git, offline install | NOT MET by design. Without Git or Clink, setup needs network access once. A clean VM was NOT TESTED; missing tools were simulated. |
| macOS M1/M4 offline Git without Homebrew/Xcode CLT | NOT TESTED |
| macOS x64 / Universal x64 | NOT TESTED |
| Theme, font, Chinese path/input, window buttons, resize, 4K | PARTIAL. Theme/font/Chinese/input/buttons observed on a 3840x2160 display. Formal resize/DPI matrix NOT TESTED. |
| Ctrl+C interrupt vs copy, paste, selection copy, right click, tabs/splits | PARTIAL. Ping/Node/SSH interrupt, selection copy, paste, right-click paste, Ctrl+T, and splits verified. Vim received Ctrl+C but stayed open, which is Vim's own behavior. |
| Git Tab completion, branch completion, inline suggestion, syntax highlight | PARTIAL. Windows `git che`/`git switch` Tab, branch completion, inline suggestion, Right/End insert, and unknown-command highlighting verified. History search (Ctrl+R) NOT TESTED. macOS NOT TESTED. |
| Git prompt across repo states | PARTIAL. Live GUI prompt covered home, non-git `D:\wtp-nongit-plain`, spaced/Chinese repo, subdirectory, worktree, submodule, detached HEAD, and branch switch. The `plain dir` fixture sits under this Git checkout and therefore showed `(main)`. Unsafe repo and permission-error prompts NOT TESTED. |
| New tab/split inherit cwd; spaces/Chinese; other disk; portable move | PARTIAL. Split and live Ctrl+T inherited `repo space 中文`. Portable tree launched from `D:\wtp-plus-portable`. `wezterm cli spawn` still opened the new tab in `C:/Users/Hank`; that CLI path is not the GUI tab action. |
| Offline multi-tab, no extra download, no full git status scan | PARTIAL. Once Git and Clink are available, runtime does not download. Prompt uses `git.getbranch(..., true)`. Plus GUI TCP connections during a live session: `remote_count=0`. Packet-level capture NOT TESTED. |
| Coexist with old Cmder/Clink/Git/WezTerm; macOS `.zshrc` untouched | PARTIAL. Official WezTerm and system Git remained installed; Plus used `/d` and its own profile. Cmder coexistence and macOS `.zshrc` NOT TESTED. |
| Upgrade/reinstall keeps history and overrides; uninstall keeps unrelated data | PARTIAL. History survived a Plus restart. Uninstall kept `%LOCALAPPDATA%\WezTermPlus`. Upgrade/reinstall cycle NOT TESTED. |
| Lock hash error, download failure, unknown arch, GPU fallback | PARTIAL. Hash mismatch and HTTPS checks passed, and a failed on-demand download aborted setup. Unknown CPU arch path exists in scripts. GPU fallback is documented as user override `front_end = "OpenGL"`; driver-failure GUI path NOT TESTED. |
| Windows install/uninstall, ZIP migrate; Mac DMG Finder/Dock; signing | PARTIAL. Windows install/uninstall and ZIP extract passed. Packages are unsigned. macOS NOT TESTED. |
| Artifacts extract, SHA256, component versions/arch | PASS for Windows x64 artifacts built here. macOS NOT TESTED. |

## Performance (section 12)

NOT TESTED. No cold/hot start median or P95 numbers were recorded. No fabricated timings.

## Stages

### Stage A — PASS (local)

Independent `wezterm-plus/` tree, lockfile, Lua config, README, local staging.

### Stage B — PARTIAL

Windows P0 packaging works on this developer machine: Clink, completions, on-demand PortableGit, prompt, ZIP, Inno Setup, and the interactive Ctrl+C/tab/suggestion checks recorded above. Clean-VM, upgrade/reinstall, and performance numbers remain open.

### Stage C — NOT TESTED

macOS work is on hold. Its CI workflows run only by hand, and releases need only the Windows build.

macOS scripts, App wrapper, relocatable Git build, and DMG creator exist. They were not executed. This is **not** a complete offline macOS P0 release.

### Stage D — PARTIAL

Workflow files exist under `wezterm-plus/.github/workflows/` and additive wrappers under the repo root `.github/workflows/wezterm-plus-*.yml`. They have not run on GitHub. The active workflows pass actionlint, and the release build, tag check, and checksum steps ran locally. Release publishing was not authorized.

Needed later:

- Commit and push to `chendss/wezterm`
- Actions enabled
- Optional Authenticode / Apple Developer ID / notary secrets

### Stage E — PARTIAL

This report records local results. Unverified items stay NOT TESTED.

## Known issues and limits

1. Clink 1.9.38 cannot load its DLL from a non-ASCII directory. The Windows launcher copies Clink into an ASCII runtime directory when needed.
2. WezTerm 20240203 has no `copy_on_select` config field. Selection copy uses a mouse binding.
3. Windows packages are unsigned; SmartScreen may warn. Users should not disable OS security features.
4. `wezterm cli` on this host attached to the already-running official WezTerm GUI, not Plus. Plus itself does not need the CLI for normal use.
5. P1 dirty Git status is implemented behind `WEZTERM_PLUS_GIT_STATUS=1` and was not GUI-tested.
6. On Windows, GPL components are downloaded from upstream. Source URLs are listed in `licenses/SOURCE_OFFER.md`; this is a packaging checklist, not a license review.
7. Windows live Ctrl letter events must match both `C` and mapped `c`. Binding only `key='C'` left Ctrl+C/Ctrl+T on the default path in this WezTerm 20240203 GUI.
8. `window:get_selection_text_for_pane` is async. Wrapping it in `pcall` made every selection look empty, so Ctrl+C never copied.
9. The Ctrl+C, tab, and suggestion checks used the portable tree. Setup was run again later for the reuse and download checks and then uninstalled.
10. Right/End were originally bound to `clink-accept-suggested-line`, which executes the suggested command. The distribution now uses `clink-insert-suggested-line`. The launcher copies `.inputrc` only when the profile file is missing, so an already-created profile keeps the old bindings until that file is replaced.
11. Bare `vim` is not on the Plus PATH. PortableGit includes `git\usr\bin\vim.exe`, and system Git's Vim is also outside the prepended `git\cmd` path.
12. On-demand downloads depend on the pinned GitHub release assets staying available and reachable. `WEZTERM_PLUS_DOWNLOAD_MIRROR` can point to another HTTPS host.

## What a user can run now

Windows build:

```powershell
powershell -File wezterm-plus/scripts/build-windows.ps1
```

Local artifacts from this session:

- `wezterm-plus/dist/WezTermPlus-v0.1.1-windows-x64-setup.exe`
- `wezterm-plus/dist/WezTermPlus-v0.1.1-windows-x64-portable.zip`
