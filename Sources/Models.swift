import Foundation

enum ClockFormat: String, Codable, CaseIterable, Identifiable {
    case hm = "HH:mm"
    case hms = "HH:mm:ss"
    case mdHm = "MM/dd HH:mm"
    case weekdayHm = "EEE HH:mm"
    case fullCompact = "MM/dd EEE HH:mm"

    var id: String { rawValue }

    var displayName: String { displayName(.zh) }

    func displayName(_ lang: AppLanguage) -> String {
        switch self {
        case .hm: return lang == .zh ? "极简时分 (19:10)" : "Minimal (19:10)"
        case .hms: return lang == .zh ? "包含秒数 (19:10:08)" : "With Seconds (19:10:08)"
        case .mdHm: return lang == .zh ? "月日时分 (11/27 19:10)" : "Date & Time (11/27 19:10)"
        case .weekdayHm: return lang == .zh ? "星期时分 (周五 19:10)" : "Weekday (Fri 19:10)"
        case .fullCompact: return lang == .zh ? "完整日期 (11/27 周五 19:10)" : "Full Compact (11/27 Fri 19:10)"
        }
    }
}

enum GaugeStyle: String, Codable, CaseIterable, Identifiable {
    case concentric = "concentric"
    case concentricWithPercent = "concentric_percent"
    case pieDisc = "pie_disc"

    var id: String { rawValue }

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        switch raw {
        case "concentric", "ring_letter":
            self = .concentric
        case "concentric_percent", "ring_percent":
            self = .concentricWithPercent
        case "pie_disc":
            self = .pieDisc
        default:
            self = .concentricWithPercent
        }
    }

    var displayName: String { displayName(.zh) }

    func displayName(_ lang: AppLanguage) -> String {
        switch self {
        case .concentric: return lang == .zh ? "同心双环 (外周/内5h)" : "Concentric Rings"
        case .concentricWithPercent: return lang == .zh ? "同心双环 + 百分比" : "Concentric + %"
        case .pieDisc: return lang == .zh ? "实心扇形圆盘" : "Pie Disc"
        }
    }
}

enum ProviderID: String, Codable, CaseIterable, Identifiable, Hashable {
    case antigravity = "antigravity"
    case codex = "codex"
    case claude = "claude"
    case falAI = "fal_ai"
    case deepseekAPI = "deepseek_api"
    case openrouterAPI = "openrouter_api"
    case customQuota = "custom_quota"

    var id: String { rawValue }

    var title: String { title(.zh) }

    func title(_ lang: AppLanguage) -> String {
        switch self {
        case .antigravity: return "Antigravity (AGY)"
        case .codex: return "Codex"
        case .claude: return "Claude"
        case .falAI: return "fal.ai"
        case .deepseekAPI: return "DeepSeek API"
        case .openrouterAPI: return "OpenRouter"
        case .customQuota: return lang == .zh ? "自定义 / 中转站" : "Custom / Relay"
        }
    }

    var shortLabel: String {
        switch self {
        case .antigravity: return "AGY"
        case .codex: return "Codex"
        case .claude: return "Claude"
        case .falAI: return "fal"
        case .deepseekAPI: return "DS"
        case .openrouterAPI: return "OR"
        case .customQuota: return "Custom"
        }
    }

    var gaugeLetter: String {
        switch self {
        case .antigravity: return "A"
        case .codex: return "X"
        case .claude: return "C"
        case .falAI: return "F"
        case .deepseekAPI: return "D"
        case .openrouterAPI: return "R"
        case .customQuota: return "Q"
        }
    }

    var isBalanceAPI: Bool {
        switch self {
        case .falAI, .deepseekAPI, .openrouterAPI:
            return true
        default:
            return false
        }
    }

    var dashboardKeysURL: URL? {
        switch self {
        case .falAI: return URL(string: "https://fal.ai/dashboard/keys")
        case .deepseekAPI: return URL(string: "https://platform.deepseek.com/api_keys")
        case .openrouterAPI: return URL(string: "https://openrouter.ai/settings/keys")
        default: return nil
        }
    }

