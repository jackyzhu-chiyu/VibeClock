import Foundation
import Combine

enum BarFormatter {
    static func formatTooltip(
        config: AppConfig,
        snapshots: [ProviderID: UsageSnapshot],
        envStatus: EnvSentinel.EnvStatus? = nil
    ) -> String {
        let lang = config.language
        let opt = TargetZoneOption.option(for: config.targetTimeZoneID)
        var lines: [String] = [
            "\(opt.fullLabel(lang)): \(BeijingClock.formatFullBeijingDate(timeZoneID: config.targetTimeZoneID, language: lang))",
            "\(L10n.localRefPrefix(lang)) \(BeijingClock.formatLocalTime(language: lang))"
        ]
        if let envStatus, envStatus.level != .disabled {
            lines.append(envStatus.detail(lang))
        }
        for id in config.enabledProviders {
            guard let snap = snapshots[id] else { continue }
            let pct = snap.remainingPercent.map { "\(Int($0.rounded()))%" } ?? "—"
            lines.append("\(id.title(lang)): \(L10n.remaining(Int(snap.remainingPercent?.rounded() ?? 0), lang: lang)) (\(snap.statusNote)) [\(pct)]")
        }
        return lines.joined(separator: "\n")
    }
}

@MainActor
final class UsageManager: ObservableObject {
    @Published var config: AppConfig
    @Published var snapshots: [ProviderID: UsageSnapshot] = [:]
    @Published var envStatus: EnvSentinel.EnvStatus = .checking
    @Published var isRefreshing: Bool = false
    @Published var isSyncingAgy: Bool = false
    @Published var lastRefreshDate: Date?

    private let store: ConfigStore
    private var refreshTask: Task<Void, Never>?
    private var agySyncTask: Task<Void, Never>?
    private var envTask: Task<Void, Never>?
    private var alertTracker = QuotaAlertTracker(persistCooldown: true)
    private var directoryWatcher: DirectoryWatcher?

    init(store: ConfigStore = .shared) {
        self.store = store
        let loaded = store.load()
        self.config = loaded
        self.envStatus = loaded.enableEnvSentinel ? .checking : .disabled
        setupDirectoryWatcher()
    }

