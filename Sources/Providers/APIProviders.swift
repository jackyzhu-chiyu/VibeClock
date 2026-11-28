import Foundation

enum APIProviders {
    private static let session: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 8
        cfg.timeoutIntervalForResource = 10
        return URLSession(configuration: cfg)
    }()

    static func parseDeepSeekResponse(_ data: Data, now: Date = Date()) -> UsageSnapshot {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let infos = obj["balance_infos"] as? [[String: Any]] else {
            return UsageSnapshot(
                provider: .deepseekAPI,
                available: false,
                statusNote: "DeepSeek 响应解析失败",
                todayInputTokens: 0,
                todayOutputTokens: 0,
                todayCacheTokens: 0,
                todayCostUSD: nil,
                todayRequests: 0,
                balanceText: nil,
                remainingPercent: nil,
                outerRemainingPercent: nil,
                innerRemainingPercent: nil,
                quotaWindows: [],
                models: [],
                updatedAt: now
            )
        }

        let preferred = infos.first(where: { ($0["currency"] as? String) == "CNY" }) ?? infos.first
        let currency = (preferred?["currency"] as? String) ?? "CNY"
        let totalStr = (preferred?["total_balance"] as? String) ?? "0.00"
        let totalNum = Double(totalStr) ?? 0
        let symbol = currency == "CNY" ? "¥" : "$"
        let available = (obj["is_available"] as? Bool) ?? true

        // Heuristic gauge if user hasn't set a baseline: 100% when available & >0, scaled below 10
        let pct = available ? min(100.0, max(5.0, (totalNum / 50.0) * 100.0)) : 0.0

        return UsageSnapshot(
            provider: .deepseekAPI,
            available: true,
            statusNote: available ? "余额 \(symbol)\(totalStr)" : "余额不足",
            todayInputTokens: 0,
            todayOutputTokens: 0,
            todayCacheTokens: 0,
            todayCostUSD: nil,
            todayRequests: 0,
            balanceText: "\(symbol)\(totalStr)",
            remainingPercent: pct,
            outerRemainingPercent: pct,
            innerRemainingPercent: nil,
            quotaWindows: [],
            models: [],
            updatedAt: now
        )
    }

    static func fetchDeepSeek(apiKey: String, now: Date = Date()) async -> UsageSnapshot {
        let trimmed = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return UsageSnapshot(
                provider: .deepseekAPI,
                available: false,
                statusNote: "请在设置中填写 DeepSeek API Key",
                todayInputTokens: 0,
                todayOutputTokens: 0,
                todayCacheTokens: 0,
                todayCostUSD: nil,
                todayRequests: 0,
                balanceText: nil,
                remainingPercent: nil,
                outerRemainingPercent: nil,
                innerRemainingPercent: nil,
                quotaWindows: [],
                models: [],
                updatedAt: now
            )
        }

        var req = URLRequest(url: URL(string: "https://api.deepseek.com/user/balance")!)
        req.setValue("Bearer \(trimmed)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Accept")

        do {
            let (data, resp) = try await session.data(for: req)
            if let http = resp as? HTTPURLResponse, http.statusCode != 200 {
                return UsageSnapshot(
                    provider: .deepseekAPI,
                    available: false,
                    statusNote: "DeepSeek HTTP \(http.statusCode)",
                    todayInputTokens: 0,
                    todayOutputTokens: 0,
                    todayCacheTokens: 0,
                    todayCostUSD: nil,
                    todayRequests: 0,
                    balanceText: nil,
                    remainingPercent: nil,
                    quotaWindows: [],
                    models: [],
                    updatedAt: now
                )
            }
            return parseDeepSeekResponse(data, now: now)
        } catch {
            return UsageSnapshot(
                provider: .deepseekAPI,
                available: false,
                statusNote: "DeepSeek 请求失败: \(error.localizedDescription)",
                todayInputTokens: 0,
                todayOutputTokens: 0,
                todayCacheTokens: 0,
                todayCostUSD: nil,
                todayRequests: 0,
                balanceText: nil,
                remainingPercent: nil,
                outerRemainingPercent: nil,
                innerRemainingPercent: nil,
                quotaWindows: [],
                models: [],
                updatedAt: now
            )
        }
    }

    static func parseOpenRouterCredits(_ data: Data, now: Date = Date()) -> UsageSnapshot? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let payload = obj["data"] as? [String: Any] else { return nil }

        if let totalCredits = (payload["total_credits"] as? NSNumber)?.doubleValue,
           let totalUsage = (payload["total_usage"] as? NSNumber)?.doubleValue {
            let remaining = max(0, totalCredits - totalUsage)
            let pct = totalCredits > 0 ? max(0, min(100, (remaining / totalCredits) * 100.0)) : 0
            return UsageSnapshot(
                provider: .openrouterAPI,
                available: true,
                statusNote: String(format: "剩余 $%.2f / 总额 $%.2f", remaining, totalCredits),
                todayInputTokens: 0,
                todayOutputTokens: 0,
                todayCacheTokens: 0,
                todayCostUSD: totalUsage,
                todayRequests: 0,
                balanceText: TokenFormatter.compactUSD(remaining),
                remainingPercent: pct,
                outerRemainingPercent: pct,
                innerRemainingPercent: nil,
                quotaWindows: [],
                models: [],
                updatedAt: now
            )
        }

        if let usage = (payload["usage"] as? NSNumber)?.doubleValue {
            let limitRem = (payload["limit_remaining"] as? NSNumber)?.doubleValue
            let limit = (payload["limit"] as? NSNumber)?.doubleValue
            let balText = limitRem.map { TokenFormatter.compactUSD($0) }
            let pct = (limit != nil && limit! > 0 && limitRem != nil) ? max(0, min(100, (limitRem! / limit!) * 100.0)) : nil
            let note = limit != nil
                ? String(format: "已用 $%.2f / 限额 $%.2f", usage, limit!)
                : String(format: "Key 累计已用 $%.2f", usage)
            return UsageSnapshot(
                provider: .openrouterAPI,
                available: true,
                statusNote: note,
                todayInputTokens: 0,
                todayOutputTokens: 0,
                todayCacheTokens: 0,
                todayCostUSD: usage,
                todayRequests: 0,
                balanceText: balText ?? TokenFormatter.compactUSD(usage),
                remainingPercent: pct,
                outerRemainingPercent: pct,
                innerRemainingPercent: nil,
                quotaWindows: [],
                models: [],
                updatedAt: now
            )
        }

        return nil
    }

    static func fetchOpenRouter(apiKey: String, now: Date = Date()) async -> UsageSnapshot {
        let trimmed = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return UsageSnapshot(
                provider: .openrouterAPI,
                available: false,
                statusNote: "请在设置中填写 OpenRouter Key",
                todayInputTokens: 0,
                todayOutputTokens: 0,
                todayCacheTokens: 0,
                todayCostUSD: nil,
                todayRequests: 0,
                balanceText: nil,
                remainingPercent: nil,
                outerRemainingPercent: nil,
                innerRemainingPercent: nil,
                quotaWindows: [],
                models: [],
                updatedAt: now
            )
        }

        let endpoints = [
            "https://openrouter.ai/api/v1/credits",
            "https://openrouter.ai/api/v1/key"
        ]

        var lastCode = 0
        for urlStr in endpoints {
            var req = URLRequest(url: URL(string: urlStr)!)
            req.setValue("Bearer \(trimmed)", forHTTPHeaderField: "Authorization")
            do {
                let (data, resp) = try await session.data(for: req)
                if let http = resp as? HTTPURLResponse {
                    lastCode = http.statusCode
                    if http.statusCode == 200, let snap = parseOpenRouterCredits(data, now: now) {
                        return snap
                    }
                }
            } catch {
                return UsageSnapshot(
                    provider: .openrouterAPI,
                    available: false,
                    statusNote: "OpenRouter 请求失败: \(error.localizedDescription)",
                    todayInputTokens: 0,
                    todayOutputTokens: 0,
                    todayCacheTokens: 0,
                    todayCostUSD: nil,
                    todayRequests: 0,
                    balanceText: nil,
                    remainingPercent: nil,
                    quotaWindows: [],
                    models: [],
                    updatedAt: now
                )
            }
        }

        return UsageSnapshot(
            provider: .openrouterAPI,
            available: false,
            statusNote: "OpenRouter HTTP \(lastCode)",
            todayInputTokens: 0,
            todayOutputTokens: 0,
            todayCacheTokens: 0,
            todayCostUSD: nil,
            todayRequests: 0,
            balanceText: nil,
            remainingPercent: nil,
            quotaWindows: [],
            models: [],
            updatedAt: now
        )
    }

    static func fetchCustomTrackers(_ trackers: [CustomModelTracker], now: Date = Date()) async -> UsageSnapshot {
        let active = trackers.filter { $0.enabled }
        guard !active.isEmpty else {
            return UsageSnapshot(
                provider: .customQuota,
                available: false,
                statusNote: "未配置自定义中转站",
                todayInputTokens: 0,
                todayOutputTokens: 0,
                todayCacheTokens: 0,
                todayCostUSD: nil,
                todayRequests: 0,
                balanceText: nil,
                remainingPercent: nil,
                outerRemainingPercent: nil,
                innerRemainingPercent: nil,
                quotaWindows: [],
                models: [],
                updatedAt: now
            )
        }

        var parts: [String] = []
        var notes: [String] = []
        var pctSum: Double = 0
        var pctCount = 0

        for tracker in active {
            let base = tracker.apiBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            let token = tracker.apiToken.trimmingCharacters(in: .whitespacesAndNewlines)
            if !base.isEmpty, !token.isEmpty, let url = URL(string: base.hasSuffix("/") ? "\(base)api/user/self" : "\(base)/api/user/self") {
                var req = URLRequest(url: url)
                req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                if !tracker.apiUserID.isEmpty {
                    req.setValue(tracker.apiUserID, forHTTPHeaderField: "New-Api-User")
                }
                if let (data, resp) = try? await session.data(for: req),
                   let http = resp as? HTTPURLResponse, http.statusCode == 200,
                   let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let user = obj["data"] as? [String: Any],
                   let quota = (user["quota"] as? NSNumber)?.doubleValue {
                    let usedQuota = (user["used_quota"] as? NSNumber)?.doubleValue ?? 0
                    let usd = quota / 500_000.0
                    let total = quota + usedQuota
                    let pct = total > 0 ? (quota / total) * 100.0 : 100.0
                    pctSum += pct
                    pctCount += 1
                    let formatted = TokenFormatter.compactUSD(usd)
                    parts.append("\(tracker.name):\(formatted)")
                    notes.append("\(tracker.name) 余额 \(formatted)")
                    continue
                }
            }

            let pct = Int(tracker.remainingPercent.rounded())
            parts.append("\(tracker.name):\(pct)%")
            notes.append("\(tracker.name) 剩余 \(pct)%")
            pctSum += tracker.remainingPercent
            pctCount += 1
        }

        return UsageSnapshot(
            provider: .customQuota,
            available: true,
            statusNote: notes.joined(separator: " · "),
            todayInputTokens: 0,
            todayOutputTokens: 0,
            todayCacheTokens: 0,
            todayCostUSD: nil,
            todayRequests: 0,
            balanceText: parts.joined(separator: " · "),
            remainingPercent: pctCount > 0 ? (pctSum / Double(pctCount)) : nil,
            outerRemainingPercent: pctCount > 0 ? (pctSum / Double(pctCount)) : nil,
            innerRemainingPercent: nil,
            quotaWindows: [],
            models: [],
            updatedAt: now
        )
    }
}
