import AppKit
import ServiceManagement
import Combine

@MainActor
final class PreferencesWindowController: NSWindowController, NSWindowDelegate {
    private let manager: UsageManager
    private var cancellables = Set<AnyCancellable>()

    // Tab 1 controls
    private let previewLabel = NSTextField(labelWithString: "")
    private let targetZonePopup = NSPopUpButton()
    private let languagePopup = NSPopUpButton()
    private let clockFormatPopup = NSPopUpButton()
    private let prefixCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let beijingDayCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let showUsageCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let gaugeStylePopup = NSPopUpButton()
    private let autoCompactCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let notificationsCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let envSentinelCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let refreshPopup = NSPopUpButton()
    private let launchAtLoginCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let launchStatusLabel = NSTextField(labelWithString: "")

    // Tab 2 controls
    private var providerChecks: [ProviderID: NSButton] = [:]
    private var providerStatusLabels: [ProviderID: NSTextField] = [:]
    private let codexBudgetField = NSTextField()
    private let claudeBudgetField = NSTextField()

    // Tab 3 controls
    private let deepseekField = NSSecureTextField()
    private let openrouterField = NSSecureTextField()
    private let customStack = NSStackView()

    private var tab1Item: NSTabViewItem?
    private var tab2Item: NSTabViewItem?
    private var tab3Item: NSTabViewItem?

    init(manager: UsageManager) {
        self.manager = manager
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 560),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        win.title = "VibeClock · Settings"
        win.isReleasedWhenClosed = false
        win.center()
        super.init(window: win)
        win.delegate = self

        setupUI()
        syncFromManager()
        bindManager()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func bindManager() {
        manager.$config
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.syncFromManager()
            }
            .store(in: &cancellables)