    private func setupDirectoryWatcher() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let urls = [
            home.appendingPathComponent(".gemini/antigravity-cli", isDirectory: true),
            home.appendingPathComponent(".codex/sessions", isDirectory: true),
            home.appendingPathComponent(".claude/projects", isDirectory: true)
        ]
        directoryWatcher = DirectoryWatcher(urls: urls) { [weak self] in
            Task { @MainActor in
                self?.refreshNow(triggerAgySyncIfStale: false)
            }
        }
    }

    func updateConfig(_ mutate: (inout AppConfig) -> Void) {
        let oldTZ = config.targetTimeZoneID
        let oldLang = config.language
        let oldSentinel = config.enableEnvSentinel
        mutate(&config)
        store.save(config)

        if config.enableEnvSentinel != oldSentinel {
            if config.enableEnvSentinel {
                refreshEnvStatusNow()
            } else {
                envStatus = .disabled
            }
        }
        if config.targetTimeZoneID != oldTZ || config.language != oldLang {
            refreshNow(triggerAgySyncIfStale: false)
        }
    }

    func toggleProvider(_ id: ProviderID) {
        let nowEnabled = !config.isProviderEnabled(id)
        updateConfig { $0.setProvider(id, enabled: nowEnabled) }
        refreshNow()
    }

    func setAntigravityRemaining(_ percent: Double) {
        let clamped = max(0, min(100, percent))
        updateConfig { $0.antigravityRemainingPercent = clamped }
        snapshots[.antigravity] = Self.buildAntigravitySnapshot(config: config, now: Date())
    }

    nonisolated static func buildAntigravitySnapshot(config: AppConfig, now: Date = Date()) -> UsageSnapshot {
        AntigravityProvider().fetch(
            fallbackPercent: config.antigravityRemainingPercent,
            fallbackNote: config.antigravityNote,
            poolFilter: config.agyPoolFilter,
            language: config.language,
            now: now
        )
    }

    func refreshEnvStatusNow() {
        envTask?.cancel()
        let enabled = config.enableEnvSentinel
        if !enabled {
            envStatus = .disabled
            return
        }
        envStatus = .checking
        envTask = Task {
            let status = await EnvSentinel.fetchLiveStatus(enabled: enabled)
            guard !Task.isCancelled else { return }
            self.envStatus = status
        }
    }

    func refreshNow(triggerAgySyncIfStale: Bool = true) {
        refreshTask?.cancel()
        let currentConfig = config
        isRefreshing = true

        refreshTask = Task {
            let fetched = await Self.collectAll(config: currentConfig)
            guard !Task.isCancelled else { return }
            self.snapshots = fetched
            self.lastRefreshDate = Date()
            self.isRefreshing = false

            if currentConfig.enableNotifications {
                let alerts = self.alertTracker.evaluate(
                    config: currentConfig,
                    snapshots: fetched,
                    language: currentConfig.language
                )
                for alert in alerts {
                    NotificationDispatcher.send(alert)
                }
            }
        }

        if triggerAgySyncIfStale && config.isProviderEnabled(.antigravity) {
            let age = AgyLiveSyncer.cacheAgeSeconds() ?? .infinity
            if age > 180 {
                syncAgyAndRefresh(force: false)
            }
        }
    }

    func syncAgyAndRefresh(force: Bool = true) {
        if !force {
            let age = AgyLiveSyncer.cacheAgeSeconds() ?? .infinity
            if age <= 180 { return }
        }
        guard agySyncTask == nil else { return }

        isSyncingAgy = true
        agySyncTask = Task {
            _ = await AgyLiveSyncer.syncNow(timeoutSeconds: 12.0)
            self.agySyncTask = nil
            self.isSyncingAgy = false
            self.refreshNow(triggerAgySyncIfStale: false)
        }
    }

    nonisolated static func collectAll(config: AppConfig) async -> [ProviderID: UsageSnapshot] {
        var targets = Set(config.enabledProviders).union([.antigravity, .codex, .claude])
        if !APIProviders.normalizeFalKey(config.falAPIKey).isEmpty {
            targets.insert(.falAI)
        }
        let useTargetDay = config.useBeijingDayBoundary
        let tzID = config.targetTimeZoneID
        let lang = config.language
        let now = Date()

        return await withTaskGroup(of: (ProviderID, UsageSnapshot).self) { group in
            for provider in targets {
                group.addTask {
                    let snap: UsageSnapshot
                    switch provider {
                    case .antigravity:
                        snap = buildAntigravitySnapshot(config: config, now: now)
                    case .codex:
                        snap = CodexProvider().fetch(
                            useBeijingDay: useTargetDay,
                            dailyTokenBudget: config.codexDailyTokenBudget,
                            targetTimeZoneID: tzID,
                            language: lang,
                            now: now
                        )
                    case .claude:
                        snap = ClaudeCodeProvider().fetch(
                            useBeijingDay: useTargetDay,
                            dailyUSDBudget: config.claudeDailyUSDBudget,
                            targetTimeZoneID: tzID,
                            language: lang,
                            now: now
                        )
                    case .falAI:
                        snap = await APIProviders.fetchFalAI(
                            apiKey: config.falAPIKey,
                            budgetUSD: config.falBudgetUSD,
                            useBeijingDay: useTargetDay,
                            targetTimeZoneID: tzID,
                            language: lang,
                            now: now
                        )
                    case .deepseekAPI:
                        snap = await APIProviders.fetchDeepSeek(apiKey: config.deepseekAPIKey, now: now)
                    case .openrouterAPI:
                        snap = await APIProviders.fetchOpenRouter(apiKey: config.openrouterAPIKey, now: now)
                    case .customQuota:
                        snap = await APIProviders.fetchCustomTrackers(config.customTrackers, now: now)
                    }
                    return (provider, snap)
                }
            }

            var result: [ProviderID: UsageSnapshot] = [:]
            for await (id, snap) in group {
                result[id] = snap
            }
            return result
        }
    }
}
