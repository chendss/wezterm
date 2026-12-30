# WezTerm Plus：跨平台终端增强发行版——Cursor 实现任务书

> 这是一份可直接交给 Cursor Agent 执行的项目开发规格（不是单纯的配置教程）。
> 项目名暂定 **WezTerm Plus**，可以在不改变项目功能的情况下修改名称。最终要求是下载 Windows 安装包或 macOS DMG，安装、打开即可使用，首次运行不需要手动安装插件、修改配置文件或运行初始化命令。

## 1. 给 Cursor 的执行指令

你是负责本项目落地的资深跨平台桌面应用及 DevOps 工程师。请在当前仓库中从零实现一个独立的 WezTerm 增强发行版，支持 Windows 和 macOS。

- 优先检查当前仓库、操作系统及可使用的工具；如已有文件，先分析再修改，不要覆盖无关功能。
- **不要 Fork WezTerm，不要修改或编译 WezTerm Rust 核心，不要创建 Electron/网页套壳。** 从官方 Release 下载已构建的 WezTerm，进行资源整合与二次打包。
- Windows 使用 CMD + Clink + clink-completions，macOS 使用原生 Zsh + 轻量插件。两端保持统一的外观、交互习惯及开发体验。
- 直接实现真实文件、可执行构建脚本、GitHub Actions、安装程序和测试，不要仅输出示例配置或伪代码。
- 先实现可运行的本地构建，然后实现原生平台打包和 CI，最后按验收标准逐项验证。
- 如果实际运行环境不具备某平台，允许通过 GitHub Actions 验证，但必须明确区分静态检查、CI 测试与真实桌面验证；不得把没测试过的功能标成已完成。
- 如当前仓库尚未关联远程地址，先完成本地代码，记录需要的仓库设置；不要擅自创建远程仓库、推送、发布或使用用户的签名密钥。
- 查阅本文末尾的官方文档，核对正在使用的实际版本、配置 API、发行资产名称、签名流程。不要假设上游版本或资产永远不变。

## 2. 产品目标

构建一个类似 Cmder 使用体验、但基于 WezTerm GPU 加速的开发终端发行版。核心目标是启动快、输入响应快、分屏流畅、配置开箱即用、跨设备迁移简单。

用户当前开发环境包括 Windows x64（高性能台式机、4K 显示器）和 Apple Silicon Mac mini（M1、M4），常用 Git、Node.js、npm、pnpm、Rust/Cargo、SSH 等工具；已有大型 Git 仓库，因此速度比丰富的状态栏更重要。

**设计原则：不通过每次启动执行大量脚本来换取便利。** 所有下载和插件初始化生成工作尽可能在打包阶段完成，运行时只加载本地文件。任何需要较长时间的仓库检查不得阻塞输入。

### 2.1 功能范围

| 功能 | Windows | macOS | 优先级 |
|---|---|---|---|
| GPU 渲染、流畅滚动 | WezTerm | WezTerm | P0 |
| Catppuccin Mocha 默认主题 | 内置 | 内置 | P0 |
| JetBrains Mono 字体 | 使用 WezTerm 自带字体 | 同左 | P0 |
| 最小化、最大化、关闭、窗口缩放 | 原生或集成按钮 | 原生窗口按钮 | P0 |
| 多标签页、分屏、快捷键 | 内置 | 内置 | P0 |
| 输入命令语法高亮 | Clink | zsh-syntax-highlighting | P0 |
| 行内灰色命令建议 | Clink | zsh-autosuggestions | P0 |
| Git 子命令、参数、分支补全 | clink-completions | Zsh _git | P0 |
| Git 当前分支提示 | Clink Lua 快速提示符 | Zsh 快速提示符 | P0 |
| 命令历史持久化与搜索 | Clink | Zsh | P0 |
| 复制粘贴、鼠标选中复制 | 内置 | 内置 | P0 |
| 当前工作目录继承 | Shell integration / 本地识别 | 同左 | P0 |
| 无需 Cmder / Oh My Zsh | 是 | 是 | P0 |
| 离线安装、首次启动不下载依赖 | 是 | 是 | P0 |
| 用户配置备份与迁移 | 支持 | 支持 | P0 |
| 可选 Git 工作区详细状态 | 默认关闭 | 默认关闭 | P1 |
| 可选主题和快捷键切换配置 | 支持用户覆盖 | 支持用户覆盖 | P1 |
| 上游版本自动检查和升级构建 | CI | CI | P1 |

P0 为正式发行必须具备；P1 可以在 P0 全部通过后实现。项目不包含 AI 聊天、终端多路复用服务器改造、独立插件市场、应用内联网自动升级等功能。

### 2.2 发布平台

- Windows 10/11 x64：安装版 EXE + 便携版 ZIP。首版按 Windows x64 实现，不声称支持 Windows ARM64。
- macOS Apple Silicon arm64：DMG + 可选 APP ZIP，必须覆盖 M1/M4；Intel x64 也作为目标，单独生成并测试，或者在所有组件均为 Universal 时交付 Universal DMG。
- macOS 最低版本由实际捆绑的 WezTerm/Git 及测试结果决定，在 README 和发布说明中明确，不凭空承诺适配所有 macOS 版本。
- 两端不依赖对方平台的程序。不是把 CMD、Clink 拿到 Mac 上运行。

