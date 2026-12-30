-- WezTerm Plus entry config.
-- Loaded only via --config-file from the distribution launcher.
-- User ~/.wezterm.lua and WEZTERM_CONFIG_FILE must not affect this file.
-- WezTerm's Lua runtime does not expose the debug library, so paths come from
-- wezterm.config_file / wezterm.config_dir.

local wezterm = require("wezterm")

local config_file = wezterm.config_file
local config_dir = wezterm.config_dir
package.path = config_dir .. "/?.lua;" .. config_dir .. "/?/init.lua;" .. package.path

local common = require("common")
local config = wezterm.config_builder()

local ok, err = pcall(function()
  common.apply(config, {
    config_dir = config_dir,
    config_file = config_file,
  })

  local triple = wezterm.target_triple or ""
  if triple:find("windows") then
    require("windows").apply(config, { config_dir = config_dir })
  elseif triple:find("apple") or triple:find("darwin") then
    require("macos").apply(config, { config_dir = config_dir })
  end

  common.apply_user_override(config, { config_dir = config_dir })
end)
if not ok then
  wezterm.log_error("WezTerm Plus: failed to apply distribution config: " .. tostring(err))
end

return config
