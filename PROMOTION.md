# VibeClock 全平台高赞发布文案包

## 1. Linux.do / V2EX（「分享创造」）发帖模板

**标题**：
> [开源] 为了防封号锁美西时区，顺手写了个看北京时间 + AGY/Codex/Claude 同心双环配额的状态栏工具 (macOS & Win)

**正文**：
平时主力用美区纯净环境跑 Claude / Codex / Antigravity，为了防封号把系统时区锁在 `America/Los_Angeles`，看国内时间老得心算 +16 小时；更烦的是几个 Agent 多持换着用，经常不知道哪个 5h 窗口快见底、哪个已经回血满格。

于是顺手撸了一个极简开源状态栏工具 **VibeClock**，专注解决「看时间 + 盯配额 + 护环境」的日常便利度：

> 💡 **100% 纯本地只读公开日志与官方 `agy statusLine` 钩子，不改写任何 CLI 配置、不挂本地代理、不探测未公开内部端口、零遥测。**

![](https://raw.githubusercontent.com/jackyzhu-chiyu/VibeClock/main/assets/hero-banner.png)

- **系统保留美区，状态栏独立看目标时间**：系统继续锁美西，顶栏看北京时间（也支持东京/新加坡/香港/伦敦/柏林/美东/UTC 自由切换）；Mac 上把系统自带时钟改成“模拟”小圆表盘退居二线即可。
- **防封号环境一致性哨兵**：弹窗右上角顺手核对「系统时区 vs 当前代理出口 IP」，一致亮绿灯 `🟢 环境一致 · US`，节点掉线或漂移立刻黄灯提醒 `🟡 出口偏移`。
- **同心双环区分长短周期**：外圈看周额度（Weekly / 7d），内圈看 5h 短窗口；快见底（≤35% 橙 / ≤15% 红）直接变色预警，顶部还会自动提示目前余量最充裕的 Agent，5h 满血重置弹系统通知叫你回来。
- **双端支持**：macOS 为原生 Swift 零后台开销；Windows 10/11 源码附带「任务栏贴靠条 / 托盘弹窗 / 穿透胶囊」三种形态。

**一行体验（macOS Apple Silicon）**：
```zsh
brew tap jackyzhu-chiyu/tap && brew install --cask vibeclock
# 或使用一键安装脚本（自动处理未公证属性并启动）
curl -fsSL https://raw.githubusercontent.com/jackyzhu-chiyu/VibeClock/main/Scripts/install_macos.sh | zsh
```

GitHub 开源地址：https://github.com/jackyzhu-chiyu/VibeClock

抛砖引玉，欢迎大家提 Issue 许愿你想接入的下一个工具（比如 Cursor / Windsurf / Copilot），觉得顺手也求个 Star 支持！

---

## 2. 小红书（严格 3:4 图文：`xhs-1-cover.png` + `xhs-2-rings.png` + `xhs-3-install.png`）

**标题（19字，≤20字红线）**：
> 防封锁美区时区？我写了个AI配额状态栏

**正文（无外链防限流）**：
为了防止 Claude 和各种 AI 工具封号，把电脑系统时区锁在美西的人举个手🙋‍♂️
每天看北京时间还要自己加 16 个小时真的太反人类了，而且几个 AI 轮着写代码，经常写到一半才发现 5 小时额度耗尽了……

于是趁周末自己写了个纯本地的状态栏小组件✨
✅ **系统不动，顶栏只看北京时间**：电脑继续留美西纯净环境，右上角直接看北京/东京时间（把原生时钟调成模拟小圆点就好）
✅ **同心双环盯紧长短周期**：外圈看 7 天周额度，内圈看 5 小时窗口，快见底直接变橙红预警，重置满血弹通知叫你回来
✅ **防封号出口哨兵**：顺手帮你盯着系统时区跟代理出口一不一致，掉线飘了立刻黄灯提示
✅ **纯本地只读完全开源**：不改配置、不抓包、零遥测，Mac 原生 + Win11 三形态都带了

想自取的朋友直接在 GitHub 搜：`jackyzhu-chiyu/VibeClock`
弹窗里还留了「💡提建议」按钮，欢迎许愿你想加的下一个 AI 工具～

#独立开发者 #VibeCoding #ClaudeCode #Codex #Mac效率工具 #开源项目 #程序员日常

---

## 3. X (Twitter) — 双条 Thread（主贴无外链防降权 + 自评放链接）

**Tweet 1（附图 `assets/hero-banner.png`）**：
Got tired of doing +16h mental math because my OS is locked to `America/Los_Angeles` for clean AI coding sessions — while constantly guessing which 5h quota window is about to hit zero.

So I built VibeClock — a tiny native menu bar & Windows tray widget:
• Dual-timezone bar clock without touching your OS timezone
• Concentric rings: Outer = Weekly limit, Inner = 5h window (AGY / Codex / Claude)
• Clean-Env Sentinel: flags system TZ vs outbound IP drift
• Native alerts when <=15% or reset to 100%

Pure Swift (macOS) + .NET (Win). 100% local read-only, zero telemetry, MIT.

Repo & 1-line brew install below 👇

**Tweet 2（立即回复 Tweet 1）**：
GitHub (macOS + Windows releases):
https://github.com/jackyzhu-chiyu/VibeClock

1-line macOS install:
`brew tap jackyzhu-chiyu/tap && brew install --cask vibeclock`

Would love feedback on which agent quota to add next (Cursor / Windsurf / Copilot)! ⭐
