import Foundation

enum APIProviders {
    private static let session: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 8
        cfg.timeoutIntervalForResource = 10
        return URLSession(configuration: cfg)
    }()

    private static func emptySnapshot(provider: ProviderID, note: String, now: Date) -> UsageSnapshot {
        UsageSnapshot(
            provider: provider,
            available: false,
            statusNote: note,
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

    // MARK: - fal.ai Platform API (BILLING / READONLY Key)

    struct FalUsageSummaryResult: Sendable {
        let todayCostUSD: Double
        let todayUnits: Int
        let models: [ModelBreakdown]
    }

    /// Normalizes a fal.ai key from UI input or env vars and strips any accidental auth scheme prefix.
    static func normalizeFalKey(_ raw: String, env: [String: String] = ProcessInfo.processInfo.environment) -> String {
        var candidate = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if candidate.isEmpty {
            candidate = (env["FAL_BILLING_KEY"] ?? env["FAL_ADMIN_KEY"] ?? env["FAL_KEY"] ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let lower = candidate.lowercased()
        if lower.hasPrefix("key ") {
            candidate = String(candidate.dropFirst(4))
        } else if lower.hasPrefix("bearer ") {
            candidate = String(candidate.dropFirst(7))
        }
        return candidate.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Parses `/v1/models/usage?expand=summary` rows, aggregating multiple discount/price entries per endpoint.
    static func parseFalUsageSummary(_ data: Data) -> FalUsageSummaryResult? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let summary = obj["summary"] as? [[String: Any]] else {
            return nil
        }

        var costByModel: [String: Double] = [:]
        var qtyByModel: [String: Double] = [:]
        var totalCost = 0.0
        var totalUnits = 0.0

        for row in summary {
            guard let rawEndpoint = row["endpoint_id"] as? String, !rawEndpoint.isEmpty else { continue }
            let modelName = rawEndpoint.hasPrefix("fal-ai/") ? String(rawEndpoint.dropFirst(7)) : rawEndpoint
            let cost = (row["cost_total"] as? NSNumber)?.doubleValue
                ?? (row["cost"] as? NSNumber)?.doubleValue
                ?? 0.0
            let qty = (row["quantity"] as? NSNumber)?.doubleValue ?? 0.0

            costByModel[modelName, default: 0] += cost
            qtyByModel[modelName, default: 0] += qty
            totalCost += cost
            totalUnits += qty
        }

        let models = costByModel.map { (name, cost) -> ModelBreakdown in
            let qty = qtyByModel[name] ?? 0
            return ModelBreakdown(
                model: name,
                inputTokens: 0,
                outputTokens: 0,
                cacheReadTokens: 0,
                cacheWriteTokens: 0,
                costUSD: cost,
                requests: Int(qty.rounded())
            )
        }.sorted {
            if $0.costUSD != $1.costUSD { return $0.costUSD > $1.costUSD }
            return $0.model < $1.model
        }

        return FalUsageSummaryResult(
            todayCostUSD: totalCost,
            todayUnits: Int(totalUnits.rounded()),
            models: models
        )
    }

    /// Parses `/v1/account/billing?expand=credits` and optionally combines today's model spend summary.
    static func parseFalBillingResponse(
        _ data: Data,
        usage: FalUsageSummaryResult? = nil,
        budgetUSD: Double = 20.0,
        language: AppLanguage = .zh,
        now: Date = Date()
    ) -> UsageSnapshot? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let credits = obj["credits"] as? [String: Any] else {
            return nil
        }

        let balance: Double?
        if let num = credits["current_balance"] as? NSNumber {
            balance = num.doubleValue
        } else if let str = credits["current_balance"] as? String {
            balance = Double(str)
        } else {
            balance = nil
        }
        guard let balance else { return nil }

        let currency = ((credits["currency"] as? String) ?? "USD").uppercased()
        let symbol = currency == "CNY" ? "¥" : "$"
        let safeBudget = max(1.0, budgetUSD)
        let pct = balance <= 0 ? 0.0 : min(100.0, max(1.0, (balance / safeBudget) * 100.0))

        let balText = balance >= 100
            ? String(format: "%@%.0f", symbol, balance)
            : String(format: "%@%.2f", symbol, balance)

        let username = (obj["username"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let statusNote: String
        if let usage {
            if usage.todayCostUSD > 0.0001 {
                let spendStr = String(format: "%@%.2f", symbol, usage.todayCostUSD)
                let modelHint: String
                if let top = usage.models.first {
                    modelHint = usage.models.count > 1
                        ? " (\(top.model) +\(usage.models.count - 1))"
                        : " (\(top.model))"
                } else {
                    modelHint = ""
                }
                statusNote = language == .zh
                    ? "余额 \(balText) · 今日 -\(spendStr)\(modelHint)"
                    : "Bal \(balText) · Today -\(spendStr)\(modelHint)"
            } else {
                statusNote = language == .zh
                    ? "余额 \(balText) · 今日 \(symbol)0.00"
                    : "Bal \(balText) · Today \(symbol)0.00"
            }
        } else if !username.isEmpty {
            statusNote = language == .zh
                ? "余额 \(balText) (@\(username))"
                : "Bal \(balText) (@\(username))"
        } else {
            statusNote = language == .zh
                ? "余额 \(balText)"
                : "Bal \(balText)"
        }

        return UsageSnapshot(
            provider: .falAI,
            available: true,
            statusNote: statusNote,
            todayInputTokens: 0,
            todayOutputTokens: 0,
            todayCacheTokens: 0,
            todayCostUSD: usage?.todayCostUSD,
            todayRequests: usage?.todayUnits ?? 0,
            balanceText: balText,
            remainingPercent: pct,
            outerRemainingPercent: pct,
            innerRemainingPercent: nil,
            quotaWindows: [],
            models: usage?.models ?? [],
            updatedAt: now
        )
    }

    static func fetchFalAI(
        apiKey: String,
        budgetUSD: Double,
        useBeijingDay: Bool,
        targetTimeZoneID: String,
        language: AppLanguage = .zh,
        now: Date = Date()
    ) async -> UsageSnapshot {
        let cleanKey = normalizeFalKey(apiKey)
        guard !cleanKey.isEmpty else {
            return emptySnapshot(
                provider: .falAI,
                note: L10n.t("请在设置填写 fal.ai BILLING Key", "Enter fal.ai BILLING Key in Settings", lang: language),
                now: now
            )
        }

        var billingReq = URLRequest(url: URL(string: "https://api.fal.ai/v1/account/billing?expand=credits")!)
        billingReq.setValue("Key \(cleanKey)", forHTTPHeaderField: "Authorization")
        billingReq.setValue("application/json", forHTTPHeaderField: "Accept")

        let billingData: Data
        do {
            let (data, resp) = try await session.data(for: billingReq)
            if let http = resp as? HTTPURLResponse, http.statusCode != 200 {
                switch http.statusCode {
                case 401:
                    return emptySnapshot(
                        provider: .falAI,
                        note: L10n.t("fal.ai Key 无效或已失效 (401)", "Invalid fal.ai Key (401)", lang: language),
                        now: now
                    )
                case 403:
                    return emptySnapshot(
                        provider: .falAI,
                        note: L10n.t("需 BILLING/READONLY 权限 Key (普通推理 Key 返回 403)", "Needs BILLING/READONLY key (inference key got 403)", lang: language),
                        now: now
                    )
                default:
                    return emptySnapshot(provider: .falAI, note: "fal.ai HTTP \(http.statusCode)", now: now)
                }
            }
            billingData = data
        } catch {
            return emptySnapshot(
                provider: .falAI,
                note: L10n.t("fal.ai 请求失败: \(error.localizedDescription)", "fal.ai error: \(error.localizedDescription)", lang: language),
                now: now
            )
        }

        // Best-effort fetch of today's spend summary; READONLY keys may get 403 here, so degrade gracefully.
        var usageSummary: FalUsageSummaryResult? = nil
        let startDate = BeijingClock.startOfToday(date: now, useBeijingDay: useBeijingDay, timeZoneID: targetTimeZoneID)
        let iso = ISO8601DateFormatter()
        iso.timeZone = TimeZone(secondsFromGMT: 0)
        var comps = URLComponents(string: "https://api.fal.ai/v1/models/usage")!
        comps.queryItems = [
            URLQueryItem(name: "expand", value: "summary"),
            URLQueryItem(name: "start", value: iso.string(from: startDate)),
            URLQueryItem(name: "limit", value: "50")
        ]
        if let usageURL = comps.url {
            var usageReq = URLRequest(url: usageURL)
            usageReq.setValue("Key \(cleanKey)", forHTTPHeaderField: "Authorization")
            usageReq.setValue("application/json", forHTTPHeaderField: "Accept")
            if let (uData, uResp) = try? await session.data(for: usageReq),
               let uHttp = uResp as? HTTPURLResponse, uHttp.statusCode == 200 {
                usageSummary = parseFalUsageSummary(uData)
            }
        }

        guard let snapshot = parseFalBillingResponse(
            billingData,
            usage: usageSummary,
            budgetUSD: budgetUSD,
            language: language,
            now: now
        ) else {
            return emptySnapshot(
                provider: .falAI,
                note: L10n.t("fal.ai 账单响应解析失败", "fal.ai billing parse error", lang: language),
                now: now
            )
        }
        return snapshot
    }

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
