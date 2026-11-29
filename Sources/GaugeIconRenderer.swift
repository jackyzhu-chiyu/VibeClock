import AppKit

enum GaugeIconRenderer {
    static func outerBrandColor(for provider: ProviderID) -> NSColor {
        switch provider {
        case .antigravity:
            return NSColor(calibratedRed: 0.06, green: 0.65, blue: 0.91, alpha: 1.0) // Sky Blue (Weekly)
        case .codex:
            return NSColor(calibratedRed: 0.06, green: 0.73, blue: 0.51, alpha: 1.0) // Emerald (7d)
        case .claude:
            return NSColor(calibratedRed: 0.85, green: 0.47, blue: 0.34, alpha: 1.0) // Terracotta
        case .falAI:
            return NSColor(calibratedRed: 0.93, green: 0.28, blue: 0.60, alpha: 1.0) // Rose-Magenta
        case .deepseekAPI:
            return NSColor(calibratedRed: 0.23, green: 0.51, blue: 0.96, alpha: 1.0)
        case .openrouterAPI:
            return NSColor(calibratedRed: 0.55, green: 0.36, blue: 0.96, alpha: 1.0)
        case .customQuota:
            return NSColor(calibratedRed: 0.96, green: 0.62, blue: 0.04, alpha: 1.0)
        }
    }

    static func innerBrandColor(for provider: ProviderID) -> NSColor {
        switch provider {
        case .antigravity:
            return NSColor(calibratedRed: 0.55, green: 0.36, blue: 0.96, alpha: 1.0) // Indigo-Violet (5h)
        case .codex:
            return NSColor(calibratedRed: 0.02, green: 0.71, blue: 0.83, alpha: 1.0) // Cyan-Teal (5h)
        default:
            return outerBrandColor(for: provider)
        }
    }

    static func colorForRemaining(_ percent: Double, provider: ProviderID? = nil, isInner: Bool = false) -> NSColor {
        if percent <= 15 {
            return NSColor.systemRed
        } else if percent <= 35 {
            return NSColor.systemOrange
        } else if let provider {
            return isInner ? innerBrandColor(for: provider) : outerBrandColor(for: provider)
        } else {
            return NSColor.systemGreen
        }
    }

    static func labelText(
        outerPercent: Double,
        innerPercent: Double?,
        balanceText: String? = nil,
        provider: ProviderID? = nil
    ) -> String {
        if provider?.isBalanceAPI == true, let bal = balanceText, !bal.isEmpty {
            return bal
        }
        let outInt = Int(max(0, min(100, outerPercent)).rounded())
        if let innerPercent {
            let inInt = Int(max(0, min(100, innerPercent)).rounded())
            return "\(inInt)/\(outInt)%"
        }
        return "\(outInt)%"
    }

