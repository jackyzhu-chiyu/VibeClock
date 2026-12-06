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

func testFalAIProviderAndMigration() {
    // 1. Key normalization & env var precedence
    assertEqual(APIProviders.normalizeFalKey("Key abc:def"), "abc:def", "Strip 'Key ' prefix")
    assertEqual(APIProviders.normalizeFalKey("  bearer x:y  "), "x:y", "Strip 'bearer ' prefix case-insensitively")
    assertEqual(
        APIProviders.normalizeFalKey("", env: ["FAL_KEY": "infer:key", "FAL_BILLING_KEY": "bill:key"]),
        "bill:key",
        "Prefer FAL_BILLING_KEY over FAL_KEY"
    )

    // 2. Parse /v1/models/usage?expand=summary with duplicate endpoints & fal-ai/ prefix stripping
    let usageJSON = """
    {
      "has_more": false,
      "next_cursor": null,
      "summary": [
        { "endpoint_id": "fal-ai/flux/dev", "unit": "image", "quantity": 4, "cost_total": 0.48 },
        { "endpoint_id": "fal-ai/flux/dev", "unit": "image", "quantity": 2, "cost_total": 0.24 },
        { "endpoint_id": "fal-ai/kling-video/v1.6", "unit": "video", "quantity": 1, "cost_total": 0.56 }
      ]
    }
    """.data(using: .utf8)!
    let usage = APIProviders.parseFalUsageSummary(usageJSON)!
    assertEqual(usage.todayUnits, 7, "fal usage units summed across rows")
    assertTrue(abs(usage.todayCostUSD - 1.28) < 0.001, "fal todayCostUSD summed to 1.28")
    assertEqual(usage.models.count, 2, "fal duplicate endpoint rows aggregated")
    assertEqual(usage.models[0].model, "flux/dev", "Top model sorted descending by cost and stripped fal-ai/")
    assertEqual(usage.models[0].requests, 6, "Top model units aggregated")
    assertEqual(usage.models[1].model, "kling-video/v1.6", "Second model stripped fal-ai/")

    // 3. Parse /v1/account/billing?expand=credits & check QuotaAlertTracker trigger
    let billingHighJSON = """
    {
      "username": "redagate",
      "credits": { "current_balance": 24.5, "currency": "USD" }
    }
    """.data(using: .utf8)!
    let snapZh = APIProviders.parseFalBillingResponse(billingHighJSON, usage: usage, budgetUSD: 50.0, language: .zh)!
    assertTrue(snapZh.available, "fal billing snapshot available")
    assertEqual(snapZh.balanceText ?? "", "$24.50", "fal balanceText formatted")
    assertTrue(abs((snapZh.remainingPercent ?? 0) - 49.0) < 0.01, "fal remainingPercent = 24.5/50 = 49%")
    assertEqual(snapZh.statusNote, "余额 $24.50 · 今日 -$1.28 (flux/dev +1)", "fal zh statusNote")

    let snapEn = APIProviders.parseFalBillingResponse(billingHighJSON, usage: usage, budgetUSD: 50.0, language: .en)!
    assertEqual(snapEn.statusNote, "Bal $24.50 · Today -$1.28 (flux/dev +1)", "fal en statusNote")

    let billingLowJSON = """
    {
      "username": "redagate",
      "credits": { "current_balance": 2.4, "currency": "USD" }
    }
    """.data(using: .utf8)!
    let lowSnap = APIProviders.parseFalBillingResponse(billingLowJSON, usage: nil, budgetUSD: 20.0, language: .zh)!
    assertEqual(lowSnap.statusNote, "余额 $2.40 (@redagate)", "fal statusNote with username fallback")
    assertTrue((lowSnap.remainingPercent ?? 100) <= 15.0, "fal low balance <= 15% of $20 budget")

    var alertCfg = AppConfig()
    alertCfg.enabledProviders = [.falAI]
    var alertTracker = QuotaAlertTracker()
    let falAlerts = alertTracker.evaluate(config: alertCfg, snapshots: [.falAI: lowSnap], language: .zh)
    assertEqual(falAlerts.count, 1, "Low alert emitted for fal.ai")
    assertEqual(falAlerts[0].id, "low-fal_ai", "Low alert id matches fal_ai")

    // 4. Backward-compatible v1.1.0 config decoding + round-trip persistence
    let v110Data = """
    {
      "targetTimeZoneID": "Asia/Tokyo",
      "language": "en",
      "enabledProviders": ["antigravity", "codex"],
      "deepseekAPIKey": "sk-legacy"
    }
    """.data(using: .utf8)!
    let decodedV110 = try! JSONDecoder().decode(AppConfig.self, from: v110Data)
    assertEqual(decodedV110.targetTimeZoneID, "Asia/Tokyo", "v1.1.0 timezone preserved")
    assertEqual(decodedV110.falAPIKey, "", "v1.1.0 missing falAPIKey defaults to empty")
    assertEqual(decodedV110.falBudgetUSD, 20.0, "v1.1.0 missing falBudgetUSD defaults to 20.0")

    let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("bjclock-fal-cfg-\(UUID().uuidString)")
    let cfgURL = tmpDir.appendingPathComponent("config.json")
    defer { try? FileManager.default.removeItem(at: tmpDir) }
    let store = ConfigStore(customURL: cfgURL)
    var falCfg = decodedV110
    falCfg.falAPIKey = "test-id:test-sec"
    falCfg.falBudgetUSD = 35.0
    falCfg.setProvider(.falAI, enabled: true)
    store.save(falCfg)
    let roundTripped = store.load()
    assertEqual(roundTripped, falCfg, "AppConfig round-trip with .falAI and falBudgetUSD")
    print("PASS: testFalAIProviderAndMigration")
}

