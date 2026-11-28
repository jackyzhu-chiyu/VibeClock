using System;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Input;
using System.Windows.Interop;
using WinForms = System.Windows.Forms;

namespace VibeClock.Win;

public partial class TaskbarBandWindow : Window
{
    private readonly UsageEngine _engine;
    private readonly Action _onClick;

    [DllImport("user32.dll")]
    private static extern int GetWindowLong(IntPtr hwnd, int index);

    [DllImport("user32.dll")]
    private static extern int SetWindowLong(IntPtr hwnd, int index, int newStyle);

    private const int GWL_EXSTYLE = -20;
    private const int WS_EX_TRANSPARENT = 0x20;
    private const int WS_EX_TOOLWINDOW = 0x80;

    public TaskbarBandWindow(UsageEngine engine, Action onClick)
    {
        _engine = engine;
        _onClick = onClick;
        InitializeComponent();
    }

    public void ApplyModeAndRefresh()
    {
        var cfg = _engine.Config;
        if (cfg.DisplayMode == WinDisplayMode.TrayFlyout)
        {
            if (IsVisible) Hide();
            return;
        }

        var tzOpt = TargetZoneOption.ForId(cfg.TargetTimeZoneID);
        var timeStr = tzOpt.FormatTime(DateTimeOffset.UtcNow, cfg.ShowSeconds);
        var prefix = cfg.ShowPrefix ? (cfg.Language == "zh" ? $"{tzOpt.ShortZh} " : $"{tzOpt.ShortEn} ") : "";
        ClockText.Text = prefix + timeStr;

        if (cfg.EnabledProviders.Contains(ProviderKind.Antigravity) && _engine.Snapshots.TryGetValue(ProviderKind.Antigravity, out var agy))
        {
            AgyRing.Visibility = Visibility.Visible;
            AgyRing.OuterPercent = agy.OuterPercent ?? 100;
            AgyRing.InnerPercent = agy.InnerPercent;
        }
        else
        {
            AgyRing.Visibility = Visibility.Collapsed;
        }

        if (cfg.EnabledProviders.Contains(ProviderKind.Codex) && _engine.Snapshots.TryGetValue(ProviderKind.Codex, out var codex))
        {
            CodexRing.Visibility = Visibility.Visible;
            CodexRing.OuterPercent = codex.OuterPercent ?? 100;
            CodexRing.InnerPercent = codex.InnerPercent;
        }
        else
        {
            CodexRing.Visibility = Visibility.Collapsed;
        }

        if (!IsVisible) Show();
        UpdatePlacementAndClickThrough(cfg.DisplayMode);
    }

    private void UpdatePlacementAndClickThrough(WinDisplayMode mode)
    {
        var screen = WinForms.Screen.PrimaryScreen;
        if (screen != null)
        {
            if (mode == WinDisplayMode.TaskbarBand)
            {
                Left = screen.Bounds.Right - ActualWidth - 210;
                Top = screen.WorkingArea.Bottom + Math.Max(4, (screen.Bounds.Height - screen.WorkingArea.Height - ActualHeight) / 2);
            }
            else
            {
                Left = screen.WorkingArea.Right - ActualWidth - 18;
                Top = screen.WorkingArea.Top + 16;
            }
        }

        var hwnd = new WindowInteropHelper(this).Handle;
        if (hwnd != IntPtr.Zero)
        {
            int style = GetWindowLong(hwnd, GWL_EXSTYLE) | WS_EX_TOOLWINDOW;
            if (mode == WinDisplayMode.DesktopPill) style |= WS_EX_TRANSPARENT;
            else style &= ~WS_EX_TRANSPARENT;
            SetWindowLong(hwnd, GWL_EXSTYLE, style);
        }
    }

    private void OnMouseClick(object sender, MouseButtonEventArgs e)
    {
        _onClick();
    }
}
