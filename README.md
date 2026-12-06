# VibeClock (`BJClockUsageBar`)

[English](README_EN.md) | 简体中文

![Release](https://img.shields.io/github/v/release/jackyzhu-chiyu/VibeClock?color=0ea5e9&label=Release)
![Platform](https://img.shields.io/badge/Platform-macOS%2014%2B%20%7C%20Windows%2010%2F11-10b981)
![Privacy](https://img.shields.io/badge/Privacy-100%25%20Local%20Read--Only-6366f1)
![License](https://img.shields.io/badge/License-MIT-f59e0b)

![VibeClock Preview](assets/hero-banner.png)

专为 **「保留美区纯净系统防封环境 + 多持 AI 编程工具」** 开发者设计的轻量状态栏 / 任务栏小组件。不碰代理网关、不改写任何 CLI 配置文件、不注入进程，让你**不用换系统时区看准确时间，并用同心双环一眼掌握所有主力 AI 的剩余配额与回血时间**。

---

## 核心亮点

1. **防封号系统环境零污染**：保持 macOS / Windows 系统原生美国时区（如 `America/Los_Angeles`）与系统语言不变，状态栏独立显示**北京 / 东京 / 新加坡 / 香港 / 伦敦 / 柏林 / 美东 / UTC** 任选目标时区。
2. **防封号环境一致性哨兵**：自动对比系统当前时区与公网出口 IP 所属国家/时区——代理正常显示 `🟢 环境一致 · US`，一旦节点掉线或漂移立刻黄灯提醒 `🟡 出口偏移`。
3. **同心双环区分长短周期**：
   - **外圈**：长周期周额度（Weekly / 7d）
   - **内圈**：短周期 5 小时窗口（5h）
   - 原生支持 **Antigravity (AGY)**（含 `Gemini` / `3P/Claude` 分池切换）、**Codex**、**Claude**，以及 **`fal.ai`**（只读 `BILLING`/`READONLY` Key 监控美元余额与今日生图/视频模型花费）/ DeepSeek / OpenRouter / 中转站。
4. **极简仪表盘交互 & 自定义防刷屏预警**（`v1.2.1`）：
   - 主面板仅展示活跃数据源，未用源收进 `+ 添加数据源`；底部保留「双环 / 双环+% / 圆盘」与显示开关一键切换，支持卡片内**一键粘贴 Key**、**展开今日模型明细**以及**状态栏右键快捷菜单**。
   - 余额类 API 在状态栏直接显示美元余额（如 `$24.50`）；支持在设置中自定义低额预警阈值（`0%` 关闭 / `5%`–`30%`）与 **6 小时跨重启防刷屏冷却**，右键可一秒静音，并在顶部给出切换建议。
5. **100% 纯本地只读 · 零遥测**：只读读取本机公开日志/官方缓存（`~/.gemini/antigravity-cli/quota-cache.json`、`~/.codex/sessions`、`~/.claude/projects`），不抓包、不探测未公开内部端口、不上传任何数据。

---

## 快速安装

### macOS（Apple Silicon，macOS 14+）

**方式一：一行命令自动安装（自动处理未公证属性并启动）**
```zsh
curl -fsSL https://raw.githubusercontent.com/jackyzhu-chiyu/VibeClock/main/Scripts/install_macos.sh | zsh
```

**方式二：Homebrew Tap**
```zsh
brew tap jackyzhu-chiyu/tap && brew install --cask vibeclock
```

**方式三：手动下载 Releases**
下载 [Releases](https://github.com/jackyzhu-chiyu/VibeClock/releases/latest) 中的 `BJClockUsageBar-macOS-arm64.zip` 或 `.dmg`，拖入 `/Applications` 后如遇未公证提示运行一次：
```zsh
xattr -cr /Applications/BJClockUsageBar.app
```

> 💡 **小技巧**：在 macOS「系统设置 → 控制中心 → 时钟选项」改为 **模拟 (Analog)**，系统仍保持美区时区，本组件的时钟即为顶部主数字时钟。
> 💡 **同步 Antigravity (AGY) 真实配额**：点开组件弹窗 → 点击 **「配置agy钩子」**（或运行 `./Scripts/setup_agy_statusline.sh`），安装官方 `agy` CLI 后即可自动同步真实 5h / 周额度。

---

### Windows 10 / 11（源码位于 `Windows/VibeClock.Win/`）

![Windows Modes](assets/windows-modes.png)

下载 [Releases](https://github.com/jackyzhu-chiyu/VibeClock/releases/latest) 中的 `VibeClock-Windows-x64.zip` 解压直接运行 `VibeClock.exe`（单文件自包含，无需预装 .NET），支持三种桌面形态一键切换：
1. **任务栏贴靠条**（默认）：贴靠 Win11 任务栏右侧，无需点击随时可见。
2. **托盘毛玻璃弹窗**：仅留托盘动态双环图标，点击弹出控制面板。
3. **桌面置顶穿透胶囊**：支持鼠标穿透（`WS_EX_TRANSPARENT`），全屏写代码不挡点击。

---

## 反馈与迭代（欢迎许愿新平台）

- **应用内一键提建议**：点开面板底部 **`💡提建议`** 直接提交需求或 Bug。
- **需求投票**：前往 [GitHub Discussions](https://github.com/jackyzhu-chiyu/VibeClock/discussions) 或 [Issues](https://github.com/jackyzhu-chiyu/VibeClock/issues) 用 `👍` 给你想接入的下一个 AI 工具（Cursor / Windsurf / Copilot / Cline 等）投票！

## 隐私与开源协议

- 配置文件仅保存在本机（macOS：`~/Library/Application Support/BJClockUsageBar/config.json`，`0600` 权限；Windows：`%APPDATA%\VibeClock\config.json`）。
- 基于 [MIT License](LICENSE) 开源。
