import AppKit
import ServiceManagement
import Combine

@MainActor
final class PreferencesWindowController: NSWindowController, NSWindowDelegate, NSTextFieldDelegate {
    private let manager: UsageManager
    private var cancellables = Set<AnyCancellable>()

    // Tab 1 controls
    private let previewTitle = NSTextField(labelWithString: "")
    private let previewLabel = NSTextField(labelWithString: "")
    private let zoneRowLabel = NSTextField(labelWithString: "")
    private let targetZonePopup = NSPopUpButton()
    private let langRowLabel = NSTextField(labelWithString: "")
    private let languagePopup = NSPopUpButton()
    private let formatRowLabel = NSTextField(labelWithString: "")
    private let clockFormatPopup = NSPopUpButton()
    private let prefixCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let beijingDayCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let showUsageCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let gaugeRowLabel = NSTextField(labelWithString: "")
    private let gaugeStylePopup = NSPopUpButton()
    private let autoCompactCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let notificationsCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let alertThresholdRowLabel = NSTextField(labelWithString: "")
    private let alertThresholdPopup = NSPopUpButton()
    private let alertThresholdOptions: [Int] = [0, 5, 10, 15, 20, 30]
    private let envSentinelCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let refreshRowLabel = NSTextField(labelWithString: "")
    private let refreshPopup = NSPopUpButton()
    private let launchAtLoginCheck = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let launchStatusLabel = NSTextField(labelWithString: "")
    private let tipText = NSTextField(wrappingLabelWithString: "")
    private let openClockBtn = NSButton(title: "", target: nil, action: nil)

    // Tab 2 controls
    private let introLabel = NSTextField(labelWithString: "")
    private var providerChecks: [ProviderID: NSButton] = [:]
    private var providerStatusLabels: [ProviderID: NSTextField] = [:]
    private let budgetTitle = NSTextField(labelWithString: "")
    private let codexBudgetRowLabel = NSTextField(labelWithString: "")
    private let codexBudgetField = NSTextField()
    private let claudeBudgetRowLabel = NSTextField(labelWithString: "")
    private let claudeBudgetField = NSTextField()
    private let saveBudgetsBtn = NSButton(title: "", target: nil, action: nil)

    // Tab 3 controls
    private let keyNote = NSTextField(labelWithString: "")
    private let falKeyRowLabel = NSTextField(labelWithString: "")
    private let falField = NSSecureTextField()
    private let pasteFalBtn = NSButton(title: "粘贴", target: nil, action: nil)
    private let getFalKeyBtn = NSButton(title: "获取 Key ↗", target: nil, action: nil)
    private let falStatusLabel = NSTextField(labelWithString: "")
    private let falBudgetRowLabel = NSTextField(labelWithString: "")
    private let falBudgetField = NSTextField()
    private let falBudgetHint = NSTextField(labelWithString: "")
    private let deepseekRowLabel = NSTextField(labelWithString: "")
    private let deepseekField = NSSecureTextField()
    private let pasteDeepSeekBtn = NSButton(title: "粘贴", target: nil, action: nil)
    private let deepseekStatusLabel = NSTextField(labelWithString: "")
    private let openrouterRowLabel = NSTextField(labelWithString: "")
    private let openrouterField = NSSecureTextField()
    private let pasteOpenRouterBtn = NSButton(title: "粘贴", target: nil, action: nil)
    private let openrouterStatusLabel = NSTextField(labelWithString: "")
    private let saveAPIBtn = NSButton(title: "", target: nil, action: nil)
    private let customLabel = NSTextField(labelWithString: "")
    private let addCustomBtn = NSButton(title: "", target: nil, action: nil)
    private let customStack = NSStackView()

    private var tab1Item: NSTabViewItem?
    private var tab2Item: NSTabViewItem?
    private var tab3Item: NSTabViewItem?

    init(manager: UsageManager) {
        self.manager = manager
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 665),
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
        root.addArrangedSubview(labeledRow(zoneRowLabel, control: targetZonePopup))

