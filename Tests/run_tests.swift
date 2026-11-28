import Foundation
import AppKit

func assertEqual<T: Equatable>(_ actual: T, _ expected: T, _ msg: String) {
    if actual != expected {
        fputs("FAIL: \(msg) | expected=\(expected) actual=\(actual)\n", stderr)
        exit(1)
    }
}

func assertTrue(_ cond: Bool, _ msg: String) {
    if !cond {
        fputs("FAIL: \(msg)\n", stderr)
        exit(1)
    }
}

func testTargetZonesAndL10n() {
    let iso = ISO8601DateFormatter()
    let date = iso.date(from: "2026-11-27T01:18:48-08:00")! // 09:18:48 UTC

    let bj = BeijingClock.formatMenuBarTime(date: date, format: .hm, showPrefix: true, timeZoneID: "Asia/Shanghai", language: .zh)
    assertEqual(bj, "北京 17:18", "Beijing HH:mm with zh prefix")

    let tokyo = BeijingClock.formatMenuBarTime(date: date, format: .hm, showPrefix: true, timeZoneID: "Asia/Tokyo", language: .en)
    assertEqual(tokyo, "TYO 18:18", "Tokyo HH:mm with en prefix")

    let utc = BeijingClock.formatMenuBarTime(date: date, format: .hms, showPrefix: false, timeZoneID: "UTC", language: .en)
    assertEqual(utc, "09:18:48", "UTC HH:mm:ss")

    assertEqual(L10n.remaining(75, lang: .zh), "余 75%", "zh remaining")
    assertEqual(L10n.remaining(75, lang: .en), "75% left", "en remaining")
    print("PASS: testTargetZonesAndL10n")
}

func testClaudeCodeProviderAndFileCache() {
    FileScanCache.shared.invalidateAll()
    let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("bjclock-claude-\(UUID().uuidString)")
    let projDir = tmpDir.appendingPathComponent("proj1")
    try! FileManager.default.createDirectory(at: projDir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tmpDir) }

    let now = Date()
    let nowStr = ISO8601DateFormatter().string(from: now)
    let jsonl = """
    {"timestamp":"\(nowStr)","message":{"id":"msg_1","model":"claude-sonnet-4-5","usage":{"input_tokens":100000,"output_tokens":50000,"cache_read_input_tokens":0,"cache_creation_input_tokens":0}}}
    """
    let fileURL = projDir.appendingPathComponent("session.jsonl")
    try! jsonl.write(to: fileURL, atomically: true, encoding: .utf8)

    let snap1 = ClaudeCodeProvider(projectsURL: tmpDir).fetch(useBeijingDay: true, dailyUSDBudget: 10.0, now: now)
    assertTrue(snap1.available, "ClaudeCode snapshot available")
    assertTrue((snap1.remainingPercent ?? 0) < 100.0, "Claude remaining percent decreases with usage")
    let statsAfter1 = FileScanCache.shared.stats()
    assertEqual(statsAfter1.misses, 1, "First scan is a cache miss")
    assertEqual(statsAfter1.hits, 0, "First scan has 0 hits")

    let _ = ClaudeCodeProvider(projectsURL: tmpDir).fetch(useBeijingDay: true, dailyUSDBudget: 10.0, now: now)
    let statsAfter2 = FileScanCache.shared.stats()
    assertEqual(statsAfter2.hits, 1, "Second scan hits FileScanCache without re-parsing")

    // Modify file -> cache invalidates and misses again
    let jsonl2 = jsonl + "\n{\"timestamp\":\"\(nowStr)\",\"message\":{\"id\":\"msg_2\",\"model\":\"claude-sonnet-4-5\",\"usage\":{\"input_tokens\":1000,\"output_tokens\":500,\"cache_read_input_tokens\":0,\"cache_creation_input_tokens\":0}}}"
    try! jsonl2.write(to: fileURL, atomically: true, encoding: .utf8)
    let _ = ClaudeCodeProvider(projectsURL: tmpDir).fetch(useBeijingDay: true, dailyUSDBudget: 10.0, now: now)
    let statsAfter3 = FileScanCache.shared.stats()
    assertEqual(statsAfter3.misses, 2, "Modified file invalidates cache")
    print("PASS: testClaudeCodeProviderAndFileCache")
}

