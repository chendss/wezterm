local wezterm = require 'wezterm'
local act = wezterm.action
local config = wezterm.config_builder()

-- ==========================================
-- 1. Clink 轻量环境
-- ==========================================

local clink_root = [[C:\Program Files (x86)\clink]]
local cmder_root = [[E:\SoftWare\cmder]]

config.set_environment_variables = {
    PATH = clink_root .. ';' .. (os.getenv('PATH') or ''),

    -- Git 分支提示符
    CLINK_CUSTOMPROMPT = [[C:\Users\Hank\AppData\Local\clink\fast-git.clinkprompt]],

    -- 复用 Cmder 命令补全脚本
    CLINK_PATH = cmder_root .. '\\vendor\\clink-completions',
}

-- 仅注入 Clink，不初始化 Cmder
config.default_prog = {
    'cmd.exe',
    '/d',
    '/k',
    'clink_x64.exe inject --quiet',
}

-- ==========================================
-- 2. 主题与字体
-- ==========================================

config.color_scheme = 'Catppuccin Mocha'
config.font = wezterm.font('JetBrains Mono')
config.font_size = 12.0

-- ==========================================
-- 3. GPU 渲染与性能
-- ==========================================

config.front_end = 'WebGpu'
config.max_fps = 120
config.animation_fps = 60
config.scrollback_lines = 10000

-- ==========================================
-- 4. 窗口
-- ==========================================

config.window_background_opacity = 1.0
config.window_decorations = 'INTEGRATED_BUTTONS|RESIZE'

config.integrated_title_button_style = 'Windows'
config.integrated_title_button_alignment = 'Right'

config.integrated_title_buttons = {
    'Hide',
    'Maximize',
    'Close',
}

config.initial_cols = 120
config.initial_rows = 35

config.window_padding = {
    left = 10,
    right = 10,
    top = 8,
    bottom = 8,
}

-- ==========================================
-- 5. 标签栏
-- ==========================================

config.enable_tab_bar = true
config.use_fancy_tab_bar = true
config.hide_tab_bar_if_only_one_tab = false
config.show_new_tab_button_in_tab_bar = true
config.show_tabs_in_tab_bar = true
config.tab_bar_at_bottom = false
config.tab_max_width = 32

-- ==========================================
-- 6. 光标与滚动条
-- ==========================================

config.default_cursor_style = 'SteadyBar'
config.enable_scroll_bar = false

-- ==========================================
-- 7. 键盘快捷键
-- ==========================================

config.keys = {

    -- Ctrl+C：复制或中断命令
    {
        key = 'c',
        mods = 'CTRL',
        action = wezterm.action_callback(function(window, pane)
            if window:get_selection_text_for_pane(pane) ~= '' then
                window:perform_action(
                    act.CopyTo 'Clipboard', pane
                )
                window:perform_action(
                    act.ClearSelection, pane
                )
            else
                window:perform_action(
                    act.SendKey {
                        key = 'c',
                        mods = 'CTRL',
                    },
                    pane
                )
            end
        end),
    },

    -- Ctrl+V：粘贴
    {
        key = 'v',
        mods = 'CTRL',
        action = act.PasteFrom 'Clipboard',
    },

    -- Ctrl+Shift+C：复制
    {
        key = 'c',
        mods = 'CTRL|SHIFT',
        action = act.CopyTo 'Clipboard',
    },

    -- Ctrl+Shift+V：粘贴
    {
        key = 'v',
        mods = 'CTRL|SHIFT',
        action = act.PasteFrom 'Clipboard',
    },

    -- Ctrl+T：新建标签页
    {
        key = 't',
        mods = 'CTRL',
        action = act.SpawnTab 'CurrentPaneDomain',
    },

    -- Ctrl+W：关闭标签页
    {
        key = 'w',
        mods = 'CTRL',
        action = act.CloseCurrentTab {
            confirm = true,
        },
    },

    -- Ctrl+N：新建窗口
    {
        key = 'n',
        mods = 'CTRL',
        action = act.SpawnWindow,
    },

    -- Ctrl+Tab：下一个标签页
    {
        key = 'Tab',
        mods = 'CTRL',
        action = act.ActivateTabRelative(1),
    },

    -- Ctrl+Shift+Tab：上一个标签页
    {
        key = 'Tab',
        mods = 'CTRL|SHIFT',
        action = act.ActivateTabRelative(-1),
    },

    -- Alt+Enter：全屏
    {
        key = 'Enter',
        mods = 'ALT',
        action = act.ToggleFullScreen,
    },

    -- Ctrl+Shift+D：左右分屏
    {
        key = 'd',
        mods = 'CTRL|SHIFT',
        action = act.SplitHorizontal {
            domain = 'CurrentPaneDomain',
        },
    },

    -- Ctrl+Shift+E：上下分屏
    {
        key = 'e',
        mods = 'CTRL|SHIFT',
        action = act.SplitVertical {
            domain = 'CurrentPaneDomain',
        },
    },

    -- Ctrl+Shift+W：关闭当前分屏
    {
        key = 'w',
        mods = 'CTRL|SHIFT',
        action = act.CloseCurrentPane {
            confirm = true,
        },
    },

    -- Alt+方向键：切换分屏
    {
        key = 'LeftArrow',
        mods = 'ALT',
        action = act.ActivatePaneDirection 'Left',
    },
    {
        key = 'RightArrow',
        mods = 'ALT',
        action = act.ActivatePaneDirection 'Right',
    },
    {
        key = 'UpArrow',
        mods = 'ALT',
        action = act.ActivatePaneDirection 'Up',
    },
    {
        key = 'DownArrow',
        mods = 'ALT',
        action = act.ActivatePaneDirection 'Down',
    },
}

-- ==========================================
-- 8. 鼠标操作
-- ==========================================

config.mouse_bindings = {

    -- 鼠标选中文字自动复制
    {
        event = {
            Up = {
                streak = 1,
                button = 'Left',
            },
        },
        mods = 'NONE',
        action =
            act.CompleteSelectionOrOpenLinkAtMouseCursor
            'Clipboard',
    },

    -- 鼠标右键粘贴
    {
        event = {
            Down = {
                streak = 1,
                button = 'Right',
            },
        },
        mods = 'NONE',
        action = act.PasteFrom 'Clipboard',
    },
}

return config