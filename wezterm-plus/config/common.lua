local wezterm = require("wezterm")
local act = wezterm.action
local M = {}

local function env(name)
  local v = os.getenv(name)
  if v == nil or v == "" then
    return nil
  end
  return v
end

function M.user_data_dir()
  return env("WEZTERM_PLUS_USERDATA")
end

function M.app_root()
  return env("WEZTERM_PLUS_ROOT")
end

local function selection_text(window, pane)
  -- This API is async in WezTerm 20240203. Wrapping it in pcall swallows the
  -- yield and makes every selection look empty, so Ctrl+C never copies.
  local text = window:get_selection_text_for_pane(pane)
  if text == nil then
    return ""
  end
  return text
end

local function copy_or_interrupt()
  return wezterm.action_callback(function(window, pane)
    local sel = selection_text(window, pane)
    if sel ~= "" then
      window:perform_action(act.CopyTo("Clipboard"), pane)
      window:perform_action(act.ClearSelection, pane)
    else
      window:perform_action(act.SendKey({ key = "c", mods = "CTRL" }), pane)
    end
  end)
end

local function keys_for(platform)
  local keys = {}
  local function add(mods, key, action)
    table.insert(keys, { mods = mods, key = key, action = action })
  end

  -- WezTerm 20240203 matching rules, verified with show-keys and live keys:
  -- * CTRL letter bindings must cover both C and mapped c on Windows
  -- * Ctrl+Shift letter bindings need phys: so SHIFT is preserved
  local function add_ctrl_letter(letter, action)
    local upper = string.upper(letter)
    local lower = string.lower(letter)
    add("CTRL", upper, action)
    add("CTRL", lower, action)
    add("CTRL", "mapped:" .. lower, action)
    add("CTRL", "phys:" .. upper, action)
  end
  local function add_shift_letter(mods, letter, action)
    add(mods, "phys:" .. string.upper(letter), action)
  end

  -- Copy when a selection exists; otherwise send Ctrl+C to the foreground process.
  add_ctrl_letter("C", copy_or_interrupt())
  add_shift_letter("CTRL|SHIFT", "C", act.CopyTo("Clipboard"))
  add_ctrl_letter("V", act.PasteFrom("Clipboard"))
  add_shift_letter("CTRL|SHIFT", "V", act.PasteFrom("Clipboard"))

  add("CTRL", "Tab", act.ActivateTabRelative(1))
  add("CTRL|SHIFT", "Tab", act.ActivateTabRelative(-1))

  if platform == "windows" then
    add_ctrl_letter("T", act.SpawnTab("CurrentPaneDomain"))
    add_ctrl_letter("W", act.CloseCurrentTab({ confirm = true }))
    add_ctrl_letter("N", act.SpawnWindow)
    add_shift_letter("CTRL|SHIFT", "D", act.SplitHorizontal({ domain = "CurrentPaneDomain" }))
    add_shift_letter("CTRL|SHIFT", "E", act.SplitVertical({ domain = "CurrentPaneDomain" }))
    add_shift_letter("CTRL|SHIFT", "W", act.CloseCurrentPane({ confirm = true }))
    add("ALT", "LeftArrow", act.ActivatePaneDirection("Left"))
    add("ALT", "RightArrow", act.ActivatePaneDirection("Right"))
    add("ALT", "UpArrow", act.ActivatePaneDirection("Up"))
    add("ALT", "DownArrow", act.ActivatePaneDirection("Down"))
    add("ALT", "Enter", act.ToggleFullScreen)
  else
    add("CMD", "C", act.CopyTo("Clipboard"))
    add("CMD", "V", act.PasteFrom("Clipboard"))
    add("CMD", "T", act.SpawnTab("CurrentPaneDomain"))
    add("CMD", "W", act.CloseCurrentTab({ confirm = true }))
    add("CMD", "N", act.SpawnWindow)
    add_shift_letter("CMD|SHIFT", "D", act.SplitHorizontal({ domain = "CurrentPaneDomain" }))
    add_shift_letter("CMD|SHIFT", "E", act.SplitVertical({ domain = "CurrentPaneDomain" }))
    add_shift_letter("CMD|SHIFT", "W", act.CloseCurrentPane({ confirm = true }))
    add("CMD|CTRL", "F", act.ToggleFullScreen)
    -- Keep Ctrl+C as interrupt on macOS; copy-on-selection is available via Cmd+C.
    add_ctrl_letter("C", copy_or_interrupt())
    -- Option+Arrow is also used by shells for word motion. Default binds pane
    -- switching; users can override these keys in wezterm.lua.
    if env("WEZTERM_PLUS_MAC_OPTION_PANE_NAV") ~= "0" then
      add("OPT", "LeftArrow", act.ActivatePaneDirection("Left"))
      add("OPT", "RightArrow", act.ActivatePaneDirection("Right"))
      add("OPT", "UpArrow", act.ActivatePaneDirection("Up"))
      add("OPT", "DownArrow", act.ActivatePaneDirection("Down"))
    end
  end

  return keys
