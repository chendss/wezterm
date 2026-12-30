local M = {}

function M.apply(config, _opts)
  local zsh = "/bin/zsh"
  config.default_prog = { zsh, "-l", "-i" }

  local env = {}
  local zdot = os.getenv("ZDOTDIR")
  if zdot and zdot ~= "" then
    env.ZDOTDIR = zdot
  end
  local path_prefix = os.getenv("WEZTERM_PLUS_PATH_PREFIX")
  local path = os.getenv("PATH") or "/usr/bin:/bin:/usr/sbin:/sbin"
  if path_prefix and path_prefix ~= "" then
    env.PATH = path_prefix .. ":" .. path
  end
  local git_exec = os.getenv("GIT_EXEC_PATH")
  if git_exec and git_exec ~= "" then
    env.GIT_EXEC_PATH = git_exec
  end
  local git_template = os.getenv("GIT_TEMPLATE_DIR")
  if git_template and git_template ~= "" then
    env.GIT_TEMPLATE_DIR = git_template
  end
  env.WEZTERM_PLUS = "1"
  config.set_environment_variables = env
end

return M
