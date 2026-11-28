import AppKit

@main
struct GenerateAssets {
    @MainActor
    static func main() async {
        _ = NSApplication.shared
        let outDir = CommandLine.arguments[1]
        let fm = FileManager.default
        try? fm.createDirectory(atPath: outDir, withIntermediateDirectories: true)

        // Build showcase manager state (independent of host files)
        let manager = UsageManager(store: ConfigStore(customURL: fm.temporaryDirectory.appendingPathComponent("gen-\(UUID().uuidString).json")))
        manager.config = AppConfig()
        manager.config.enabledProviders = [.antigravity, .codex, .claude]
        manager.config.showBeijingPrefix = true
        manager.config.gaugeStyle = .concentricWithPercent
        manager.envStatus = EnvSentinel.evaluate(
            systemTZ: TimeZone(identifier: "America/Los_Angeles")!,
            ipCountry: "US",
            ipTimeZoneID: "America/Los_Angeles"
        )
        manager.snapshots = [
            .antigravity: UsageSnapshot(
                provider: .antigravity, available: true,
                statusNote: "Pro · gemini-5h 78% · gemini-weekly 91%",
                todayInputTokens: 0, todayOutputTokens: 0, todayCacheTokens: 0,
                todayCostUSD: nil, todayRequests: 0, balanceText: nil,
                remainingPercent: 78, outerRemainingPercent: 91, innerRemainingPercent: 78,
                quotaWindows: [
                    QuotaWindow(label: "gemini-weekly", remainingPercent: 91, resetsAt: Date().addingTimeInterval(5 * 86400), isLongPeriod: true),
                    QuotaWindow(label: "gemini-5h", remainingPercent: 78, resetsAt: Date().addingTimeInterval(3.5 * 3600), isLongPeriod: false)
                ],
                models: [], updatedAt: Date()
            ),
            .codex: UsageSnapshot(
                provider: .codex, available: true,
                statusNote: "7天窗口 72%(2天20时后重置)",
                todayInputTokens: 42000, todayOutputTokens: 12000, todayCacheTokens: 90000,
                todayCostUSD: nil, todayRequests: 18, balanceText: nil,
                remainingPercent: 72, outerRemainingPercent: 72, innerRemainingPercent: 89,
                quotaWindows: [
                    QuotaWindow(label: "7天窗口", remainingPercent: 72, resetsAt: Date().addingTimeInterval(2.8 * 86400), isLongPeriod: true),
                    QuotaWindow(label: "5h窗口", remainingPercent: 89, resetsAt: Date().addingTimeInterval(2.2 * 3600), isLongPeriod: false)
                ],
                models: [], updatedAt: Date()
            ),
            .claude: UsageSnapshot(
                provider: .claude, available: true,
                statusNote: "今日 36.2K tok · $2.80 / $20.0",
                todayInputTokens: 24000, todayOutputTokens: 12200, todayCacheTokens: 48000,
                todayCostUSD: 2.80, todayRequests: 11, balanceText: nil,
                remainingPercent: 86, outerRemainingPercent: 86, innerRemainingPercent: nil,
                quotaWindows: [], models: [], updatedAt: Date()
            )
        ]

        // 1. Render popover-preview.png
        let vc = PopoverViewController(manager: manager, onOpenPreferences: {}, onOpenSystemClock: {})
        vc.loadView()
        vc.view.appearance = NSAppearance(named: .darkAqua)
        vc.view.layoutSubtreeIfNeeded()
        let pSize = vc.preferredContentSize
        vc.view.frame = NSRect(origin: .zero, size: pSize)
        vc.view.layoutSubtreeIfNeeded()
        let pRep = vc.view.bitmapImageRepForCachingDisplay(in: vc.view.bounds)!
        vc.view.cacheDisplay(in: vc.view.bounds, to: pRep)
        let popImg = NSImage(size: pSize)
        popImg.addRepresentation(pRep)
        try! pRep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(outDir)/popover-preview.png"))

        // 2. Render hero-banner.png (1280 x 720)
        renderHeroBanner(outPath: "\(outDir)/hero-banner.png", popImage: popImg, manager: manager)

        // 3. Render windows-modes.png (1200 x 460)
        renderWindowsModes(outPath: "\(outDir)/windows-modes.png")

        // 4. Render Xiaohongshu 3:4 slides (1080 x 1440)
        renderXHS1Cover(outPath: "\(outDir)/xhs-1-cover.png", popImage: popImg)
        renderXHS2Rings(outPath: "\(outDir)/xhs-2-rings.png")
        renderXHS3Install(outPath: "\(outDir)/xhs-3-install.png")

        print("Generated all assets in \(outDir)")
    }

