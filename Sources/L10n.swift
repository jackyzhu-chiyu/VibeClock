import Foundation

enum AppLanguage: String, Codable, CaseIterable, Identifiable {
    case zh = "zh"
    case en = "en"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .zh: return "中文"
        case .en: return "English"
        }
    }

    var toggleBadge: String {
        switch self {
        case .zh: return "EN"
        case .en: return "中"
        }
    }
}

struct TargetZoneOption: Identifiable, Equatable, Sendable {
    let id: String
    let nameZh: String
    let nameEn: String
    let shortZh: String
    let shortEn: String
    let flag: String

    var timeZone: TimeZone {
        TimeZone(identifier: id) ?? TimeZone(identifier: "Asia/Shanghai")!
    }

    func displayName(_ lang: AppLanguage) -> String {
        lang == .zh ? "\(flag) \(nameZh)" : "\(flag) \(nameEn)"
    }

    func shortPrefix(_ lang: AppLanguage) -> String {
        lang == .zh ? shortZh : shortEn
    }

    func fullLabel(_ lang: AppLanguage) -> String {
        lang == .zh ? "\(nameZh)时间" : "\(nameEn) Time"
    }

    static let all: [TargetZoneOption] = [
        TargetZoneOption(id: "Asia/Shanghai", nameZh: "北京", nameEn: "Beijing", shortZh: "北京", shortEn: "BJ", flag: "🇨🇳"),
        TargetZoneOption(id: "Asia/Tokyo", nameZh: "东京", nameEn: "Tokyo", shortZh: "东京", shortEn: "TYO", flag: "🇯🇵"),
        TargetZoneOption(id: "Asia/Singapore", nameZh: "新加坡", nameEn: "Singapore", shortZh: "新加坡", shortEn: "SGP", flag: "🇸🇬"),
        TargetZoneOption(id: "Asia/Hong_Kong", nameZh: "香港", nameEn: "Hong Kong", shortZh: "香港", shortEn: "HKG", flag: "🇭🇰"),
        TargetZoneOption(id: "Europe/London", nameZh: "伦敦", nameEn: "London", shortZh: "伦敦", shortEn: "LDN", flag: "🇬🇧"),
        TargetZoneOption(id: "Europe/Berlin", nameZh: "柏林", nameEn: "Berlin", shortZh: "柏林", shortEn: "BER", flag: "🇩🇪"),
        TargetZoneOption(id: "America/New_York", nameZh: "美东", nameEn: "New York", shortZh: "美东", shortEn: "NYC", flag: "🇺🇸"),
        TargetZoneOption(id: "UTC", nameZh: "UTC", nameEn: "UTC", shortZh: "UTC", shortEn: "UTC", flag: "🌐")
    ]

    static func option(for id: String) -> TargetZoneOption {
        all.first(where: { $0.id == id }) ?? all[0]
    }
}

enum L10n {
    static func t(_ zh: String, _ en: String, lang: AppLanguage) -> String {
        lang == .zh ? zh : en
    }

    static func popSectionTitle(_ lang: AppLanguage) -> String {
        t("勾选菜单栏显示的 AI 同心圆用量", "Toggle AI concentric rings in menu bar", lang: lang)
    }

    static func moreSources(_ expanded: Bool, lang: AppLanguage) -> String {
        if expanded {
            return t("收起更多数据源 ▾", "Hide extra sources ▾", lang: lang)
        }
        return t("更多数据源 (fal.ai / DeepSeek / OpenRouter / 中转站) ▸", "More sources (fal.ai / DeepSeek / OpenRouter / Relay) ▸", lang: lang)
    }

    static func gaugeStyleLabel(_ lang: AppLanguage) -> String {
        t("圆盘样式", "Gauge Style", lang: lang)
    }

    static func showGaugesLabel(_ lang: AppLanguage) -> String {
        t("显示圆盘", "Show Rings", lang: lang)
    }

    static func prefixLabel(_ lang: AppLanguage) -> String {
        t("地区前缀", "Prefix", lang: lang)
    }

    static func secondsLabel(_ lang: AppLanguage) -> String {
        t("秒数", "Sec", lang: lang)
    }

    static func shrinkSystemClock(_ lang: AppLanguage) -> String {
        t("缩小系统时钟", "Shrink Clock", lang: lang)
    }

    static func feedbackButton(_ lang: AppLanguage) -> String {
        t("💡提建议", "💡Feedback", lang: lang)
    }

    static func settingsButton(_ lang: AppLanguage) -> String {
        t("设置", "Settings", lang: lang)
    }

    static func quitButton(_ lang: AppLanguage) -> String {
        t("退出", "Quit", lang: lang)
    }

    static func localRefPrefix(_ lang: AppLanguage) -> String {
        t("系统本地:", "System Local:", lang: lang)
    }

    static func outerWeekly(_ pct: Int, reset: String?, lang: AppLanguage) -> String {
        let base = lang == .zh ? "外圈 · 长周期(周): \(pct)%" : "Outer · Weekly: \(pct)%"
        return reset.map { "\(base) · \($0)" } ?? base
    }

    static func inner5h(_ pct: Int, reset: String?, lang: AppLanguage) -> String {
        let base = lang == .zh ? "内圈 · 短周期(5h): \(pct)%" : "Inner · 5h Window: \(pct)%"
        return reset.map { "\(base) · \($0)" } ?? base
    }

    static func remaining(_ pct: Int, lang: AppLanguage) -> String {
        lang == .zh ? "余 \(pct)%" : "\(pct)% left"
    }

    static func updatedAt(_ timeStr: String, lang: AppLanguage) -> String {
        lang == .zh ? "更新 \(timeStr)" : "Updated \(timeStr)"
    }
}