        for lang in AppLanguage.allCases {
            languagePopup.addItem(withTitle: lang.displayName)
        }
        languagePopup.target = self
        languagePopup.action = #selector(languageChanged)
        root.addArrangedSubview(labeledRow(langRowLabel, control: languagePopup))

        clockFormatPopup.target = self
        clockFormatPopup.action = #selector(clockFormatChanged)
        root.addArrangedSubview(labeledRow(formatRowLabel, control: clockFormatPopup))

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
        root.addArrangedSubview(labeledRow(gaugeRowLabel, control: gaugeStylePopup))

        autoCompactCheck.target = self
        autoCompactCheck.action = #selector(toggleAutoCompact)
        root.addArrangedSubview(autoCompactCheck)

        notificationsCheck.target = self
        notificationsCheck.action = #selector(toggleNotifications)
        root.addArrangedSubview(notificationsCheck)

        alertThresholdPopup.target = self
        alertThresholdPopup.action = #selector(alertThresholdChanged)
        root.addArrangedSubview(labeledRow(alertThresholdRowLabel, control: alertThresholdPopup))

        envSentinelCheck.target = self
        envSentinelCheck.action = #selector(toggleEnvSentinel)
        root.addArrangedSubview(envSentinelCheck)

        refreshPopup.addItems(withTitles: ["30s", "1m", "5m"])
        refreshPopup.target = self
        refreshPopup.action = #selector(refreshIntervalChanged)
        root.addArrangedSubview(labeledRow(refreshRowLabel, control: refreshPopup))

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
        tipText.font = NSFont.systemFont(ofSize: 11)
        tipText.textColor = .secondaryLabelColor
        tipText.preferredMaxLayoutWidth = 390
        openClockBtn.target = self
        openClockBtn.action = #selector(openSystemClockSettings)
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

        introLabel.font = NSFont.systemFont(ofSize: 12)
        introLabel.textColor = .secondaryLabelColor
        root.addArrangedSubview(introLabel)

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

        budgetTitle.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        root.addArrangedSubview(budgetTitle)

        codexBudgetField.widthAnchor.constraint(equalToConstant: 140).isActive = true
        codexBudgetField.delegate = self
        codexBudgetField.target = self
        codexBudgetField.action = #selector(saveBudgetsClicked)
        claudeBudgetField.widthAnchor.constraint(equalToConstant: 140).isActive = true
        claudeBudgetField.delegate = self
        claudeBudgetField.target = self
        claudeBudgetField.action = #selector(saveBudgetsClicked)
        root.addArrangedSubview(labeledRow(codexBudgetRowLabel, control: codexBudgetField))
        root.addArrangedSubview(labeledRow(claudeBudgetRowLabel, control: claudeBudgetField))

