import Foundation
import Darwin

struct AntigravityProvider {
    let cacheURL: URL

    init(cacheURL: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".gemini/antigravity-cli/quota-cache.json")) {
        self.cacheURL = cacheURL
    }

    func fetch(
        fallbackPercent: Double,
        fallbackNote: String,
        poolFilter: AgyPoolFilter = .gemini,
        language: AppLanguage = .zh,
        now: Date = Date()
    ) -> UsageSnapshot {
        guard let data = try? Data(contentsOf: cacheURL),
              let parsed = Self.parseStatusLinePayload(data, poolFilter: poolFilter, language: language, now: now) else {
            let pct = max(0, min(100, fallbackPercent))
            let note = language == .zh
                ? "未检测到 agy 缓存，当前手动 \(Int(pct.rounded()))%（\(fallbackNote)）"
                : "No agy cache, manual \(Int(pct.rounded()))%"
            return UsageSnapshot(
                provider: .antigravity,
                available: true,
                statusNote: note,
                todayInputTokens: 0,
                todayOutputTokens: 0,
                todayCacheTokens: 0,
                todayCostUSD: nil,
                todayRequests: 0,
                balanceText: nil,
                remainingPercent: pct,
                outerRemainingPercent: pct,
                innerRemainingPercent: nil,
                quotaWindows: [],
                models: [],
                updatedAt: now
            )
        }

        return parsed
    }

    static func parseStatusLinePayload(
        _ data: Data,
        poolFilter: AgyPoolFilter = .gemini,
        language: AppLanguage = .zh,
        now: Date = Date()
    ) -> UsageSnapshot? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let quotaDict = obj["quota"] as? [String: Any],
              !quotaDict.isEmpty else {
            return nil
        }

        let isoFrac = ISO8601DateFormatter()
        isoFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let isoPlain = ISO8601DateFormatter()
        isoPlain.formatOptions = [.withInternetDateTime]

        let cachedAt: Date? = (obj["_cached_at"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) }
        let planTier = (obj["plan_tier"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)

        var allWindows: [QuotaWindow] = []
        for key in quotaDict.keys.sorted() {
            guard let bucket = quotaDict[key] as? [String: Any] else { continue }
            if (bucket["disabled"] as? Bool) == true { continue }
            guard let remainingFrac = (bucket["remaining_fraction"] as? NSNumber)?.doubleValue else { continue }

            var resetDate: Date?
            if let resetStr = bucket["reset_time"] as? String,
               let parsed = isoFrac.date(from: resetStr) ?? isoPlain.date(from: resetStr),
               parsed.timeIntervalSince1970 > 86400 {
                resetDate = parsed
            } else if let resetInSec = (bucket["reset_in_seconds"] as? NSNumber)?.doubleValue,
                      resetInSec > 0,
                      let base = cachedAt {
                resetDate = base.addingTimeInterval(resetInSec)
            }

            let effectivePct: Double
            if let resetDate, now >= resetDate {
                effectivePct = 100.0
            } else {
                effectivePct = max(0, min(100, remainingFrac * 100.0))
            }

            let lowerKey = key.lowercased()
            let isLong = lowerKey.contains("weekly") || lowerKey.contains("7d") || lowerKey.contains("long")

            allWindows.append(QuotaWindow(
                label: key,
                remainingPercent: effectivePct,
                resetsAt: resetDate,
                isLongPeriod: isLong
            ))
        }

        guard !allWindows.isEmpty else { return nil }

        // Select pool subset for the primary concentric gauge
        let filteredWindows: [QuotaWindow]
        switch poolFilter {
        case .gemini:
            let g = allWindows.filter { $0.label.lowercased().contains("gemini") }
            filteredWindows = g.isEmpty ? allWindows : g
        case .thirdParty:
            let t = allWindows.filter { !$0.label.lowercased().contains("gemini") }
            filteredWindows = t.isEmpty ? allWindows : t
        case .bottleneck:
            filteredWindows = allWindows
        }

        var sortedForDisplay = filteredWindows
        sortedForDisplay.sort {
            if $0.remainingPercent != $1.remainingPercent {
                return $0.remainingPercent < $1.remainingPercent
            }
            return $0.label < $1.label
        }

        let longWindows = sortedForDisplay.filter { $0.isLongPeriod }
        let shortWindows = sortedForDisplay.filter { !$0.isLongPeriod }
        let outerPct = longWindows.map(\.remainingPercent).min()
        let innerPct = shortWindows.map(\.remainingPercent).min()
        let bottleneck = sortedForDisplay.map(\.remainingPercent).min() ?? 100.0

        var parts: [String] = []
        if let planTier, !planTier.isEmpty {
            parts.append(planTier)
        }
        for w in sortedForDisplay {
            let pctInt = Int(w.remainingPercent.rounded())
            if let countdown = TokenFormatter.formatResetCountdown(until: w.resetsAt, now: now, language: language) {
                parts.append("\(w.label) \(pctInt)%(\(countdown))")
            } else {
                parts.append("\(w.label) \(pctInt)%")
            }
        }
        if let cachedAt {
            let mins = Int(max(0, now.timeIntervalSince(cachedAt) / 60.0))
            if mins >= 60 {
                parts.append(language == .zh ? "\(mins / 60)h前同步" : "\(mins / 60)h ago")
            } else if mins >= 1 {
                parts.append(language == .zh ? "\(mins)m前同步" : "\(mins)m ago")
            } else {
                parts.append(language == .zh ? "刚刚同步" : "just now")
            }
        }

        return UsageSnapshot(
            provider: .antigravity,
            available: true,
            statusNote: parts.joined(separator: " · "),
            todayInputTokens: 0,
            todayOutputTokens: 0,
            todayCacheTokens: 0,
            todayCostUSD: nil,
            todayRequests: 0,
            balanceText: nil,
            remainingPercent: bottleneck,
            outerRemainingPercent: outerPct ?? bottleneck,
            innerRemainingPercent: innerPct,
            quotaWindows: sortedForDisplay,
            models: [],
            updatedAt: cachedAt ?? now
        )
    }
}