## 3. 架构与仓库设计

新建独立仓库（如 wezterm-plus），不与官方仓库建立 Fork 关系。上游 WezTerm、Clink、Git、插件都是外部依赖，而非本仓库源码。

```text
wezterm-plus/
├── .github/workflows/
│   ├── ci.yml
│   ├── build-windows.yml
│   ├── build-macos.yml
│   ├── release.yml
│   └── check-upstream.yml
├── config/
│   ├── wezterm.lua               # 平台判断、加载共同配置和用户覆盖
│   ├── common.lua                # 主题、字体、性能、按键及窗口
│   ├── windows.lua               # CMD/Clink 环境
│   ├── macos.lua                 # Zsh 环境
│   ├── windows/
│   │   ├── fast-git.clinkprompt
│   │   ├── clink_settings        # 或由初始化命令生成的模板
│   │   └── inputrc               # 如需自定义 Clink/Readline 按键
│   └── macos/
│       ├── .zshrc
│       ├── fast-git.zsh
│       └── local.zsh.example
├── scripts/
│   ├── build-windows.ps1
│   ├── build-macos.sh
│   ├── build-macos-git.sh        # 若采用自行构建可重定位 Git
│   ├── resolve-dependencies.*   # 语言自行选择，CI 与本地共用
│   ├── verify-artifacts.*
│   └── upgrade-dependencies.*
├── launcher/
│   ├── windows/                  # 初始化、便携和安装模式启动器
│   └── macos/                    # App bundle 引导程序与 Info.plist
├── installer/
│   ├── windows.iss
│   └── macos/
│       └── create-dmg.sh
├── tests/
│   ├── fixtures/
│   ├── windows/
│   ├── macos/
│   └── integration/
├── licenses/
├── docs/
│   ├── build.md
│   ├── architecture.md
│   ├── configuration.md
│   ├── release.md
│   └── test-report.md
├── dependencies.lock.json         # 版本、来源、哈希、平台、架构
├── version.json
├── README.md
├── LICENSE
└── .gitignore
```

上述目录名可适当调整，但职责必须分离。dist/、build/、cache/、临时解压目录不得提交 Git；不将大型上游二进制长期放在仓库里。

### 3.1 构建与运行分离

1. CI/本地构建脚本读取锁文件，下载官方二进制和插件，校验完整性。
2. 解压到 staging 目录，复制本项目配置、启动器、许可证和版本清单。
3. 执行配置校验、依赖校验和原生平台集成测试。
4. Windows 生成 EXE、ZIP；macOS 生成完整 APP，再生成 DMG。
5. 生成 SHA256 清单，上传构建产物或发布 Release。
6. 用户安装后，启动器仅创建缺失的用户目录、读取配置并启动本地 WezTerm。运行时不得拉取仓库或安装组件。

## 4. WezTerm 公共默认配置

采用 Lua 配置，使用 WezTerm 官方 API 和平台判断（如 wezterm.target_triple），不修改 Rust 默认结构体。启动器显式传入自身的 --config-file，避免用户已有的 ~/.wezterm.lua 或 WEZTERM_CONFIG_FILE 影响本发行版。不要全局覆盖用户原来的 WezTerm 配置。

建议值如下，必须在实际捆绑版本上校验；不支持的字段按官方行为兼容并记录原因：

| 参数 | 默认值 |
|---|---|
| color_scheme | Catppuccin Mocha |
| font | JetBrains Mono（使用自带字体回退，中文正常显示） |
| font_size | 12 |
| front_end | WebGpu（驱动不支持时允许选择 OpenGL） |
| max_fps | 120 |
| animation_fps | 60 |
| scrollback_lines | 10000 |
| window_background_opacity | 1.0 |
| initial_cols / rows | 120 / 35 |
| window_padding | 左右 10、上下 8 |
| enable_tab_bar | true |
| use_fancy_tab_bar | true |
| hide_tab_bar_if_only_one_tab | false |
| show_new_tab_button_in_tab_bar | true |
| tab_bar_at_bottom | false |
| tab_max_width | 32 |
| default_cursor_style | SteadyBar |
| enable_scroll_bar | false |

窗口设计：Windows 使用 INTEGRATED_BUTTONS|RESIZE，Windows 风格的 Hide、Maximize、Close 三个按钮，右侧显示；Mac 使用原生 TITLE|RESIZE 和系统红黄绿按钮（或经验证的 MacOsNative 集成按钮）。明确禁止默认全屏、无边框导致无法最大化或最小化。Mac 保持系统自带的窗口全屏行为。

配色遵循 Catppuccin Mocha：路径蓝 #89b4fa，Git 分支绿 #a6e3a1，提示符紫 #cba6f7，建议文字使用低对比灰 #6c7086（确保可读），终端主体采用内置配色。命令高亮由具体 Shell 的编辑器负责，不能误以为设置 WezTerm 主题就会得到命令语法高亮。

### 4.1 快捷键

