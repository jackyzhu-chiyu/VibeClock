import Foundation

struct ClaudeCodeProvider {
    let projectsURL: URL

    init(projectsURL: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/projects", isDirectory: true)) {
        self.projectsURL = projectsURL
    }

    private struct ParsedRow: Sendable {
        let key: String
        let timestamp: Date?
        let model: String
        let input: Int64
        let output: Int64
        let cacheRead: Int64
        let cacheWrite: Int64
    }

    func fetch(
        useBeijingDay: Bool,
        dailyUSDBudget: Double = 20.0,
        targetTimeZoneID: String = "Asia/Shanghai",
        language: AppLanguage = .zh,
        now: Date = Date()
    ) -> UsageSnapshot {
        let fm = FileManager.default
        guard fm.fileExists(atPath: projectsURL.path) else {
            return UsageSnapshot(
                provider: .claude,
                available: false,
                statusNote: L10n.t("未检测到 ~/.claude/projects", "~/.claude/projects not found", lang: language),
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
        let mtimeCutoff = startToday.addingTimeInterval(-86400)

        var jsonlFiles: [URL] = []
        if let enumerator = fm.enumerator(
            at: projectsURL,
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

        var dedupByKey: [String: ParsedRow] = [:]

        for fileURL in jsonlFiles {
            let rows: [ParsedRow] = FileScanCache.shared.getOrCompute(for: fileURL) { data in
                Self.parseFileRows(data: data, fileName: fileURL.lastPathComponent)
            } ?? []

            for row in rows {
                if let ts = row.timestamp, ts < startToday { continue }
                if let existing = dedupByKey[row.key] {
                    if row.output >= existing.output {
                        dedupByKey[row.key] = row
                    }
                } else {
                    dedupByKey[row.key] = row
                }
            }
        }

        var grouped: [String: (inTok: Int64, outTok: Int64, cRead: Int64, cWrite: Int64, reqs: Int)] = [:]
        for entry in dedupByKey.values {
            var cur = grouped[entry.model] ?? (0, 0, 0, 0, 0)
            cur.inTok += entry.input
            cur.outTok += entry.output
            cur.cRead += entry.cacheRead
            cur.cWrite += entry.cacheWrite
            cur.reqs += 1
            grouped[entry.model] = cur
        }

        let models = grouped.map { model, vals in
            let estCost = Self.estimateCostUSD(
                model: model,
                input: vals.inTok,
                output: vals.outTok,
                cacheRead: vals.cRead,
                cacheWrite: vals.cWrite
            )
            return ModelBreakdown(
                model: model,
                inputTokens: vals.inTok,
                outputTokens: vals.outTok,
                cacheReadTokens: vals.cRead,
                cacheWriteTokens: vals.cWrite,
                costUSD: estCost,
                requests: vals.reqs
            )
        }.sorted { $0.totalTokens > $1.totalTokens }

        let totalIn = models.reduce(0) { $0 + $1.inputTokens }
        let totalOut = models.reduce(0) { $0 + $1.outputTokens }
        let totalCache = models.reduce(0) { $0 + $1.cacheReadTokens + $1.cacheWriteTokens }
        let totalCost = models.reduce(0.0) { $0 + $1.costUSD }
        let totalReqs = models.reduce(0) { $0 + $1.requests }

        let remainingPct: Double = dailyUSDBudget > 0
            ? max(0, min(100, (1.0 - totalCost / dailyUSDBudget) * 100.0))
            : 100.0

        let statusNote: String
        if totalReqs > 0 {
            let tokStr = TokenFormatter.compactTokens(totalIn + totalOut)
            let costStr = TokenFormatter.compactUSD(totalCost)
            let budgetStr = TokenFormatter.compactUSD(dailyUSDBudget)
            statusNote = language == .zh
                ? "今日 \(tokStr) tok · \(costStr) / 日预算 \(budgetStr)"
                : "Today \(tokStr) tok · \(costStr) / \(budgetStr) budget"
        } else {
            statusNote = L10n.t("今日暂无 Claude Code 记录", "No Claude Code usage today", lang: language)
        }

        return UsageSnapshot(
            provider: .claude,
            available: true,
            statusNote: statusNote,
            todayInputTokens: totalIn,
            todayOutputTokens: totalOut,
            todayCacheTokens: totalCache,
            todayCostUSD: totalCost,
            todayRequests: totalReqs,
            balanceText: nil,
            remainingPercent: remainingPct,
            outerRemainingPercent: remainingPct,
            innerRemainingPercent: nil,
            quotaWindows: [],
            models: models,
            updatedAt: now
        )
    }

    private static func parseFileRows(data: Data, fileName: String) -> [ParsedRow] {
        guard let content = String(data: data, encoding: .utf8) else { return [] }
        let isoFrac = ISO8601DateFormatter()
        isoFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let isoPlain = ISO8601DateFormatter()
        isoPlain.formatOptions = [.withInternetDateTime]

        var rows: [ParsedRow] = []
        var fallbackCounter = 0

        for line in content.split(separator: "\n") {
            guard line.contains("\"usage\""),
                  let lineData = line.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any] else { continue }

            let tsDate: Date? = (obj["timestamp"] as? String).flatMap {
                isoFrac.date(from: $0) ?? isoPlain.date(from: $0)
            }

            guard let message = obj["message"] as? [String: Any],
                  let usage = message["usage"] as? [String: Any] else { continue }

            let model = (message["model"] as? String) ?? "claude"
            let input = (usage["input_tokens"] as? NSNumber)?.int64Value ?? 0
            let output = (usage["output_tokens"] as? NSNumber)?.int64Value ?? 0
            let cacheRead = (usage["cache_read_input_tokens"] as? NSNumber)?.int64Value ?? 0
            let cacheWrite = (usage["cache_creation_input_tokens"] as? NSNumber)?.int64Value ?? 0

            guard input + output + cacheRead + cacheWrite > 0 else { continue }

            let msgId = (message["id"] as? String) ?? (obj["requestId"] as? String) ?? {
                fallbackCounter += 1
                return "row-\(fileName)-\(fallbackCounter)"
            }()

            rows.append(ParsedRow(
                key: msgId,
                timestamp: tsDate,
                model: model,
                input: input,
                output: output,
                cacheRead: cacheRead,
                cacheWrite: cacheWrite
            ))
        }
        return rows
    }

    static func estimateCostUSD(model: String, input: Int64, output: Int64, cacheRead: Int64, cacheWrite: Int64) -> Double {
        let lower = model.lowercased()
        let (inRate, outRate, cReadRate, cWriteRate): (Double, Double, Double, Double)
        if lower.contains("opus") {
            (inRate, outRate, cReadRate, cWriteRate) = (15.0, 75.0, 1.50, 18.75)
        } else if lower.contains("haiku") {
            (inRate, outRate, cReadRate, cWriteRate) = (0.80, 4.0, 0.08, 1.00)
        } else {
            (inRate, outRate, cReadRate, cWriteRate) = (3.0, 15.0, 0.30, 3.75)
        }
        return (Double(input) * inRate +
                Double(output) * outRate +
                Double(cacheRead) * cReadRate +
                Double(cacheWrite) * cWriteRate) / 1_000_000.0
    }
}
