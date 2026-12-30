# GptNetFix 1.0.7

Windows 上给 ChatGPT 桌面端、Codex、Skydive 使用的按应用网络修复工具。**Clash 保持规则模式、TUN 保持关闭、Windows 系统代理保持开启**——其他软件照常走 Clash，ChatGPT/Codex/Skydive 获得兼容代理层。

## 本版更新

- 修复 1.0.6 下 Skydive 仍提示 “Couldn’t connect to Skydive” 的问题。
- 在 ProxyBridge 按进程 TCP/UDP 转发之外，增加用户级 `HTTP_PROXY` / `HTTPS_PROXY` / `ALL_PROXY` / `NO_PROXY`（`http://127.0.0.1:7897`）及 WinHTTP 代理，覆盖不读取 `.codex/.env` 或绕过按进程重定向的流量。
- 启用时只读检查 Clash 为规则模式且 TUN 关闭；**不修改 Windows 系统代理开关、不修改 Clash 规则/模式/节点/TUN**。
- 首次启用备份用户环境和 WinHTTP 原值，关闭时恢复。
- 自动重启 ChatGPT 使新进程继承代理环境；Skydive 只关闭旧实例，不自动重开，需要时请从 ChatGPT 手动打开。
- 保留：无托盘/无任务栏按钮；“先开 GptNetFix、检测不到 GPT 时等待，打开 ChatGPT 后自动启用并隐藏”；可选安装目录与桌面快捷方式。

## 实测结果

在 Windows 11 x64 中文环境、Clash Verge 系内核规则模式、TUN 关闭、Windows 系统代理开启的条件下：

- 启用后 `ProxyEnable=1` 保持不变；Chrome、QQ 等其他应用正常联网。
- ChatGPT 界面正常加载，TCP 连接走 `127.0.0.1:7897`；Clash 活跃连接同时出现 `ChatGPT.exe` 与 `Skydive.exe`。
- Skydive 的 3 条 TCP 连接经 Clash 节点规则转发，顶栏 “Couldn’t connect to Skydive” 消失，控制/麦克风按钮可用。
- 规则模式 + TUN 关闭全程保持不变。

## 安装

1. 运行 `GptNetFix-Setup-1.0.7.exe`（需要管理员确认；可选安装目录、是否创建桌面快捷方式）。
2. 先正常打开 Clash Verge 并保持规则模式、TUN 关闭、系统代理开启。
3. 建议顺序：**先开 GptNetFix → 再打开 ChatGPT**。若 ChatGPT 已经在运行，GptNetFix 会按需重启它以继承新环境；Skydive 需要时从 ChatGPT 手动打开。
4. 再次双击图标可查看状态；点“关闭 GptNetFix”会停止隐藏引擎并恢复原环境变量和 WinHTTP 设置。

## 注意

- 启用会临时修改 `HKCU\Environment` 的代理变量、WinHTTP 代理与 hosts 中 OpenAI 相关映射，并重启 ChatGPT；请先保存工作。
- 环境变量和 WinHTTP 是用户/系统级设置，依赖它们的其他软件也会走同一个本地 Clash 入口；Windows “系统代理”开关本身不会被修改。
- 默认 Clash 入口为 `127.0.0.1:7897`。若你的端口不同，请同时修改 `engine\GptNetFix.pbprofile` 与 `engine\GptNetFix.ps1`。
- 节点或客户端必须支持 SOCKS5 UDP；不使用 TUN 时实际语音质量仍受节点 UDP 质量影响。
- 仅在作者当前环境实测；不同客户端/节点/版本可能行为不同。非 OpenAI 官方工具，按“现状”提供，无担保。许可证与第三方声明见仓库 `LICENSE`、`THIRD_PARTY_NOTICES.md`。

SHA-256 见 `SHA256SUMS.txt`。

## 发布补充说明

- 作者报告在自己的环境中，Clash 规则模式、TUN 关闭时，ChatGPT 语音流畅，Skydive 可用，YouTube 等日常网页仍可访问；其他环境未保证兼容。
- 本版本安装包未签名，请核对随 Release 提供的 SHA-256；内置 ProxyBridge 文件与上游 GitHub Release 公布的摘要一致。
- 已安装或使用其他 ProxyBridge 配置者请先备份：工具启停时会停止现有 ProxyBridge 进程和服务，卸载时会尝试卸载 ProxyBridge。普通关闭不清理 hosts 标记区块（卸载时清理）；WinHTTP 已有本地代理的绕过列表并非完整备份/还原，异常退出后请检查代理设置。详情见 README。