Windows 尽量延续用户的 Cmder 习惯。Mac 支持原生 Command 操作，并在不破坏终端正常输入的情况下兼容同类操作。

| 操作 | Windows | macOS |
|---|---|---|
| 有终端选区时复制 | Ctrl+C | Cmd+C，兼容 Ctrl+C 有选区时复制 |
| 无选区时中断程序 | Ctrl+C 发送 SIGINT 对应控制键 | Ctrl+C |
| 粘贴 | Ctrl+V / Ctrl+Shift+V | Cmd+V / Ctrl+Shift+V |
| 明确复制 | Ctrl+Shift+C | Cmd+C / Ctrl+Shift+C |
| 新标签 | Ctrl+T | Cmd+T |
| 关闭标签（确认） | Ctrl+W | Cmd+W |
| 新窗口 | Ctrl+N | Cmd+N |
| 切换标签 | Ctrl+Tab / Ctrl+Shift+Tab | Ctrl+Tab / Ctrl+Shift+Tab |
| 左右分屏 | Ctrl+Shift+D | Cmd+Shift+D |
| 上下分屏 | Ctrl+Shift+E | Cmd+Shift+E |
| 关闭分屏（确认） | Ctrl+Shift+W | Cmd+Shift+W |
| 切换分屏 | Alt+方向键 | Option+方向键（注意与编辑键冲突，提供可覆盖设置） |
| 全屏切换 | Alt+Enter | Cmd+Ctrl+F 或系统快捷键 |
| 鼠标拖选复制 | 选中后松开左键 | 同左 |
| 鼠标右键粘贴 | 默认开启 | 提供同等操作，默认开启 |
| 补全 | Tab；F2 打开 Clink 建议列表 | Tab；Zsh 原生候选列表 |
| 接受行内建议 | Right / End | Right / End |
| 历史搜索 | Ctrl+R | Ctrl+R |

实现 Ctrl+C 时使用 action_callback 获取选区，有选区执行 CopyTo Clipboard，清除选区；没有选区用 SendKey 把 Ctrl+C 交给 Shell 或前台程序。绝不能无条件劫持 Ctrl+C。保留 WezTerm 默认绑定中未明确改写的必要功能。

用 WezTerm 的实际键名（CMD/SUPER 等实际可用 API）配置 Mac，不能直接把表中的人类可读名称抄成无效 Lua。测试 Vim、SSH、Node dev 进程中按键行为；对于鼠标上报的 TUI，不要强制抢占其鼠标操作，保留 Shift 绕过的正常方式。

## 5. Windows 实现

### 5.1 运行组件

- 官方 WezTerm Windows portable ZIP（不是对官方安装包运行二次安装）。
- 官方 Clink x64 ZIP（使用独立版 Clink，不调用 Cmder init.bat，不依赖已有 Cmder 目录）。
- vladimir-kotikov/clink-completions 的固定提交或发行版归档，包括 git.lua、模块与其余所需目录，不能仅复制一个 Git 脚本。
- 官方 Git for Windows PortableGit x64 自解压包，在构建时用其正式支持的无交互解压参数展开，不在用户机器上运行下载器。
- 按依赖锁文件确定实际版本。Clink 至少采用已验证支持 autosuggest.inline、git.getbranch(..., true) 的现代版本（用户此前用过 1.9.38）；不要在代码里无依据地锁死该版本。

### 5.2 安装布局

默认每用户安装，例如 %LOCALAPPDATA%\Programs\WezTermPlus，不要求管理员。可选全局安装到 Program Files 时同样保证用户配置可写。

```text
<app-dir>/
├── wezterm/
│   ├── wezterm.exe
│   └── wezterm-gui.exe
├── clink/
├── clink-completions/
├── git/                          # PortableGit 整体
├── config/                       # 只读默认配置
├── licenses/
├── manifest.json
└── WezTermPlus.exe               # 或通过已验证的直接快捷方式启动
```

运行时用户数据：%LOCALAPPDATA%\WezTermPlus\profile\（Clink settings、history、缓存、日志及用户覆盖）。不要写入安装目录。便携版通过明确的 portable 标志或独立启动器，将可写数据放入自身 data/ 目录；复制整个 ZIP 解压目录即可迁移。便携目录不可写时给出明确提示。

启动器解析自身绝对路径，支持中文、空格及不同盘符。通过 Windows 安全参数传递方式调用官方 WezTerm GUI，不通过拼接未引用的 CMD 路径调用程序。

### 5.3 CMD 与 Clink

WezTerm 启动 cmd.exe /d /k，注入自己捆绑的 Clink（相当于 clink_x64.exe inject --quiet）。使用绝对路径或可靠的已验证启动方式，不允许当前工作目录中的同名程序替代本发行版的 Clink。

