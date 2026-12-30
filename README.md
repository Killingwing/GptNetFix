# GptNetFix

> Windows 上给 ChatGPT 桌面端、Codex 和 Skydive 使用的按应用网络修复工具：**Clash 保持规则模式、TUN 保持关闭、Windows 系统代理保持开启**。其他软件照常走 Clash；ChatGPT/Codex/Skydive 额外获得兼容代理层。

![GptNetFix 已启用](assets/screenshot-enabled.png)

**简体中文** | 当前版本：**1.0.7** | 平台：Windows 10/11 x64

[下载 Windows 安装包（GitHub Releases）](https://github.com/Killingwing/GptNetFix/releases/tag/v1.0.7) · [问题反馈](https://github.com/Killingwing/GptNetFix/issues)

> 非 OpenAI 官方工具。启用时会重启 ChatGPT（以及已运行的 Skydive），请先保存工作。本工具不收集或上传凭据。

## 它解决什么问题

只开 Clash“系统代理”时，ChatGPT 实时语音的 UDP、Skydive 的电脑控制连接以及部分 Codex 子进程可能不按预期走代理；开 TUN 又会接管全部流量。GptNetFix 的取舍是：

- **不动 Clash 的模式、节点、规则或 TUN**，也不改 Windows 的“系统代理”开关。Chrome、Edge、微信、QQ 等其他软件继续走你原来的 Clash + 系统代理。
- **增加用户级代理环境**：在 `HKCU\Environment` 写入 `HTTP_PROXY`、`HTTPS_PROXY`、`ALL_PROXY`（`http://127.0.0.1:7897`）及 `NO_PROXY`，并设置 WinHTTP 代理到同一 Clash 本地入口。这覆盖新版 ChatGPT/Skydive 中不读取 `.codex/.env` 或绕过普通按进程重定向的流量。原值会先备份，关闭时恢复。
- **ProxyBridge 隐藏引擎**：按程序名接管 `ChatGPT.exe`、`codex.exe`、`codex-code-mode-host.exe`、`Skydive.exe` 的 TCP/UDP，把能捕获的连接送到 Clash SOCKS5 `127.0.0.1:7897`。
- **自动重启 ChatGPT**，让新进程继承用户级代理环境；Skydive 旧实例会关闭，不自动重开（避免消耗试用额度），需要时从 ChatGPT 手动打开。
- 通过 Clash 代理查询 Cloudflare DoH，维护 OpenAI 相关域名的干净解析并刷新 DNS。
- 无托盘、无任务栏按钮；启用/关闭完成后窗口自动关闭。支持“先开 GptNetFix、后开 ChatGPT”：未检测到 ChatGPT 时显示等待界面，检测到后自动启用并隐藏。

## 界面预览

| 已启用 | 等待 ChatGPT 启动 |
| :---: | :---: |
| ![已启用](assets/screenshot-enabled.png) | ![等待 ChatGPT](assets/screenshot-waiting.png) |

## 环境要求

- Windows 10/11 x64。
- 已安装并运行 **Clash Verge 系列**，使用其默认混合端口 `127.0.0.1:7897`（同时支持 HTTP 与 SOCKS5/UDP）。
- Clash 处于 **规则（rule）模式**、**TUN 关闭**；建议 Windows 系统代理保持开启。
- 节点需支持 UDP 转发（SOCKS5 UDP ASSOCIATE），否则语音类 UDP 无法保证可用。
- 管理员权限用于安装内置 ProxyBridge 4.4.0、注册按需提权任务及设置 WinHTTP；无开机/登录常驻后台。

## 安装与使用

从 GitHub Releases 下载 `GptNetFix-Setup-1.0.7.exe`（仓库内 `release/GptNetFix-Setup-1.0.7.exe`）运行。安装向导支持选择目录、勾选是否创建桌面快捷方式。

两种启动顺序都支持：

1. **先开 Clash，再开 ChatGPT，再开 GptNetFix**：界面显示“当前未启用”，点“启用 GptNetFix”。它会配置代理层、启动隐藏引擎、自动重启 ChatGPT。之后需要在 ChatGPT 里用 Skydive 时手动打开即可。
2. **先开 GptNetFix（ChatGPT 未运行）**：显示“检测不到 GPT”，等待期间不改任何网络/代理设置；打开 ChatGPT 后自动完成启用并隐藏。脚本会再重启一次 ChatGPT 让新环境生效。

再次双击桌面图标：若已启用会显示“已启用”，可点“关闭 GptNetFix”停止隐藏引擎并恢复启用前的环境变量和 WinHTTP 设置。它不会改变你的 Windows 系统代理开关或 Clash 规则/TUN。

## 启用后做了什么

1. 只读探测 Clash 控制管道，确认当前为 `rule` 模式、`tun.enable=false`、`7897` 在监听。**不调用任何修改 Clash 的接口。**
2. 首次启用把 `HKCU\Environment` 四个代理变量和 `netsh winhttp show proxy` 状态备份到 `%LOCALAPPDATA%\GptNetFix\proxy_layers.state.json`。
3. 写入用户级 `HTTP_PROXY/HTTPS_PROXY/ALL_PROXY=http://127.0.0.1:7897`、`NO_PROXY=localhost,127.0.0.1,::1`；广播 `WM_SETTINGCHANGE(Environment)`；设置 WinHTTP 代理 `127.0.0.1:7897` 并带本地/内网绕过列表。**不写 `ProxyEnable`/`ProxyServer`。**
4. 通过 Clash 查询 Cloudflare DoH 更新 hosts 的 OpenAI 干净解析区块并刷新 DNS。
5. 启动隐藏 ProxyBridge CLI（四进程、TCP/UDP、`127.0.0.1:7897` SOCKS5）。
6. 关闭旧 Skydive；如 ChatGPT 在运行，通过 Explorer 的 `shell:AppsFolder` 重新激活它，使新进程继承用户级代理环境。Skydive 不自动重开。
7. 写入启用状态并自动隐藏窗口。

关闭时：停止引擎、恢复备份的四个用户环境变量、广播环境变更；若原 WinHTTP 是直连则 `netsh winhttp reset proxy`；删除启用状态与备份；**Windows 系统代理和 Clash 始终不改**。

## 已实测（2026-12-30，Windows 11 x64 中文环境）

环境：Clash Verge 系内核、规则模式、TUN 关闭、Windows 系统代理 `127.0.0.1:7897` 保持开启，ChatGPT 桌面版 `26.1218.14179.0`。

- 启用后 `ProxyEnable=1` 保持不变；Chrome、QQ、Clash 等应用正常联网，经 Clash HTTP 入口访问 Google 返回 HTTP 204。
- ChatGPT 29 条已建立 TCP 连接全部指向本地 `127.0.0.1:7897`，界面正常加载；Clash 活跃连接中同时存在 `ChatGPT.exe` 与 `Skydive.exe`。
- 写入用户级代理环境并重启后，Skydive 的 3 条已建立 TCP 连接全部走 `127.0.0.1:7897`（Clash 显示 `Skydive.exe → chatgpt.com` 规则 `Match` 经节点转发），顶栏不再报 “Couldn’t connect to Skydive”，麦克风/控制按钮可用。
- ProxyBridge 引擎能捕获 ChatGPT/Codex/Skydive 的部分 TCP/UDP；同时确认高完整性（uiAccess）的 Skydive 并非所有流量都能被 WinDivert 按进程识别，因此 1.0.7 增加了用户级代理环境 + WinHTTP 的兼容路径。

> 实测只覆盖作者当前机器与节点；其他 Clash 客户端、端口、系统版本、代理节点或 ChatGPT 更新可能需要调整。如果 Clash 端口不是 `7897`，请同时修改 `engine/GptNetFix.pbprofile` 与 `engine/GptNetFix.ps1` 中代理地址/端口。

## 排错

- 日志：`%LOCALAPPDATA%\GptNetFix\gptnetfix.log`（安装日志同目录 `install.log`）
- 用户环境备份：`%LOCALAPPDATA%\GptNetFix\proxy_layers.state.json`
- 如果启用后其他网站突然不能开：先确认 Clash 的 Windows“系统代理”仍开启且 Clash 正在运行；GptNetFix 1.0.7 不会关闭它。
- 若 Skydive 仍提示无法连接：确认 ChatGPT/Skydive 是在启用**之后**重新启动的，并检查 `netsh winhttp show proxy` 和用户环境变量是否指向 `127.0.0.1:7897`。
- 卸载：Windows 应用列表卸载 GptNetFix，或运行安装目录的 `unins000.exe`；卸载脚本会关闭引擎并清理任务。

## 从源码构建

需要 Windows PowerShell 5.1+、.NET Framework 4.x 自带 `csc.exe`、[Inno Setup 6](https://jrsoftware.org/isinfo.php)。

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\build.ps1
```

构建脚本调用 `csc.exe` 编译 `src/GptNetFix.cs`（使用 `assets/GptNetFix.ico` 同时作为 exe 图标并嵌入为资源名 `GptNetFix.assets.logo`），生成 `build/app/launch.vbs`，再调用 Inno Setup 生成 `dist/GptNetFix-Setup-1.0.7.exe`，同步到 `release/` 并更新 `release/SHA256SUMS.txt`。

## 项目结构

```text
.
├─ src/GptNetFix.cs              # WinForms 界面、状态检测、等待 ChatGPT 自动启用
├─ engine/
│  ├─ GptNetFix.ps1              # 启用/关闭/状态、Clash 只读探测、DNS、代理环境、重启逻辑
│  ├─ GptNetFix.pbprofile        # ProxyBridge 四条按文件名 TCP/UDP 规则
│  ├─ InstallTasks.ps1           # 安装任务、提权按需入口、清理依赖图标
│  └─ UninstallTasks.ps1         # 卸载任务
├─ installer/GptNetFix.iss       # Inno Setup 脚本（可选安装目录、桌面快捷方式）
├─ assets/                       # GN 图标、预览图、界面截图
├─ vendor/                       # ProxyBridge 4.4.0 安装包与 MIT 许可证
├─ build.ps1                     # 一键编译/出安装包
├─ release/                      # 发行安装包、Release 说明、SHA256SUMS
├─ UPLOAD_TO_GITHUB.md           # 给上传者的步骤
├─ CHANGELOG.md / THIRD_PARTY_NOTICES.md / LICENSE
```

## 安全与限制

- 启用会写当前用户的四个环境变量、WinHTTP 代理、hosts 中 OpenAI 相关映射，并重启 ChatGPT（关闭旧 Skydive）。关闭会恢复环境备份。**请先保存工作并确认接受这些改动。**
- 环境变量和 WinHTTP 是用户/系统级设置，影响范围不限于 ChatGPT；本工具将它们指向同一个 Clash 本地代理入口，其他依赖这些设置的软件也会走 Clash。Windows 系统代理设置本身不被修改。
- 不支持 HTTP 代理的 UDP 或节点不支持 UDP ASSOCIATE 时，实时语音仍可能不可用；可在 ProxyBridge 文档中确认代理 Test 4。
- 本项目不是 OpenAI 官方工具，使用第三方代理、订阅或 API 可能受各自条款约束，风险自担。


### 安装前务必了解

- **本版本安装包未进行 Authenticode 数字签名**；请从本项目 Release 下载并核对 SHA-256。内置 ProxyBridge 4.4.0 安装包与[上游官方发布](https://github.com/InterceptSuite/ProxyBridge/releases/tag/v4.4.0_Windows)文件摘要一致。
- 启用、关闭时会停止现有的 ProxyBridge CLI、GUI 和服务；卸载本工具时也会尝试卸载 ProxyBridge，包括此前自行安装的副本。若已将 ProxyBridge 用于其他用途，请先备份配置并避免并用。
- 关闭时会尝试恢复用户级代理环境变量；原 WinHTTP 为直连的情况下会重置为直连，非本地自定义代理通常保持原样，已有本地 WinHTTP 代理的绕过列表不保证精确还原。hosts 中写入的标记区块在卸载流程中清理，普通关闭不会移除。异常退出或恢复失败时需手动检查网络设置。
- 不要分享包含真实代理凭据的环境备份或日志。上文实测结果仅为作者报告：规则模式、TUN 关闭时，ChatGPT 语音流畅、Skydive 可用，YouTube 等日常网站仍正常访问；并非对所有系统、节点或版本的兼容性保证。

## 参与贡献

欢迎在 Issues 提供复现步骤、系统版本、Clash 客户端与端口、ChatGPT 版本及脱敏后的日志，也欢迎提交 Pull Request 改善兼容性、恢复逻辑或界面。请勿公开个人信息、代理订阅或 API 密钥。

## 许可证

GptNetFix 自有代码以 [MIT License](LICENSE) 发布。随安装包分发的 ProxyBridge 4.4.0 为独立 MIT 项目，详见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) 与 `vendor/ProxyBridge-LICENSE.txt`。