    static func gaugeWidth(
        outerPercent: Double,
        innerPercent: Double?,
        style: GaugeStyle,
        size: CGFloat = 20,
        balanceText: String? = nil,
        provider: ProviderID? = nil
    ) -> CGFloat {
        guard style == .concentricWithPercent else { return size }
        let text = labelText(
            outerPercent: outerPercent,
            innerPercent: innerPercent,
            balanceText: balanceText,
            provider: provider
        ) as NSString
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .semibold)
        ]
        return size + 3.5 + ceil(text.size(withAttributes: attrs).width)
    }

    static func drawGauge(
        in origin: NSPoint,
        letter: String,
        outerPercent: Double,
        innerPercent: Double?,
        style: GaugeStyle,
        provider: ProviderID? = nil,
        size: CGFloat = 20,
        showCenterLetter: Bool = true,
        balanceText: String? = nil
    ) {
        let clampedOuter = max(0, min(100, outerPercent))
        let clampedInner = innerPercent.map { max(0, min(100, $0)) }
        let outerAccent = colorForRemaining(clampedOuter, provider: provider, isInner: false)

        let pad: CGFloat = 1.4
        let circleRect = NSRect(x: origin.x + pad, y: origin.y + pad, width: size - pad * 2, height: size - pad * 2)
        let center = NSPoint(x: circleRect.midX, y: circleRect.midY)
        let radius = circleRect.width / 2.0

        switch style {
        case .pieDisc:
            NSColor.labelColor.withAlphaComponent(0.14).setFill()
            NSBezierPath(ovalIn: circleRect).fill()

            let displayPct = clampedInner ?? clampedOuter
            let pieColor = clampedInner != nil
                ? colorForRemaining(displayPct, provider: provider, isInner: true)
                : outerAccent

            if displayPct > 0 {
                let startAngle: CGFloat = 90
                let endAngle: CGFloat = 90 - CGFloat(displayPct / 100.0) * 360.0
                let path = NSBezierPath()
                path.move(to: center)
                path.appendArc(withCenter: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: true)
                path.close()
                pieColor.withAlphaComponent(0.86).setFill()
                path.fill()
            }

            let border = NSBezierPath(ovalIn: circleRect)
            border.lineWidth = 1.0
            NSColor.labelColor.withAlphaComponent(0.26).setStroke()
            border.stroke()

            if showCenterLetter {
                drawCenteredLetter(letter, in: circleRect, fontSize: size * 0.42, color: NSColor.labelColor)
            }

        case .concentric, .concentricWithPercent:
            if let innerPct = clampedInner {
                // Concentric Dual-Ring: Outer = Long Period (Weekly), Inner = Short Period (5h)
                let outerLine: CGFloat = max(2.1, size * 0.125)
                let innerLine: CGFloat = max(1.9, size * 0.11)
                let outerRadius = radius - outerLine / 2.0
                let gap = max(1.3, size * 0.07)
                let innerRadius = outerRadius - outerLine / 2.0 - gap - innerLine / 2.0

                // Outer track + arc
                drawRing(center: center, radius: outerRadius, lineWidth: outerLine, percent: clampedOuter, color: outerAccent)

                // Inner track + arc
                let innerAccent = colorForRemaining(innerPct, provider: provider, isInner: true)
                drawRing(center: center, radius: innerRadius, lineWidth: innerLine, percent: innerPct, color: innerAccent)

                if showCenterLetter {
                    let letterSize = max(6.2, innerRadius * 1.1)
                    drawCenteredLetter(letter, in: circleRect, fontSize: letterSize, color: NSColor.labelColor)
                }
            } else {
                // Single ring when only 1 metric exists
                let ringLine: CGFloat = max(2.2, size * 0.13)
                let ringRadius = radius - ringLine / 2.0
                drawRing(center: center, radius: ringRadius, lineWidth: ringLine, percent: clampedOuter, color: outerAccent)
                if showCenterLetter {
                    drawCenteredLetter(letter, in: circleRect, fontSize: size * 0.42, color: NSColor.labelColor)
                }
            }

            if style == .concentricWithPercent {
                let text = labelText(
                    outerPercent: clampedOuter,
                    innerPercent: clampedInner,
                    balanceText: balanceText,
                    provider: provider
                ) as NSString
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .semibold),
                    .foregroundColor: NSColor.labelColor
                ]
                let tSize = text.size(withAttributes: attrs)
                let tPoint = NSPoint(x: origin.x + size + 2.5, y: origin.y + (size - tSize.height) / 2.0 - 0.5)
                text.draw(at: tPoint, withAttributes: attrs)
            }
        }
    }

    private static func drawRing(center: NSPoint, radius: CGFloat, lineWidth: CGFloat, percent: Double, color: NSColor) {
        guard radius > 1 else { return }
        let track = NSBezierPath()
        track.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360, clockwise: false)
        track.lineWidth = lineWidth
        NSColor.labelColor.withAlphaComponent(0.16).setStroke()
        track.stroke()

        if percent > 0 {
            let startAngle: CGFloat = 90
            let endAngle: CGFloat = 90 - CGFloat(percent / 100.0) * 360.0
            let arc = NSBezierPath()
            arc.appendArc(withCenter: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: true)
            arc.lineWidth = lineWidth
            arc.lineCapStyle = .round
            color.setStroke()
            arc.stroke()
        }
    }

    static func renderStatusGauge(
        letter: String,
        outerPercent: Double,
        innerPercent: Double? = nil,
        style: GaugeStyle,
        provider: ProviderID? = nil,
        size: CGFloat = 20,
        showCenterLetter: Bool = true,
        balanceText: String? = nil
    ) -> NSImage {
        let totalWidth = gaugeWidth(
            outerPercent: outerPercent,
            innerPercent: innerPercent,
            style: style,
            size: size,
            balanceText: balanceText,
            provider: provider
        )
        let imgSize = NSSize(width: totalWidth, height: size)
        let img = NSImage(size: imgSize, flipped: false) { _ in
            drawGauge(
                in: .zero,
                letter: letter,
                outerPercent: outerPercent,
                innerPercent: innerPercent,
                style: style,
                provider: provider,
                size: size,
                showCenterLetter: showCenterLetter,
                balanceText: balanceText
            )
            return true
        }
        img.isTemplate = false
        return img
    }

    static func renderCombinedGaugesImage(
        config: AppConfig,
        snapshots: [ProviderID: UsageSnapshot],
        size: CGFloat = 20,
        spacing: CGFloat = 7
    ) -> NSImage? {
        guard config.showBarUsage else { return nil }

        let items: [(ProviderID, Double, Double?, String?)] = config.enabledProviders.compactMap { id in
            guard let snap = snapshots[id],
                  let outer = snap.outerRemainingPercent ?? snap.remainingPercent else { return nil }
            return (id, outer, snap.innerRemainingPercent, snap.balanceText)
        }
        guard !items.isEmpty else { return nil }

        let widths = items.map {
            gaugeWidth(
                outerPercent: $0.1,
                innerPercent: $0.2,
                style: config.gaugeStyle,
                size: size,
                balanceText: $0.3,
                provider: $0.0
            )
        }
        let totalWidth = widths.reduce(0, +) + spacing * CGFloat(max(0, items.count - 1))
        let imgSize = NSSize(width: ceil(totalWidth), height: size)

        let img = NSImage(size: imgSize, flipped: false) { _ in
            var x: CGFloat = 0
            for (idx, (id, outer, inner, bal)) in items.enumerated() {
                drawGauge(
                    in: NSPoint(x: x, y: 0),
                    letter: id.gaugeLetter,
                    outerPercent: outer,
                    innerPercent: inner,
                    style: config.gaugeStyle,
                    provider: id,
                    size: size,
                    showCenterLetter: true,
                    balanceText: bal
                )
                x += widths[idx] + spacing
            }
            return true
        }
        img.isTemplate = false
        return img
    }

    private static func drawCenteredLetter(_ letter: String, in rect: NSRect, fontSize: CGFloat, color: NSColor) {
        let str = letter as NSString
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: fontSize, weight: .bold),
            .foregroundColor: color
        ]
        let tSize = str.size(withAttributes: attrs)
        let point = NSPoint(
            x: rect.midX - tSize.width / 2.0,
            y: rect.midY - tSize.height / 2.0
        )
        str.draw(at: point, withAttributes: attrs)
    }

    static func renderMenuBarAttributedTitle(
        timeText: String,
        config: AppConfig,
        snapshots: [ProviderID: UsageSnapshot]
    ) -> NSAttributedString {
        let result = NSMutableAttributedString()
        let font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .medium)
        result.append(NSAttributedString(string: timeText, attributes: [.font: font]))

        if let combined = renderCombinedGaugesImage(config: config, snapshots: snapshots) {
            result.append(NSAttributedString(string: "  ", attributes: [.font: NSFont.systemFont(ofSize: 7)]))
            let attachment = NSTextAttachment()
            attachment.image = combined
            attachment.bounds = NSRect(x: 0, y: -4.5, width: combined.size.width, height: combined.size.height)
            result.append(NSAttributedString(attachment: attachment))
        }

        return result
    }
}

enum AppMenuBuilder {
    static func buildMainMenu() -> NSMenu {
        let mainMenu = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit VibeClock", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(NSMenuItem.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu
        mainMenu.addItem(editItem)

        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowItem.submenu = windowMenu
        mainMenu.addItem(windowItem)

        return mainMenu
    }
}
