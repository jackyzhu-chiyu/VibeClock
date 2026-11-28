import AppKit
import Combine

@MainActor
final class StatusBarController: NSObject {
    private let statusItem: NSStatusItem
    private let manager: UsageManager
    private let popover: NSPopover
    private var eventMonitor: Any?
    private var clockTimer: Timer?
    private var refreshTimer: Timer?
    private var envTimer: Timer?
    private var cancellables = Set<AnyCancellable>()
    private var lastRenderedTimeText: String = ""
    private var lastRenderedGaugeSignature: String = ""
    private var preferencesController: PreferencesWindowController?

    init(manager: UsageManager) {
        self.manager = manager
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.statusItem.autosaveName = "com.jackyzhu.BJClockUsageBar.statusItem"
        self.popover = NSPopover()
        super.init()

        let popoverVC = PopoverViewController(
            manager: manager,
            onOpenPreferences: { [weak self] in self?.openPreferences() },
            onOpenSystemClock: { [weak self] in self?.openSystemClockSettings() },
            onSizeChanged: { [weak self] size in
                self?.popover.contentSize = size
            }
        )
        popover.contentViewController = popoverVC
        popover.behavior = .transient
        popover.animates = true

        if let button = statusItem.button {
            button.font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .medium)
            button.target = self
            button.action = #selector(togglePopover(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        bindManager()
        startTimers()
        updateButtonTitle(force: true)
        manager.refreshNow()
        manager.refreshEnvStatusNow()
    }

    private func bindManager() {
        manager.$snapshots
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateButtonTitle()
            }
            .store(in: &cancellables)

        manager.$config
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateButtonTitle(force: true)
                self?.restartRefreshTimer()
            }
            .store(in: &cancellables)

        manager.$envStatus
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateButtonTitle(force: true)
            }
            .store(in: &cancellables)
    }

    private func startTimers() {
        clockTimer?.invalidate()
        clockTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.updateButtonTitle()
            }
        }
        RunLoop.main.add(clockTimer!, forMode: .common)

        envTimer?.invalidate()
        envTimer = Timer.scheduledTimer(withTimeInterval: 600.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.manager.refreshEnvStatusNow()
            }
        }
        RunLoop.main.add(envTimer!, forMode: .common)

        restartRefreshTimer()
    }

    private func restartRefreshTimer() {
        refreshTimer?.invalidate()
        let interval = TimeInterval(max(15, manager.config.refreshIntervalSeconds))
        refreshTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.manager.refreshNow()
            }
        }
        RunLoop.main.add(refreshTimer!, forMode: .common)
    }

    private func resolvedConfigForMenuBar(timeStr: String) -> AppConfig {
        var cfg = manager.config
        guard cfg.autoCompactOnNotch,
              cfg.gaugeStyle == .concentricWithPercent,
              cfg.enabledProviders.count >= 2 else {
            return cfg
        }

        let hasNotch = NSScreen.screens.contains { $0.safeAreaInsets.top > 0 }
        guard hasNotch else { return cfg }

        // Estimate rendered width with percentage labels; drop percentage text on notched screens if > 130pt
        let font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .medium)
        let timeWidth = ceil((timeStr as NSString).size(withAttributes: [.font: font]).width)
        let imgWidth = GaugeIconRenderer.renderCombinedGaugesImage(
            config: cfg,
            snapshots: manager.snapshots,
            size: 20,
            spacing: 7
        )?.size.width ?? 0

        if timeWidth + imgWidth + 8 > 130 {
            cfg.gaugeStyle = .concentric
        }
        return cfg
    }

    private func updateButtonTitle(force: Bool = false) {
        guard let button = statusItem.button else { return }
        let timeStr = BeijingClock.formatMenuBarTime(
            date: Date(),
            format: manager.config.clockFormat,
            showPrefix: manager.config.showBeijingPrefix,
            timeZoneID: manager.config.targetTimeZoneID,
            language: manager.config.language
        )
        let effectiveConfig = resolvedConfigForMenuBar(timeStr: timeStr)
        let gaugeSig = Self.gaugeSignature(config: effectiveConfig, snapshots: manager.snapshots)
        guard force || timeStr != lastRenderedTimeText || gaugeSig != lastRenderedGaugeSignature else {
            return
        }
        lastRenderedTimeText = timeStr
        lastRenderedGaugeSignature = gaugeSig

        let gaugesImage = GaugeIconRenderer.renderCombinedGaugesImage(
            config: effectiveConfig,
            snapshots: manager.snapshots,
            size: 20,
            spacing: 7
        )

        button.title = gaugesImage != nil ? "\(timeStr) " : timeStr
        button.image = gaugesImage
        button.imagePosition = gaugesImage != nil ? .imageRight : .noImage
        button.sizeToFit()
        statusItem.length = NSStatusItem.variableLength
        button.toolTip = BarFormatter.formatTooltip(
            config: manager.config,
            snapshots: manager.snapshots,
            envStatus: manager.envStatus
        )
    }

    private static func gaugeSignature(config: AppConfig, snapshots: [ProviderID: UsageSnapshot]) -> String {
        guard config.showBarUsage else { return "hidden" }
        let parts = config.enabledProviders.map { id -> String in
            let snap = snapshots[id]
            let o = snap?.outerRemainingPercent ?? snap?.remainingPercent
            let i = snap?.innerRemainingPercent
            let oInt = o.map { Int($0.rounded()) } ?? -1
            let iInt = i.map { Int($0.rounded()) } ?? -1
            return "\(id.rawValue):\(oInt):\(iInt)"
        }
        return "\(config.gaugeStyle.rawValue)|" + parts.joined(separator: ",")
    }

    func handleReopen() {
        if statusItem.button?.window != nil && statusItem.isVisible {
            showPopover()
        } else {
            openPreferences()
        }
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        if popover.isShown {
            closePopover(sender)
        } else {
            showPopover()
        }
    }

    private func showPopover() {
        guard let button = statusItem.button else { return }
        manager.refreshNow()
        if let vc = popover.contentViewController {
            vc.view.layoutSubtreeIfNeeded()
            popover.contentSize = vc.preferredContentSize
        }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        NSApp.activate(ignoringOtherApps: true)

        eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                if self?.popover.isShown == true {
                    self?.closePopover(nil)
                }
            }
        }
    }

    private func closePopover(_ sender: AnyObject?) {
        popover.performClose(sender)
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
    }

    private func openPreferences() {
        if preferencesController == nil {
            preferencesController = PreferencesWindowController(manager: manager)
        }
        preferencesController?.showWindow(nil)
        preferencesController?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func openSystemClockSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.ControlCenter-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }
}