func testMainMenuEditShortcuts() {
    let menu = AppMenuBuilder.buildMainMenu()
    let editMenu = menu.items.compactMap { $0.submenu }.first { $0.title == "Edit" }
    assertTrue(editMenu != nil, "MainMenu contains Edit submenu")

    let items = editMenu?.items ?? []
    assertTrue(items.contains { $0.keyEquivalent == "v" && $0.action == #selector(NSText.paste(_:)) }, "Edit menu supports Cmd+V paste:")
    assertTrue(items.contains { $0.keyEquivalent == "c" && $0.action == #selector(NSText.copy(_:)) }, "Edit menu supports Cmd+C copy:")
    assertTrue(items.contains { $0.keyEquivalent == "x" && $0.action == #selector(NSText.cut(_:)) }, "Edit menu supports Cmd+X cut:")
    assertTrue(items.contains { $0.keyEquivalent == "a" && $0.action == #selector(NSText.selectAll(_:)) }, "Edit menu supports Cmd+A selectAll:")
    assertTrue(items.contains { $0.keyEquivalent == "z" && $0.action == Selector(("undo:")) }, "Edit menu supports Cmd+Z undo:")
    print("PASS: testMainMenuEditShortcuts")
}

func testBalanceLabelAndProviderURLs() {
    assertEqual(
        GaugeIconRenderer.labelText(outerPercent: 49, innerPercent: nil, balanceText: "$24.50", provider: .falAI),
        "$24.50",
        "Balance API provider shows USD balance in menu bar"
    )
    assertEqual(
        GaugeIconRenderer.labelText(outerPercent: 79, innerPercent: 19, balanceText: nil, provider: .antigravity),
        "19/79%",
        "Dual-ring provider keeps 5h/weekly percentage label"
    )
    let falWidth = GaugeIconRenderer.gaugeWidth(
        outerPercent: 49,
        innerPercent: nil,
        style: .concentricWithPercent,
        size: 20,
        balanceText: "$24.50",
        provider: .falAI
    )
    assertTrue(falWidth > 20, "Balance gauge width expands to include $24.50")
    assertTrue(ProviderID.falAI.isBalanceAPI, "fal.ai is marked as balance API")
    assertTrue(!ProviderID.antigravity.isBalanceAPI, "antigravity is not balance API")
    assertTrue(ProviderID.falAI.dashboardKeysURL != nil, "fal.ai dashboardKeysURL present")
    assertTrue(ProviderID.falAI.dashboardBillingURL != nil, "fal.ai dashboardBillingURL present")
    print("PASS: testBalanceLabelAndProviderURLs")
}

func testBudgetParsing() {
    assertEqual(TokenFormatter.parsePositiveNumber("100", fallback: 20.0), 100.0, "Plain number parses to 100")
    assertEqual(TokenFormatter.parsePositiveNumber(" $100 ", fallback: 20.0), 100.0, "Dollar sign and whitespace stripped")
    assertEqual(TokenFormatter.parsePositiveNumber("1,500", fallback: 20.0), 1500.0, "Comma separator stripped")
    assertEqual(TokenFormatter.parsePositiveNumber("0", fallback: 20.0), 20.0, "Zero returns fallback")
    assertEqual(TokenFormatter.parsePositiveNumber("abc", fallback: 20.0), 20.0, "Invalid text returns fallback")
    print("PASS: testBudgetParsing")
}

func testCustomAlertThresholdAndCooldown() {
    let suite = "com.jackyzhu.BJClockUsageBar.test.\(UUID().uuidString)"
    defer { UserDefaults.standard.removePersistentDomain(forName: suite) }

    func snap(_ pct: Double) -> UsageSnapshot {
        UsageSnapshot(
            provider: .antigravity, available: true, statusNote: "test",
            todayInputTokens: 0, todayOutputTokens: 0, todayCacheTokens: 0,
            todayCostUSD: nil, todayRequests: 0, balanceText: nil,
            remainingPercent: pct, quotaWindows: [], models: [], updatedAt: Date()
        )
    }

    var cfg = AppConfig()
    cfg.enabledProviders = [.antigravity]
    cfg.lowQuotaAlertPercent = 10

    let t0 = Date()
    var tracker1 = QuotaAlertTracker(persistCooldown: true, suiteName: suite, cooldownSeconds: 6 * 3600)
    assertEqual(tracker1.evaluate(config: cfg, snapshots: [.antigravity: snap(12)], language: .zh, now: t0).count, 0, "12% above 10% threshold emits 0 alerts")

    let low = tracker1.evaluate(config: cfg, snapshots: [.antigravity: snap(8)], language: .zh, now: t0)
    assertEqual(low.count, 1, "8% below 10% threshold emits 1 alert")
    assertEqual(low[0].id, "low-antigravity", "Low alert id matches antigravity")

    // Fresh tracker (simulates app restart) within 6h cooldown must NOT spam again
    var tracker2 = QuotaAlertTracker(persistCooldown: true, suiteName: suite, cooldownSeconds: 6 * 3600)
    assertEqual(
        tracker2.evaluate(config: cfg, snapshots: [.antigravity: snap(8)], language: .zh, now: t0.addingTimeInterval(60)).count,
        0,
        "Fresh tracker respects 6h persisted cooldown"
    )
    assertEqual(
        tracker2.evaluate(config: cfg, snapshots: [.antigravity: snap(8)], language: .zh, now: t0.addingTimeInterval(6 * 3600 + 10)).count,
        1,
        "Fresh tracker emits again after 6h cooldown expires"
    )

    // Threshold 0 disables low alerts completely
    cfg.lowQuotaAlertPercent = 0
    var trackerOff = QuotaAlertTracker()
    assertEqual(
        trackerOff.evaluate(config: cfg, snapshots: [.antigravity: snap(5)], language: .zh, now: t0).count,
        0,
        "Threshold 0 disables low quota alerts"
    )

    // Backward-compatible decoding defaults to 15
    let oldData = "{\"targetTimeZoneID\":\"Asia/Shanghai\"}".data(using: .utf8)!
    let oldCfg = try! JSONDecoder().decode(AppConfig.self, from: oldData)
    assertEqual(oldCfg.lowQuotaAlertPercent, 15, "Legacy config without lowQuotaAlertPercent defaults to 15")
    print("PASS: testCustomAlertThresholdAndCooldown")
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
        testFalAIProviderAndMigration()
        testMainMenuEditShortcuts()
        testBalanceLabelAndProviderURLs()
        testBudgetParsing()
        testCustomAlertThresholdAndCooldown()
        print("ALL TESTS PASSED")
    }
}
