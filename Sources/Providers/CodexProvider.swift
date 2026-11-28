import Foundation

struct CodexProvider {
    let sessionsURL: URL

    init(sessionsURL: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex/sessions", isDirectory: true)) {
        self.sessionsURL = sessionsURL
    }

    private struct RawRateWindow: Sendable {
        let usedPercent: Double
        let windowMinutes: Int
        let resetsAt: Date?
    }

    private struct RawTokenDelta: Sendable {
        let timestamp: Date?
        let model: String
        let input: Int64
        let output: Int64
        let cached: Int64
    }

    private struct ParsedCodexFile: Sendable {
        let deltas: [RawTokenDelta]
        let latestRateTimestamp: Date?
        let rawWindows: [RawRateWindow]
    }

    func fetch(
        useBeijingDay: Bool,
        dailyTokenBudget: Int64 = 1_000_000,
        targetTimeZoneID: String = "Asia/Shanghai",
        language: AppLanguage = .zh,
        now: Date = Date()
    ) -> UsageSnapshot {
        let fm = FileManager.default
        guard fm.fileExists(atPath: sessionsURL.path) else {
            return UsageSnapshot(
                provider: .codex,
                available: false,
                statusNote: L10n.t("未检测到 ~/.codex/sessions", "~/.codex/sessions not found", lang: language),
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

        let startToday = BeijingClock.startOfToday(date: now, useBeijingDay: useBeijingDay, timeZoneID: targetTimeZoneID)
        let mtimeCutoff = now.addingTimeInterval(-7 * 86400)

        var jsonlFiles: [URL] = []
        if let enumerator = fm.enumerator(
            at: sessionsURL,
            includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) {
            for case let fileURL as URL in enumerator {
                guard fileURL.pathExtension == "jsonl" else { continue }
                if let vals = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey]),
                   vals.isRegularFile == true,
                   let mtime = vals.contentModificationDate,
                   mtime >= mtimeCutoff {
                    jsonlFiles.append(fileURL)
                }
            }
        }

        var totalIn: Int64 = 0
        var totalOut: Int64 = 0
        var totalCached: Int64 = 0
        var totalTurns = 0
        var modelCounts: [String: (inTok: Int64, outTok: Int64, cached: Int64, turns: Int)] = [:]

        var latestRateTimestamp: Date = .distantPast
        var latestRawWindows: [RawRateWindow] = []

        for fileURL in jsonlFiles {
            guard let parsed: ParsedCodexFile = FileScanCache.shared.getOrCompute(for: fileURL, compute: { Self.parseFile($0) }) else {
                continue
            }

            if let ts = parsed.latestRateTimestamp, ts >= latestRateTimestamp, !parsed.rawWindows.isEmpty {
                latestRateTimestamp = ts
                latestRawWindows = parsed.rawWindows
            }

            for d in parsed.deltas {
                let isToday = d.timestamp.map { $0 >= startToday } ?? true
                guard isToday else { continue }
                totalIn += d.input
                totalOut += d.output
                totalCached += d.cached
                totalTurns += 1
                var cur = modelCounts[d.model] ?? (0, 0, 0, 0)
                cur.inTok += d.input
                cur.outTok += d.output
                cur.cached += d.cached
                cur.turns += 1
                modelCounts[d.model] = cur
            }
        }

        let latestWindows: [QuotaWindow] = latestRawWindows.map { rw in
            let isLong = rw.windowMinutes >= 1440
            let label: String
            if isLong {
                let days = rw.windowMinutes / 1440
                label = language == .zh ? "\(days)天窗口" : "\(days)d Window"
            } else {
                let hrs = max(1, rw.windowMinutes / 60)
                label = language == .zh ? "\(hrs)h窗口" : "\(hrs)h Window"
            }
            let effectiveUsed = (rw.resetsAt != nil && now >= rw.resetsAt!) ? 0.0 : rw.usedPercent
            return QuotaWindow(
                label: label,
                remainingPercent: max(0, min(100, 100.0 - effectiveUsed)),
                resetsAt: rw.resetsAt,
                isLongPeriod: isLong
            )
        }

        let models = modelCounts.map { model, vals in
            ModelBreakdown(
                model: model,
                inputTokens: vals.inTok,
                outputTokens: vals.outTok,
                cacheReadTokens: vals.cached,
                cacheWriteTokens: 0,
                costUSD: 0,
                requests: vals.turns
            )
        }.sorted { $0.totalTokens > $1.totalTokens }

        let remainingPct: Double
        let statusNote: String
        if !latestWindows.isEmpty {
            remainingPct = latestWindows.map(\.remainingPercent).min() ?? 100.0
            let summaryParts = latestWindows.map { w -> String in
                let reset = TokenFormatter.formatResetCountdown(until: w.resetsAt, now: now, language: language).map { "(\($0))" } ?? ""
                return "\(w.label) \(Int(w.remainingPercent.rounded()))%\(reset)"
            }
            statusNote = summaryParts.joined(separator: " · ")
        } else if dailyTokenBudget > 0 {
            let used = Double(totalIn + totalOut)
            remainingPct = max(0, min(100, (1.0 - used / Double(dailyTokenBudget)) * 100.0))
            if totalTurns > 0 {
                let tokStr = TokenFormatter.compactTokens(totalIn + totalOut)
                statusNote = language == .zh ? "今日 \(tokStr) tok (按日预算)" : "Today \(tokStr) tok (budget)"
            } else {
                statusNote = L10n.t("今日暂无 Codex 记录", "No Codex usage today", lang: language)
            }
        } else {
            remainingPct = 100.0
            statusNote = totalTurns > 0
                ? (language == .zh ? "今日 \(totalTurns) 次响应" : "Today \(totalTurns) turns")
                : L10n.t("今日暂无 Codex 记录", "No Codex usage today", lang: language)
        }

        let outerPct = latestWindows.first(where: { $0.isLongPeriod })?.remainingPercent
        let innerPct = latestWindows.first(where: { !$0.isLongPeriod })?.remainingPercent

        return UsageSnapshot(
            provider: .codex,
            available: true,
            statusNote: statusNote,
            todayInputTokens: totalIn,
            todayOutputTokens: totalOut,
            todayCacheTokens: totalCached,
            todayCostUSD: nil,
            todayRequests: totalTurns,
            balanceText: nil,
            remainingPercent: remainingPct,
            outerRemainingPercent: outerPct ?? remainingPct,
            innerRemainingPercent: innerPct,
            quotaWindows: latestWindows,
            models: models,
            updatedAt: now
        )
    }

