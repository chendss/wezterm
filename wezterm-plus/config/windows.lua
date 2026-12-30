local wezterm = require("wezterm")
local M = {}

local function join(a, b)
  if a:sub(-1) == "\\" or a:sub(-1) == "/" then
    return a .. b
  end
  return a .. "\\" .. b
end

function M.apply(config, opts)
  local root = os.getenv("WEZTERM_PLUS_ROOT")
  if not root or root == "" then
    -- config/ is directly under the install root
    root = opts.config_dir:match("^(.*)[/\\][^/\\]+$") or opts.config_dir
  end

  local clink = os.getenv("WEZTERM_PLUS_CLINK") or join(join(root, "clink"), "clink_x64.exe")
  -- The launcher picks system or downloaded Git. "none" means add nothing to PATH.
  local git_cmd = os.getenv("WEZTERM_PLUS_GIT_DIR")
  if not git_cmd or git_cmd == "" then
    git_cmd = join(join(root, "git"), "cmd")
  end
  local clink_dir = os.getenv("WEZTERM_PLUS_CLINK_DIR") or join(root, "clink")
  local path_prefix = clink_dir .. ";"
  if git_cmd ~= "none" then
    path_prefix = path_prefix .. git_cmd .. ";"
  end
  local completions = os.getenv("CLINK_PATH") or join(root, "clink-completions")
  local profile = os.getenv("CLINK_PROFILE") or os.getenv("WEZTERM_PLUS_PROFILE")
  local prompt = os.getenv("CLINK_CUSTOMPROMPT")
    or join(join(opts.config_dir, "windows"), "fast-git.clinkprompt")

  config.default_prog = {
    "cmd.exe",
    "/d",
    "/k",
    clink,
    "inject",
    "--quiet",
  }

  local path = os.getenv("PATH") or ""
  if path:sub(1, #path_prefix) ~= path_prefix then
    path = path_prefix .. path
  end
  config.set_environment_variables = {
    PATH = path,
    CLINK_NOAUTORUN = "1",
    CLINK_PATH = completions,
    CLINK_CUSTOMPROMPT = prompt,
  }
  if profile and profile ~= "" then
    config.set_environment_variables.CLINK_PROFILE = profile
    -- Clink treats CLINK_SETTINGS as a directory that contains clink_settings.
    config.set_environment_variables.CLINK_SETTINGS = profile
  end

  -- Keep cmd.exe from using a user/global AutoRun that reintroduces Cmder/Clink.
  -- Do not set default_cwd: new tabs and splits must inherit the pane cwd from OSC 7.
end

return M