- /d 禁止 CMD AutoRun，避免 Cmder 或其他历史配置在启动时执行。
- 仅给本发行版子进程设置 PATH，加入 Clink 和 PortableGit 的 cmd 目录；不要修改系统或用户全局 PATH，不要抢占用户原有 Git。
- 设置 CLINK_PROFILE 指向本发行版可写 profile。
- 设置 CLINK_SETTINGS 指向此 profile 下 clink_settings，必要时使用 CLINK_CUSTOMPROMPT 指向内置 fast-git.clinkprompt。
- CLINK_PATH 指向完整的 clink-completions 目录，注意 Clink 也可能加载历史注册的全局 scripts。检测或兼容重复脚本；未经许可不要删除其他 Clink 安装的注册表项。验证新旧 Cmder/Clink 并存场景。
- 不执行 clink autorun install，不要求用户手工注入 Clink，也不改 CMD 全局注册表。
- 首次启动仅在自己的 profile 缺失时复制模板；升级、重新安装不重置历史、用户设置或用户覆盖文件。
- 核对 clink info 的 state、settings、scripts、injected 输出，确保实际加载正确目录。

至少默认持久化下列设置（使用对应版本的受支持 API/配置语法，并校验实际值）：

```bat
clink set autosuggest.enable true
clink set autosuggest.inline true
clink set autosuggest.async true
clink set autosuggest.strategy "history completion"
clink set suggestionlist.default false
clink set clink.colorize_input true
clink set prompt.async true
clink set clink.autoupdate off
clink set clink.autostart nul
```

这些只在生成默认模板或首次需要初始化时执行，不要每打开一个标签页就运行九条命令。默认行内灰字建议，F2 列表仍可用；Tab 完整功能依赖实际加载的补全脚本。建议从历史与补全生成，按 Right 或 End 接受。

Git 补全至少支持 git che<Tab> → checkout 候选、git switch / checkout 后的本地分支候选、git commit - 的选项、git add 文件路径。不要将历史自动建议误当作真正的 Git 参数补全。npm、pnpm、cargo 等按对应脚本的真实可用性扩展补全，不承诺所有第三方工具都有动态补全器。

## 6. macOS 实现

### 6.1 组件选择

- 官方 WezTerm macOS Release ZIP。官方提供过 Universal 构建，实际使用版本必须核对 arm64/x86_64 架构。
- 系统自带 /bin/zsh，使用其原生补全系统 compinit 和 _git；不加载 Oh My Zsh、Prezto、Powerlevel10k 等重型框架。
- zsh-users/zsh-autosuggestions、zsh-users/zsh-syntax-highlighting，构建阶段下载固定提交/发行归档并校验。
- 使用独立的 ZDOTDIR 作为本发行版用户配置目录，避免污染 ~/.zshrc；不要更改全局默认 Shell，也不强制加载用户现有的 Oh My Zsh。
- 允许用户选配 local.zsh 接入个人环境变量；默认兼容 Homebrew、Volta、Cargo、常见用户 bin 目录。Node、Rust、pnpm 等工具本体不属于本发行版，若已安装，应可被正常发现。

### 6.2 全新 Mac 的 Git 是特殊问题（必须真实处理）

macOS 的 /usr/bin/git 可能仅是 Apple Command Line Tools 的触发器，首次运行会弹出安装提示，不能以 command -v git 有输出便认定 Git 可用。

完整离线安装、首次运行无需额外确认的正式版，应捆绑经过验证的可重定位 Git CLI：
- 优先选择可核验、允许再分发并且与目标架构匹配的可靠构建。
- 若没有可靠预编译分发，CI 使用官方 Git 源码在 macOS runner 构建并暂存到 App 资源中。这只构建 Git，不构建 WezTerm。必须正确处理 Git 子程序、模板、HTTPS/TLS、证书信任和动态库依赖；不能只复制一个 git 可执行文件。
- 通过相对定位或 GIT_EXEC_PATH / GIT_TEMPLATE_DIR 等受支持的方式验证重定位；不依赖构建机 Homebrew 绝对路径，也不假定用户安装了 Xcode。
- 至少验证 git init、clone（本地及 HTTPS）、fetch、commit、switch、status、log、worktree；SSH 使用系统 ssh 或经验证的配套实现。凭据使用用户指定的系统凭据方案，禁止在安装包内携带账号密码或私钥。
- 处理并公开实际 Git 构建选项、缺失的可选功能及对应许可证和源码。

开发阶段可先使用机器已有的真实 Git 来验证 UI 与补全，或给出 Apple / Homebrew 安装依赖的明确提示。**这只算依赖版，不算完整离线开箱即用版。** 禁止在未完成 Git 独立分发及验证的情况下宣称正式版满足 P0。若用户选择不捆绑 Git，必须显式调整验收与发行名称。

### 6.3 App 组织与启动

交付一个可拖入 Applications 的 WezTermPlus.app（别名可选），而不是要求用户双击多个脚本。建议以独立 App wrapper 包含官方 WezTerm.app，加上配置和 Git/插件资源；避免直接改动官方已经签名的二进制文件。使用独立的 Bundle Identifier；能够显式传入 --config-file 并从自身 Resources 动态解析路径。验证从 Finder、Dock、Spotlight 的启动行为及多窗口/多实例。

用户可写数据放在 ~/Library/Application Support/WezTermPlus/；不要写入签名后的 App bundle。缓存可放 ~/Library/Caches/WezTermPlus/。新标签页、分屏均使用同一套独立的 zsh 配置和历史，不读写用户原来的 ~/.zshrc。

