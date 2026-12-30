# WezTerm Plus

独立发行版源码位于 [`wezterm-plus/`](../wezterm-plus/)。

当前工作区同时包含官方 WezTerm 源码树。WezTerm Plus **不修改、不编译** WezTerm Rust 核心，只下载官方已构建产物并做资源整合与二次打包。

构建入口：

```text
Windows:  powershell -File wezterm-plus/scripts/build-windows.ps1
```

macOS 暂不考虑。

在 GitHub 上开启 Actions 后，推送 `wezterm-plus/` 的改动会自动构建 Windows 版，推送 `v*` 标签会自动发布。流程定义在仓库根目录的 `.github/workflows/wezterm-plus-*.yml`。详见 [`wezterm-plus/docs/release.md`](../wezterm-plus/docs/release.md)。
