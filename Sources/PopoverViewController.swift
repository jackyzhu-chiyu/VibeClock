import AppKit
import Combine

final class ProgressBarView: NSView {
    var progress: Double = 0 { didSet { needsDisplay = true } }
    var barColor: NSColor = .systemGreen { didSet { needsDisplay = true } }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let trackRect = NSRect(x: 0, y: 0, width: bounds.width, height: bounds.height)
        let radius = bounds.height / 2.0

        NSColor.labelColor.withAlphaComponent(0.10).setFill()
        NSBezierPath(roundedRect: trackRect, xRadius: radius, yRadius: radius).fill()

        let clamped = max(0, min(1, progress))
        if clamped > 0 {
            let fillWidth = max(bounds.height, bounds.width * CGFloat(clamped))
            let fillRect = NSRect(x: 0, y: 0, width: fillWidth, height: bounds.height)
            barColor.withAlphaComponent(0.9).setFill()
            NSBezierPath(roundedRect: fillRect, xRadius: radius, yRadius: radius).fill()
        }
    }
}

@MainActor
final class PopoverViewController: NSViewController {
    private let manager: UsageManager
    private let onOpenPreferences: () -> Void
    private let onOpenSystemClock: () -> Void
    private let onSizeChanged: ((NSSize) -> Void)?
    private var cancellables = Set<AnyCancellable>()
    private var clockTimer: Timer?

    private let popoverWidth: CGFloat = 408
    private let contentWidth: CGFloat = 380

    private let mainStack = NSStackView()
    private let bjBigTimeLabel = NSTextField(labelWithString: "")
    private let bjDateSubLabel = NSTextField(labelWithString: "")
    private let localPillLabel = NSTextField(labelWithString: "")
    private let envSentinelBtn = NSButton(title: "", target: nil, action: nil)
    private let listTitle = NSTextField(labelWithString: "")
    private let lastUpdateLabel = NSTextField(labelWithString: "")
    private let advisorBox = NSBox()
    private let advisorLabel = NSTextField(labelWithString: "")

    private var cardBoxes: [ProviderID: NSBox] = [:]
    private var providerChecks: [ProviderID: NSButton] = [:]
    private var providerGaugeViews: [ProviderID: NSImageView] = [:]
    private var providerPctLabels: [ProviderID: NSTextField] = [:]
    private var providerDetailLabels: [ProviderID: NSTextField] = [:]
    private var providerBars: [ProviderID: ProgressBarView] = [:]

    private var providerInnerRows: [ProviderID: NSView] = [:]
    private var providerInnerBars: [ProviderID: ProgressBarView] = [:]
    private var providerOuterLegendLabels: [ProviderID: NSTextField] = [:]
    private var providerInnerLegendLabels: [ProviderID: NSTextField] = [:]

    private let extraStack = NSStackView()
    private let extraToggleBtn = NSButton(title: "", target: nil, action: nil)
    private var showExtras = false

    private let agySlider = NSSlider(value: 100, minValue: 0, maxValue: 100, target: nil, action: nil)
    private var agyCalRow: NSView?
    private let agyHookBtn = NSButton(title: "", target: nil, action: nil)
    private var agyPoolRow: NSView?
    private let agyPoolSeg = NSSegmentedControl(labels: ["最低瓶颈", "Gemini", "3P/Claude"], trackingMode: .selectOne, target: nil, action: nil)
    private let agySyncBtn = NSButton(title: "", target: nil, action: nil)

    private let styleLbl = NSTextField(labelWithString: "")
    private let gaugeStyleSeg = NSSegmentedControl(labels: ["同心双环", "同心环+%", "实心圆盘"], trackingMode: .selectOne, target: nil, action: nil)
    private let prefixCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let secondsCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let showGaugesCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let langToggleBtn = NSButton(title: "EN", target: nil, action: nil)

    private let sysClockBtn = NSButton(title: "", target: nil, action: nil)
    private let feedbackBtn = NSButton(title: "", target: nil, action: nil)
    private let starBtn = NSButton(title: "★", target: nil, action: nil)
    private let moreBtn = NSButton(title: "", target: nil, action: nil)
    private let quitBtn = NSButton(title: "", target: nil, action: nil)

    private let coreProviders: [ProviderID] = [.antigravity, .codex, .claude]
    private let extraProviders: [ProviderID] = [.deepseekAPI, .openrouterAPI, .customQuota]