Zsh 初始化原则：
- 使用 /bin/zsh 交互 Shell，通过 ZDOTDIR 加载受控 .zshrc（必要时使用独立 .zprofile 来处理登录环境，明确避免重复加载）。
- autoload -Uz compinit；使用持久化 .zcompdump 缓存，合理处理权限检查，单次生成后复用；不要默认忽略安全检查。
- 开启持久化历史、历史去重、历史搜索及合理的保存上限。
- source zsh-autosuggestions，使用 history + completion 策略、灰字样式、异步行为；验证 Right/End 接受。
- 最后 source zsh-syntax-highlighting（在 compinit 和其他 ZLE widget 建立之后）。
- 用户配置 local.zsh 作为明确的扩展入口，放在 syntax-highlighting 之前，避免插件失效。
- 默认只加载本地文件，不运行 brew update、git pull、联网检查或重型 profile 脚本。

## 7. 两端统一 Git 提示符

期望效果：

```text
E:\work\web-h5-admin (feat/rust)
λ git che▏
```

```text
~/work/web-h5-admin (feat/rust)
λ git che▏
```

- 路径蓝色、分支绿色、λ 紫色，普通目录不显示括号；分支切换后下一次提示符更新。
- Windows 用 Clink prompt filter、git.getgitdir() + git.getbranch(git_dir, true) 读取本地分支，处理 nil、空值、.invalid 和 detached HEAD。遇到需要外部 Git 的场景，使用 clink.promptcoroutine 异步查询；参考 API，不能在普通目录每次执行 git.exe。
- macOS 用 Zsh 内建目录检查和 read 读取 .git/HEAD，向上查找仓库根目录。兼容 .git 为文件（worktree/submodule）、相对 gitdir 路径、分离头指针及无提交的新仓库。必要时考虑 GIT_DIR/GIT_WORK_TREE 与 reftable 的可靠 fallback；正常路径不得反复创建 Git 子进程。可用经过验证的异步更新机制处理慢查询，且不得把上一仓库的信息显示到新目录。
- 可选 dirty、ahead/behind 等状态默认关闭，并异步、限时、带缓存。绝不要每次显示提示符执行 git status、git fetch 或扫描全部仓库。
- 转义路径及分支名中的提示符控制字符，防止 ANSI 注入或 Zsh prompt expansion 非预期执行。
- 尽量交付 Shell integration，使用官方支持的 OSC 7 等当前目录信息，使新标签、分屏继承当前目录，而不是每次回到用户主目录。
- 终端空白、无 Git、损坏仓库、仓库不安全、分支检测失败时应降级显示路径，不影响输入。

## 8. 配置、迁移、更新

区分四类内容：

| 内容 | 默认位置 | 升级策略 |
|---|---|---|
| 程序、插件、默认配置 | 安装目录/App Resources | 由新安装包替换 |
| 用户覆盖配置 | 用户数据目录 | 保留 |
| Shell 设置与历史 | 用户数据目录 | 保留，可选择导出历史 |
| 缓存和日志 | 缓存目录或 profile | 可重新生成 |

- 提供可读的用户覆盖模板（Lua），按“内置默认 → 平台默认 → 用户覆盖”加载；如果用户覆盖语法错误，明确报错并使用默认，不导致无法启动。
- 提供 Windows 便携模式以及 Win/Mac 配置导入导出脚本（至少主题、字体、共享快捷键）；系统特有的 Shell 配置分别存放。
- 迁移不要把 Windows 二进制拿到 Mac 运行，软件由目标平台安装包提供；通用配置在两端复用。历史文件默认不导出，若选择导出需提醒其中可能包含密钥/命令敏感参数。
- 不自动复制 ~/.gitconfig、SSH 私钥、凭据管理器数据或令牌。用户按需单独迁移个人 Git 身份及认证。
- 不覆盖系统已有 WezTerm、Clink、Git、Cmder、Zsh 的设置。
- 默认不自动更新、无遥测、无运行时下载。上游更新由 CI 完成。卸载默认保留用户数据；只有明确勾选才清除。

## 9. 依赖管理及构建脚本规范

依赖锁文件记录项目名、版本/提交、平台、架构、下载 URL、预期 SHA256、许可证、源码位置以及必要的构建选项。Windows 和 Mac 使用同一个 WezTerm 版本。每个可发布构建必须可追溯到锁文件和仓库提交。

- 官方来源包括 wezterm/wezterm、chrisant996/clink、git-for-windows/git、vladimir-kotikov/clink-completions、zsh-users 两个插件仓库及 Git 官方源码。
- 发现新 Release 时解析 API 资产，严格匹配对应平台和架构；多个匹配或缺失时直接失败。不得静默使用 nightly、ARM 资产或不受信镜像。
- 锁文件固定版本与实际 SHA256，验证官方提供的校验信息、签名或可信来源。首次锁定来源要记录验证依据；只有 HTTPS 或文件大小不能替代哈希校验。若上游未提供独立校验值，明确记录验证限制并经维护者批准后锁定已核验文件的摘要。正常构建不能临时改写锁文件来绕过摘要不匹配。
- 解压到隔离 staging，检查路径穿越与符号链接风险；校验组件存在、可执行架构和版本，失败后清理临时目录。
- 支持 --version 或等价参数、--offline 使用已有校验缓存、输出目录参数、明确退出码；脚本可重复执行，失败不留下被误认成成功的文件。
- 本地和 CI 复用同一套实现，不维护两个不同的打包算法。
- 生成 manifest.json（发行版版本、上游版本、组件摘要、平台、Git 提交、构建时间），在发布包中放置许可证与对应源码信息。
- 根目录 README 给出最少操作的本地构建方式，如 Windows PowerShell 运行 scripts/build-windows.ps1；Mac 执行 bash scripts/build-macos.sh。普通用户获得的是最终安装包，不依赖 Git Bash、PowerShell 命令或 Homebrew 来安装应用。

