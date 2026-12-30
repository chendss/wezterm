# Configuration

Load order:

1. Built-in defaults in `config/common.lua`
2. Platform defaults in `config/windows.lua` or `config/macos.lua`
3. User override `wezterm.lua` in the user data directory

If the user override has a syntax error, WezTerm Plus logs the error and continues with defaults.

On Windows, releasing the left mouse button copies the selection to the clipboard through `CompleteSelectionOrOpenLinkAtMouseCursor`. On macOS the default `CompleteSelection` binding does this. `copy_on_select` is not a valid field in that release and must not be set.

Ctrl+C copies when the pane has a selection, and otherwise sends Ctrl+C to the foreground process. Windows live key events can arrive as either `C` or mapped `c`, so the distribution binds both.

On Windows, Right and End insert the current Clink inline suggestion. They do not execute the command.

On Windows, the bell, config hot reload, and window resizing on font changes keep WezTerm's defaults. Edits to the user override apply without a restart. `check_for_updates` stays off because the distribution pins its WezTerm version.

The Windows prompt shows the full working directory in blue, the branch or detached commit hash in green parentheses, and a purple `λ`.

`clink_settings` and `inputrc` include Clink's enhanced defaults: command colors, substring completion, environment variable expansion, 25,000 history lines with timestamps, and colored completion. The Clink installer enables these and the downloaded ZIP does not, so the templates make both behave alike.

The launcher copies `clink_settings`, `inputrc`, and `fast-git.clinkprompt` into the profile and refreshes each copy after an upgrade unless the user edited it.

## User data

| Kind | Windows | macOS |
|---|---|---|
| Program files | install dir / portable dir | `WezTermPlus.app` |
| Override | `%LOCALAPPDATA%\WezTermPlus\wezterm.lua` | `~/Library/Application Support/WezTermPlus/wezterm.lua` |
| Shell state | `...\WezTermPlus\profile` | `...\WezTermPlus\zdotdir` |
| Portable | `<dir>\data` | n/a |

## Import / export

```powershell
powershell -File scripts/export-config.ps1
powershell -File scripts/import-config.ps1 -Source <dir>
```

```bash
bash scripts/export-config.sh
bash scripts/import-config.sh <dir>
```

History is omitted unless explicitly requested. Git credentials, SSH keys, and `~/.gitconfig` are never copied automatically.

## Optional Git status

Detailed dirty status is off by default. Set `WEZTERM_PLUS_GIT_STATUS=1` to enable an asynchronous, untracked-files-omitted `git status` marker (`*`). The prompt still does not run `git status` on the normal path.