    static func saveBitmap(width: Int, height: Int, outPath: String, draw: (NSRect) -> Void) {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        draw(NSRect(x: 0, y: 0, width: width, height: height))
        NSGraphicsContext.restoreGraphicsState()
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: outPath))
    }

    static func drawText(_ str: String, at point: NSPoint, size: CGFloat, weight: NSFont.Weight = .regular, color: NSColor, mono: Bool = false) {
        let font = mono ? NSFont.monospacedSystemFont(ofSize: size, weight: weight) : NSFont.systemFont(ofSize: size, weight: weight)
        (str as NSString).draw(at: point, withAttributes: [.font: font, .foregroundColor: color])
    }

    static func drawWrappedText(_ str: String, in rect: NSRect, size: CGFloat, weight: NSFont.Weight = .regular, color: NSColor) {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 6
        let font = NSFont.systemFont(ofSize: size, weight: weight)
        (str as NSString).draw(in: rect, withAttributes: [.font: font, .foregroundColor: color, .paragraphStyle: style])
    }

    static func drawConcentricVector(center: NSPoint, outerR: CGFloat, innerR: CGFloat?, outerPct: Double, innerPct: Double?, outerCol: NSColor, innerCol: NSColor, strokeW: CGFloat) {
        let t1 = NSBezierPath()
        t1.appendArc(withCenter: center, radius: outerR, startAngle: 0, endAngle: 360, clockwise: false)
        t1.lineWidth = strokeW
        NSColor.white.withAlphaComponent(0.14).setStroke()
        t1.stroke()

        let a1 = NSBezierPath()
        a1.appendArc(withCenter: center, radius: outerR, startAngle: 90, endAngle: 90 - CGFloat(outerPct / 100.0) * 360.0, clockwise: true)
        a1.lineWidth = strokeW
        a1.lineCapStyle = .round
        outerCol.setStroke()
        a1.stroke()

        if let innerR, let innerPct {
            let t2 = NSBezierPath()
            t2.appendArc(withCenter: center, radius: innerR, startAngle: 0, endAngle: 360, clockwise: false)
            t2.lineWidth = strokeW * 0.85
            NSColor.white.withAlphaComponent(0.14).setStroke()
            t2.stroke()

            let a2 = NSBezierPath()
            a2.appendArc(withCenter: center, radius: innerR, startAngle: 90, endAngle: 90 - CGFloat(innerPct / 100.0) * 360.0, clockwise: true)
            a2.lineWidth = strokeW * 0.85
            a2.lineCapStyle = .round
            innerCol.setStroke()
            a2.stroke()
        }
    }

    @MainActor
    static func renderHeroBanner(outPath: String, popImage: NSImage, manager: UsageManager) {
        saveBitmap(width: 1280, height: 720, outPath: outPath) { rect in
            let bg = NSGradient(colors: [
                NSColor(calibratedRed: 0.05, green: 0.08, blue: 0.14, alpha: 1.0),
                NSColor(calibratedRed: 0.09, green: 0.14, blue: 0.24, alpha: 1.0)
            ])!
            bg.draw(in: rect, angle: -28)

            // Subtle ambient glow
            let glow = NSBezierPath(ovalIn: NSRect(x: 680, y: 120, width: 520, height: 520))
            NSColor(calibratedRed: 0.06, green: 0.65, blue: 0.91, alpha: 0.10).setFill()
            glow.fill()

            // Top simulated macOS menu bar strip on left
            let barRect = NSRect(x: 56, y: 616, width: 700, height: 46)
            let barPath = NSBezierPath(roundedRect: barRect, xRadius: 12, yRadius: 12)
            NSColor.black.withAlphaComponent(0.55).setFill()
            barPath.fill()
            NSColor.white.withAlphaComponent(0.16).setStroke()
            barPath.lineWidth = 1.2
            barPath.stroke()

            drawText("  Finder   Antigravity   Terminal", at: NSPoint(x: 78, y: 630), size: 15, weight: .medium, color: NSColor.white.withAlphaComponent(0.65))
            drawText("北京 19:28", at: NSPoint(x: 416, y: 629), size: 16, weight: .semibold, color: .white, mono: true)
            drawConcentricVector(center: NSPoint(x: 530, y: 639), outerR: 12, innerR: 7, outerPct: 91, innerPct: 78,
                                 outerCol: NSColor(calibratedRed: 0.06, green: 0.65, blue: 0.91, alpha: 1),
                                 innerCol: NSColor(calibratedRed: 0.55, green: 0.36, blue: 0.96, alpha: 1), strokeW: 3.2)
            drawText("78/91%", at: NSPoint(x: 550, y: 630), size: 14, weight: .semibold, color: NSColor.white.withAlphaComponent(0.92), mono: true)
            drawConcentricVector(center: NSPoint(x: 628, y: 639), outerR: 12, innerR: 7, outerPct: 72, innerPct: 89,
                                 outerCol: NSColor(calibratedRed: 0.06, green: 0.73, blue: 0.51, alpha: 1),
                                 innerCol: NSColor(calibratedRed: 0.02, green: 0.71, blue: 0.83, alpha: 1), strokeW: 3.2)
            drawText("89/72%", at: NSPoint(x: 648, y: 630), size: 14, weight: .semibold, color: NSColor.white.withAlphaComponent(0.92), mono: true)

            // Left Headline & Value Props
            drawText("VibeClock", at: NSPoint(x: 56, y: 515), size: 54, weight: .bold, color: .white)
            drawText("美区防封环境专属 · 多持 AI 配额状态栏", at: NSPoint(x: 58, y: 468), size: 24, weight: .semibold,
                     color: NSColor(calibratedRed: 0.22, green: 0.74, blue: 0.97, alpha: 1.0))

            let bullets = [
                ("01  系统锁美区，状态栏看北京时间", "不污染 OS 时区与指纹，支持东京/伦敦/UTC 任选"),
                ("02  同心双环区分 5h 与周额度", "AGY / Codex / Claude 剩余百分比与回血倒计时"),
                ("03  防封号出口哨兵 + 100% 本地只读", "自动比对系统时区与 IP 出口，零代理注入、零遥测")
            ]
            for (i, (title, sub)) in bullets.enumerated() {
                let y = 370.0 - Double(i) * 95.0
                let card = NSBezierPath(roundedRect: NSRect(x: 56, y: y - 16, width: 690, height: 74), xRadius: 12, yRadius: 12)
                NSColor.white.withAlphaComponent(0.06).setFill()
                card.fill()
                NSColor.white.withAlphaComponent(0.10).setStroke()
                card.lineWidth = 1
                card.stroke()
                drawText(title, at: NSPoint(x: 78, y: y + 24), size: 19, weight: .semibold, color: .white)
                drawText(sub, at: NSPoint(x: 78, y: y - 2), size: 14.5, weight: .regular, color: NSColor.white.withAlphaComponent(0.70))
            }

            drawText("macOS + Windows 11  ·  MIT Open Source  ·  github.com/jackyzhu-chiyu/VibeClock",
                     at: NSPoint(x: 56, y: 46), size: 15, weight: .medium, color: NSColor.white.withAlphaComponent(0.55), mono: true)

            // Right side: Real rendered popover preview scaled cleanly
            let targetH: CGFloat = 620
            let scale = targetH / popImage.size.height
            let targetW = popImage.size.width * scale
            let popRect = NSRect(x: 1280 - targetW - 56, y: (720 - targetH) / 2.0, width: targetW, height: targetH)
            let framePath = NSBezierPath(roundedRect: popRect.insetBy(dx: -3, dy: -3), xRadius: 18, yRadius: 18)
            NSColor.black.withAlphaComponent(0.6).setFill()
            framePath.fill()
            popImage.draw(in: popRect, from: .zero, operation: .sourceOver, fraction: 1.0)
        }
    }

    static func renderWindowsModes(outPath: String) {
        saveBitmap(width: 1200, height: 460, outPath: outPath) { rect in
            let bg = NSGradient(colors: [
                NSColor(calibratedRed: 0.06, green: 0.09, blue: 0.16, alpha: 1.0),
                NSColor(calibratedRed: 0.10, green: 0.15, blue: 0.25, alpha: 1.0)
            ])!
            bg.draw(in: rect, angle: -20)

            drawText("Windows 10 / 11  三种桌面呈现形态自由切换", at: NSPoint(x: 48, y: 400), size: 28, weight: .bold, color: .white)
            drawText("VibeClock.Win (.NET 8 WPF + Tray)  ·  Taskbar Band / Tray Flyout / Desktop Pill",
                     at: NSPoint(x: 48, y: 368), size: 15, weight: .medium, color: NSColor.white.withAlphaComponent(0.65), mono: true)

            let cards: [(String, String, String, NSColor)] = [
                ("1. 任务栏贴靠条 (主推)", "类似 TrafficMonitor 无边框贴靠在 Win11 任务栏右侧，不弹窗也能看北京时间和同心双环。", "北京 19:28  ◎ 78%  ◎ 72%", NSColor(calibratedRed: 0.06, green: 0.65, blue: 0.91, alpha: 1)),
                ("2. 托盘毛玻璃弹窗", "托盘保留动态变色双环图标，点击弹出 Win11 深色面板，直觉勾选模型、看建议与换时区。", "🟢 环境一致 · US  |  ⚡️ 切至 Codex", NSColor(calibratedRed: 0.06, green: 0.73, blue: 0.51, alpha: 1)),
                ("3. 桌面置顶穿透胶囊", "悬浮屏幕右上角且支持 WS_EX_TRANSPARENT 鼠标穿透，全屏写代码不挡点击随时瞄一眼。", "🇨🇳 19:28  AGY 78/91%  Codex 72%", NSColor(calibratedRed: 0.55, green: 0.36, blue: 0.96, alpha: 1))
            ]

            for (idx, (title, desc, badge, accent)) in cards.enumerated() {
                let x = 48.0 + Double(idx) * 376.0
                let cardRect = NSRect(x: x, y: 46, width: 352, height: 290)
                let path = NSBezierPath(roundedRect: cardRect, xRadius: 16, yRadius: 16)
                NSColor.white.withAlphaComponent(0.06).setFill()
                path.fill()
                accent.withAlphaComponent(0.45).setStroke()
                path.lineWidth = 1.5
                path.stroke()

                drawText(title, at: NSPoint(x: x + 22, y: 294), size: 20, weight: .bold, color: .white)
                drawWrappedText(desc, in: NSRect(x: x + 22, y: 155, width: 308, height: 120), size: 15, color: NSColor.white.withAlphaComponent(0.78))

                let pillRect = NSRect(x: x + 22, y: 74, width: 308, height: 48)
                let pill = NSBezierPath(roundedRect: pillRect, xRadius: 10, yRadius: 10)
                accent.withAlphaComponent(0.18).setFill()
                pill.fill()
                drawText(badge, at: NSPoint(x: x + 36, y: 90), size: 13.5, weight: .semibold, color: .white, mono: true)
            }
        }
    }

    @MainActor
    static func renderXHS1Cover(outPath: String, popImage: NSImage) {
        saveBitmap(width: 1080, height: 1440, outPath: outPath) { rect in
            let bg = NSGradient(colors: [
                NSColor(calibratedRed: 0.05, green: 0.08, blue: 0.15, alpha: 1.0),
                NSColor(calibratedRed: 0.10, green: 0.16, blue: 0.28, alpha: 1.0)
            ])!
            bg.draw(in: rect, angle: -45)

            // Big XHS-style top headline
            let tagRect = NSRect(x: 72, y: 1290, width: 380, height: 48)
            let tag = NSBezierPath(roundedRect: tagRect, xRadius: 24, yRadius: 24)
            NSColor(calibratedRed: 0.06, green: 0.65, blue: 0.91, alpha: 0.25).setFill()
            tag.fill()
            drawText("macOS + Windows  开源免费", at: NSPoint(x: 102, y: 1304), size: 22, weight: .semibold,
                     color: NSColor(calibratedRed: 0.35, green: 0.85, blue: 1.0, alpha: 1))

            drawText("防封号锁美区时区？", at: NSPoint(x: 72, y: 1185), size: 64, weight: .bold, color: .white)
            drawText("我写了这个 AI 配额状态栏", at: NSPoint(x: 72, y: 1105), size: 58, weight: .bold,
                     color: NSColor(calibratedRed: 0.22, green: 0.78, blue: 0.98, alpha: 1))
            drawText("不改系统时区看北京时间  ·  同心双环盯紧 5h/周额度", at: NSPoint(x: 72, y: 1045), size: 26, weight: .medium,
                     color: NSColor.white.withAlphaComponent(0.75))

            // Centered large real popover image
            let targetH: CGFloat = 860
            let scale = targetH / popImage.size.height
            let targetW = popImage.size.width * scale
            let popRect = NSRect(x: (1080 - targetW) / 2.0, y: 135, width: targetW, height: targetH)
            let shadow = NSBezierPath(roundedRect: popRect.insetBy(dx: -6, dy: -6), xRadius: 24, yRadius: 24)
            NSColor.black.withAlphaComponent(0.55).setFill()
            shadow.fill()
            popImage.draw(in: popRect, from: .zero, operation: .sourceOver, fraction: 1.0)

            drawText("纯本地只读 · 零代理注入 · MIT 开源", at: NSPoint(x: 270, y: 58), size: 26, weight: .semibold,
                     color: NSColor.white.withAlphaComponent(0.65))
        }
    }

    static func renderXHS2Rings(outPath: String) {
        saveBitmap(width: 1080, height: 1440, outPath: outPath) { rect in
            let bg = NSGradient(colors: [
                NSColor(calibratedRed: 0.06, green: 0.09, blue: 0.17, alpha: 1.0),
                NSColor(calibratedRed: 0.09, green: 0.14, blue: 0.25, alpha: 1.0)
            ])!
            bg.draw(in: rect, angle: -35)

            drawText("同心双环  一眼区分长短周期", at: NSPoint(x: 72, y: 1270), size: 54, weight: .bold, color: .white)
            drawText("告别来回切后台翻配额，多持切换不焦虑", at: NSPoint(x: 72, y: 1205), size: 26, weight: .medium,
                     color: NSColor.white.withAlphaComponent(0.7))

            // Giant dual ring illustration
            let c = NSPoint(x: 540, y: 880)
            drawConcentricVector(center: c, outerR: 210, innerR: 140, outerPct: 82, innerPct: 19,
                                 outerCol: NSColor(calibratedRed: 0.06, green: 0.65, blue: 0.91, alpha: 1),
                                 innerCol: NSColor(calibratedRed: 0.96, green: 0.62, blue: 0.04, alpha: 1), strokeW: 36)
            drawText("19%", at: NSPoint(x: 472, y: 855), size: 60, weight: .bold, color: .white, mono: true)

            let cards: [(String, String, NSColor)] = [
                ("外圈 · 长周期周额度 (Weekly)", "平时保持品牌色，掌握本周总体余量与重置日期。", NSColor(calibratedRed: 0.06, green: 0.65, blue: 0.91, alpha: 1)),
                ("内圈 · 短周期 5 小时窗口 (5h)", "快见底（≤35% 橙 / ≤15% 红）直接变色预警 + 弹通知建议切模型。", NSColor(calibratedRed: 0.96, green: 0.62, blue: 0.04, alpha: 1)),
                ("防封号环境哨兵 + 满血提醒", "随时对比系统时区与出口 IP 是否一致，5h 重置回 100% 通知叫你回来。", NSColor(calibratedRed: 0.06, green: 0.73, blue: 0.51, alpha: 1))
            ]
            for (i, (t, d, col)) in cards.enumerated() {
                let y = 470.0 - Double(i) * 185.0
                let card = NSBezierPath(roundedRect: NSRect(x: 72, y: y, width: 936, height: 155), xRadius: 20, yRadius: 20)
                NSColor.white.withAlphaComponent(0.06).setFill()
                card.fill()
                col.withAlphaComponent(0.55).setStroke()
                card.lineWidth = 2
                card.stroke()
                drawText(t, at: NSPoint(x: 108, y: y + 92), size: 32, weight: .bold, color: .white)
                drawWrappedText(d, in: NSRect(x: 108, y: y + 18, width: 860, height: 64), size: 24, color: NSColor.white.withAlphaComponent(0.78))
            }
        }
    }

    static func renderXHS3Install(outPath: String) {
        saveBitmap(width: 1080, height: 1440, outPath: outPath) { rect in
            let bg = NSGradient(colors: [
                NSColor(calibratedRed: 0.05, green: 0.08, blue: 0.14, alpha: 1.0),
                NSColor(calibratedRed: 0.11, green: 0.15, blue: 0.25, alpha: 1.0)
            ])!
            bg.draw(in: rect, angle: -40)

            drawText("3 步无痛上手（Mac + Win）", at: NSPoint(x: 72, y: 1270), size: 54, weight: .bold, color: .white)
            drawText("100% 开源透明 · 纯本地只读 · 零配置入侵", at: NSPoint(x: 72, y: 1205), size: 26, weight: .medium,
                     color: NSColor(calibratedRed: 0.22, green: 0.78, blue: 0.98, alpha: 1))

            let steps: [(String, String)] = [
                ("Step 1 · 获取开源代码与安装包", "GitHub 搜索仓库：jackyzhu-chiyu/VibeClock\nMac 支持一行 Homebrew 或脚本安装，Win11 提供免安装单文件版"),
                ("Step 2 · 保留美区，缩小原生时钟", "Mac 系统继续锁死 America/Los_Angeles\n在「控制中心 → 时钟选项」改为模拟小圆表盘，顶栏只看北京时间"),
                ("Step 3 · 勾选你在用的 AI Agent", "自由组合 Antigravity (AGY) / Codex / Claude\n开启通知提醒，再也不怕 5h 见底断节奏")
            ]
            for (i, (t, d)) in steps.enumerated() {
                let y = 920.0 - Double(i) * 320.0
                let card = NSBezierPath(roundedRect: NSRect(x: 72, y: y, width: 936, height: 260), xRadius: 24, yRadius: 24)
                NSColor.white.withAlphaComponent(0.07).setFill()
                card.fill()
                NSColor.white.withAlphaComponent(0.14).setStroke()
                card.lineWidth = 1.5
                card.stroke()
                drawText(t, at: NSPoint(x: 108, y: y + 184), size: 34, weight: .bold, color: .white)
                drawWrappedText(d, in: NSRect(x: 108, y: y + 36, width: 860, height: 125), size: 26, color: NSColor.white.withAlphaComponent(0.80))
            }

            drawText("欢迎提 Issue 许愿你想接入的下一个 AI 工具 💡", at: NSPoint(x: 200, y: 120), size: 28, weight: .semibold,
                     color: NSColor(calibratedRed: 0.35, green: 0.85, blue: 1.0, alpha: 1))
        }
    }
}