    init(
        manager: UsageManager,
        onOpenPreferences: @escaping () -> Void,
        onOpenSystemClock: @escaping () -> Void,
        onSizeChanged: ((NSSize) -> Void)? = nil
    ) {
        self.manager = manager
        self.onOpenPreferences = onOpenPreferences
        self.onOpenSystemClock = onOpenSystemClock
        self.onSizeChanged = onSizeChanged
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        let visual = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: popoverWidth, height: 520))
        visual.material = .popover
        visual.blendingMode = .behindWindow
        visual.state = .active
        self.view = visual

        mainStack.orientation = .vertical
        mainStack.alignment = .leading
        mainStack.spacing = 9
        mainStack.edgeInsets = NSEdgeInsets(top: 14, left: 14, bottom: 12, right: 14)
        mainStack.translatesAutoresizingMaskIntoConstraints = false
        visual.addSubview(mainStack)

        NSLayoutConstraint.activate([
            mainStack.topAnchor.constraint(equalTo: visual.topAnchor),
            mainStack.leadingAnchor.constraint(equalTo: visual.leadingAnchor),
            mainStack.trailingAnchor.constraint(equalTo: visual.trailingAnchor),
            mainStack.widthAnchor.constraint(equalToConstant: popoverWidth)
        ])

        mainStack.addArrangedSubview(buildHeroClockCard())
        mainStack.addArrangedSubview(buildAdvisorBanner())

        // Section Header
        let listHeader = NSView()
        listHeader.translatesAutoresizingMaskIntoConstraints = false
        listTitle.font = NSFont.systemFont(ofSize: 11.5, weight: .semibold)
        listTitle.textColor = .secondaryLabelColor
        listTitle.translatesAutoresizingMaskIntoConstraints = false

        lastUpdateLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .regular)
        lastUpdateLabel.textColor = .tertiaryLabelColor
        lastUpdateLabel.alignment = .right
        lastUpdateLabel.translatesAutoresizingMaskIntoConstraints = false

        listHeader.addSubview(listTitle)
        listHeader.addSubview(lastUpdateLabel)
        NSLayoutConstraint.activate([
            listHeader.widthAnchor.constraint(equalToConstant: contentWidth),
            listHeader.heightAnchor.constraint(equalToConstant: 16),
            listTitle.leadingAnchor.constraint(equalTo: listHeader.leadingAnchor),
            listTitle.centerYAnchor.constraint(equalTo: listHeader.centerYAnchor),
            lastUpdateLabel.trailingAnchor.constraint(equalTo: listHeader.trailingAnchor),
            lastUpdateLabel.centerYAnchor.constraint(equalTo: listHeader.centerYAnchor),
            listTitle.trailingAnchor.constraint(lessThanOrEqualTo: lastUpdateLabel.leadingAnchor, constant: -8)
        ])
        mainStack.addArrangedSubview(listHeader)

        for id in coreProviders {
            if let idx = ProviderID.allCases.firstIndex(of: id) {
                mainStack.addArrangedSubview(buildProviderCard(id: id, tag: idx))
            }
        }

        extraToggleBtn.bezelStyle = .inline
        extraToggleBtn.isBordered = false
        extraToggleBtn.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        extraToggleBtn.contentTintColor = .secondaryLabelColor
        extraToggleBtn.target = self
        extraToggleBtn.action = #selector(toggleExtrasClicked)
        mainStack.addArrangedSubview(extraToggleBtn)

        extraStack.orientation = .vertical
        extraStack.alignment = .leading
        extraStack.spacing = 8
        for id in extraProviders {
            if let idx = ProviderID.allCases.firstIndex(of: id) {
                extraStack.addArrangedSubview(buildProviderCard(id: id, tag: idx))
            }
        }
        extraStack.isHidden = !showExtras
        mainStack.addArrangedSubview(extraStack)

        mainStack.addArrangedSubview(makeSeparator())

        // Quick Style & Clock Controls
        let styleRow = NSView()
        styleRow.translatesAutoresizingMaskIntoConstraints = false
        styleLbl.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        styleLbl.textColor = .secondaryLabelColor
        styleLbl.translatesAutoresizingMaskIntoConstraints = false

        gaugeStyleSeg.controlSize = .small
        gaugeStyleSeg.target = self
        gaugeStyleSeg.action = #selector(gaugeStyleChanged)
        gaugeStyleSeg.translatesAutoresizingMaskIntoConstraints = false

        styleRow.addSubview(styleLbl)
        styleRow.addSubview(gaugeStyleSeg)
        NSLayoutConstraint.activate([
            styleRow.widthAnchor.constraint(equalToConstant: contentWidth),
            styleRow.heightAnchor.constraint(equalToConstant: 24),
            styleLbl.leadingAnchor.constraint(equalTo: styleRow.leadingAnchor),
            styleLbl.centerYAnchor.constraint(equalTo: styleRow.centerYAnchor),
            gaugeStyleSeg.trailingAnchor.constraint(equalTo: styleRow.trailingAnchor),
            gaugeStyleSeg.centerYAnchor.constraint(equalTo: styleRow.centerYAnchor)
        ])
        mainStack.addArrangedSubview(styleRow)

        let togglesRow = NSView()
        togglesRow.translatesAutoresizingMaskIntoConstraints = false

        let leftChecks = NSStackView(views: [showGaugesCheck, prefixCheck, secondsCheck])
        leftChecks.orientation = .horizontal
        leftChecks.alignment = .centerY
        leftChecks.spacing = 12
        leftChecks.translatesAutoresizingMaskIntoConstraints = false
        [showGaugesCheck, prefixCheck, secondsCheck].forEach {
            $0.controlSize = .small
            $0.target = self
        }
        showGaugesCheck.action = #selector(toggleShowGauges)
        prefixCheck.action = #selector(togglePrefix)
        secondsCheck.action = #selector(toggleSeconds)

        langToggleBtn.controlSize = .mini
        langToggleBtn.bezelStyle = .rounded
        langToggleBtn.target = self
        langToggleBtn.action = #selector(toggleLanguageClicked)
        langToggleBtn.translatesAutoresizingMaskIntoConstraints = false

        togglesRow.addSubview(leftChecks)
        togglesRow.addSubview(langToggleBtn)
        NSLayoutConstraint.activate([
            togglesRow.widthAnchor.constraint(equalToConstant: contentWidth),
            togglesRow.heightAnchor.constraint(equalToConstant: 20),
            leftChecks.leadingAnchor.constraint(equalTo: togglesRow.leadingAnchor),
            leftChecks.centerYAnchor.constraint(equalTo: togglesRow.centerYAnchor),
            langToggleBtn.trailingAnchor.constraint(equalTo: togglesRow.trailingAnchor),
            langToggleBtn.centerYAnchor.constraint(equalTo: togglesRow.centerYAnchor)
        ])
        mainStack.addArrangedSubview(togglesRow)

        mainStack.addArrangedSubview(makeSeparator())

        // Footer Actions
        let footerRow = NSView()
        footerRow.translatesAutoresizingMaskIntoConstraints = false

        sysClockBtn.target = self
        sysClockBtn.action = #selector(sysClockClicked)
        sysClockBtn.controlSize = .small
        sysClockBtn.translatesAutoresizingMaskIntoConstraints = false

        feedbackBtn.target = self
        feedbackBtn.action = #selector(feedbackClicked)
        feedbackBtn.controlSize = .small
        feedbackBtn.translatesAutoresizingMaskIntoConstraints = false

        starBtn.target = self
        starBtn.action = #selector(starGitHubClicked)
        starBtn.controlSize = .small
        starBtn.toolTip = "Star VibeClock on GitHub"
        starBtn.translatesAutoresizingMaskIntoConstraints = false

        moreBtn.target = self
        moreBtn.action = #selector(prefsClicked)
        moreBtn.controlSize = .small
        moreBtn.translatesAutoresizingMaskIntoConstraints = false

        quitBtn.target = self
        quitBtn.action = #selector(quitClicked)
        quitBtn.controlSize = .small
        quitBtn.translatesAutoresizingMaskIntoConstraints = false

        footerRow.addSubview(sysClockBtn)
        footerRow.addSubview(feedbackBtn)
        footerRow.addSubview(starBtn)
        footerRow.addSubview(moreBtn)
        footerRow.addSubview(quitBtn)
        NSLayoutConstraint.activate([
            footerRow.widthAnchor.constraint(equalToConstant: contentWidth),
            footerRow.heightAnchor.constraint(equalToConstant: 24),
            sysClockBtn.leadingAnchor.constraint(equalTo: footerRow.leadingAnchor),
            sysClockBtn.centerYAnchor.constraint(equalTo: footerRow.centerYAnchor),
            quitBtn.trailingAnchor.constraint(equalTo: footerRow.trailingAnchor),
            quitBtn.centerYAnchor.constraint(equalTo: footerRow.centerYAnchor),
            moreBtn.trailingAnchor.constraint(equalTo: quitBtn.leadingAnchor, constant: -5),
            moreBtn.centerYAnchor.constraint(equalTo: footerRow.centerYAnchor),
            starBtn.trailingAnchor.constraint(equalTo: moreBtn.leadingAnchor, constant: -5),
            starBtn.centerYAnchor.constraint(equalTo: footerRow.centerYAnchor),
            feedbackBtn.trailingAnchor.constraint(equalTo: starBtn.leadingAnchor, constant: -5),
            feedbackBtn.centerYAnchor.constraint(equalTo: footerRow.centerYAnchor)
        ])
        mainStack.addArrangedSubview(footerRow)

        bindManager()
        syncAll()
        updatePreferredSize()
    }

    private func buildHeroClockCard() -> NSBox {
        let hero = NSBox()
        hero.boxType = .custom
        hero.cornerRadius = 11
        hero.borderWidth = 1
        hero.borderColor = NSColor.labelColor.withAlphaComponent(0.10)
        hero.fillColor = NSColor.controlBackgroundColor.withAlphaComponent(0.55)
        hero.contentViewMargins = .zero
        hero.translatesAutoresizingMaskIntoConstraints = false
        hero.widthAnchor.constraint(equalToConstant: contentWidth).isActive = true

        guard let container = hero.contentView else { return hero }

        bjBigTimeLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 21, weight: .bold)
        bjBigTimeLabel.translatesAutoresizingMaskIntoConstraints = false

        bjDateSubLabel.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        bjDateSubLabel.textColor = .secondaryLabelColor
        bjDateSubLabel.lineBreakMode = .byTruncatingTail
        bjDateSubLabel.translatesAutoresizingMaskIntoConstraints = false

        localPillLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .regular)
        localPillLabel.textColor = .secondaryLabelColor
        localPillLabel.translatesAutoresizingMaskIntoConstraints = false

        envSentinelBtn.bezelStyle = .recessed
        envSentinelBtn.controlSize = .mini
        envSentinelBtn.font = NSFont.systemFont(ofSize: 10, weight: .medium)
        envSentinelBtn.target = self
        envSentinelBtn.action = #selector(refreshEnvClicked)
        envSentinelBtn.translatesAutoresizingMaskIntoConstraints = false

        let refreshBtn = NSButton(
            image: NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: "Refresh") ?? NSImage(),
            target: self,
            action: #selector(refreshClicked)
        )
        refreshBtn.bezelStyle = .texturedRounded
        refreshBtn.controlSize = .small
        refreshBtn.translatesAutoresizingMaskIntoConstraints = false

        let gearBtn = NSButton(
            image: NSImage(systemSymbolName: "gearshape", accessibilityDescription: "Settings") ?? NSImage(),
            target: self,
            action: #selector(prefsClicked)
        )
        gearBtn.bezelStyle = .texturedRounded
        gearBtn.controlSize = .small
        gearBtn.translatesAutoresizingMaskIntoConstraints = false

        container.addSubview(bjBigTimeLabel)
        container.addSubview(bjDateSubLabel)
        container.addSubview(localPillLabel)
        container.addSubview(envSentinelBtn)
        container.addSubview(refreshBtn)
        container.addSubview(gearBtn)

        NSLayoutConstraint.activate([
            bjBigTimeLabel.topAnchor.constraint(equalTo: container.topAnchor, constant: 10),
            bjBigTimeLabel.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 12),

            bjDateSubLabel.firstBaselineAnchor.constraint(equalTo: bjBigTimeLabel.firstBaselineAnchor),
            bjDateSubLabel.leadingAnchor.constraint(equalTo: bjBigTimeLabel.trailingAnchor, constant: 7),
            bjDateSubLabel.trailingAnchor.constraint(lessThanOrEqualTo: refreshBtn.leadingAnchor, constant: -6),

            gearBtn.topAnchor.constraint(equalTo: container.topAnchor, constant: 10),
            gearBtn.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -10),
            refreshBtn.centerYAnchor.constraint(equalTo: gearBtn.centerYAnchor),
            refreshBtn.trailingAnchor.constraint(equalTo: gearBtn.leadingAnchor, constant: -4),

            localPillLabel.topAnchor.constraint(equalTo: bjBigTimeLabel.bottomAnchor, constant: 4),
            localPillLabel.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 12),
            localPillLabel.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -9),

            envSentinelBtn.centerYAnchor.constraint(equalTo: localPillLabel.centerYAnchor),
            envSentinelBtn.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -10),
            localPillLabel.trailingAnchor.constraint(lessThanOrEqualTo: envSentinelBtn.leadingAnchor, constant: -6)
        ])

        return hero
    }

    private func buildAdvisorBanner() -> NSBox {
        advisorBox.boxType = .custom
        advisorBox.cornerRadius = 8
        advisorBox.borderWidth = 0.8
        advisorBox.borderColor = NSColor.systemBlue.withAlphaComponent(0.28)
        advisorBox.fillColor = NSColor.systemBlue.withAlphaComponent(0.08)
        advisorBox.contentViewMargins = .zero
        advisorBox.translatesAutoresizingMaskIntoConstraints = false
        advisorBox.widthAnchor.constraint(equalToConstant: contentWidth).isActive = true

        guard let container = advisorBox.contentView else { return advisorBox }
        advisorLabel.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        advisorLabel.textColor = .labelColor
        advisorLabel.lineBreakMode = .byTruncatingTail
        advisorLabel.maximumNumberOfLines = 1
        advisorLabel.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(advisorLabel)

        NSLayoutConstraint.activate([
            advisorLabel.topAnchor.constraint(equalTo: container.topAnchor, constant: 5),
            advisorLabel.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -5),
            advisorLabel.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 10),
            advisorLabel.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -10)
        ])

        return advisorBox
    }

    private func buildProviderCard(id: ProviderID, tag: Int) -> NSBox {
        let box = NSBox()
        box.boxType = .custom
        box.cornerRadius = 10
        box.borderWidth = 1
        box.borderColor = NSColor.separatorColor.withAlphaComponent(0.35)
        box.fillColor = NSColor.controlBackgroundColor.withAlphaComponent(0.50)
        box.contentViewMargins = .zero
        box.translatesAutoresizingMaskIntoConstraints = false
        box.widthAnchor.constraint(equalToConstant: contentWidth).isActive = true
        cardBoxes[id] = box

        guard let container = box.contentView else { return box }

        let vStack = NSStackView()
        vStack.orientation = .vertical
        vStack.alignment = .leading
        vStack.spacing = 6
        vStack.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(vStack)

        let innerWidth = contentWidth - 20
        NSLayoutConstraint.activate([
            vStack.topAnchor.constraint(equalTo: container.topAnchor, constant: 8),
            vStack.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 10),
            vStack.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -10),
            vStack.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -8)
        ])

        let topRow = NSView()
        topRow.translatesAutoresizingMaskIntoConstraints = false

        let check = NSButton(checkboxWithTitle: id.title(manager.config.language), target: self, action: #selector(providerCheckChanged(_:)))
        check.tag = tag
        check.font = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
        check.translatesAutoresizingMaskIntoConstraints = false
        providerChecks[id] = check

        let pctLabel = NSTextField(labelWithString: "—")
        pctLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .bold)
        pctLabel.alignment = .right
        pctLabel.translatesAutoresizingMaskIntoConstraints = false
        providerPctLabels[id] = pctLabel

        let gaugeView = NSImageView()
        gaugeView.translatesAutoresizingMaskIntoConstraints = false
        providerGaugeViews[id] = gaugeView

        topRow.addSubview(check)
        topRow.addSubview(pctLabel)
        topRow.addSubview(gaugeView)
        NSLayoutConstraint.activate([
            topRow.widthAnchor.constraint(equalToConstant: innerWidth),
            topRow.heightAnchor.constraint(equalToConstant: 28),
            check.leadingAnchor.constraint(equalTo: topRow.leadingAnchor),
            check.centerYAnchor.constraint(equalTo: topRow.centerYAnchor),
            gaugeView.trailingAnchor.constraint(equalTo: topRow.trailingAnchor),
            gaugeView.centerYAnchor.constraint(equalTo: topRow.centerYAnchor),
            gaugeView.widthAnchor.constraint(equalToConstant: 28),
            gaugeView.heightAnchor.constraint(equalToConstant: 28),
            pctLabel.trailingAnchor.constraint(equalTo: gaugeView.leadingAnchor, constant: -8),
            pctLabel.centerYAnchor.constraint(equalTo: topRow.centerYAnchor),
            check.trailingAnchor.constraint(lessThanOrEqualTo: pctLabel.leadingAnchor, constant: -8)
        ])
        vStack.addArrangedSubview(topRow)

        let outerLegend = NSTextField(labelWithString: "")
        outerLegend.font = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .medium)
        outerLegend.textColor = .secondaryLabelColor
        outerLegend.lineBreakMode = .byTruncatingTail
        outerLegend.maximumNumberOfLines = 1
        outerLegend.translatesAutoresizingMaskIntoConstraints = false
        outerLegend.widthAnchor.constraint(equalToConstant: innerWidth).isActive = true
        providerOuterLegendLabels[id] = outerLegend

        let outerBar = ProgressBarView(frame: NSRect(x: 0, y: 0, width: innerWidth, height: 4.5))
        outerBar.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            outerBar.widthAnchor.constraint(equalToConstant: innerWidth),
            outerBar.heightAnchor.constraint(equalToConstant: 4.5)
        ])
        providerBars[id] = outerBar

        vStack.addArrangedSubview(outerLegend)
        vStack.addArrangedSubview(outerBar)

        let innerContainer = NSStackView()
        innerContainer.orientation = .vertical
        innerContainer.alignment = .leading
        innerContainer.spacing = 4
        innerContainer.translatesAutoresizingMaskIntoConstraints = false
        innerContainer.isHidden = true
        providerInnerRows[id] = innerContainer

        let innerLegend = NSTextField(labelWithString: "")
        innerLegend.font = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .medium)
        innerLegend.textColor = .secondaryLabelColor
        innerLegend.lineBreakMode = .byTruncatingTail
        innerLegend.maximumNumberOfLines = 1
        innerLegend.translatesAutoresizingMaskIntoConstraints = false
        innerLegend.widthAnchor.constraint(equalToConstant: innerWidth).isActive = true
        providerInnerLegendLabels[id] = innerLegend

        let innerBar = ProgressBarView(frame: NSRect(x: 0, y: 0, width: innerWidth, height: 4.5))
        innerBar.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            innerBar.widthAnchor.constraint(equalToConstant: innerWidth),
            innerBar.heightAnchor.constraint(equalToConstant: 4.5)
        ])
        providerInnerBars[id] = innerBar

        innerContainer.addArrangedSubview(innerLegend)
        innerContainer.addArrangedSubview(innerBar)
        vStack.addArrangedSubview(innerContainer)

        let detailLabel = NSTextField(labelWithString: "")
        detailLabel.font = NSFont.systemFont(ofSize: 10.5)
        detailLabel.textColor = .tertiaryLabelColor
        detailLabel.lineBreakMode = .byTruncatingTail
        detailLabel.maximumNumberOfLines = 1
        detailLabel.translatesAutoresizingMaskIntoConstraints = false
        detailLabel.widthAnchor.constraint(equalToConstant: innerWidth).isActive = true
        providerDetailLabels[id] = detailLabel
        vStack.addArrangedSubview(detailLabel)

        if id == .antigravity {
            let calRow = NSView()
            calRow.translatesAutoresizingMaskIntoConstraints = false
            self.agyCalRow = calRow

            agySlider.controlSize = .small
            agySlider.target = self
            agySlider.action = #selector(agySliderChanged)
            agySlider.translatesAutoresizingMaskIntoConstraints = false

            agyHookBtn.controlSize = .mini
            agyHookBtn.bezelStyle = .rounded
            agyHookBtn.target = self
            agyHookBtn.action = #selector(installAgyHookClicked)

            let btnStack = NSStackView(views: [
                makeTinyButton("-5%", action: #selector(agyMinus5)),
                makeTinyButton("+5%", action: #selector(agyPlus5)),
                makeTinyButton("100%", action: #selector(agyReset100)),
                agyHookBtn
            ])
            btnStack.orientation = .horizontal
            btnStack.spacing = 4
            btnStack.translatesAutoresizingMaskIntoConstraints = false

            calRow.addSubview(agySlider)
            calRow.addSubview(btnStack)
            NSLayoutConstraint.activate([
                calRow.widthAnchor.constraint(equalToConstant: innerWidth),
                calRow.heightAnchor.constraint(equalToConstant: 20),
                btnStack.trailingAnchor.constraint(equalTo: calRow.trailingAnchor),
                btnStack.centerYAnchor.constraint(equalTo: calRow.centerYAnchor),
                agySlider.leadingAnchor.constraint(equalTo: calRow.leadingAnchor),
                agySlider.trailingAnchor.constraint(equalTo: btnStack.leadingAnchor, constant: -6),
                agySlider.centerYAnchor.constraint(equalTo: calRow.centerYAnchor)
            ])
            vStack.addArrangedSubview(calRow)

            let poolRow = NSView()
            poolRow.translatesAutoresizingMaskIntoConstraints = false
            self.agyPoolRow = poolRow

            agyPoolSeg.controlSize = .mini
            agyPoolSeg.target = self
            agyPoolSeg.action = #selector(agyPoolChanged)
            agyPoolSeg.translatesAutoresizingMaskIntoConstraints = false

            agySyncBtn.controlSize = .mini
            agySyncBtn.bezelStyle = .rounded
            agySyncBtn.target = self
            agySyncBtn.action = #selector(agySyncNowClicked)
            agySyncBtn.translatesAutoresizingMaskIntoConstraints = false

            poolRow.addSubview(agyPoolSeg)
            poolRow.addSubview(agySyncBtn)
            NSLayoutConstraint.activate([
                poolRow.widthAnchor.constraint(equalToConstant: innerWidth),
                poolRow.heightAnchor.constraint(equalToConstant: 20),
                agyPoolSeg.leadingAnchor.constraint(equalTo: poolRow.leadingAnchor),
                agyPoolSeg.centerYAnchor.constraint(equalTo: poolRow.centerYAnchor),
                agySyncBtn.trailingAnchor.constraint(equalTo: poolRow.trailingAnchor),
                agySyncBtn.centerYAnchor.constraint(equalTo: poolRow.centerYAnchor)
            ])
            vStack.addArrangedSubview(poolRow)
        }

        return box
    }

    private func makeTinyButton(_ title: String, action: Selector) -> NSButton {
        let btn = NSButton(title: title, target: self, action: action)
        btn.controlSize = .mini
        btn.bezelStyle = .rounded
        return btn
    }

    private func makeSeparator() -> NSBox {
        let sep = NSBox()
        sep.boxType = .separator
        sep.translatesAutoresizingMaskIntoConstraints = false
        sep.widthAnchor.constraint(equalToConstant: contentWidth).isActive = true
        return sep
    }

    private func updatePreferredSize() {
        view.layoutSubtreeIfNeeded()
        let fitting = mainStack.fittingSize
        let size = NSSize(width: popoverWidth, height: max(300, fitting.height))
        preferredContentSize = size
        onSizeChanged?(size)
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        updateClockLabels()
        updatePreferredSize()
        clockTimer?.invalidate()
        clockTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.updateClockLabels()
            }
        }
    }

    override func viewWillDisappear() {
        super.viewWillDisappear()
        clockTimer?.invalidate()
        clockTimer = nil
    }

    private func bindManager() {
        manager.$config
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.syncAll()
            }
            .store(in: &cancellables)

        manager.$snapshots
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.syncSnapshots()
            }
            .store(in: &cancellables)

        manager.$envStatus
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.syncEnvStatus()
            }
            .store(in: &cancellables)

        manager.$lastRefreshDate
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.syncSnapshots()
            }
            .store(in: &cancellables)

        manager.$isSyncingAgy
            .receive(on: RunLoop.main)
            .sink { [weak self] syncing in
                guard let self else { return }
                let lang = self.manager.config.language
                self.agySyncBtn.title = syncing
                    ? L10n.t("同步中...", "Syncing...", lang: lang)
                    : L10n.t("同步AGY", "Sync AGY", lang: lang)
                self.agySyncBtn.isEnabled = !syncing
            }
            .store(in: &cancellables)
    }

    private func updateClockLabels() {
        let now = Date()
        let cfg = manager.config
        let parts = BeijingClock.formatHeroDateParts(date: now, timeZoneID: cfg.targetTimeZoneID, language: cfg.language)
        bjBigTimeLabel.stringValue = parts.flagAndTime
        bjDateSubLabel.stringValue = parts.subtitle
        localPillLabel.stringValue = "💻 \(L10n.localRefPrefix(cfg.language)) \(BeijingClock.formatLocalTime(date: now, language: cfg.language))"
    }

    private func syncEnvStatus() {
        let lang = manager.config.language
        let st = manager.envStatus
        envSentinelBtn.title = st.badge(lang)
        envSentinelBtn.toolTip = st.detail(lang)
        envSentinelBtn.isHidden = !manager.config.enableEnvSentinel
    }

    private func syncAll() {
        let cfg = manager.config
        let lang = cfg.language

        listTitle.stringValue = L10n.popSectionTitle(lang)
        extraToggleBtn.title = L10n.moreSources(showExtras, lang: lang)
        styleLbl.stringValue = L10n.gaugeStyleLabel(lang)
        showGaugesCheck.title = L10n.showGaugesLabel(lang)
        prefixCheck.title = L10n.prefixLabel(lang)
        secondsCheck.title = L10n.secondsLabel(lang)
        langToggleBtn.title = lang.toggleBadge
        sysClockBtn.title = L10n.shrinkSystemClock(lang)
        feedbackBtn.title = L10n.feedbackButton(lang)
        moreBtn.title = L10n.settingsButton(lang)
        quitBtn.title = L10n.quitButton(lang)

        gaugeStyleSeg.setLabel(L10n.t("同心双环", "Rings", lang: lang), forSegment: 0)
        gaugeStyleSeg.setLabel(L10n.t("同心环+%", "Rings+%", lang: lang), forSegment: 1)
        gaugeStyleSeg.setLabel(L10n.t("实心圆盘", "Pie", lang: lang), forSegment: 2)

        agyPoolSeg.setLabel(AgyPoolFilter.bottleneck.displayName(lang), forSegment: 0)
        agyPoolSeg.setLabel(AgyPoolFilter.gemini.displayName(lang), forSegment: 1)
        agyPoolSeg.setLabel(AgyPoolFilter.thirdParty.displayName(lang), forSegment: 2)

        for id in ProviderID.allCases {
            let enabled = cfg.isProviderEnabled(id)
            providerChecks[id]?.title = id.title(lang)
            providerChecks[id]?.state = enabled ? .on : .off
            let brand = GaugeIconRenderer.outerBrandColor(for: id)
            cardBoxes[id]?.borderColor = enabled
                ? brand.withAlphaComponent(0.55)
                : NSColor.separatorColor.withAlphaComponent(0.30)
            cardBoxes[id]?.borderWidth = enabled ? 1.2 : 0.8
        }
        agySlider.doubleValue = cfg.antigravityRemainingPercent

        if let pIdx = AgyPoolFilter.allCases.firstIndex(of: cfg.agyPoolFilter) {
            agyPoolSeg.selectedSegment = pIdx
        }

        if let idx = GaugeStyle.allCases.firstIndex(of: cfg.gaugeStyle) {
            gaugeStyleSeg.selectedSegment = idx
        }
        showGaugesCheck.state = cfg.showBarUsage ? .on : .off
        prefixCheck.state = cfg.showBeijingPrefix ? .on : .off
        secondsCheck.state = (cfg.clockFormat == .hms) ? .on : .off

        updateClockLabels()
        syncEnvStatus()
        syncSnapshots()
    }

    private func syncSnapshots() {
        let cfg = manager.config
        let lang = cfg.language
        let cardGaugeStyle: GaugeStyle = (cfg.gaugeStyle == .pieDisc) ? .pieDisc : .concentric
        let now = Date()

        if let advice = SmartAgentAdvisor.advise(config: cfg, snapshots: manager.snapshots, language: lang) {
            advisorBox.isHidden = false
            advisorLabel.stringValue = advice
        } else {
            advisorBox.isHidden = true
        }

        for id in ProviderID.allCases {
            let snap = manager.snapshots[id]
            let outerPct = snap?.outerRemainingPercent ?? snap?.remainingPercent
            let innerPct = snap?.innerRemainingPercent

            let outerColor = outerPct.map { GaugeIconRenderer.colorForRemaining($0, provider: id, isInner: false) }
                ?? GaugeIconRenderer.outerBrandColor(for: id)
            let innerColor = innerPct.map { GaugeIconRenderer.colorForRemaining($0, provider: id, isInner: true) }
                ?? GaugeIconRenderer.innerBrandColor(for: id)

            if let outerPct {
                if let innerPct {
                    providerPctLabels[id]?.stringValue = lang == .zh
                        ? "5h \(Int(innerPct.rounded()))% · 周 \(Int(outerPct.rounded()))%"
                        : "5h \(Int(innerPct.rounded()))% · Wk \(Int(outerPct.rounded()))%"
                    providerPctLabels[id]?.textColor = GaugeIconRenderer.colorForRemaining(min(innerPct, outerPct), provider: id, isInner: innerPct <= outerPct)
                } else {
                    providerPctLabels[id]?.stringValue = L10n.remaining(Int(outerPct.rounded()), lang: lang)
                    providerPctLabels[id]?.textColor = outerColor
                }

                providerBars[id]?.progress = outerPct / 100.0
                providerBars[id]?.barColor = outerColor
                providerGaugeViews[id]?.image = GaugeIconRenderer.renderStatusGauge(
                    letter: id.gaugeLetter,
                    outerPercent: outerPct,
                    innerPercent: innerPct,
                    style: cardGaugeStyle,
                    provider: id,
                    size: 28,
                    showCenterLetter: false
                )
            } else {
                providerPctLabels[id]?.stringValue = (snap?.balanceText) ?? "—"
                providerPctLabels[id]?.textColor = .secondaryLabelColor
                providerBars[id]?.progress = 0
                providerBars[id]?.barColor = outerColor
                providerGaugeViews[id]?.image = GaugeIconRenderer.renderStatusGauge(
                    letter: id.gaugeLetter,
                    outerPercent: 0,
                    innerPercent: nil,
                    style: cardGaugeStyle,
                    provider: id,
                    size: 28,
                    showCenterLetter: false
                )
            }

            if let snap, let innerPct, let outerPct {
                let longWin = snap.quotaWindows.first(where: { $0.isLongPeriod })
                let shortWin = snap.quotaWindows.first(where: { !$0.isLongPeriod })
                let longReset = TokenFormatter.formatResetCountdown(until: longWin?.resetsAt, now: now, language: lang)
                let shortReset = TokenFormatter.formatResetCountdown(until: shortWin?.resetsAt, now: now, language: lang)

                providerOuterLegendLabels[id]?.stringValue = L10n.outerWeekly(Int(outerPct.rounded()), reset: longReset, lang: lang)
                providerOuterLegendLabels[id]?.isHidden = false

                providerInnerRows[id]?.isHidden = false
                providerInnerLegendLabels[id]?.stringValue = L10n.inner5h(Int(innerPct.rounded()), reset: shortReset, lang: lang)
                providerInnerBars[id]?.progress = innerPct / 100.0
                providerInnerBars[id]?.barColor = innerColor

                providerDetailLabels[id]?.isHidden = true
            } else {
                providerOuterLegendLabels[id]?.isHidden = true
                providerInnerRows[id]?.isHidden = true
                providerDetailLabels[id]?.isHidden = false
                providerDetailLabels[id]?.stringValue = snap?.statusNote ?? L10n.t("等待读取...", "Loading...", lang: lang)
            }
        }

        let agySynced = !(manager.snapshots[.antigravity]?.quotaWindows.isEmpty ?? true)
        agyCalRow?.isHidden = agySynced
        agyPoolRow?.isHidden = !agySynced
        if !agySynced {
            agyHookBtn.title = AgyStatusLineInstaller.isHookConfigured
                ? L10n.t("已配钩子", "Hook Ready", lang: lang)
                : L10n.t("配置agy钩子", "Setup Hook", lang: lang)
        } else {
            agySyncBtn.title = manager.isSyncingAgy
                ? L10n.t("同步中...", "Syncing...", lang: lang)
                : L10n.t("同步AGY", "Sync AGY", lang: lang)
        }

        if let last = manager.lastRefreshDate {
            let fmt = DateFormatter()
            fmt.timeZone = BeijingClock.targetTimeZone(id: cfg.targetTimeZoneID)
            fmt.dateFormat = "HH:mm:ss"
            lastUpdateLabel.stringValue = L10n.updatedAt(fmt.string(from: last), lang: lang)
        }

        updatePreferredSize()
    }

    // MARK: - Actions

    @objc private func toggleExtrasClicked() {
        showExtras.toggle()
        extraStack.isHidden = !showExtras
        extraToggleBtn.title = L10n.moreSources(showExtras, lang: manager.config.language)
        updatePreferredSize()
    }

    @objc private func providerCheckChanged(_ sender: NSButton) {
        let idx = sender.tag
        guard idx >= 0 && idx < ProviderID.allCases.count else { return }
        let id = ProviderID.allCases[idx]
        manager.updateConfig { $0.setProvider(id, enabled: sender.state == .on) }
        manager.refreshNow()
    }

    @objc private func agySliderChanged() {
        manager.setAntigravityRemaining(agySlider.doubleValue.rounded())
    }

    @objc private func agyMinus5() {
        manager.setAntigravityRemaining(manager.config.antigravityRemainingPercent - 5)
    }

    @objc private func agyPlus5() {
        manager.setAntigravityRemaining(manager.config.antigravityRemainingPercent + 5)
    }

    @objc private func agyReset100() {
        manager.setAntigravityRemaining(100)
    }

    @objc private func agyPoolChanged() {
        let idx = agyPoolSeg.selectedSegment
        guard idx >= 0 && idx < AgyPoolFilter.allCases.count else { return }
        let chosen = AgyPoolFilter.allCases[idx]
        manager.updateConfig { $0.agyPoolFilter = chosen }
        manager.refreshNow(triggerAgySyncIfStale: false)
    }

    @objc private func agySyncNowClicked() {
        manager.syncAgyAndRefresh(force: true)
    }

    @objc private func refreshEnvClicked() {
        manager.refreshEnvStatusNow()
    }

    @objc private func toggleLanguageClicked() {
        manager.updateConfig {
            $0.language = ($0.language == .zh) ? .en : .zh
        }
    }

    @objc private func installAgyHookClicked() {
        do {
            try AgyStatusLineInstaller.installHook()
            let lang = manager.config.language
            agyHookBtn.title = L10n.t("已配钩子", "Hook Ready", lang: lang)
            let alert = NSAlert()
            alert.messageText = L10n.t("已配置 agy statusLine 钩子", "agy statusLine Hook Configured", lang: lang)
            alert.informativeText = L10n.t(
                "已写入 ~/.gemini/antigravity-cli/statusline.sh 与 settings.json。\n若尚未安装 agy CLI，请在终端运行：\ncurl -fsSL https://antigravity.google/cli/install.sh | bash",
                "Configured ~/.gemini/antigravity-cli/statusline.sh & settings.json.\nIf agy CLI is not installed yet, run:\ncurl -fsSL https://antigravity.google/cli/install.sh | bash",
                lang: lang
            )
            alert.addButton(withTitle: L10n.t("复制安装命令", "Copy Install Command", lang: lang))
            alert.addButton(withTitle: L10n.t("好的", "OK", lang: lang))
            if alert.runModal() == .alertFirstButtonReturn {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString("curl -fsSL https://antigravity.google/cli/install.sh | bash", forType: .string)
            }
            manager.refreshNow()
        } catch {
            let alert = NSAlert()
            alert.messageText = "Error"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    @objc private func gaugeStyleChanged() {
        let idx = gaugeStyleSeg.selectedSegment
        guard idx >= 0 && idx < GaugeStyle.allCases.count else { return }
        manager.updateConfig { $0.gaugeStyle = GaugeStyle.allCases[idx] }
    }

    @objc private func toggleShowGauges() {
        manager.updateConfig { $0.showBarUsage = (showGaugesCheck.state == .on) }
    }

    @objc private func togglePrefix() {
        manager.updateConfig { $0.showBeijingPrefix = (prefixCheck.state == .on) }
    }

    @objc private func toggleSeconds() {
        manager.updateConfig {
            $0.clockFormat = (secondsCheck.state == .on) ? .hms : .hm
        }
    }

    @objc private func refreshClicked() {
        manager.refreshNow(triggerAgySyncIfStale: false)
        manager.syncAgyAndRefresh(force: true)
    }

    @objc private func prefsClicked() {
        view.window?.performClose(nil)
        onOpenPreferences()
    }

    @objc private func sysClockClicked() {
        view.window?.performClose(nil)
        onOpenSystemClock()
    }

    @objc private func feedbackClicked() {
        if let url = URL(string: "https://github.com/jackyzhu-chiyu/VibeClock/issues/new/choose") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func starGitHubClicked() {
        if let url = URL(string: "https://github.com/jackyzhu-chiyu/VibeClock") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func quitClicked() {
        NSApp.terminate(nil)
    }
}