## 10. 安装包制作

### 10.1 Windows（Inno Setup）

- Inno Setup 在构建阶段编译安装器；普通用户安装不需要 Inno Setup。
- 设置唯一稳定 AppId、版本、应用名称、卸载项、默认安装目标和架构限制。
- 默认当前用户安装，可选择安装位置；桌面快捷方式可选，开始菜单入口必须能启动完整的增强配置。
- 安装结束可勾选立即启动。界面简洁，不运行任何非必要下载。
- 通过明确的 --config-file 与启动器进入应用，避免直接启动原版时加载用户老配置。
- 支持升级覆盖程序文件、保留 profile；若正在运行需提示关窗，支持无交互测试安装（使用 Inno 自带参数）。
- 生成独立便携版 ZIP，所有功能一致，并以独立便携启动器为入口。
- 若有 Authenticode 证书，在 CI 发布前签名并验证。没有证书时允许测试包，但明确提示 Windows SmartScreen 可能告警，不要求用户关闭系统安全功能。

### 10.2 macOS（APP + DMG）

- 使用 APP bundle，含正确的 Info.plist、可执行引导程序、资源和图标；安装后相对路径有效。
- 使用 hdiutil 或可靠的原生 DMG 创建工具，提供应用及 Applications 链接；用户拖拽安装即可。
- 校验嵌套组件及全部 Mach-O 架构/动态依赖；不能在 arm64 包中混用不可用的 x64 组件而不说明 Rosetta 依赖。
- 支持开发版/正式版两种状态：开发版可使用合适的本地签名或明确标注未公证；正式对外分发需要按 Apple 当前规则使用 Developer ID 签名、对嵌套代码从内到外签名、notarize 和 staple，并验证 Gatekeeper。签名凭据由用户提供到 CI secrets。
- 不使用关闭 Gatekeeper、批量删除 quarantine 属性等方式掩盖签名或公证问题；缺少开发者证书时如实记录为正式发布阻塞，允许提供仅供开发验证的未公证构建。
- 升级时只替换 APP，本地数据保持不变。

## 11. GitHub Actions 自动构建与发版

### 11.1 流程

```text
push / pull_request / workflow_dispatch
          |
          +-- 配置/锁文件/脚本检查
          +-- Windows 原生 runner -> 组装 -> 测试 -> EXE / ZIP
          +-- macOS 原生 runner   -> 组装 -> 测试 -> APP / DMG
          |
          +-- 上传各平台测试日志和产物

版本 tag / 手动发布（需明确授权）
          |
          +-- 使用固定锁文件执行所有平台构建
          +-- 必须通过 P0 测试
          +-- 签名 / 公证（正式版）
          +-- 生成 SHA256SUMS 与 manifest
          +-- 聚合产物
          +-- 创建本仓库 GitHub Release
```

- Windows 使用 GitHub 托管 Windows runner；Mac 使用实际匹配 arm64/x86_64 的 runner 或经验证的交叉构建方案。不要只写 macos-latest 就假定其架构，CI 输出 uname -m 并断言。
- workflow 支持 workflow_dispatch；CI 使用最小权限，只有创建本仓库 Release 的 job 需要 contents: write。第三方 Action 固定可信 commit SHA 或按仓库的安全策略固定版本。PR 不接触生产签名密钥。
- 构建产物通过 Actions artifact 传递到发布 job；任何必需平台失败都不发布完整正式版。
- 普通 CI 无签名凭据时允许调试 artifact；正式稳定版不得在无必要签名、公证或明确发布条件的情况下冒充已满足完整体验的产物。
- 不将 GitHub Token、签名证书、Apple 密钥等写入仓库、日志或安装包。
- 正式发版采用独立的版本号及 tag，发布说明明确上游版本和本发行版的变化。

建议产物名称（版本号及实际架构替换占位）：
```text
WezTermPlus-vX.Y.Z-windows-x64-setup.exe
WezTermPlus-vX.Y.Z-windows-x64-portable.zip
WezTermPlus-vX.Y.Z-macos-arm64.dmg
WezTermPlus-vX.Y.Z-macos-x64.dmg
SHA256SUMS.txt
manifest.json
```

如果所有 Mac 组件确认为 Universal 且两个架构都通过验证，允许改为一个 macos-universal.dmg。不要把仅 arm64 的包标成 Universal。

### 11.2 上游版本自动跟进

