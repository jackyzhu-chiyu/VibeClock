using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Text.Json;
using System.Text.Json.Serialization;
using System.Threading.Tasks;

namespace VibeClock.Win;

public enum WinDisplayMode
{
    TaskbarBand,
    TrayFlyout,
    DesktopPill
}

public enum ProviderKind
{
    Antigravity,
    Codex,
    Claude
}

public sealed record TargetZoneOption(string Id, string WinId, string NameZh, string NameEn, string ShortZh, string ShortEn, string Flag)
{
    public static readonly TargetZoneOption[] All =
    {
        new("Asia/Shanghai", "China Standard Time", "北京", "Beijing", "北京", "BJ", "CN"),
        new("Asia/Tokyo", "Tokyo Standard Time", "东京", "Tokyo", "东京", "TYO", "JP"),
        new("Asia/Singapore", "Singapore Standard Time", "新加坡", "Singapore", "新加坡", "SGP", "SG"),
        new("Asia/Hong_Kong", "China Standard Time", "香港", "Hong Kong", "香港", "HKG", "HK"),
        new("Europe/London", "GMT Standard Time", "伦敦", "London", "伦敦", "LDN", "UK"),
        new("Europe/Berlin", "W. Europe Standard Time", "柏林", "Berlin", "柏林", "BER", "DE"),
        new("America/New_York", "Eastern Standard Time", "美东", "New York", "美东", "NYC", "US"),
        new("UTC", "UTC", "UTC", "UTC", "UTC", "UTC", "UTC")
    };

    public static TargetZoneOption ForId(string id) =>
        All.FirstOrDefault(x => x.Id == id) ?? All[0];

    public TimeZoneInfo ResolveTimeZone()
    {
        try { return TimeZoneInfo.FindSystemTimeZoneById(Id); }
        catch
        {
            try { return TimeZoneInfo.FindSystemTimeZoneById(WinId); }
            catch { return TimeZoneInfo.Utc; }
        }
    }

    public string FormatTime(DateTimeOffset utcNow, bool showSeconds)
    {
        var local = TimeZoneInfo.ConvertTime(utcNow, ResolveTimeZone());
        return local.ToString(showSeconds ? "HH:mm:ss" : "HH:mm");
    }
}

public sealed class WinAppConfig
{
    public string TargetTimeZoneID { get; set; } = "Asia/Shanghai";
    public string Language { get; set; } = "zh";
    public WinDisplayMode DisplayMode { get; set; } = WinDisplayMode.TaskbarBand;
    public bool ShowSeconds { get; set; } = false;
    public bool ShowPrefix { get; set; } = true;
    public bool EnableEnvSentinel { get; set; } = true;
    public List<ProviderKind> EnabledProviders { get; set; } = new() { ProviderKind.Antigravity, ProviderKind.Codex };
    public double ClaudeDailyUsdBudget { get; set; } = 20.0;
    public long CodexDailyTokenBudget { get; set; } = 1_000_000;
}

public sealed record ProviderSnapshot(
    ProviderKind Kind,
    bool Available,
    double? OuterPercent,
    double? InnerPercent,
    string SummaryText,
    string DetailText)
{
    public double? BottleneckPercent => (OuterPercent, InnerPercent) switch
    {
        (double o, double i) => Math.Min(o, i),
        (double o, null) => o,
        (null, double i) => i,
        _ => null
    };
}

public sealed record EnvCheckResult(bool IsClean, bool IsUnknown, string BadgeZh, string BadgeEn);

public sealed class UsageEngine : IDisposable
{
    public WinAppConfig Config { get; private set; }
    public Dictionary<ProviderKind, ProviderSnapshot> Snapshots { get; private set; } = new();
    public EnvCheckResult EnvStatus { get; private set; } = new(true, true, "⏳ 检测出口中...", "⏳ Checking IP...");

    public event Action? StateChanged;

    private readonly string _configPath;
    private readonly HttpClient _http = new() { Timeout = TimeSpan.FromSeconds(6) };
    private readonly System.Timers.Timer _clockTimer;
    private readonly System.Timers.Timer _refreshTimer;
    private readonly List<FileSystemWatcher> _watchers = new();