enum AgyLiveSyncer {
    static var agyBinaryURL: URL? {
        let candidates = [
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin/agy"),
            URL(fileURLWithPath: "/usr/local/bin/agy"),
            URL(fileURLWithPath: "/opt/homebrew/bin/agy")
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    static func cacheAgeSeconds(cacheURL: URL = AgyStatusLineInstaller.cacheURL, now: Date = Date()) -> TimeInterval? {
        guard let data = try? Data(contentsOf: cacheURL),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let ts = (obj["_cached_at"] as? NSNumber)?.doubleValue else {
            return nil
        }
        return now.timeIntervalSince1970 - ts
    }

    /// Runs official `agy` CLI briefly in a pseudo-TTY so its `statusLine` hook writes fresh quota-cache.json.
    static func syncNow(timeoutSeconds: TimeInterval = 12.0) async -> Bool {
        guard let binary = agyBinaryURL, AgyStatusLineInstaller.isHookConfigured else {
            return false
        }

        let cacheURL = AgyStatusLineInstaller.cacheURL
        let oldTs: Double = {
            guard let data = try? Data(contentsOf: cacheURL),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return 0 }
            return (obj["_cached_at"] as? NSNumber)?.doubleValue ?? 0
        }()

        var master: Int32 = -1
        var slave: Int32 = -1
        guard openpty(&master, &slave, nil, nil, nil) == 0 else {
            return false
        }

        let slaveHandle = FileHandle(fileDescriptor: slave, closeOnDealloc: false)
        let proc = Process()
        proc.executableURL = binary
        proc.arguments = []
        proc.standardInput = slaveHandle
        proc.standardOutput = slaveHandle
        proc.standardError = slaveHandle

        do {
            try proc.run()
        } catch {
            close(master)
            close(slave)
            return false
        }

        let deadline = Date().addingTimeInterval(timeoutSeconds)
        var updated = false
        while Date() < deadline {
            if let data = try? Data(contentsOf: cacheURL),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let newTs = (obj["_cached_at"] as? NSNumber)?.doubleValue,
               newTs > oldTs,
               let quota = obj["quota"] as? [String: Any],
               !quota.isEmpty {
                updated = true
                break
            }
            try? await Task.sleep(nanoseconds: 300_000_000)
        }

        var ctrlD: [UInt8] = [0x04, 0x04]
        _ = write(master, &ctrlD, 2)
        try? await Task.sleep(nanoseconds: 250_000_000)
        if proc.isRunning {
            kill(proc.processIdentifier, SIGKILL)
        }
        proc.waitUntilExit()
        close(master)
        close(slave)
        return updated
    }
}

enum AgyStatusLineInstaller {
    static let cliDir = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".gemini/antigravity-cli", isDirectory: true)

    static var scriptURL: URL { cliDir.appendingPathComponent("statusline.sh") }
    static var settingsURL: URL { cliDir.appendingPathComponent("settings.json") }
    static var cacheURL: URL { cliDir.appendingPathComponent("quota-cache.json") }

    static let scriptContent = """
    #!/bin/sh
    set -eu
    CLI_DIR="$HOME/.gemini/antigravity-cli"
    CACHE_FILE="$CLI_DIR/quota-cache.json"
    mkdir -p "$CLI_DIR"

    PAYLOAD="$(cat)"
    if [ -n "$PAYLOAD" ]; then
      printf '%s' "$PAYLOAD" | /usr/bin/python3 -c '
    import json, os, sys, time
    raw = sys.stdin.read()
    try:
        data = json.loads(raw)
    except Exception:
        sys.exit(0)
    data["_cached_at"] = int(time.time())
    tmp = os.path.expanduser("~/.gemini/antigravity-cli/quota-cache.json.tmp")
    dst = os.path.expanduser("~/.gemini/antigravity-cli/quota-cache.json")
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False)
    os.replace(tmp, dst)
    quota = data.get("quota") or {}
    parts = []
    for k in sorted(quota.keys()):
        b = quota[k] or {}
        if b.get("disabled"):
            continue
        rf = b.get("remaining_fraction")
        if isinstance(rf, (int, float)):
            parts.append(f"{k}:{round(rf * 100)}%")
    tier = data.get("plan_tier") or "AGY"
    if parts:
        print(f"{tier} | " + " ".join(parts[:3]))
    '
    fi
    """

    static func installHook() throws {
        let fm = FileManager.default
        try fm.createDirectory(at: cliDir, withIntermediateDirectories: true)

        try scriptContent.write(to: scriptURL, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

        var settings: [String: Any] = [:]
        if let existingData = try? Data(contentsOf: settingsURL),
           let existingObj = try? JSONSerialization.jsonObject(with: existingData) as? [String: Any] {
            settings = existingObj
        }

        settings["statusLine"] = [
            "type": "command",
            "command": scriptURL.path,
            "enabled": true,
            "padding": 0,
            "stack_with_default": false
        ]

        let outData = try JSONSerialization.data(withJSONObject: settings, options: [.prettyPrinted, .sortedKeys])
        try outData.write(to: settingsURL, options: [.atomic])
    }

    static var isHookConfigured: Bool {
        guard FileManager.default.fileExists(atPath: scriptURL.path),
              let data = try? Data(contentsOf: settingsURL),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sl = obj["statusLine"] as? [String: Any],
              (sl["enabled"] as? Bool) == true else {
            return false
        }
        return true
    }
}