func testCodexRateLimitsAndTokens() {
    FileScanCache.shared.invalidateAll()
    let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("bjclock-codex-\(UUID().uuidString)")
    try! FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tmpDir) }

    let now = Date()
    let nowStr = ISO8601DateFormatter().string(from: now)
    let futureReset = Int64(now.timeIntervalSince1970) + 7200

    let jsonl = """
    {"timestamp":"\(nowStr)","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":1600,"cached_input_tokens":700,"output_tokens":180},"last_token_usage":{"input_tokens":600,"cached_input_tokens":200,"output_tokens":80}},"rate_limits":{"primary":{"used_percent":15.0,"window_minutes":300,"resets_at":\(futureReset)},"secondary":{"used_percent":28.0,"window_minutes":10080,"resets_at":\(futureReset + 86400)}}}}
    """
    try! jsonl.write(to: tmpDir.appendingPathComponent("rollout-1.jsonl"), atomically: true, encoding: .utf8)

    let snap = CodexProvider(sessionsURL: tmpDir).fetch(useBeijingDay: true, now: now)
    assertTrue(snap.available, "Codex snapshot available")
    assertEqual(snap.quotaWindows.count, 2, "Codex 5h & 7d quota windows parsed")
    assertTrue(abs((snap.remainingPercent ?? 0) - 72.0) < 0.01, "Codex remainingPercent equals min window remaining (72%)")
    print("PASS: testCodexRateLimitsAndTokens")
}

func testGaugeRendererAndBar() {
    let imgConcentric = GaugeIconRenderer.renderStatusGauge(
        letter: "A",
        outerPercent: 79,
        innerPercent: 19,
        style: .concentric,
        provider: .antigravity,
        size: 20
    )
    assertEqual(imgConcentric.size, NSSize(width: 20, height: 20), "Compact concentric gauge is 20x20")

    let imgPct = GaugeIconRenderer.renderStatusGauge(
        letter: "A",
        outerPercent: 79,
        innerPercent: 19,
        style: .concentricWithPercent,
        provider: .antigravity,
        size: 20
    )
    assertTrue(imgPct.size.width > 20, "Concentric with percent includes width for 19/79% label")
    assertEqual(GaugeIconRenderer.labelText(outerPercent: 79, innerPercent: 19), "19/79%", "Dual label text")
    print("PASS: testGaugeRendererAndBar")
}

func testConfigStoreRoundTrip() {
    let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("bjclock-cfg-\(UUID().uuidString)")
    let cfgURL = tmpDir.appendingPathComponent("config.json")
    defer { try? FileManager.default.removeItem(at: tmpDir) }

    let store = ConfigStore(customURL: cfgURL)
    var cfg = AppConfig()
    cfg.targetTimeZoneID = "Asia/Tokyo"
    cfg.language = .en
    cfg.gaugeStyle = .pieDisc
    cfg.enableNotifications = false
    cfg.enabledProviders = [.antigravity, .codex, .claude]
    store.save(cfg)

    let loaded = store.load()
    assertEqual(loaded, cfg, "ConfigStore round-trip")
    print("PASS: testConfigStoreRoundTrip")
}

func testAntigravityStatusLineCache() {
    let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("bjclock-agy-\(UUID().uuidString)")
    try! FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tmpDir) }

    let cacheURL = tmpDir.appendingPathComponent("quota-cache.json")
    let now = Date()
    let iso = ISO8601DateFormatter()
    let futureStr = iso.string(from: now.addingTimeInterval(7200))
    let pastStr = iso.string(from: now.addingTimeInterval(-60))

    let json = """
    {
      "product": "antigravity",
      "plan_tier": "Pro",
      "_cached_at": \(Int(now.timeIntervalSince1970)),
      "quota": {
        "gemini-flash": {
          "remaining_fraction": 0.64,
          "reset_time": "\(futureStr)",
          "reset_in_seconds": 7200
        },
        "claude": {
          "remaining_fraction": 0.30,
          "reset_time": "\(pastStr)"
        },
        "legacy": {
          "remaining_fraction": 0.10,
          "disabled": true
        }
      }
    }
    """
    try! json.write(to: cacheURL, atomically: true, encoding: .utf8)

    let snap = AntigravityProvider(cacheURL: cacheURL).fetch(
        fallbackPercent: 100,
        fallbackNote: "manual",
        poolFilter: .bottleneck,
        now: now
    )
    assertTrue(snap.available, "Antigravity cache snapshot available")
    assertEqual(snap.quotaWindows.count, 2, "Disabled bucket excluded")
    assertTrue(abs((snap.remainingPercent ?? 0) - 64.0) < 0.01, "Antigravity remainingPercent equals 64%")
    print("PASS: testAntigravityStatusLineCache")
}