    public UsageEngine()
    {
        var dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "VibeClock");
        Directory.CreateDirectory(dir);
        _configPath = Path.Combine(dir, "config.json");
        Config = LoadConfig();

        _clockTimer = new System.Timers.Timer(1000);
        _clockTimer.Elapsed += (_, _) => StateChanged?.Invoke();

        _refreshTimer = new System.Timers.Timer(60_000);
        _refreshTimer.Elapsed += async (_, _) => await RefreshAllAsync();
    }

    public void Start()
    {
        SetupWatchers();
        _clockTimer.Start();
        _refreshTimer.Start();
        _ = RefreshAllAsync();
        _ = RefreshEnvAsync();
    }

    public void UpdateConfig(Action<WinAppConfig> mutate)
    {
        mutate(Config);
        SaveConfig();
        StateChanged?.Invoke();
    }

    public void ToggleProvider(ProviderKind kind)
    {
        UpdateConfig(c =>
        {
            if (c.EnabledProviders.Contains(kind)) c.EnabledProviders.Remove(kind);
            else c.EnabledProviders.Add(kind);
        });
        _ = RefreshAllAsync();
    }

    public async Task RefreshAllAsync()
    {
        var now = DateTimeOffset.UtcNow;
        var next = new Dictionary<ProviderKind, ProviderSnapshot>
        {
            [ProviderKind.Antigravity] = ReadAntigravity(now),
            [ProviderKind.Codex] = ReadCodex(now),
            [ProviderKind.Claude] = ReadClaude(now)
        };
        Snapshots = next;
        StateChanged?.Invoke();
        await Task.CompletedTask;
    }

    public async Task RefreshEnvAsync()
    {
        if (!Config.EnableEnvSentinel)
        {
            EnvStatus = new(true, true, "⚪️ 哨兵关闭", "⚪️ Sentinel Off");
            StateChanged?.Invoke();
            return;
        }

        try
        {
            var json = await _http.GetStringAsync("https://ipwho.is/");
            using var doc = JsonDocument.Parse(json);
            var root = doc.RootElement;
            var country = root.TryGetProperty("country_code", out var cc) ? cc.GetString() ?? "" : "";
            var tz = root.TryGetProperty("timezone", out var tzObj) && tzObj.TryGetProperty("id", out var idEl)
                ? idEl.GetString() ?? ""
                : "";

            var sysOffset = TimeZoneInfo.Local.GetUtcOffset(DateTime.UtcNow);
            bool looksUS = TimeZoneInfo.Local.Id.Contains("Pacific", StringComparison.OrdinalIgnoreCase)
                        || TimeZoneInfo.Local.Id.Contains("Eastern", StringComparison.OrdinalIgnoreCase)
                        || TimeZoneInfo.Local.Id.StartsWith("America/", StringComparison.OrdinalIgnoreCase);
            bool isDrift = looksUS && (country == "CN" || tz == "Asia/Shanghai");

            if (!isDrift && (country == "US" || tz.StartsWith("America/", StringComparison.OrdinalIgnoreCase)))
            {
                EnvStatus = new(true, false, $"🟢 环境一致 · {country}", $"🟢 Clean · {country}");
            }
            else if (string.IsNullOrEmpty(tz))
            {
                EnvStatus = new(true, true, "⚪️ 出口未知", "⚪️ IP Unknown");
            }
            else
            {
                EnvStatus = new(false, false, $"🟡 出口偏移 · {country}", $"🟡 IP Drift · {country}");
            }
        }
        catch
        {
            EnvStatus = new(true, true, "⚪️ 出口未知", "⚪️ IP Unknown");
        }
        StateChanged?.Invoke();
    }

    public string? GetAdviceText()
    {
        var candidates = new[] { ProviderKind.Antigravity, ProviderKind.Codex, ProviderKind.Claude }
            .Select(k => Snapshots.TryGetValue(k, out var s) && s.Available && s.BottleneckPercent is double p ? (k, p) : ((ProviderKind, double)?)null)
            .Where(x => x.HasValue)
            .Select(x => x!.Value)
            .ToList();

        if (candidates.Count == 0) return null;
        var best = candidates.OrderByDescending(x => x.Item2).First();
        var zh = Config.Language == "zh";
        return zh
            ? $"⚡️ 当前最充裕: {best.Item1} (余 {(int)Math.Round(best.Item2)}%)"
            : $"⚡️ Best Headroom: {best.Item1} ({(int)Math.Round(best.Item2)}% left)";
    }

    private ProviderSnapshot ReadAntigravity(DateTimeOffset now)
    {
        var home = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
        var path = Path.Combine(home, ".gemini", "antigravity-cli", "quota-cache.json");
        if (!File.Exists(path))
        {
            return new(ProviderKind.Antigravity, false, null, null, "—",
                Config.Language == "zh" ? "未检测到 quota-cache.json" : "No quota-cache.json");
        }

        try
        {
            using var doc = JsonDocument.Parse(File.ReadAllText(path));
            if (!doc.RootElement.TryGetProperty("quota", out var quota))
            {
                return new(ProviderKind.Antigravity, false, null, null, "—", "No quota field");
            }

            double? outer = null;
            double? inner = null;
            foreach (var prop in quota.EnumerateObject())
            {
                if (!prop.Name.Contains("gemini", StringComparison.OrdinalIgnoreCase)) continue;
                if (prop.Value.TryGetProperty("disabled", out var d) && d.ValueKind == JsonValueKind.True) continue;
                if (!prop.Value.TryGetProperty("remaining_fraction", out var rf)) continue;

                double pct = Math.Clamp(rf.GetDouble() * 100.0, 0, 100);
                if (prop.Value.TryGetProperty("reset_time", out var rt) &&
                    DateTimeOffset.TryParse(rt.GetString(), out var resetAt) &&
                    resetAt.Year > 1971 &&
                    now >= resetAt)
                {
                    pct = 100.0;
                }

                if (prop.Name.Contains("weekly", StringComparison.OrdinalIgnoreCase))
                    outer = outer.HasValue ? Math.Min(outer.Value, pct) : pct;
                else
                    inner = inner.HasValue ? Math.Min(inner.Value, pct) : pct;
            }

            outer ??= inner ?? 100.0;
            var summary = inner.HasValue ? $"5h {(int)Math.Round(inner.Value)}% · 周 {(int)Math.Round(outer.Value)}%" : $"{(int)Math.Round(outer.Value)}%";
            var detail = inner.HasValue
                ? (Config.Language == "zh" ? $"外圈周 {(int)Math.Round(outer.Value)}% · 内圈5h {(int)Math.Round(inner.Value)}%" : $"Weekly {(int)Math.Round(outer.Value)}% · 5h {(int)Math.Round(inner.Value)}%")
                : "Synced";
            return new(ProviderKind.Antigravity, true, outer, inner, summary, detail);
        }
        catch
        {
            return new(ProviderKind.Antigravity, false, null, null, "—", "Parse error");
        }
    }

    private ProviderSnapshot ReadCodex(DateTimeOffset now)
    {
        var home = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
        var dir = Path.Combine(home, ".codex", "sessions");
        if (!Directory.Exists(dir))
        {
            return new(ProviderKind.Codex, false, null, null, "—", "No ~/.codex/sessions");
        }

        double? outer = null;
        double? inner = null;
        DateTimeOffset latest = DateTimeOffset.MinValue;

        foreach (var file in Directory.EnumerateFiles(dir, "*.jsonl", SearchOption.AllDirectories)
                     .Where(f => File.GetLastWriteTimeUtc(f) >= DateTime.UtcNow.AddDays(-7)))
        {
            try
            {
                foreach (var line in File.ReadLines(file))
                {
                    if (!line.Contains("rate_limits")) continue;
                    using var doc = JsonDocument.Parse(line);
                    var root = doc.RootElement;
                    if (!root.TryGetProperty("payload", out var payload)) continue;
                    if (!payload.TryGetProperty("rate_limits", out var rl)) continue;

                    var ts = root.TryGetProperty("timestamp", out var tsEl) && DateTimeOffset.TryParse(tsEl.GetString(), out var parsedTs)
                        ? parsedTs
                        : now;
                    if (ts < latest) continue;
                    latest = ts;

                    if (rl.TryGetProperty("primary", out var p) && p.TryGetProperty("used_percent", out var pu))
                        inner = Math.Clamp(100.0 - pu.GetDouble(), 0, 100);
                    if (rl.TryGetProperty("secondary", out var s) && s.TryGetProperty("used_percent", out var su))
                        outer = Math.Clamp(100.0 - su.GetDouble(), 0, 100);
                }
            }
            catch { }
        }

        outer ??= inner ?? 100.0;
        var summary = inner.HasValue ? $"5h {(int)Math.Round(inner.Value)}% · 7d {(int)Math.Round(outer.Value)}%" : $"{(int)Math.Round(outer.Value)}%";
        return new(ProviderKind.Codex, true, outer, inner, summary, summary);
    }

    private ProviderSnapshot ReadClaude(DateTimeOffset now)
    {
        var home = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
        var dir = Path.Combine(home, ".claude", "projects");
        if (!Directory.Exists(dir))
        {
            return new(ProviderKind.Claude, false, null, null, "—", "No ~/.claude/projects");
        }

        var tz = TargetZoneOption.ForId(Config.TargetTimeZoneID).ResolveTimeZone();
        var todayStart = new DateTimeOffset(TimeZoneInfo.ConvertTime(now, tz).Date, tz.GetUtcOffset(now));
        long tokens = 0;

        foreach (var file in Directory.EnumerateFiles(dir, "*.jsonl", SearchOption.AllDirectories)
                     .Where(f => File.GetLastWriteTimeUtc(f) >= DateTime.UtcNow.AddDays(-2)))
        {
            try
            {
                foreach (var line in File.ReadLines(file))
                {
                    if (!line.Contains("\"usage\"")) continue;
                    using var doc = JsonDocument.Parse(line);
                    var root = doc.RootElement;
                    if (root.TryGetProperty("timestamp", out var tsEl) &&
                        DateTimeOffset.TryParse(tsEl.GetString(), out var ts) &&
                        ts < todayStart)
                        continue;
                    if (!root.TryGetProperty("message", out var msg) || !msg.TryGetProperty("usage", out var u)) continue;
                    long i = u.TryGetProperty("input_tokens", out var iv) ? iv.GetInt64() : 0;
                    long o = u.TryGetProperty("output_tokens", out var ov) ? ov.GetInt64() : 0;
                    tokens += i + o;
                }
            }
            catch { }
        }

        double estCost = tokens * 0.000008;
        double rem = Config.ClaudeDailyUsdBudget > 0 ? Math.Clamp((1.0 - estCost / Config.ClaudeDailyUsdBudget) * 100.0, 0, 100) : 100.0;
        return new(ProviderKind.Claude, true, rem, null, $"{(int)Math.Round(rem)}%", $"{tokens / 1000.0:F1}K tok · ~${estCost:F2}");
    }

    private void SetupWatchers()
    {
        var home = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
        foreach (var path in new[]
        {
            Path.Combine(home, ".gemini", "antigravity-cli"),
            Path.Combine(home, ".codex", "sessions"),
            Path.Combine(home, ".claude", "projects")
        })
        {
            if (!Directory.Exists(path)) continue;
            var w = new FileSystemWatcher(path) { IncludeSubdirectories = true, EnableRaisingEvents = true };
            w.Changed += (_, _) => _ = RefreshAllAsync();
            w.Created += (_, _) => _ = RefreshAllAsync();
            _watchers.Add(w);
        }
    }

    private WinAppConfig LoadConfig()
    {
        try
        {
            if (File.Exists(_configPath))
            {
                var json = File.ReadAllText(_configPath);
                return JsonSerializer.Deserialize<WinAppConfig>(json) ?? new WinAppConfig();
            }
        }
        catch { }
        return new WinAppConfig();
    }

    private void SaveConfig()
    {
        try
        {
            var json = JsonSerializer.Serialize(Config, new JsonSerializerOptions { WriteIndented = true });
            File.WriteAllText(_configPath, json);
        }
        catch { }
    }

    public void Dispose()
    {
        _clockTimer.Dispose();
        _refreshTimer.Dispose();
        _http.Dispose();
        foreach (var w in _watchers) w.Dispose();
    }
}