    var dashboardBillingURL: URL? {
        switch self {
        case .falAI: return URL(string: "https://fal.ai/dashboard/billing")
        case .deepseekAPI: return URL(string: "https://platform.deepseek.com/usage")
        case .openrouterAPI: return URL(string: "https://openrouter.ai/activity")
        default: return nil
        }
    }
}

struct ModelBreakdown: Identifiable, Sendable {
    var id: String { model }
    let model: String
    let inputTokens: Int64
    let outputTokens: Int64
    let cacheReadTokens: Int64
    let cacheWriteTokens: Int64
    let costUSD: Double
    let requests: Int

    var totalTokens: Int64 {
        inputTokens + outputTokens + cacheReadTokens + cacheWriteTokens
    }
}

struct QuotaWindow: Sendable {
    let label: String
    let remainingPercent: Double
    let resetsAt: Date?
    let isLongPeriod: Bool

    init(label: String, remainingPercent: Double, resetsAt: Date?, isLongPeriod: Bool = false) {
        self.label = label
        self.remainingPercent = remainingPercent
        self.resetsAt = resetsAt
        self.isLongPeriod = isLongPeriod
    }
}

struct UsageSnapshot: Identifiable, Sendable {
    var id: ProviderID { provider }
    let provider: ProviderID
    let available: Bool
    let statusNote: String
    let todayInputTokens: Int64
    let todayOutputTokens: Int64
    let todayCacheTokens: Int64
    let todayCostUSD: Double?
    let todayRequests: Int
    let balanceText: String?
    let remainingPercent: Double?
    let outerRemainingPercent: Double?
    let innerRemainingPercent: Double?
    let quotaWindows: [QuotaWindow]
    let models: [ModelBreakdown]
    let updatedAt: Date

    init(
        provider: ProviderID,
        available: Bool,
        statusNote: String,
        todayInputTokens: Int64,
        todayOutputTokens: Int64,
        todayCacheTokens: Int64,
        todayCostUSD: Double?,
        todayRequests: Int,
        balanceText: String?,
        remainingPercent: Double?,
        outerRemainingPercent: Double? = nil,
        innerRemainingPercent: Double? = nil,
        quotaWindows: [QuotaWindow],
        models: [ModelBreakdown],
        updatedAt: Date
    ) {
        self.provider = provider
        self.available = available
        self.statusNote = statusNote
        self.todayInputTokens = todayInputTokens
        self.todayOutputTokens = todayOutputTokens
        self.todayCacheTokens = todayCacheTokens
        self.todayCostUSD = todayCostUSD
        self.todayRequests = todayRequests
        self.balanceText = balanceText
        self.remainingPercent = remainingPercent
        self.outerRemainingPercent = outerRemainingPercent ?? remainingPercent
        self.innerRemainingPercent = innerRemainingPercent
        self.quotaWindows = quotaWindows
        self.models = models
        self.updatedAt = updatedAt
    }

    var todayTotalTokens: Int64 {
        todayInputTokens + todayOutputTokens + todayCacheTokens
    }

    var activeTokens: Int64 {
        todayInputTokens + todayOutputTokens
    }
}

struct CustomModelTracker: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var name: String
    var enabled: Bool
    var remainingPercent: Double
    var note: String
    var apiBaseURL: String
    var apiToken: String
    var apiUserID: String
}

enum AgyPoolFilter: String, Codable, CaseIterable, Identifiable {
    case bottleneck = "bottleneck"
    case gemini = "gemini"
    case thirdParty = "3p"

    var id: String { rawValue }

    var displayName: String { displayName(.zh) }

    func displayName(_ lang: AppLanguage) -> String {
        switch self {
        case .bottleneck: return lang == .zh ? "最低瓶颈" : "Lowest"
        case .gemini: return "Gemini"
        case .thirdParty: return "3P/Claude"
        }
    }
}

