# VibeClock 用户反馈收集与持续迭代指南

## 1. 已内置的用户需求收集闭环
1. **应用内一键直达入口**：弹窗底部集成 **`💡 提建议`**（跳转 GitHub Issue 模板选择器）与 **`★`**（跳转 GitHub 主页），让高频使用者遇到需求或 Bug 时 1 秒提交，不需要手动找仓库地址。
2. **结构化 GitHub Issue Forms**：
   - `feature_request.yml`：下拉框直接收集用户想新增的 AI 平台（如 Cursor / Windsurf / Copilot / Cline）、操作系统与具体诉求。
   - `bug_report.yml`：自动规范收集系统版本、版本号与复现步骤。
   - `config.yml`：引导大众在 **GitHub Discussions** 用 `👍` 给想要的新功能投票，按赞数排优先级。
3. **社区评论区归档**：在 Linux.do、V2EX、小红书和 X 帖子评论区收到的高频需求（例如“支持 Cursor 配额”、“支持自定义 5h 阈值”），直接转成 GitHub Issue 打上 `community-request` 标签。

## 2. AI 辅助每周快速迭代工作流
1. 一键拉取最新未解决的用户需求与 Bug：
   ```zsh
   gh issue list --repo jackyzhu-chiyu/VibeClock --state open --limit 30
   ```
2. 按 `👍` 点赞数与重复提及次数排定下个版本（如 `v1.2.0`）的 2~3 个核心改动。
3. 在本地修改代码并跑通 `Tests/run_tests.swift`，提交后打新 Tag：
   ```zsh
   git tag v1.2.0 && git push origin main --tags
   ```
4. GitHub Actions（`.github/workflows/release.yml`）会自动构建 macOS `.zip`/`.dmg` 与 Windows `.zip` 并发布新版 Release，然后在原帖子回复“已支持，欢迎更新到 v1.2.0”触发二次传播。