实现 check-upstream.yml，可每天定时检查官方 WezTerm 稳定 Release、Clink、Git 与插件的可用更新：
1. 只在 CI 中检查，不在用户启动时检查。
2. 新版产生候选依赖锁变更，并生成可审查的 PR 或报告；重新获取并审核来源、校验值、许可证。
3. 自动执行双平台构建及验收。
4. 测试通过且维护者批准后合并、打 tag，再创建新版本。可在后续设立经授权的全自动发布策略，但禁止仅因为发现新版就不经验证发布。
5. 依赖或 API 变化失败时保留旧的可用版本，输出错误信息，避免影响用户旧安装。
6. README 记录如何重新构建任一历史版本、手动回滚以及识别上游与本发行版版本。

## 12. 性能要求与验收

以下数值是工程目标，不是实测承诺。对相同硬件、相同 WezTerm 版本、相同本地工作目录，和官方 WezTerm + 原生 Shell 基线对比；测量多轮冷启动与热启动，记录中位数、P95、机器和版本、是否杀毒扫描或磁盘缓存。区分启动第一帧和 Shell 真正可输入的时间。

| 项目 | 目标 |
|---|---|
| 热启动到可输入的额外开销 | 相对基线优先控制在 200–300 ms 内 |
| 新标签/分屏额外开销 | 相对基线优先控制在 150 ms 内 |
| 普通本地目录及常规仓库 | Git 分支显示不产生每条命令的外部 Git 子进程 |
| 大型 Git 仓库 | 提示符不全量扫描工作区，输入、切页持续流畅 |
| 高频键入 | 无阻塞联网、无同步大型命令检查 |
| 启动时网络请求 | 0 个本发行版主动请求（用户命令行为除外） |
| 进程模型 | WezTerm 原生 + Shell 必要组件；不额外持久化后台服务 |

如果指标未达成，分析实际瓶颈并记录，不伪造测试数值。优先减少磁盘扫描、Clink 脚本加载、Zsh compinit 缓存失效、Git 状态查询。禁止用删除 P0 功能或关闭安全软件来掩盖问题。

### 12.1 必测清单

在实际干净环境和已有开发环境中分别验证：

- [ ] Windows 新用户环境，无 Cmder、无 Clink、无 Git、无 Git Bash，离线安装后打开即可进行 Git 操作和补全。
- [ ] macOS M1/M4 或对应 arm64 环境，新用户不依赖 Homebrew/Xcode CLI Tools，完整版离线安装后可运行 Git。无真实 Git 时不能把 Apple stub 判断为通过。
- [ ] macOS x64 或 Universal 的 x64 同类测试；未具备环境就明确标注未验证。
- [ ] 默认主题、字体、中文路径与输入、窗口按钮、大小调整均可用，4K 高 DPI 无严重模糊。
- [ ] 无选区 Ctrl+C 能终止 ping/Node 等前台进程；有选区时复制；粘贴、选中复制、右键、标签和分屏快捷键正确。
- [ ] 输入 git che 后 Tab 能补全；输入 git switch 后能补全真实分支；历史输入产生行内灰字，Right/End 接受；输入不存在命令有相应的高亮区分。
- [ ] Git 普通目录、普通仓库、子目录、worktree、submodule、detached HEAD、未提交的新分支、非标准仓库、权限异常处理正常；cd 或切换分支后更新，非 Git 目录不显示上一仓库分支。
- [ ] 新标签、分屏继承当前目录；路径带空格和中文，支持安装在其他磁盘及搬家后的便携目录。
- [ ] 离线打开多个标签与分屏，没有额外下载；无 Git status 全量扫描导致大仓库提示符卡顿。
- [ ] 旧 Cmder、Clink、Git、原版 WezTerm 并存；macOS 已有 .zshrc / Oh My Zsh 时不会被覆盖；用户自定义 Node/Volta 等 PATH 可以通过扩展配置接入。
- [ ] 升级、重装保留历史、用户覆盖文件及设置；卸载不删除系统工具或无关用户数据。
- [ ] 锁文件校验错误、下载失败、未知 CPU 架构、GPU backend 不支持等情况下给出明确错误或降级方式。
- [ ] Windows 包可安装/卸载，ZIP 可迁移；Mac DMG 安装后 Finder 和 Dock 启动正常，正式版签名/公证结果已核验。
- [ ] 所有发布文件可以解压或挂载，SHA256 正确，各平台实际组件版本和架构正确。

### 12.2 测试实现方式

- 单元测试：版本锁解析、资产匹配、路径定位、配置生成、用户设置合并、Git HEAD 解析。
- 集成测试：用临时目录建立 Git 仓库及分支、worktree、detached HEAD；模拟大仓库目录及中文空格路径；校验 Clink 设置、脚本目录和 Zsh 加载。
- 原生 runner 上执行 WezTerm 配置/键位检查（例如 wezterm --config-file ... show-keys，并检查错误输出）、Git 和 Clink 版本检查、Zsh 语法与插件加载检查。
- GUI 手工测试：在真实或可交互的干净 VM/设备上验证安装、首个提示符、快捷键、自动补全、窗口与启动延迟。Headless CI 不能替代真实桌面测试。
- docs/test-report.md 逐项记录 PASS / FAIL / NOT TESTED、执行环境、命令、证据及已知问题。未验证的 Windows/macOS 功能不能被标成 PASS。

