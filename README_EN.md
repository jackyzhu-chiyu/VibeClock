# VibeClock (`BJClockUsageBar`)

English | [简体中文](README.md)

![Release](https://img.shields.io/github/v/release/jackyzhu-chiyu/VibeClock?color=0ea5e9&label=Release)
![Platform](https://img.shields.io/badge/Platform-macOS%2014%2B%20%7C%20Windows%2010%2F11-10b981)
![Privacy](https://img.shields.io/badge/Privacy-100%25%20Local%20Read--Only-6366f1)
![License](https://img.shields.io/badge/License-MIT-f59e0b)

![VibeClock Preview](assets/hero-banner.png)

A lightweight, zero-telemetry menu bar (macOS) & taskbar/tray (Windows) companion built for **cross-region developers running multiple AI coding agents** (`Antigravity`, `Codex`, `Claude`) who want to keep their OS timezone clean (e.g., `America/Los_Angeles`) while tracking local time and agent quota limits at a glance.

---

## Highlights

- **Clean System Environment, Home Timezone in Bar**: Keep your OS timezone untouched for account hygiene while displaying **Beijing, Tokyo, Singapore, Hong Kong, London, Berlin, New York, or UTC** in your menu bar / taskbar.
- **Clean-Env Consistency Sentinel**: Passively checks whether your system timezone aligns with your outbound IP timezone (`🟢 Clean · US` vs `🟡 IP Drift`).
- **Concentric Dual-Ring Quota Gauges**:
  - **Outer Ring**: Weekly / 7-day quota
  - **Inner Ring**: 5-hour rolling window
  - Distinguishes **Antigravity (AGY)** (`Gemini` / `3P/Claude` / `Lowest` pool switcher), **Codex** (`~/.codex/sessions` `rate_limits`), and **Claude** (`~/.claude/projects` daily budget), plus **`fal.ai`** (read-only `BILLING`/`READONLY` credit balance & today's model spend), DeepSeek, OpenRouter, and custom relays.
- **Slim Dashboard UX & Anti-Spam Alerts** (`v1.2.1`):
  - Active-only dashboard cards (`+ Add Source` for extras), inline 1-click key paste, live USD balance directly in the menu bar, expandable daily model spend breakdown, quick gauge-style switcher in the popover, and native right-click context menu.
  - Highlights which agent currently has the best headroom, lets you customize the low-quota alert threshold (`0%` off / `5%`–`30%`) with a persistent 6-hour cooldown and 1-click right-click mute, and notifies on 5h reset recovery (`>= 95%`).
- **Notch-Aware Auto-Compact**: Automatically switches to compact icon-only concentric rings when a MacBook notch crowds the menu bar.
- **100% Local Read-Only**: Reads only documented local files/official `agy statusLine` JSON cache. Never injects into processes, never probes undocumented internal RPCs, and never rewrites your CLI configs.

---

## Quick Start

### macOS (Apple Silicon, macOS 14+)

**One-line install (auto-clears Gatekeeper & launches):**
```zsh
curl -fsSL https://raw.githubusercontent.com/jackyzhu-chiyu/VibeClock/main/Scripts/install_macos.sh | zsh
```

**Homebrew Tap:**
```zsh
brew tap jackyzhu-chiyu/tap && brew install --cask vibeclock
```

**Manual Download:**
Grab `BJClockUsageBar-macOS-arm64.zip` or `.dmg` from [Releases](https://github.com/jackyzhu-chiyu/VibeClock/releases/latest), move `BJClockUsageBar.app` to `/Applications`, and run `xattr -cr /Applications/BJClockUsageBar.app` if Gatekeeper prompts.

### Windows 10 / 11 (`Windows/VibeClock.Win/`)

![Windows Modes](assets/windows-modes.png)

Download `VibeClock-Windows-x64.zip` from [Releases](https://github.com/jackyzhu-chiyu/VibeClock/releases/latest) and run `VibeClock.exe` (self-contained `.NET 8` single file). Switch freely between **Taskbar Overlay Band**, **System Tray Flyout**, and **Click-through Topmost Desktop Pill**.

---

## Feedback & Roadmap

Click **`💡Feedback`** inside the popover or open a [Feature Request](https://github.com/jackyzhu-chiyu/VibeClock/issues/new/choose) / vote with `👍` in [Discussions](https://github.com/jackyzhu-chiyu/VibeClock/discussions).

## License

[MIT License](LICENSE)