        manager.$snapshots
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.syncSnapshots()
            }
            .store(in: &cancellables)
    }

    private func setupUI() {
        guard let contentView = window?.contentView else { return }

        let tabView = NSTabView()
        tabView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(tabView)
        NSLayoutConstraint.activate([
            tabView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
            tabView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 14),
            tabView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -14),
            tabView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -14)
        ])

        let tab1 = NSTabViewItem(identifier: "clock")
        tab1.view = buildClockTab()
        tab1Item = tab1
        tabView.addTabViewItem(tab1)

        let tab2 = NSTabViewItem(identifier: "providers")
        tab2.view = buildProvidersTab()
        tab2Item = tab2
        tabView.addTabViewItem(tab2)

        let tab3 = NSTabViewItem(identifier: "api")
        tab3.view = buildAPITab()
        tab3Item = tab3
        tabView.addTabViewItem(tab3)
    }

    private func buildClockTab() -> NSView {
        let root = NSStackView()
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 10
        root.edgeInsets = NSEdgeInsets(top: 12, left: 16, bottom: 12, right: 16)

        let previewTitle = NSTextField(labelWithString: "Preview:")
        previewTitle.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        previewLabel.isBezeled = true
        previewLabel.isEditable = false
        previewLabel.drawsBackground = true
        previewLabel.backgroundColor = NSColor.controlBackgroundColor
        previewLabel.translatesAutoresizingMaskIntoConstraints = false
        previewLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 500).isActive = true

        root.addArrangedSubview(previewTitle)
        root.addArrangedSubview(previewLabel)

        targetZonePopup.target = self
        targetZonePopup.action = #selector(targetZoneChanged)
        root.addArrangedSubview(labeledRow("目标时区 / Zone:", control: targetZonePopup))

        for lang in AppLanguage.allCases {
            languagePopup.addItem(withTitle: lang.displayName)
        }
        languagePopup.target = self
        languagePopup.action = #selector(languageChanged)
        root.addArrangedSubview(labeledRow("界面语言 / Language:", control: languagePopup))

        clockFormatPopup.target = self
        clockFormatPopup.action = #selector(clockFormatChanged)
        root.addArrangedSubview(labeledRow("时间格式 / Format:", control: clockFormatPopup))

        prefixCheck.target = self
        prefixCheck.action = #selector(togglePrefix)
        root.addArrangedSubview(prefixCheck)

        beijingDayCheck.target = self
        beijingDayCheck.action = #selector(toggleBeijingDay)
        root.addArrangedSubview(beijingDayCheck)

        root.addArrangedSubview(makeSeparator())

        showUsageCheck.target = self
        showUsageCheck.action = #selector(toggleShowUsage)
        root.addArrangedSubview(showUsageCheck)

        gaugeStylePopup.target = self
        gaugeStylePopup.action = #selector(gaugeStyleChanged)
        root.addArrangedSubview(labeledRow("圆盘样式 / Gauge:", control: gaugeStylePopup))

        autoCompactCheck.target = self
        autoCompactCheck.action = #selector(toggleAutoCompact)
        root.addArrangedSubview(autoCompactCheck)

        notificationsCheck.target = self
        notificationsCheck.action = #selector(toggleNotifications)
        root.addArrangedSubview(notificationsCheck)

        envSentinelCheck.target = self
        envSentinelCheck.action = #selector(toggleEnvSentinel)
        root.addArrangedSubview(envSentinelCheck)

        refreshPopup.addItems(withTitles: ["30s", "1m", "5m"])
        refreshPopup.target = self
        refreshPopup.action = #selector(refreshIntervalChanged)
        root.addArrangedSubview(labeledRow("刷新频率 / Interval:", control: refreshPopup))

        root.addArrangedSubview(makeSeparator())

        launchAtLoginCheck.target = self
        launchAtLoginCheck.action = #selector(toggleLaunchAtLogin)
        root.addArrangedSubview(launchAtLoginCheck)

        launchStatusLabel.font = NSFont.systemFont(ofSize: 11)
        launchStatusLabel.textColor = .secondaryLabelColor
        root.addArrangedSubview(launchStatusLabel)

        let tipBox = NSStackView()
        tipBox.orientation = .horizontal
        tipBox.alignment = .centerY
        tipBox.spacing = 10
        let tipText = NSTextField(wrappingLabelWithString: "System Settings → Control Center → Clock Options → Style: Analog")
        tipText.font = NSFont.systemFont(ofSize: 11)
        tipText.textColor = .secondaryLabelColor
        tipText.preferredMaxLayoutWidth = 390
        let openClockBtn = NSButton(title: "Clock Settings", target: self, action: #selector(openSystemClockSettings))
        tipBox.addArrangedSubview(tipText)
        tipBox.addArrangedSubview(openClockBtn)
        root.addArrangedSubview(tipBox)

        return root
    }

    private func buildProvidersTab() -> NSView {
        let root = NSStackView()
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 10
        root.edgeInsets = NSEdgeInsets(top: 14, left: 16, bottom: 14, right: 16)

        let intro = NSTextField(labelWithString: "Pure local read-only parsing (~/.gemini, ~/.codex, ~/.claude):")
        intro.font = NSFont.systemFont(ofSize: 12)
        intro.textColor = .secondaryLabelColor
        root.addArrangedSubview(intro)

        let listStack = NSStackView()
        listStack.orientation = .vertical
        listStack.alignment = .leading
        listStack.spacing = 8

        for (idx, id) in ProviderID.allCases.enumerated() {
            let row = NSStackView()
            row.orientation = .horizontal
            row.alignment = .centerY
            row.spacing = 10

            let check = NSButton(checkboxWithTitle: id.title, target: self, action: #selector(providerToggled(_:)))
            check.tag = idx
            check.widthAnchor.constraint(greaterThanOrEqualToConstant: 190).isActive = true

            let status = NSTextField(labelWithString: "—")
            status.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
            status.textColor = .secondaryLabelColor
            status.lineBreakMode = .byTruncatingTail

            providerChecks[id] = check
            providerStatusLabels[id] = status
            row.addArrangedSubview(check)
            row.addArrangedSubview(status)
            listStack.addArrangedSubview(row)
        }

        root.addArrangedSubview(listStack)
        root.addArrangedSubview(makeSeparator())

        let budgetTitle = NSTextField(labelWithString: "Daily fallback budgets (used when upstream quota window is absent):")
        budgetTitle.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        root.addArrangedSubview(budgetTitle)

        codexBudgetField.widthAnchor.constraint(equalToConstant: 140).isActive = true
        claudeBudgetField.widthAnchor.constraint(equalToConstant: 140).isActive = true
        root.addArrangedSubview(labeledRow("Codex Token Budget:", control: codexBudgetField))
        root.addArrangedSubview(labeledRow("Claude USD Budget ($):", control: claudeBudgetField))

        let btnRow = NSStackView()
        btnRow.orientation = .horizontal
        btnRow.spacing = 8
        btnRow.addArrangedSubview(NSButton(title: "Save & Refresh", target: self, action: #selector(saveBudgetsClicked)))
        btnRow.addArrangedSubview(NSButton(title: "AGY + Codex", target: self, action: #selector(presetCore)))
        btnRow.addArrangedSubview(NSButton(title: "AGY + Codex + Claude", target: self, action: #selector(presetThree)))
        root.addArrangedSubview(btnRow)

        return root
    }

    private func buildAPITab() -> NSView {
        let root = NSStackView()
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 10
        root.edgeInsets = NSEdgeInsets(top: 14, left: 16, bottom: 14, right: 16)

        let keyNote = NSTextField(labelWithString: "Stored locally in ~/Library/Application Support/BJClockUsageBar/config.json (0600)")
        keyNote.font = NSFont.systemFont(ofSize: 11)
        keyNote.textColor = .secondaryLabelColor
        root.addArrangedSubview(keyNote)

        deepseekField.placeholderString = "sk-..."
        deepseekField.widthAnchor.constraint(equalToConstant: 340).isActive = true
        root.addArrangedSubview(labeledRow("DeepSeek API Key:", control: deepseekField))

        openrouterField.placeholderString = "sk-or-v1-..."
        openrouterField.widthAnchor.constraint(equalToConstant: 340).isActive = true
        root.addArrangedSubview(labeledRow("OpenRouter Key:", control: openrouterField))

        let saveBtn = NSButton(title: "Save API Keys & Fetch", target: self, action: #selector(saveAPIClicked))
        saveBtn.bezelStyle = .rounded
        root.addArrangedSubview(saveBtn)

        root.addArrangedSubview(makeSeparator())

        let customHeader = NSStackView()
        customHeader.orientation = .horizontal
        customHeader.spacing = 10
        let customLabel = NSTextField(labelWithString: "Custom Relay (One-API / New-API) or Manual Tracker:")
        customLabel.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        let addBtn = NSButton(title: "+ Add", target: self, action: #selector(addCustomTracker))
        customHeader.addArrangedSubview(customLabel)
        customHeader.addArrangedSubview(addBtn)
        root.addArrangedSubview(customHeader)

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.widthAnchor.constraint(equalToConstant: 540).isActive = true
        scroll.heightAnchor.constraint(equalToConstant: 210).isActive = true

        customStack.orientation = .vertical
        customStack.alignment = .leading
        customStack.spacing = 8
        customStack.translatesAutoresizingMaskIntoConstraints = false

        let docView = NSView()
        docView.translatesAutoresizingMaskIntoConstraints = false
        docView.addSubview(customStack)
        NSLayoutConstraint.activate([
            customStack.topAnchor.constraint(equalTo: docView.topAnchor),
            customStack.leadingAnchor.constraint(equalTo: docView.leadingAnchor),
            customStack.trailingAnchor.constraint(equalTo: docView.trailingAnchor),
            customStack.bottomAnchor.constraint(equalTo: docView.bottomAnchor),
            docView.widthAnchor.constraint(equalToConstant: 520)
        ])
        scroll.documentView = docView
        root.addArrangedSubview(scroll)

        return root
    }

    private func rebuildCustomTrackersUI() {
        customStack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        for (index, tracker) in manager.config.customTrackers.enumerated() {
            let card = NSStackView()
            card.orientation = .vertical
            card.alignment = .leading
            card.spacing = 4

            let topRow = NSStackView()
            topRow.orientation = .horizontal
            topRow.spacing = 6

            let enableBtn = NSButton(checkboxWithTitle: "", target: self, action: #selector(customTrackerChanged(_:)))
            enableBtn.state = tracker.enabled ? .on : .off
            enableBtn.tag = index * 10 + 1

            let nameField = NSTextField(string: tracker.name)
            nameField.placeholderString = "Name"
            nameField.tag = index * 10 + 2
            nameField.target = self
            nameField.action = #selector(customTrackerChanged(_:))
            nameField.widthAnchor.constraint(equalToConstant: 110).isActive = true

            let pctLabel = NSTextField(labelWithString: "\(Int(tracker.remainingPercent))%")
            pctLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
            pctLabel.widthAnchor.constraint(equalToConstant: 48).isActive = true

            let slider = NSSlider(value: tracker.remainingPercent, minValue: 0, maxValue: 100, target: self, action: #selector(customTrackerChanged(_:)))
            slider.tag = index * 10 + 3
            slider.widthAnchor.constraint(equalToConstant: 110).isActive = true

            let delBtn = NSButton(title: "Delete", target: self, action: #selector(deleteCustomTracker(_:)))
            delBtn.tag = index

            topRow.addArrangedSubview(enableBtn)
            topRow.addArrangedSubview(nameField)
            topRow.addArrangedSubview(pctLabel)
            topRow.addArrangedSubview(slider)
            topRow.addArrangedSubview(delBtn)

            let urlField = NSTextField(string: tracker.apiBaseURL)
            urlField.placeholderString = "Optional One-API/New-API URL"
            urlField.font = NSFont.systemFont(ofSize: 11)
            urlField.tag = index * 10 + 5
            urlField.target = self
            urlField.action = #selector(customTrackerChanged(_:))
            urlField.widthAnchor.constraint(equalToConstant: 250).isActive = true

            let tokField = NSSecureTextField(string: tracker.apiToken)
            tokField.placeholderString = "Access Token"
            tokField.font = NSFont.systemFont(ofSize: 11)
            tokField.tag = index * 10 + 6
            tokField.target = self
            tokField.action = #selector(customTrackerChanged(_:))
            tokField.widthAnchor.constraint(equalToConstant: 160).isActive = true

            let uidField = NSTextField(string: tracker.apiUserID)
            uidField.placeholderString = "UserID"
            uidField.font = NSFont.systemFont(ofSize: 11)
            uidField.tag = index * 10 + 7
            uidField.target = self
            uidField.action = #selector(customTrackerChanged(_:))
            uidField.widthAnchor.constraint(equalToConstant: 70).isActive = true

            let row2 = NSStackView(views: [urlField, tokField, uidField])
            row2.orientation = .horizontal
            row2.spacing = 6

            card.addArrangedSubview(topRow)
            card.addArrangedSubview(row2)
            card.addArrangedSubview(makeSeparator())
            customStack.addArrangedSubview(card)
        }
    }

    private func syncFromManager() {
        let cfg = manager.config
        let lang = cfg.language

        window?.title = L10n.t("VibeClock · 偏好设置", "VibeClock · Preferences", lang: lang)
        tab1Item?.label = L10n.t("时钟与便利", "Clock & Convenience", lang: lang)
        tab2Item?.label = L10n.t("数据源与预算", "Sources & Budgets", lang: lang)
        tab3Item?.label = L10n.t("API 与自定义", "API & Custom", lang: lang)

        targetZonePopup.removeAllItems()
        for opt in TargetZoneOption.all {
            targetZonePopup.addItem(withTitle: opt.displayName(lang))
        }
        if let zIdx = TargetZoneOption.all.firstIndex(where: { $0.id == cfg.targetTimeZoneID }) {
            targetZonePopup.selectItem(at: zIdx)
        }

        if let lIdx = AppLanguage.allCases.firstIndex(of: lang) {
            languagePopup.selectItem(at: lIdx)
        }

        clockFormatPopup.removeAllItems()
        for fmt in ClockFormat.allCases {
            clockFormatPopup.addItem(withTitle: fmt.displayName(lang))
        }
        if let idx = ClockFormat.allCases.firstIndex(of: cfg.clockFormat) {
            clockFormatPopup.selectItem(at: idx)
        }

        gaugeStylePopup.removeAllItems()
        for style in GaugeStyle.allCases {
            gaugeStylePopup.addItem(withTitle: style.displayName(lang))
        }
        if let idx = GaugeStyle.allCases.firstIndex(of: cfg.gaugeStyle) {
            gaugeStylePopup.selectItem(at: idx)
        }

        prefixCheck.title = L10n.t("在菜单栏显示地区前缀", "Show region prefix in menu bar", lang: lang)
        beijingDayCheck.title = L10n.t("按目标时区零点统计今日用量", "Use target timezone midnight for daily stats", lang: lang)
        showUsageCheck.title = L10n.t("在菜单栏显示用量圆盘", "Show usage rings in menu bar", lang: lang)
        autoCompactCheck.title = L10n.t("刘海屏多指标时自动收起百分比文字防遮挡", "Auto-compact rings on notched screens", lang: lang)
        notificationsCheck.title = L10n.t("配额 ≤15% 预警 & 5h 恢复满血时系统通知", "Notify on low quota (<=15%) & reset", lang: lang)
        envSentinelCheck.title = L10n.t("防封号环境哨兵 (对比系统时区与代理出口 IP)", "Clean-Env Sentinel (check IP vs system TZ)", lang: lang)
        launchAtLoginCheck.title = L10n.t("登录 Mac 时自动启动", "Launch at login", lang: lang)

        prefixCheck.state = cfg.showBeijingPrefix ? .on : .off
        beijingDayCheck.state = cfg.useBeijingDayBoundary ? .on : .off
        showUsageCheck.state = cfg.showBarUsage ? .on : .off
        autoCompactCheck.state = cfg.autoCompactOnNotch ? .on : .off
        notificationsCheck.state = cfg.enableNotifications ? .on : .off
        envSentinelCheck.state = cfg.enableEnvSentinel ? .on : .off

        switch cfg.refreshIntervalSeconds {
        case 30: refreshPopup.selectItem(at: 0)
        case 300: refreshPopup.selectItem(at: 2)
        default: refreshPopup.selectItem(at: 1)
        }

        launchAtLoginCheck.state = (SMAppService.mainApp.status == .enabled) ? .on : .off

        for id in ProviderID.allCases {
            providerChecks[id]?.title = id.title(lang)
            providerChecks[id]?.state = cfg.isProviderEnabled(id) ? .on : .off
        }

        codexBudgetField.stringValue = "\(cfg.codexDailyTokenBudget)"
        claudeBudgetField.stringValue = String(format: "%.0f", cfg.claudeDailyUSDBudget)

        if deepseekField.stringValue != cfg.deepseekAPIKey {
            deepseekField.stringValue = cfg.deepseekAPIKey
        }
        if openrouterField.stringValue != cfg.openrouterAPIKey {
            openrouterField.stringValue = cfg.openrouterAPIKey
        }

        rebuildCustomTrackersUI()
        syncSnapshots()
    }

    private func syncSnapshots() {
        let cfg = manager.config
        let timeStr = BeijingClock.formatMenuBarTime(
            format: cfg.clockFormat,
            showPrefix: cfg.showBeijingPrefix,
            timeZoneID: cfg.targetTimeZoneID,
            language: cfg.language
        )
        previewLabel.attributedStringValue = GaugeIconRenderer.renderMenuBarAttributedTitle(
            timeText: timeStr,
            config: cfg,
            snapshots: manager.snapshots
        )

        for id in ProviderID.allCases {
            guard let label = providerStatusLabels[id] else { continue }
            if let snap = manager.snapshots[id] {
                let pctText = snap.remainingPercent.map { "\(Int($0.rounded()))% · " } ?? ""
                label.stringValue = "\(pctText)\(snap.statusNote)"
                label.textColor = snap.available ? .labelColor : .systemOrange
            } else {
                label.stringValue = L10n.t("等待刷新", "Loading", lang: cfg.language)
                label.textColor = .secondaryLabelColor
            }
        }
    }

    private func labeledRow(_ title: String, control: NSView) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 10
        let label = NSTextField(labelWithString: title)
        label.widthAnchor.constraint(equalToConstant: 145).isActive = true
        row.addArrangedSubview(label)
        row.addArrangedSubview(control)
        return row
    }

    private func makeSeparator() -> NSBox {
        let sep = NSBox()
        sep.boxType = .separator
        sep.translatesAutoresizingMaskIntoConstraints = false
        sep.widthAnchor.constraint(equalToConstant: 520).isActive = true
        return sep
    }

    // MARK: - Actions

    @objc private func targetZoneChanged() {
        let idx = targetZonePopup.indexOfSelectedItem
        guard idx >= 0 && idx < TargetZoneOption.all.count else { return }
        manager.updateConfig { $0.targetTimeZoneID = TargetZoneOption.all[idx].id }
    }

    @objc private func languageChanged() {
        let idx = languagePopup.indexOfSelectedItem
        guard idx >= 0 && idx < AppLanguage.allCases.count else { return }
        manager.updateConfig { $0.language = AppLanguage.allCases[idx] }
    }

    @objc private func clockFormatChanged() {
        let idx = clockFormatPopup.indexOfSelectedItem
        guard idx >= 0 && idx < ClockFormat.allCases.count else { return }
        manager.updateConfig { $0.clockFormat = ClockFormat.allCases[idx] }
    }

    @objc private func togglePrefix() {
        manager.updateConfig { $0.showBeijingPrefix = (prefixCheck.state == .on) }
    }

    @objc private func toggleBeijingDay() {
        manager.updateConfig { $0.useBeijingDayBoundary = (beijingDayCheck.state == .on) }
        manager.refreshNow()
    }

    @objc private func toggleShowUsage() {
        manager.updateConfig { $0.showBarUsage = (showUsageCheck.state == .on) }
    }

    @objc private func gaugeStyleChanged() {
        let idx = gaugeStylePopup.indexOfSelectedItem
        guard idx >= 0 && idx < GaugeStyle.allCases.count else { return }
        manager.updateConfig { $0.gaugeStyle = GaugeStyle.allCases[idx] }
    }

    @objc private func toggleAutoCompact() {
        manager.updateConfig { $0.autoCompactOnNotch = (autoCompactCheck.state == .on) }
    }

    @objc private func toggleNotifications() {
        manager.updateConfig { $0.enableNotifications = (notificationsCheck.state == .on) }
    }

    @objc private func toggleEnvSentinel() {
        manager.updateConfig { $0.enableEnvSentinel = (envSentinelCheck.state == .on) }
    }

    @objc private func refreshIntervalChanged() {
        let secs: Int
        switch refreshPopup.indexOfSelectedItem {
        case 0: secs = 30
        case 2: secs = 300
        default: secs = 60
        }
        manager.updateConfig { $0.refreshIntervalSeconds = secs }
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            if launchAtLoginCheck.state == .on {
                try SMAppService.mainApp.register()
                launchStatusLabel.stringValue = L10n.t("已开启登录自启动", "Launch at login enabled", lang: manager.config.language)
            } else {
                try SMAppService.mainApp.unregister()
                launchStatusLabel.stringValue = L10n.t("已关闭登录自启动", "Launch at login disabled", lang: manager.config.language)
            }
            launchStatusLabel.textColor = .secondaryLabelColor
        } catch {
            launchStatusLabel.stringValue = "\(error.localizedDescription)"
            launchStatusLabel.textColor = .systemRed
            launchAtLoginCheck.state = (SMAppService.mainApp.status == .enabled) ? .on : .off
        }
    }

    @objc private func openSystemClockSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.ControlCenter-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func providerToggled(_ sender: NSButton) {
        let idx = sender.tag
        guard idx >= 0 && idx < ProviderID.allCases.count else { return }
        let id = ProviderID.allCases[idx]
        manager.updateConfig { $0.setProvider(id, enabled: sender.state == .on) }
        manager.refreshNow()
    }

    @objc private func saveBudgetsClicked() {
        let codexTok = Int64(codexBudgetField.stringValue) ?? manager.config.codexDailyTokenBudget
        let claudeUSD = Double(claudeBudgetField.stringValue) ?? manager.config.claudeDailyUSDBudget
        manager.updateConfig {
            $0.codexDailyTokenBudget = max(1000, codexTok)
            $0.claudeDailyUSDBudget = max(1, claudeUSD)
        }
        manager.refreshNow()
    }

    @objc private func presetCore() {
        manager.updateConfig { $0.enabledProviders = [.antigravity, .codex] }
        manager.refreshNow()
    }

    @objc private func presetThree() {
        manager.updateConfig { $0.enabledProviders = [.antigravity, .codex, .claude] }
        manager.refreshNow()
    }

    @objc private func saveAPIClicked() {
        let ds = deepseekField.stringValue
        let or = openrouterField.stringValue
        manager.updateConfig {
            $0.deepseekAPIKey = ds
            $0.openrouterAPIKey = or
        }
        manager.refreshNow()
    }

    @objc private func addCustomTracker() {
        manager.updateConfig {
            $0.customTrackers.append(CustomModelTracker(
                name: "Relay",
                enabled: true,
                remainingPercent: 100,
                note: "",
                apiBaseURL: "",
                apiToken: "",
                apiUserID: ""
            ))
            $0.setProvider(.customQuota, enabled: true)
        }
        manager.refreshNow()
    }

    @objc private func deleteCustomTracker(_ sender: NSButton) {
        let idx = sender.tag
        manager.updateConfig {
            guard idx >= 0 && idx < $0.customTrackers.count else { return }
            $0.customTrackers.remove(at: idx)
        }
        manager.refreshNow()
    }

    @objc private func customTrackerChanged(_ sender: NSControl) {
        let index = sender.tag / 10
        let field = sender.tag % 10
        manager.updateConfig { cfg in
            guard index >= 0 && index < cfg.customTrackers.count else { return }
            switch field {
            case 1:
                if let btn = sender as? NSButton {
                    cfg.customTrackers[index].enabled = (btn.state == .on)
                }
            case 2:
                cfg.customTrackers[index].name = sender.stringValue
            case 3:
                if let slider = sender as? NSSlider {
                    cfg.customTrackers[index].remainingPercent = slider.doubleValue
                }
            case 5:
                cfg.customTrackers[index].apiBaseURL = sender.stringValue
            case 6:
                cfg.customTrackers[index].apiToken = sender.stringValue
            case 7:
                cfg.customTrackers[index].apiUserID = sender.stringValue
            default:
                break
            }
        }
        manager.refreshNow()
    }
}