func testConvenienceServices() {
    // 1. EnvSentinel evaluation
    let usTZ = TimeZone(identifier: "America/Los_Angeles")!
    let match = EnvSentinel.evaluate(systemTZ: usTZ, ipCountry: "US", ipTimeZoneID: "America/Los_Angeles")
    assertEqual(match.level, .matched, "US system TZ + US IP should match")

    let driftCN = EnvSentinel.evaluate(systemTZ: usTZ, ipCountry: "CN", ipTimeZoneID: "Asia/Shanghai")
    assertEqual(driftCN.level, .mismatched, "US system TZ + CN IP should flag drift")

    let driftHK = EnvSentinel.evaluate(systemTZ: usTZ, ipCountry: "HK", ipTimeZoneID: "Asia/Hong_Kong")
    assertEqual(driftHK.level, .mismatched, "US system TZ + HK IP should flag drift")

    // 2. SmartAgentAdvisor + QuotaAlertTracker
    var cfg = AppConfig()
    cfg.enabledProviders = [.antigravity, .codex]
    let agyLow = UsageSnapshot(
        provider: .antigravity, available: true, statusNote: "low",
        todayInputTokens: 0, todayOutputTokens: 0, todayCacheTokens: 0,
        todayCostUSD: nil, todayRequests: 0, balanceText: nil,
        remainingPercent: 12, quotaWindows: [], models: [], updatedAt: Date()
    )
    let codexHigh = UsageSnapshot(
        provider: .codex, available: true, statusNote: "ok",
        todayInputTokens: 0, todayOutputTokens: 0, todayCacheTokens: 0,
        todayCostUSD: nil, todayRequests: 0, balanceText: nil,
        remainingPercent: 78, quotaWindows: [], models: [], updatedAt: Date()
    )

    let adviceZh = SmartAgentAdvisor.advise(config: cfg, snapshots: [.antigravity: agyLow, .codex: codexHigh], language: .zh) ?? ""
    assertTrue(adviceZh.contains("Codex") && adviceZh.contains("78%"), "SmartAgentAdvisor recommends Codex 78%")

    var tracker = QuotaAlertTracker()
    let alerts1 = tracker.evaluate(config: cfg, snapshots: [.antigravity: agyLow, .codex: codexHigh], language: .zh)
    assertEqual(alerts1.count, 1, "Low alert emitted once")
    assertTrue(alerts1[0].id == "low-antigravity", "Low alert id matches antigravity")

    // Second eval at 12% should not duplicate
    let alerts2 = tracker.evaluate(config: cfg, snapshots: [.antigravity: agyLow, .codex: codexHigh], language: .zh)
    assertEqual(alerts2.count, 0, "Low alert deduplicated")

    // Reset to 100% triggers recovery alert
    let agyReset = UsageSnapshot(
        provider: .antigravity, available: true, statusNote: "reset",
        todayInputTokens: 0, todayOutputTokens: 0, todayCacheTokens: 0,
        todayCostUSD: nil, todayRequests: 0, balanceText: nil,
        remainingPercent: 100, quotaWindows: [], models: [], updatedAt: Date()
    )
    let alerts3 = tracker.evaluate(config: cfg, snapshots: [.antigravity: agyReset, .codex: codexHigh], language: .zh)
    assertEqual(alerts3.count, 1, "Reset recovery alert emitted")
    assertTrue(alerts3[0].id == "reset-antigravity", "Recovery alert id matches antigravity")
    print("PASS: testConvenienceServices")
}

@main
struct TestRunner {
    static func main() {
        testTargetZonesAndL10n()
        testClaudeCodeProviderAndFileCache()
        testCodexRateLimitsAndTokens()
        testGaugeRendererAndBar()
        testConfigStoreRoundTrip()
        testAntigravityStatusLineCache()
        testConvenienceServices()
        print("ALL TESTS PASSED")
    }
}