## 13. 开源依赖、名称与发布合规

所有二进制和脚本仅从明确的开源上游获取。WezTerm 为 MIT 许可，Clink 为 GPL-3.0，Git 为 GPL-2.0 系列许可（以所用版本及具体组件为准），其他插件和字体按实际文件核对。CI 应收集并随包交付许可证、版权声明、第三方组件清单，遵守有关对应源码提供或获取方式的义务；尤其不要仅复制 GPL 许可证文本就认为完成了二进制再分发义务。对于自行构建的 Git，保留准确源码引用、补丁及构建方法。此节是实施检查项，不替代适用的许可审核。

使用独立发行版应用名称、标识和版本号，明确声明非官方 WezTerm。不要使用来源不明的商业主题、字体或图标，不使用用户真实身份、Git 凭据、私钥作为默认数据。

## 14. 开发阶段与交付顺序

### 阶段 A：基础架构
建立最小独立仓库、依赖锁、公共 Lua 配置、路径规范，生成可用的本地 staging。确认上游二进制能运行、Lua 配置真实加载，编写 README 和构建入口。

### 阶段 B：Windows P0
完整集成 Clink、补全、PortableGit、Git 分支提示、键位、独立用户数据。实现便携 ZIP、Inno Setup 安装版，验证干净 Windows 和已有 Cmder/Clink 并存。

### 阶段 C：macOS P0
集成独立 Zsh、补全、高亮、建议、Git 分支和 App 引导程序；先验证开发版，再完成可重定位 Git 与离线完整包、DMG 及实际架构测试。Mac 正式分发签名/公证所需证书由维护者提供。

### 阶段 D：CI 与发行
实现原生平台的 Actions 工作流、测试、产物聚合与 SHA256、上游检查、版本说明、可回滚发布。未提供 GitHub 远程权限或签名凭据时，提交可执行的工作流及配置说明，不假装已发布。

### 阶段 E：验收与性能优化
按第 12 节逐项核查；记录基线、实际性能、兼容性风险与未测试项，修复主要问题。最后向用户给出最短的构建/安装命令与实测结果。

最终交付必须包含：
1. 完整、可维护的源码仓库（包括实际配置和脚本）。
2. Windows x64 EXE、便携 ZIP；Mac arm64/x64 或经验证的 universal DMG（在环境允许时实际构建，否则提供 CI 结果及待完成项）。
3. GitHub Actions 构建、升级检查和发布工作流。
4. README、配置说明、构建与发布指南、许可证/源码清单、实际测试报告。
5. 已完成、未完成、阻塞事项列表；严禁声称尚未测试的部分已经稳定可用。

## 15. 官方参考资料

实施时请重新核对所用版本的文档及发行资产。

- WezTerm 官方仓库：https://github.com/wezterm/wezterm
- Windows 安装/portable ZIP/Inno Setup：https://wezterm.org/install/windows.html
- macOS 安装/Universal：https://wezterm.org/install/macos.html
- 配置定位与优先级：https://wezterm.org/config/files.html
- 默认 Shell：https://wezterm.org/config/lua/config/default_prog.html
- 环境变量：https://wezterm.org/config/lua/config/set_environment_variables.html
- 字体与自带字体：https://wezterm.org/config/fonts.html
- 窗口装饰：https://wezterm.org/config/lua/config/window_decorations.html
- 键位检查：https://wezterm.org/cli/show-keys.html
- Shell integration：https://wezterm.org/shell-integration.html
- Clink 官方仓库：https://github.com/chrisant996/clink
- Clink API、设置、profile、Git 与行内建议：https://chrisant996.github.io/clink/clink.html
- Clink 补全仓库：https://github.com/vladimir-kotikov/clink-completions
- Git for Windows：https://github.com/git-for-windows/git
- PortableGit 无交互解压：https://gitforwindows.org/zip-archives-extracting-the-released-archives.html
- Git 官方源码：https://github.com/git/git
- Git CLI 环境变量：https://git-scm.com/docs/git
- Zsh Autosuggestions：https://github.com/zsh-users/zsh-autosuggestions
- Zsh Syntax Highlighting：https://github.com/zsh-users/zsh-syntax-highlighting
- Apple Command Line Tools：https://developer.apple.com/documentation/xcode/installing-the-command-line-tools
- Apple 签名：https://developer.apple.com/documentation/xcode/creating-distribution-signed-code-for-the-mac
- Apple 公证：https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution
- Inno Setup：https://jrsoftware.org/isinfo.php
- GitHub Actions runner：https://docs.github.com/en/actions/how-tos/manage-runners/github-hosted-runners/use-github-hosted-runners
- GitHub Actions 工作流：https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax

---

**现在开始执行本项目。** 先检查当前仓库，给出简洁的实施计划与检测到的约束，然后按阶段连续完成代码、配置、构建、测试。重点不是再给用户一堆需要手动执行的 Clink/Zsh 配置命令，而是让安装包本身具备所有默认能力。
