using System;
using System.IO;
using System.Threading;
using System.Windows;
using WinForms = System.Windows.Forms;

namespace VibeClock.Win;

public partial class App : System.Windows.Application
{
    private Mutex? _singleInstanceMutex;
    private UsageEngine? _engine;
    private WinForms.NotifyIcon? _trayIcon;
    private TaskbarBandWindow? _bandWindow;
    private FlyoutWindow? _flyoutWindow;
    private System.Drawing.Icon? _currentTrayIcon;

    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);

        _singleInstanceMutex = new Mutex(true, "VibeClock_Win_SingleInstance", out bool createdNew);
        if (!createdNew)
        {
            Shutdown();
            return;
        }

        _engine = new UsageEngine();
        _flyoutWindow = new FlyoutWindow(_engine);
        _bandWindow = new TaskbarBandWindow(_engine, ToggleFlyout);

        _trayIcon = new WinForms.NotifyIcon
        {
            Visible = true,
            Text = "VibeClock"
        };
        _trayIcon.MouseClick += (_, args) =>
        {
            if (args.Button == WinForms.MouseButtons.Left)
            {
                Dispatcher.Invoke(ToggleFlyout);
            }
        };

        var ctx = new WinForms.ContextMenuStrip();
        ctx.Items.Add("Open VibeClock", null, (_, _) => Dispatcher.Invoke(ShowFlyout));
        ctx.Items.Add("Refresh", null, (_, _) => _ = _engine.RefreshAllAsync());
        ctx.Items.Add("Exit", null, (_, _) => ExitApp());
        _trayIcon.ContextMenuStrip = ctx;

        _engine.StateChanged += () => Dispatcher.Invoke(UpdateVisuals);
        _engine.Start();
        UpdateVisuals();
    }

    private void ToggleFlyout()
    {
        if (_flyoutWindow == null) return;
        if (_flyoutWindow.IsVisible)
        {
            _flyoutWindow.Hide();
        }
        else
        {
            ShowFlyout();
        }
    }

    private void ShowFlyout()
    {
        if (_flyoutWindow == null || _engine == null) return;
        _ = _engine.RefreshAllAsync();
        var work = WinForms.Screen.PrimaryScreen?.WorkingArea ?? new System.Drawing.Rectangle(0, 0, 1920, 1040);
        _flyoutWindow.Left = work.Right - _flyoutWindow.Width - 12;
        _flyoutWindow.Top = work.Bottom - _flyoutWindow.Height - 12;
        _flyoutWindow.Show();
        _flyoutWindow.Activate();
    }

    private void UpdateVisuals()
    {
        if (_engine == null || _trayIcon == null || _bandWindow == null) return;

        var oldIcon = _currentTrayIcon;
        _currentTrayIcon = TrayIconRenderer.CreateIcon(_engine.Config, _engine.Snapshots);
        _trayIcon.Icon = _currentTrayIcon;
        oldIcon?.Dispose();

        var tzOpt = TargetZoneOption.ForId(_engine.Config.TargetTimeZoneID);
        var timeStr = tzOpt.FormatTime(DateTimeOffset.UtcNow, _engine.Config.ShowSeconds);
        _trayIcon.Text = $"{tzOpt.ShortEn} {timeStr}";

        _bandWindow.ApplyModeAndRefresh();
        _flyoutWindow?.RefreshView();
    }

    private void ExitApp()
    {
        _engine?.Dispose();
        if (_trayIcon != null)
        {
            _trayIcon.Visible = false;
            _trayIcon.Dispose();
        }
        _currentTrayIcon?.Dispose();
        _singleInstanceMutex?.ReleaseMutex();
        _singleInstanceMutex?.Dispose();
        Shutdown();
    }
}