    private static func parseFile(_ data: Data) -> ParsedCodexFile {
        guard let content = String(data: data, encoding: .utf8) else {
            return ParsedCodexFile(deltas: [], latestRateTimestamp: nil, rawWindows: [])
        }

        let isoFrac = ISO8601DateFormatter()
        isoFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let isoPlain = ISO8601DateFormatter()
        isoPlain.formatOptions = [.withInternetDateTime]

        var deltas: [RawTokenDelta] = []
        var latestRateTS: Date?
        var rawWindows: [RawRateWindow] = []

        var currentModel = "codex"
        var prevCumulativeIn: Int64 = 0
        var prevCumulativeOut: Int64 = 0
        var prevCumulativeCached: Int64 = 0

        for line in content.split(separator: "\n") {
            guard let lineData = line.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any] else { continue }

            if let modelFromTurn = (obj["payload"] as? [String: Any])?["model"] as? String {
                currentModel = modelFromTurn
            }

            guard (obj["type"] as? String) == "event_msg",
                  let payload = obj["payload"] as? [String: Any],
                  (payload["type"] as? String) == "token_count" else { continue }

            let eventDate: Date? = (obj["timestamp"] as? String).flatMap {
                isoFrac.date(from: $0) ?? isoPlain.date(from: $0)
            }

            if let rateLimits = payload["rate_limits"] as? [String: Any] {
                let ts = eventDate ?? .distantPast
                if latestRateTS == nil || ts >= latestRateTS! {
                    var found: [RawRateWindow] = []
                    for key in ["primary", "secondary"] {
                        if let bucket = rateLimits[key] as? [String: Any],
                           let usedPct = (bucket["used_percent"] as? NSNumber)?.doubleValue {
                            let resetsAt = (bucket["resets_at"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) }
                            let defaultMin = (key == "primary") ? 300 : 10080
                            let winMin = (bucket["window_minutes"] as? NSNumber)?.intValue ?? defaultMin
                            found.append(RawRateWindow(usedPercent: usedPct, windowMinutes: winMin, resetsAt: resetsAt))
                        }
                    }
                    if !found.isEmpty {
                        latestRateTS = ts
                        rawWindows = found
                    }
                }
            }

            guard let info = payload["info"] as? [String: Any] else { continue }
            var deltaIn: Int64 = 0
            var deltaOut: Int64 = 0
            var deltaCached: Int64 = 0

            if let last = info["last_token_usage"] as? [String: Any] {
                deltaIn = (last["input_tokens"] as? NSNumber)?.int64Value ?? 0
                deltaOut = (last["output_tokens"] as? NSNumber)?.int64Value ?? 0
                deltaCached = (last["cached_input_tokens"] as? NSNumber)?.int64Value ?? 0
                if let total = info["total_token_usage"] as? [String: Any] {
                    prevCumulativeIn = (total["input_tokens"] as? NSNumber)?.int64Value ?? prevCumulativeIn
                    prevCumulativeOut = (total["output_tokens"] as? NSNumber)?.int64Value ?? prevCumulativeOut
                    prevCumulativeCached = (total["cached_input_tokens"] as? NSNumber)?.int64Value ?? prevCumulativeCached
                }
            } else if let total = info["total_token_usage"] as? [String: Any] {
                let cumIn = (total["input_tokens"] as? NSNumber)?.int64Value ?? 0
                let cumOut = (total["output_tokens"] as? NSNumber)?.int64Value ?? 0
                let cumCached = (total["cached_input_tokens"] as? NSNumber)?.int64Value ?? 0
                deltaIn = max(0, cumIn - prevCumulativeIn)
                deltaOut = max(0, cumOut - prevCumulativeOut)
                deltaCached = max(0, cumCached - prevCumulativeCached)
                prevCumulativeIn = cumIn
                prevCumulativeOut = cumOut
                prevCumulativeCached = cumCached
            }

            if deltaIn + deltaOut + deltaCached > 0 {
                deltas.append(RawTokenDelta(
                    timestamp: eventDate,
                    model: currentModel,
                    input: deltaIn,
                    output: deltaOut,
                    cached: deltaCached
                ))
            }
        }

        return ParsedCodexFile(deltas: deltas, latestRateTimestamp: latestRateTS, rawWindows: rawWindows)
    }
}
