-- Copy this file to your WezTerm Plus user data directory as wezterm.lua.
-- Windows installed: %LOCALAPPDATA%\WezTermPlus\wezterm.lua
-- Windows portable:  <portable-dir>\data\wezterm.lua
-- macOS:             ~/Library/Application Support/WezTermPlus/wezterm.lua
--
-- Return a table of WezTerm config keys, or a table with apply(config).
-- Syntax errors are reported and ignored so the app still starts.

return {
  font_size = 12,
  -- color_scheme = "Catppuccin Mocha",
  -- front_end = "OpenGL", -- use if WebGpu is unsupported
  -- keys = {
  --   { key = "F12", mods = "CTRL", action = wezterm.action.ShowDebugOverlay },
  -- },
}