end

function M.apply(config, _opts)
  config.color_scheme = "Catppuccin Mocha"
  config.font = wezterm.font("JetBrains Mono")
  config.font_size = 12
  config.front_end = "WebGpu"
  config.max_fps = 120
  config.animation_fps = 60
  config.scrollback_lines = 10000
  config.window_background_opacity = 1.0
  config.initial_cols = 120
  config.initial_rows = 35
  config.window_padding = { left = 10, right = 10, top = 8, bottom = 8 }
  config.enable_tab_bar = true
  config.use_fancy_tab_bar = true
  config.hide_tab_bar_if_only_one_tab = false
  config.show_new_tab_button_in_tab_bar = true
  config.tab_bar_at_bottom = false
  config.tab_max_width = 32
  config.default_cursor_style = "SteadyBar"
  config.enable_scroll_bar = false
  config.show_tabs_in_tab_bar = true
  config.check_for_updates = false
  config.use_ime = true
  config.exit_behavior = "Close"
  config.prefer_to_spawn_tabs = false

  local triple = wezterm.target_triple or ""
  local platform = triple:find("windows") and "windows" or "macos"
  if platform == "windows" then
    config.window_decorations = "INTEGRATED_BUTTONS|RESIZE"
    config.integrated_title_button_style = "Windows"
    config.integrated_title_button_alignment = "Right"
    config.integrated_title_buttons = { "Hide", "Maximize", "Close" }
    config.window_close_confirmation = "AlwaysPrompt"
  else
    -- Windows leaves these at WezTerm's defaults.
    config.automatically_reload_config = false
    config.audible_bell = "Disabled"
    config.adjust_window_size_when_changing_font_size = false
    config.window_decorations = "TITLE|RESIZE"
    config.native_macos_fullscreen_mode = true
  end

  config.keys = keys_for(platform)
  local right_click_paste = {
    event = { Down = { streak = 1, button = "Right" } },
    mods = "NONE",
    action = act.PasteFrom("Clipboard"),
  }
  if platform == "windows" then
    config.mouse_bindings = {
      {
        event = { Up = { streak = 1, button = "Left" } },
        mods = "NONE",
        action = act.CompleteSelectionOrOpenLinkAtMouseCursor("Clipboard"),
      },
      right_click_paste,
    }
  else
    config.mouse_bindings = {
      right_click_paste,
      {
        event = { Down = { streak = 1, button = "Right" } },
        mods = "SHIFT",
        action = act.PasteFrom("Clipboard"),
      },
    }
  end
end

function M.apply_user_override(config, opts)
  local user_dir = M.user_data_dir()
  if not user_dir then
    return
  end
  local override = user_dir .. "/wezterm.lua"
  wezterm.add_to_config_reload_watch_list(override)
  local f = io.open(override, "r")
  if not f then
    return
  end
  f:close()

  local ok, user = pcall(dofile, override)
  if not ok then
    wezterm.log_error("WezTerm Plus: user override failed: " .. tostring(user))
    return
  end
  if type(user) ~= "table" then
    wezterm.log_error("WezTerm Plus: user override must return a table")
    return
  end

  if type(user.apply) == "function" then
    local apply_ok, err = pcall(user.apply, config)
    if not apply_ok then
      wezterm.log_error("WezTerm Plus: user override apply() failed: " .. tostring(err))
    end
    return
  end

  for k, v in pairs(user) do
    if k == "keys" and type(v) == "table" then
      for _, binding in ipairs(v) do
        table.insert(config.keys, binding)
      end
    else
      config[k] = v
    end
  end
end

return M
