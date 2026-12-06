import Foundation
import UserNotifications

enum EnvSentinel {
    struct EnvStatus: Sendable, Equatable {
        enum Level: Sendable, Equatable {
            case matched
            case mismatched
            case unknown
            case disabled
        }

        let level: Level
        let badgeZh: String
        let badgeEn: String
        let detailZh: String
        let detailEn: String

        func badge(_ lang: AppLanguage) -> String {
            lang == .zh ? badgeZh : badgeEn
        }

        func detail(_ lang: AppLanguage) -> String {
            lang == .zh ? detailZh : detailEn
        }

        static let disabled = EnvStatus(
            level: .disabled,
            badgeZh: "⚪️ 哨兵已关闭",
            badgeEn: "⚪️ Sentinel Off",
            detailZh: "可在设置中开启系统时区与代理出口一致性检测",
            detailEn: "Enable outbound IP vs system timezone check in Settings"
        )

        static let checking = EnvStatus(
            level: .unknown,
            badgeZh: "⏳ 检测出口中...",
            badgeEn: "⏳ Checking IP...",
            detailZh: "正在检测系统时区与代理出口 IP 是否一致",
            detailEn: "Checking if system timezone matches outbound IP"
        )
    }

    private static let session: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 6
        cfg.timeoutIntervalForResource = 8
        return URLSession(configuration: cfg)
    }()

    static func evaluate(
        systemTZ: TimeZone = .current,
        ipCountry: String?,
        ipTimeZoneID: String?,
        now: Date = Date()
    ) -> EnvStatus {
        guard let ipTZID = ipTimeZoneID, !ipTZID.isEmpty else {
            return EnvStatus(
                level: .unknown,
                badgeZh: "⚪️ 出口未探测",
                badgeEn: "⚪️ IP Unknown",
                detailZh: "无法获取公网出口时区，请检查网络",
                detailEn: "Could not resolve outbound IP timezone"
            )
        }

        let country = ipCountry?.uppercased() ?? ""
        let sysID = systemTZ.identifier
        let ipTZ = TimeZone(identifier: ipTZID)

        let sameID = (sysID == ipTZID)
        let bothUS = sysID.hasPrefix("America/") && (country == "US" || ipTZID.hasPrefix("America/"))
        let sameOffset = ipTZ.map { $0.secondsFromGMT(for: now) == systemTZ.secondsFromGMT(for: now) } ?? false
        let isChinaDrift = (country == "CN" || ipTZID == "Asia/Shanghai") && sysID.hasPrefix("America/")

        let matched = !isChinaDrift && (sameID || bothUS || sameOffset)
        let regionTag = country.isEmpty ? ipTZID : country

        if matched {
            return EnvStatus(
                level: .matched,
                badgeZh: "🟢 环境一致 · \(regionTag)",
                badgeEn: "🟢 Clean · \(regionTag)",
                detailZh: "系统时区 (\(sysID)) 与出口 IP (\(ipTZID)) 匹配",
                detailEn: "System TZ (\(sysID)) aligns with IP (\(ipTZID))"
            )
        } else {
            return EnvStatus(
                level: .mismatched,
                badgeZh: "🟡 出口偏移 · \(regionTag)",
                badgeEn: "🟡 IP Drift · \(regionTag)",
                detailZh: "注意：系统为 \(sysID)，当前出口为 \(regionTag) (\(ipTZID))",
                detailEn: "Warning: System is \(sysID) while IP is \(regionTag) (\(ipTZID))"
            )
        }
    }

    static func fetchLiveStatus(enabled: Bool, systemTZ: TimeZone = .current) async -> EnvStatus {
        guard enabled else { return .disabled }

        if let res = await queryIPWhoIs() {
            return evaluate(systemTZ: systemTZ, ipCountry: res.country, ipTimeZoneID: res.tzID)
        }
        if let res = await queryIPApiCo() {
            return evaluate(systemTZ: systemTZ, ipCountry: res.country, ipTimeZoneID: res.tzID)
        }
        return evaluate(systemTZ: systemTZ, ipCountry: nil, ipTimeZoneID: nil)
    }

    private static func queryIPWhoIs() async -> (country: String?, tzID: String?)? {
        guard let url = URL(string: "https://ipwho.is/") else { return nil }
        guard let (data, resp) = try? await session.data(from: url),
              let http = resp as? HTTPURLResponse, http.statusCode == 200,
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        if let success = obj["success"] as? Bool, !success { return nil }
        let country = obj["country_code"] as? String
        let tzID = (obj["timezone"] as? [String: Any])?["id"] as? String
        return (country, tzID)
    }

    private static func queryIPApiCo() async -> (country: String?, tzID: String?)? {
        guard let url = URL(string: "https://ipapi.co/json/") else { return nil }
        var req = URLRequest(url: url)
        req.setValue("VibeClock/1.0", forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await session.data(for: req),
              let http = resp as? HTTPURLResponse, http.statusCode == 200,
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        return (obj["country_code"] as? String, obj["timezone"] as? String)
    }
}