struct AppConfig: Codable, Equatable {
    var targetTimeZoneID: String = "Asia/Shanghai"
    var language: AppLanguage = .zh
    var clockFormat: ClockFormat = .hm
    var showBeijingPrefix: Bool = false
    var showBarUsage: Bool = true
    var gaugeStyle: GaugeStyle = .concentricWithPercent
    var enabledProviders: [ProviderID] = [.antigravity, .codex]
    var refreshIntervalSeconds: Int = 60
    var useBeijingDayBoundary: Bool = true
    var showCacheInBarTokens: Bool = false
    var agyPoolFilter: AgyPoolFilter = .gemini

    // Convenience features
    var enableNotifications: Bool = true
    var lowQuotaAlertPercent: Int = 15
    var enableEnvSentinel: Bool = true
    var autoCompactOnNotch: Bool = true

    // Antigravity manual calibration state (fallback when agy cache not present)
    var antigravityRemainingPercent: Double = 100.0
    var antigravityNote: String = "无公开本地接口，支持滑块快速校准"

    // Fallback daily budgets when an upstream rate_limit isn't provided
    var codexDailyTokenBudget: Int64 = 1_000_000
    var claudeDailyUSDBudget: Double = 20.0

    // API Credentials stored in ~/Library/Application Support/BJClockUsageBar/config.json (0600)
    var falAPIKey: String = ""
    var falBudgetUSD: Double = 20.0
    var deepseekAPIKey: String = ""
    var openrouterAPIKey: String = ""
    var customTrackers: [CustomModelTracker] = []

    init() {}

    enum CodingKeys: String, CodingKey {
        case targetTimeZoneID, language
        case clockFormat, showBeijingPrefix, showBarUsage, gaugeStyle, enabledProviders
        case refreshIntervalSeconds, useBeijingDayBoundary, showCacheInBarTokens, agyPoolFilter
        case enableNotifications, lowQuotaAlertPercent, enableEnvSentinel, autoCompactOnNotch
        case antigravityRemainingPercent, antigravityNote
        case codexDailyTokenBudget, claudeDailyUSDBudget
        case falAPIKey, falBudgetUSD, deepseekAPIKey, openrouterAPIKey, customTrackers
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        targetTimeZoneID = (try? c.decode(String.self, forKey: .targetTimeZoneID)) ?? "Asia/Shanghai"
        language = (try? c.decode(AppLanguage.self, forKey: .language)) ?? .zh
        clockFormat = (try? c.decode(ClockFormat.self, forKey: .clockFormat)) ?? .hm
        showBeijingPrefix = (try? c.decode(Bool.self, forKey: .showBeijingPrefix)) ?? false
        showBarUsage = (try? c.decode(Bool.self, forKey: .showBarUsage)) ?? true
        gaugeStyle = (try? c.decode(GaugeStyle.self, forKey: .gaugeStyle)) ?? .concentricWithPercent
        enabledProviders = (try? c.decode([ProviderID].self, forKey: .enabledProviders)) ?? [.antigravity, .codex]
        refreshIntervalSeconds = (try? c.decode(Int.self, forKey: .refreshIntervalSeconds)) ?? 60
        useBeijingDayBoundary = (try? c.decode(Bool.self, forKey: .useBeijingDayBoundary)) ?? true
        showCacheInBarTokens = (try? c.decode(Bool.self, forKey: .showCacheInBarTokens)) ?? false
        agyPoolFilter = (try? c.decode(AgyPoolFilter.self, forKey: .agyPoolFilter)) ?? .gemini
        enableNotifications = (try? c.decode(Bool.self, forKey: .enableNotifications)) ?? true
        lowQuotaAlertPercent = max(0, min(50, (try? c.decode(Int.self, forKey: .lowQuotaAlertPercent)) ?? 15))
        enableEnvSentinel = (try? c.decode(Bool.self, forKey: .enableEnvSentinel)) ?? true
        autoCompactOnNotch = (try? c.decode(Bool.self, forKey: .autoCompactOnNotch)) ?? true
        antigravityRemainingPercent = (try? c.decode(Double.self, forKey: .antigravityRemainingPercent)) ?? 100.0
        antigravityNote = (try? c.decode(String.self, forKey: .antigravityNote)) ?? "无公开本地接口，支持滑块快速校准"
        codexDailyTokenBudget = (try? c.decode(Int64.self, forKey: .codexDailyTokenBudget)) ?? 1_000_000
        claudeDailyUSDBudget = (try? c.decode(Double.self, forKey: .claudeDailyUSDBudget)) ?? 20.0
        falAPIKey = (try? c.decode(String.self, forKey: .falAPIKey)) ?? ""
        falBudgetUSD = (try? c.decode(Double.self, forKey: .falBudgetUSD)) ?? 20.0
        deepseekAPIKey = (try? c.decode(String.self, forKey: .deepseekAPIKey)) ?? ""
        openrouterAPIKey = (try? c.decode(String.self, forKey: .openrouterAPIKey)) ?? ""
        customTrackers = (try? c.decode([CustomModelTracker].self, forKey: .customTrackers)) ?? []
    }

