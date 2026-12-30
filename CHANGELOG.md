# Changelog

## 1.0.7 — 2026-12-30

- 修复 1.0.6 下 Skydive 仍提示 “Couldn’t connect to Skydive” 的问题：除 ProxyBridge 按进程转发外，增加用户级 `HTTP_PROXY` / `HTTPS_PROXY` / `ALL_PROXY` / `NO_PROXY` 和 WinHTTP 代理，统一指向 Clash 本地入口 `127.0.0.1:7897`。
- 首次启用备份用户环境和 WinHTTP 原状态到 `%LOCALAPPDATA%\GptNetFix\proxy_layers.state.json`；关闭时恢复，绝不修改 Windows 系统代理开关或 Clash 规则/TUN。
- 启用后通过 Explorer `shell:AppsFolder` 重启 ChatGPT，使新进程继承用户级代理环境；不再传 `--no-proxy-server`。Skydive 只关闭旧实例，仍不自动重开。
- 实测系统代理保持开启时，其他软件正常；Skydive 3 条连接经 Clash 本地入口走节点并恢复可用（控制/麦克风按钮可用）。

## 1.0.6 — 2026-12-30

- **修复启用 GptNetFix 导致其他软件断网的问题**：不再关闭 Windows 系统代理，不再修改 Clash 模式、节点或 TUN；只读检查 Clash 已是规则模式且 TUN 关闭。
- ChatGPT 改用 Windows 应用激活接口 `IApplicationActivationManager` 启动，并传入 Chromium 参数 `--no-proxy-server`；由 ProxyBridge 接管 ChatGPT/Codex/Skydive 的 TCP+UDP，Chrome/Edge/微信等继续使用原系统代理走 Clash。
- 只重启 ChatGPT；Skydive 仅在运行中时关闭旧实例，绝不自动重新打开（避免消耗试用额度）。
- 界面文案更新为“不改系统代理和 Clash · 只接管 ChatGPT/Codex/Skydive”。
- 关闭 GptNetFix 只停止隐藏引擎与状态标记，不改任何系统代理/Clash 设置。

## 1.0.5 — 2026-12-30

- 支持“先打开 GptNetFix、后打开 ChatGPT”的顺序。
- ChatGPT 未运行时显示“检测不到 GPT”，不启动引擎、不修改 Clash 或系统代理。
- 每 0.8 秒检测一次 ChatGPT 主窗口；检测到后自动启用隐藏转发引擎、重启 ChatGPT/Skydive，成功后对话框自动隐藏退出。
- 等待期间可按 Esc、点取消或关闭窗口退出等待。
- 修正界面嵌入图标资源名并更新项目截图与使用说明。

## 1.0.4 — 2026-12-30

- 目标明确为 Clash 规则模式、TUN 保持关闭。
- 使用 ProxyBridge CLI 隐藏引擎，按文件名接管 `ChatGPT.exe`、`codex.exe`、`codex-code-mode-host.exe`、`Skydive.exe` 的 TCP/UDP 流量。
- 启用期间临时关闭 Windows 系统代理，让流量进入 GptNetFix 的按进程转发；关闭时恢复启用前状态。
- 启用后自动重启 ChatGPT/Skydive，使新连接进入转发引擎。
- 动态发现 Clash Verge 命名管道，并维护 OpenAI 相关域名的干净解析。