enum SmartAgentAdvisor {
    static func advise(
        config: AppConfig,
        snapshots: [ProviderID: UsageSnapshot],
        language: AppLanguage
    ) -> String? {
        let coreOrder: [ProviderID] = [.antigravity, .codex, .claude]
        let candidates = coreOrder.compactMap { id -> (provider: ProviderID, pct: Double)? in
            guard let snap = snapshots[id], snap.available, let pct = snap.remainingPercent else { return nil }
            return (id, pct)
        }
        guard !candidates.isEmpty else { return nil }

        let best = candidates.max(by: { $0.pct < $1.pct })!
        let enabledCandidates = candidates.filter { config.isProviderEnabled($0.provider) }
        let lowestEnabled = enabledCandidates.min(by: { $0.pct < $1.pct })

        if let low = lowestEnabled,
           low.pct <= 20.0,
           best.provider != low.provider,
           best.pct > 30.0 {
            let bestInt = Int(best.pct.rounded())
            return language == .zh
                ? "💡 \(low.provider.shortLabel) 余量紧缺，建议切至 \(best.provider.shortLabel) (余 \(bestInt)%)"
                : "💡 \(low.provider.shortLabel) low — switch to \(best.provider.shortLabel) (\(bestInt)% left)"
        }

        let bestInt = Int(best.pct.rounded())
        return language == .zh
            ? "⚡️ 当前最充裕: \(best.provider.shortLabel) (余 \(bestInt)%)"
            : "⚡️ Best Headroom: \(best.provider.shortLabel) (\(bestInt)% left)"
    }
}

struct QuotaAlertTracker: Sendable {
    struct AlertPayload: Sendable, Equatable {
        let id: String
        let title: String
        let body: String
    }

    private let persistCooldown: Bool
    private let suiteName: String?
    private let cooldownSeconds: TimeInterval

    private(set) var notifiedLowKeys: Set<String> = []
    private(set) var depletedKeys: Set<String> = []
    private(set) var lastNotifiedAt: [String: Date] = [:]

    init(
        persistCooldown: Bool = false,
        suiteName: String? = nil,
        cooldownSeconds: TimeInterval = 6 * 3600
    ) {
        self.persistCooldown = persistCooldown
        self.suiteName = suiteName
        self.cooldownSeconds = cooldownSeconds
    }

    private func persistedDate(for key: String) -> Date? {
        guard persistCooldown else { return nil }
        let defaults = suiteName.flatMap { UserDefaults(suiteName: $0) } ?? .standard
        let ts = defaults.double(forKey: "BJClockUsageBar.lastLowAlertAt.\(key)")
        return ts > 0 ? Date(timeIntervalSince1970: ts) : nil
    }

    private func savePersistedDate(_ date: Date, for key: String) {
        guard persistCooldown else { return }
        let defaults = suiteName.flatMap { UserDefaults(suiteName: $0) } ?? .standard
        defaults.set(date.timeIntervalSince1970, forKey: "BJClockUsageBar.lastLowAlertAt.\(key)")
    }

    mutating func evaluate(
        config: AppConfig,
        snapshots: [ProviderID: UsageSnapshot],
        language: AppLanguage,
        now: Date = Date()
    ) -> [AlertPayload] {
        var alerts: [AlertPayload] = []
        let advice = SmartAgentAdvisor.advise(config: config, snapshots: snapshots, language: language)
        let threshold = max(0, min(50, config.lowQuotaAlertPercent))

        for id in config.enabledProviders {
            guard let snap = snapshots[id], snap.available, let pct = snap.remainingPercent else { continue }
            let key = id.rawValue

            if pct < 50.0 {
                depletedKeys.insert(key)
            }

            if threshold > 0 {
                if pct <= Double(threshold) {
                    let lastTime = lastNotifiedAt[key] ?? persistedDate(for: key)
                    let cooldownElapsed = lastTime.map { now.timeIntervalSince($0) >= cooldownSeconds } ?? true
                    if !notifiedLowKeys.contains(key), cooldownElapsed {
                        notifiedLowKeys.insert(key)
                        lastNotifiedAt[key] = now
                        savePersistedDate(now, for: key)
                        let pctInt = Int(pct.rounded())
                        let title = language == .zh
                            ? "⚠️ \(id.shortLabel) 配额仅剩 \(pctInt)%"
                            : "⚠️ \(id.shortLabel) Quota Low (\(pctInt)% left)"
                        let body = advice ?? (language == .zh ? "请留意配额消耗或切换其他 Agent。" : "Consider switching to another agent.")
                        alerts.append(AlertPayload(id: "low-\(key)", title: title, body: body))
                    }
                } else if pct >= Double(threshold + 10) {
                    notifiedLowKeys.remove(key)
                }
            }

            if pct >= 95.0, depletedKeys.contains(key) {
                depletedKeys.remove(key)
                let title = language == .zh
                    ? "⚡️ \(id.shortLabel) 配额已恢复满血"
                    : "⚡️ \(id.shortLabel) Quota Restored"
                let body = language == .zh
                    ? "当前剩余 \(Int(pct.rounded()))%，可切回主力使用。"
                    : "Now at \(Int(pct.rounded()))% remaining."
                alerts.append(AlertPayload(id: "reset-\(key)", title: title, body: body))
            }
        }

        return alerts
    }
}

enum NotificationDispatcher {
    private static var hasRequestedAuth = false

    static func send(_ alert: QuotaAlertTracker.AlertPayload) {
        // Never invoke UNUserNotificationCenter outside a proper .app bundle (e.g. CLI test binary)
        guard Bundle.main.bundleURL.pathExtension == "app" else { return }

        let center = UNUserNotificationCenter.current()
        if !hasRequestedAuth {
            hasRequestedAuth = true
            center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }

        let content = UNMutableNotificationContent()
        content.title = alert.title
        content.body = alert.body
        content.sound = .default

        let req = UNNotificationRequest(identifier: alert.id, content: content, trigger: nil)
        center.add(req, withCompletionHandler: nil)
    }
}
