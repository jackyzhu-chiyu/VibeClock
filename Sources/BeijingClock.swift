import Foundation

enum BeijingClock {
    static let beijingTimeZone = TimeZone(identifier: "Asia/Shanghai")!
    private static let zhLocale = Locale(identifier: "zh_CN")
    private static let enLocale = Locale(identifier: "en_US")

    static func targetTimeZone(id: String = "Asia/Shanghai") -> TimeZone {
        TimeZone(identifier: id) ?? beijingTimeZone
    }

    static func formatMenuBarTime(
        date: Date = Date(),
        format: ClockFormat,
        showPrefix: Bool,
        timeZoneID: String = "Asia/Shanghai",
        language: AppLanguage = .zh
    ) -> String {
        let formatter = DateFormatter()
        formatter.timeZone = targetTimeZone(id: timeZoneID)
        formatter.locale = language == .zh ? zhLocale : enLocale

        switch format {
        case .hm:
            formatter.dateFormat = "HH:mm"
        case .hms:
            formatter.dateFormat = "HH:mm:ss"
        case .mdHm:
            formatter.dateFormat = "MM/dd HH:mm"
        case .weekdayHm:
            formatter.dateFormat = "EEE HH:mm"
        case .fullCompact:
            formatter.dateFormat = "MM/dd EEE HH:mm"
        }

        let formatted = formatter.string(from: date)
        guard showPrefix else { return formatted }
        let prefix = TargetZoneOption.option(for: timeZoneID).shortPrefix(language)
        return "\(prefix) \(formatted)"
    }

    static func formatFullBeijingDate(
        date: Date = Date(),
        timeZoneID: String = "Asia/Shanghai",
        language: AppLanguage = .zh
    ) -> String {
        let formatter = DateFormatter()
        formatter.timeZone = targetTimeZone(id: timeZoneID)
        formatter.locale = language == .zh ? zhLocale : enLocale
        formatter.dateFormat = language == .zh ? "yyyy年MM月dd日 EEEE HH:mm:ss" : "yyyy-MM-dd EEE HH:mm:ss"
        return formatter.string(from: date)
    }

    static func formatHeroDateParts(
        date: Date = Date(),
        timeZoneID: String = "Asia/Shanghai",
        language: AppLanguage = .zh
    ) -> (flagAndTime: String, subtitle: String) {
        let opt = TargetZoneOption.option(for: timeZoneID)
        let tz = opt.timeZone

        let timeFmt = DateFormatter()
        timeFmt.timeZone = tz
        timeFmt.dateFormat = "HH:mm:ss"

        let dateFmt = DateFormatter()
        dateFmt.timeZone = tz
        dateFmt.locale = language == .zh ? zhLocale : enLocale
        dateFmt.dateFormat = language == .zh ? "M/d EEE" : "MMM d, EEE"

        return (
            "\(opt.flag) \(timeFmt.string(from: date))",
            "\(opt.fullLabel(language)) · \(dateFmt.string(from: date))"
        )
    }

    static func formatLocalTime(
        date: Date = Date(),
        timeZone: TimeZone = .current,
        language: AppLanguage = .zh
    ) -> String {
        let formatter = DateFormatter()
        formatter.timeZone = timeZone
        formatter.locale = language == .zh ? zhLocale : enLocale
        formatter.dateFormat = "MM/dd HH:mm (zzz)"
        return formatter.string(from: date)
    }

    static func startOfToday(
        date: Date = Date(),
        useBeijingDay: Bool,
        timeZoneID: String = "Asia/Shanghai"
    ) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = useBeijingDay ? targetTimeZone(id: timeZoneID) : .current
        return cal.startOfDay(for: date)
    }

    static func todayDateString(
        date: Date = Date(),
        useBeijingDay: Bool,
        timeZoneID: String = "Asia/Shanghai"
    ) -> String {
        let formatter = DateFormatter()
        formatter.timeZone = useBeijingDay ? targetTimeZone(id: timeZoneID) : .current
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}