        let btnRow = NSStackView()
        btnRow.orientation = .horizontal
        btnRow.spacing = 8
        saveBudgetsBtn.target = self
        saveBudgetsBtn.action = #selector(saveBudgetsClicked)
        btnRow.addArrangedSubview(saveBudgetsBtn)
        btnRow.addArrangedSubview(NSButton(title: "AGY + Codex", target: self, action: #selector(presetCore)))
        btnRow.addArrangedSubview(NSButton(title: "AGY + Codex + Claude", target: self, action: #selector(presetThree)))
        root.addArrangedSubview(btnRow)

        return root
    }

    private func buildAPITab() -> NSView {
        let root = NSStackView()
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 7
        root.edgeInsets = NSEdgeInsets(top: 12, left: 16, bottom: 12, right: 16)

        keyNote.font = NSFont.systemFont(ofSize: 11)
        keyNote.textColor = .secondaryLabelColor
        root.addArrangedSubview(keyNote)

        falField.placeholderString = "key_id:key_secret (BILLING / READONLY)"
        falField.widthAnchor.constraint(equalToConstant: 215).isActive = true
        falField.delegate = self
        falField.target = self
        falField.action = #selector(saveAPIClicked)
        pasteFalBtn.bezelStyle = .rounded
        pasteFalBtn.controlSize = .small
        pasteFalBtn.target = self
        pasteFalBtn.action = #selector(pasteFalKeyClicked)
        getFalKeyBtn.bezelStyle = .rounded
        getFalKeyBtn.controlSize = .small
        getFalKeyBtn.target = self
        getFalKeyBtn.action = #selector(openFalKeysPage)
        let falKeyRow = NSStackView(views: [falField, pasteFalBtn, getFalKeyBtn])
        falKeyRow.orientation = .horizontal
        falKeyRow.alignment = .centerY
        falKeyRow.spacing = 6
        root.addArrangedSubview(labeledRow(falKeyRowLabel, control: falKeyRow))

        configureAPIStatusLabel(falStatusLabel)
        root.addArrangedSubview(indentedStatusRow(falStatusLabel))

        falBudgetField.placeholderString = "20"
        falBudgetField.widthAnchor.constraint(equalToConstant: 90).isActive = true
        falBudgetField.delegate = self
        falBudgetField.target = self
        falBudgetField.action = #selector(saveAPIClicked)
        falBudgetHint.font = NSFont.systemFont(ofSize: 11)
        falBudgetHint.textColor = .secondaryLabelColor
        let falBudgetRow = NSStackView(views: [falBudgetField, falBudgetHint])
        falBudgetRow.orientation = .horizontal
        falBudgetRow.alignment = .centerY
        falBudgetRow.spacing = 8
        root.addArrangedSubview(labeledRow(falBudgetRowLabel, control: falBudgetRow))

        deepseekField.placeholderString = "sk-..."
        deepseekField.widthAnchor.constraint(equalToConstant: 280).isActive = true
        deepseekField.delegate = self
        deepseekField.target = self
        deepseekField.action = #selector(saveAPIClicked)
        pasteDeepSeekBtn.bezelStyle = .rounded
        pasteDeepSeekBtn.controlSize = .small
        pasteDeepSeekBtn.target = self
        pasteDeepSeekBtn.action = #selector(pasteDeepSeekKeyClicked)
        let dsRow = NSStackView(views: [deepseekField, pasteDeepSeekBtn])
        dsRow.orientation = .horizontal
        dsRow.alignment = .centerY
        dsRow.spacing = 6
        root.addArrangedSubview(labeledRow(deepseekRowLabel, control: dsRow))

        configureAPIStatusLabel(deepseekStatusLabel)
        root.addArrangedSubview(indentedStatusRow(deepseekStatusLabel))

        openrouterField.placeholderString = "sk-or-v1-..."
        openrouterField.widthAnchor.constraint(equalToConstant: 280).isActive = true
        openrouterField.delegate = self
        openrouterField.target = self
        openrouterField.action = #selector(saveAPIClicked)
        pasteOpenRouterBtn.bezelStyle = .rounded
        pasteOpenRouterBtn.controlSize = .small
        pasteOpenRouterBtn.target = self
        pasteOpenRouterBtn.action = #selector(pasteOpenRouterKeyClicked)
        let orRow = NSStackView(views: [openrouterField, pasteOpenRouterBtn])
        orRow.orientation = .horizontal
        orRow.alignment = .centerY
        orRow.spacing = 6
        root.addArrangedSubview(labeledRow(openrouterRowLabel, control: orRow))

        configureAPIStatusLabel(openrouterStatusLabel)
        root.addArrangedSubview(indentedStatusRow(openrouterStatusLabel))

        saveAPIBtn.bezelStyle = .rounded
        saveAPIBtn.target = self
        saveAPIBtn.action = #selector(saveAPIClicked)
        root.addArrangedSubview(saveAPIBtn)

        root.addArrangedSubview(makeSeparator())

        let customHeader = NSStackView()
        customHeader.orientation = .horizontal
        customHeader.spacing = 10
        customLabel.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        addCustomBtn.target = self
        addCustomBtn.action = #selector(addCustomTracker)
        customHeader.addArrangedSubview(customLabel)
        customHeader.addArrangedSubview(addCustomBtn)
        root.addArrangedSubview(customHeader)

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.widthAnchor.constraint(equalToConstant: 540).isActive = true
        scroll.heightAnchor.constraint(equalToConstant: 125).isActive = true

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

        previewTitle.stringValue = L10n.t("菜单栏实时预览：", "Menu Bar Live Preview:", lang: lang)
        zoneRowLabel.stringValue = L10n.t("目标时区：", "Target Zone:", lang: lang)
        langRowLabel.stringValue = L10n.t("界面语言：", "Language:", lang: lang)
        formatRowLabel.stringValue = L10n.t("时间格式：", "Time Format:", lang: lang)
        gaugeRowLabel.stringValue = L10n.t("圆盘样式：", "Gauge Style:", lang: lang)
        refreshRowLabel.stringValue = L10n.t("刷新频率：", "Refresh Interval:", lang: lang)
        tipText.stringValue = L10n.t(
            "系统设置 → 控制中心 → 时钟选项 → 样式选「模拟」可缩小右上角系统时钟",
            "System Settings → Control Center → Clock Options → Style: Analog",
            lang: lang
        )
        openClockBtn.title = L10n.t("系统时钟设置", "Clock Settings", lang: lang)

        introLabel.stringValue = L10n.t(
            "纯本地只读解析 (~/.gemini, ~/.codex, ~/.claude)，零代理劫持：",
            "Pure local read-only parsing (~/.gemini, ~/.codex, ~/.claude):",
            lang: lang
        )
        budgetTitle.stringValue = L10n.t(
            "日预算兜底基线（仅在上游未返回额度窗口时启用）：",
            "Daily fallback budgets (used when upstream quota window is absent):",
            lang: lang
        )
        codexBudgetRowLabel.stringValue = L10n.t("Codex Token 日预算：", "Codex Token Budget:", lang: lang)
        claudeBudgetRowLabel.stringValue = L10n.t("Claude 日预算 ($)：", "Claude USD Budget ($):", lang: lang)
        saveBudgetsBtn.title = L10n.t("保存并刷新", "Save & Refresh", lang: lang)

        keyNote.stringValue = L10n.t(
            "密钥仅以 0600 权限保存在 ~/Library/Application Support/BJClockUsageBar/config.json",
            "Stored locally in ~/Library/Application Support/BJClockUsageBar/config.json (0600)",
            lang: lang
        )
        falKeyRowLabel.stringValue = L10n.t("fal.ai 账单 Key：", "fal.ai Key (BILLING):", lang: lang)
        falBudgetRowLabel.stringValue = L10n.t("fal.ai 预算基线 ($)：", "fal.ai Budget ($):", lang: lang)
        falBudgetHint.stringValue = L10n.t("用于折算圆盘 100% 与低额预警", "100% ring baseline / low alert", lang: lang)
        deepseekRowLabel.stringValue = L10n.t("DeepSeek API Key：", "DeepSeek API Key:", lang: lang)
        openrouterRowLabel.stringValue = L10n.t("OpenRouter Key：", "OpenRouter Key:", lang: lang)
        pasteFalBtn.title = L10n.t("粘贴", "Paste", lang: lang)
        getFalKeyBtn.title = L10n.t("获取 Key ↗", "Get Key ↗", lang: lang)
        pasteDeepSeekBtn.title = L10n.t("粘贴", "Paste", lang: lang)
        pasteOpenRouterBtn.title = L10n.t("粘贴", "Paste", lang: lang)
        saveAPIBtn.title = L10n.t("保存 API Key 并立即拉取", "Save API Keys & Fetch", lang: lang)
        customLabel.stringValue = L10n.t("自定义中转站 (One-API / New-API) 或手动追踪：", "Custom Relay (One-API / New-API) or Manual Tracker:", lang: lang)
        addCustomBtn.title = L10n.t("+ 添加", "+ Add", lang: lang)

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
        notificationsCheck.title = L10n.t("低配额预警 & 5h 恢复满血时系统通知", "Low-quota & 5h reset notifications", lang: lang)
        alertThresholdRowLabel.stringValue = L10n.t("低额预警阈值：", "Low Quota Threshold:", lang: lang)
        alertThresholdPopup.removeAllItems()
        for val in alertThresholdOptions {
            if val == 0 {
                alertThresholdPopup.addItem(withTitle: L10n.t("关闭低额预警 (0%)", "Off (0%)", lang: lang))
            } else {
                alertThresholdPopup.addItem(withTitle: "≤ \(val)%")
            }
        }
        if let aIdx = alertThresholdOptions.firstIndex(of: cfg.lowQuotaAlertPercent) {
            alertThresholdPopup.selectItem(at: aIdx)
        } else if let defIdx = alertThresholdOptions.firstIndex(of: 15) {
            alertThresholdPopup.selectItem(at: defIdx)
        }
        alertThresholdPopup.isEnabled = cfg.enableNotifications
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

        if window?.firstResponder != codexBudgetField.currentEditor() {
            codexBudgetField.stringValue = "\(cfg.codexDailyTokenBudget)"
        }
        if window?.firstResponder != claudeBudgetField.currentEditor() {
            claudeBudgetField.stringValue = String(format: "%.0f", cfg.claudeDailyUSDBudget)
        }

        if window?.firstResponder != falField.currentEditor(), falField.stringValue != cfg.falAPIKey {
            falField.stringValue = cfg.falAPIKey
        }
        if window?.firstResponder != falBudgetField.currentEditor() {
            falBudgetField.stringValue = String(format: "%.0f", cfg.falBudgetUSD)
        }

        if window?.firstResponder != deepseekField.currentEditor(), deepseekField.stringValue != cfg.deepseekAPIKey {
            deepseekField.stringValue = cfg.deepseekAPIKey
        }
        if window?.firstResponder != openrouterField.currentEditor(), openrouterField.stringValue != cfg.openrouterAPIKey {
            openrouterField.stringValue = cfg.openrouterAPIKey
        }

        rebuildCustomTrackersUI()
        syncSnapshots()
    }

    private func updateAPIStatusLabel(_ label: NSTextField, provider: ProviderID, hasKey: Bool, lang: AppLanguage) {
        if let snap = manager.snapshots[provider], snap.available {
            label.stringValue = "🟢 \(snap.statusNote)"
            label.textColor = .systemGreen
        } else if hasKey {
            let note = manager.snapshots[provider]?.statusNote ?? L10n.t("检测中...", "Checking...", lang: lang)
            label.stringValue = "🔴 \(note)"
            label.textColor = .systemRed
        } else {
            label.stringValue = L10n.t("⚪️ 未配置", "⚪️ Not configured", lang: lang)
            label.textColor = .secondaryLabelColor
        }
    }

    private func syncSnapshots() {
        let cfg = manager.config
        let lang = cfg.language
        let timeStr = BeijingClock.formatMenuBarTime(
            format: cfg.clockFormat,
            showPrefix: cfg.showBeijingPrefix,
            timeZoneID: cfg.targetTimeZoneID,
            language: lang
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
                label.stringValue = L10n.t("等待刷新", "Loading", lang: lang)
                label.textColor = .secondaryLabelColor
            }
        }

        updateAPIStatusLabel(
            falStatusLabel,
            provider: .falAI,
            hasKey: !APIProviders.normalizeFalKey(cfg.falAPIKey).isEmpty,
            lang: lang
        )
        updateAPIStatusLabel(
            deepseekStatusLabel,
            provider: .deepseekAPI,
            hasKey: !cfg.deepseekAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            lang: lang
        )
        updateAPIStatusLabel(
            openrouterStatusLabel,
            provider: .openrouterAPI,
            hasKey: !cfg.openrouterAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            lang: lang
        )
    }

    private func configureAPIStatusLabel(_ label: NSTextField) {
        label.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        label.textColor = .secondaryLabelColor
        label.lineBreakMode = .byTruncatingTail
        label.maximumNumberOfLines = 1
        label.translatesAutoresizingMaskIntoConstraints = false
        label.widthAnchor.constraint(lessThanOrEqualToConstant: 385).isActive = true
    }

    private func indentedStatusRow(_ label: NSTextField) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 10
        let spacer = NSView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        spacer.widthAnchor.constraint(equalToConstant: 145).isActive = true
        spacer.heightAnchor.constraint(equalToConstant: 1).isActive = true
        row.addArrangedSubview(spacer)
        row.addArrangedSubview(label)
        return row
    }

    private func labeledRow(_ label: NSTextField, control: NSView) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 10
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

    @objc private func alertThresholdChanged() {
        let idx = alertThresholdPopup.indexOfSelectedItem
        guard idx >= 0 && idx < alertThresholdOptions.count else { return }
        let threshold = alertThresholdOptions[idx]
        manager.updateConfig { $0.lowQuotaAlertPercent = threshold }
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
        saveBudgetsIfNeeded(forceRefresh: true)
    }

    private func saveBudgetsIfNeeded(forceRefresh: Bool) {
        let codexTok = Int64(TokenFormatter.parsePositiveNumber(
            codexBudgetField.stringValue,
            fallback: Double(manager.config.codexDailyTokenBudget),
            minValue: 1000
        ).rounded())
        let claudeUSD = TokenFormatter.parsePositiveNumber(
            claudeBudgetField.stringValue,
            fallback: manager.config.claudeDailyUSDBudget,
            minValue: 1.0
        )
        let changed = codexTok != manager.config.codexDailyTokenBudget
            || abs(claudeUSD - manager.config.claudeDailyUSDBudget) > 0.001
        guard changed || forceRefresh else { return }
        if changed {
            manager.updateConfig {
                $0.codexDailyTokenBudget = codexTok
                $0.claudeDailyUSDBudget = claudeUSD
            }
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

    @objc private func pasteFalKeyClicked() {
        guard let pasted = NSPasteboard.general.string(forType: .string)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !pasted.isEmpty else {
            return
        }
        falField.stringValue = pasted
        saveAPIIfNeeded(forceRefresh: true)
    }

    @objc private func pasteDeepSeekKeyClicked() {
        guard let pasted = NSPasteboard.general.string(forType: .string)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !pasted.isEmpty else {
            return
        }
        deepseekField.stringValue = pasted
        saveAPIIfNeeded(forceRefresh: true)
    }

    @objc private func pasteOpenRouterKeyClicked() {
        guard let pasted = NSPasteboard.general.string(forType: .string)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !pasted.isEmpty else {
            return
        }
        openrouterField.stringValue = pasted
        saveAPIIfNeeded(forceRefresh: true)
    }

    @objc private func openFalKeysPage() {
        if let url = URL(string: "https://fal.ai/dashboard/keys") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func saveAPIClicked() {
        saveAPIIfNeeded(forceRefresh: true)
    }

    private func saveAPIIfNeeded(forceRefresh: Bool) {
        let oldFal = manager.config.falAPIKey
        let oldDS = manager.config.deepseekAPIKey
        let oldOR = manager.config.openrouterAPIKey
        let falKey = falField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let falBudget = TokenFormatter.parsePositiveNumber(
            falBudgetField.stringValue,
            fallback: manager.config.falBudgetUSD,
            minValue: 1.0
        )
        let ds = deepseekField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let or = openrouterField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let changed = falKey != oldFal
            || abs(falBudget - manager.config.falBudgetUSD) > 0.001
            || ds != oldDS
            || or != oldOR
        guard changed || forceRefresh else { return }
        if changed {
            manager.updateConfig {
                $0.falAPIKey = falKey
                $0.falBudgetUSD = falBudget
                if oldFal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !falKey.isEmpty {
                    $0.setProvider(.falAI, enabled: true)
                }
                $0.deepseekAPIKey = ds
                if oldDS.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !ds.isEmpty {
                    $0.setProvider(.deepseekAPI, enabled: true)
                }
                $0.openrouterAPIKey = or
                if oldOR.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !or.isEmpty {
                    $0.setProvider(.openrouterAPI, enabled: true)
                }
            }
        }
        manager.refreshNow()
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        guard let sender = obj.object as? NSTextField else { return }
        if sender === falBudgetField || sender === falField || sender === deepseekField || sender === openrouterField {
            saveAPIIfNeeded(forceRefresh: false)
        } else if sender === codexBudgetField || sender === claudeBudgetField {
            saveBudgetsIfNeeded(forceRefresh: false)
        }
    }

    func windowWillClose(_ notification: Notification) {
        window?.makeFirstResponder(nil)
        saveBudgetsIfNeeded(forceRefresh: false)
        saveAPIIfNeeded(forceRefresh: false)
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
