using System;
using System.Windows;
using System.Windows.Controls;

namespace VibeClock.Win;

public partial class FlyoutWindow : Window
{
    private readonly UsageEngine _engine;
    private bool _updating;

    public FlyoutWindow(UsageEngine engine)
    {
        _engine = engine;
        InitializeComponent();
        PopulateCombos();
    }

    private void PopulateCombos()
    {
        _updating = true;
        ZoneCombo.ItemsSource = TargetZoneOption.All;
        ZoneCombo.DisplayMemberPath = "NameEn";
        ModeCombo.ItemsSource = new[]
        {
            WinDisplayMode.TaskbarBand,
            WinDisplayMode.TrayFlyout,
            WinDisplayMode.DesktopPill
        };
        _updating = false;
    }

    public void RefreshView()
    {
        _updating = true;
        var cfg = _engine.Config;
        var tzOpt = TargetZoneOption.ForId(cfg.TargetTimeZoneID);
        TargetTimeText.Text = $"{tzOpt.Flag} {tzOpt.FormatTime(DateTimeOffset.UtcNow, true)}";
        LocalTimeText.Text = $"System: {DateTimeOffset.Now:MM/dd HH:mm} ({TimeZoneInfo.Local.StandardName})";
        EnvBadgeText.Text = cfg.Language == "zh" ? _engine.EnvStatus.BadgeZh : _engine.EnvStatus.BadgeEn;
        AdviceText.Text = _engine.GetAdviceText() ?? "Monitoring local usage logs...";

        ChkAgy.IsChecked = cfg.EnabledProviders.Contains(ProviderKind.Antigravity);
        ChkCodex.IsChecked = cfg.EnabledProviders.Contains(ProviderKind.Codex);
        ChkClaude.IsChecked = cfg.EnabledProviders.Contains(ProviderKind.Claude);

        if (_engine.Snapshots.TryGetValue(ProviderKind.Antigravity, out var agy))
        {
            AgyDetailText.Text = agy.DetailText;
            FlyoutAgyRing.OuterPercent = agy.OuterPercent ?? 0;
            FlyoutAgyRing.InnerPercent = agy.InnerPercent;
        }
        if (_engine.Snapshots.TryGetValue(ProviderKind.Codex, out var codex))
        {
            CodexDetailText.Text = codex.DetailText;
            FlyoutCodexRing.OuterPercent = codex.OuterPercent ?? 0;
            FlyoutCodexRing.InnerPercent = codex.InnerPercent;
        }
        if (_engine.Snapshots.TryGetValue(ProviderKind.Claude, out var claude))
        {
            ClaudeDetailText.Text = claude.DetailText;
            FlyoutClaudeRing.OuterPercent = claude.OuterPercent ?? 0;
            FlyoutClaudeRing.InnerPercent = null;
        }

        ZoneCombo.SelectedItem = tzOpt;
        ModeCombo.SelectedItem = cfg.DisplayMode;
        LangBtn.Content = cfg.Language == "zh" ? "EN" : "中";
        _updating = false;
    }

    private void OnToggleAgy(object sender, RoutedEventArgs e) => _engine.ToggleProvider(ProviderKind.Antigravity);
    private void OnToggleCodex(object sender, RoutedEventArgs e) => _engine.ToggleProvider(ProviderKind.Codex);
    private void OnToggleClaude(object sender, RoutedEventArgs e) => _engine.ToggleProvider(ProviderKind.Claude);

    private void OnZoneChanged(object sender, SelectionChangedEventArgs e)
    {
        if (_updating || ZoneCombo.SelectedItem is not TargetZoneOption opt) return;
        _engine.UpdateConfig(c => c.TargetTimeZoneID = opt.Id);
        _ = _engine.RefreshAllAsync();
    }

    private void OnModeChanged(object sender, SelectionChangedEventArgs e)
    {
        if (_updating || ModeCombo.SelectedItem is not WinDisplayMode mode) return;
        _engine.UpdateConfig(c => c.DisplayMode = mode);
    }

    private void OnToggleLang(object sender, RoutedEventArgs e)
    {
        _engine.UpdateConfig(c => c.Language = c.Language == "zh" ? "en" : "zh");
        _ = _engine.RefreshAllAsync();
    }

    private void OnDeactivated(object? sender, EventArgs e) => Hide();
}