    func isProviderEnabled(_ id: ProviderID) -> Bool {
        enabledProviders.contains(id)
    }

    mutating func setProvider(_ id: ProviderID, enabled: Bool) {
        if enabled {
            if !enabledProviders.contains(id) {
                enabledProviders.append(id)
            }
        } else {
            enabledProviders.removeAll { $0 == id }
        }
    }
}

final class ConfigStore {
    static let shared = ConfigStore()

    let configURL: URL

    init(customURL: URL? = nil) {
        if let customURL = customURL {
            self.configURL = customURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            let dir = appSupport.appendingPathComponent("BJClockUsageBar", isDirectory: true)
            self.configURL = dir.appendingPathComponent("config.json")
        }
    }

    func load() -> AppConfig {
        guard let data = try? Data(contentsOf: configURL) else {
            return AppConfig()
        }
        let decoder = JSONDecoder()
        return (try? decoder.decode(AppConfig.self, from: data)) ?? AppConfig()
    }

    func save(_ config: AppConfig) {
        let dir = configURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(config) else { return }
        try? data.write(to: configURL, options: [.atomic])
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: configURL.path)
    }
}

enum TokenFormatter {
    static func compactTokens(_ count: Int64) -> String {
        if count >= 1_000_000_000 {
            return String(format: "%.1fB", Double(count) / 1_000_000_000.0)
        } else if count >= 1_000_000 {
            return String(format: "%.1fM", Double(count) / 1_000_000.0)
        } else if count >= 1_000 {
            return String(format: "%.1fK", Double(count) / 1_000.0)
        } else {
            return "\(count)"
        }
    }

    static func compactUSD(_ amount: Double) -> String {
        if amount >= 100 {
            return String(format: "$%.0f", amount)
        } else if amount >= 10 {
            return String(format: "$%.1f", amount)
        } else {
            return String(format: "$%.2f", amount)
        }
    }

    static func parsePositiveNumber(_ raw: String, fallback: Double, minValue: Double = 1.0) -> Double {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "$", with: "")
            .replacingOccurrences(of: "¥", with: "")
            .replacingOccurrences(of: ",", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = Double(cleaned), value > 0 else { return fallback }
        return max(minValue, value)
    }

    static func formatResetCountdown(until resetDate: Date?, now: Date = Date(), language: AppLanguage = .zh) -> String? {
        guard let resetDate else { return nil }
        let diff = resetDate.timeIntervalSince(now)
        if diff <= 0 {
            return language == .zh ? "已重置" : "Reset"
        }
        let mins = Int(diff / 60)
        let hours = mins / 60
        let remMins = mins % 60
        if language == .en {
            if hours >= 24 {
                return "\(hours / 24)d\(hours % 24)h"
            } else if hours > 0 {
                return "\(hours)h\(remMins)m"
            } else {
                return "\(max(1, remMins))m"
            }
        } else {
            if hours >= 24 {
                return "\(hours / 24)天\(hours % 24)时后重置"
            } else if hours > 0 {
                return "\(hours)时\(remMins)分后重置"
            } else {
                return "\(max(1, remMins))分后重置"
            }
        }
    }
}
