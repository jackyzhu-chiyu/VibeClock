using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Media;

namespace VibeClock.Win;

public sealed class ConcentricRingControl : FrameworkElement
{
    public static readonly DependencyProperty OuterPercentProperty =
        DependencyProperty.Register(nameof(OuterPercent), typeof(double), typeof(ConcentricRingControl),
            new FrameworkPropertyMetadata(100.0, FrameworkPropertyMetadataOptions.AffectsRender));

    public static readonly DependencyProperty InnerPercentProperty =
        DependencyProperty.Register(nameof(InnerPercent), typeof(double?), typeof(ConcentricRingControl),
            new FrameworkPropertyMetadata(null, FrameworkPropertyMetadataOptions.AffectsRender));

    public static readonly DependencyProperty OuterColorProperty =
        DependencyProperty.Register(nameof(OuterColor), typeof(System.Windows.Media.Color), typeof(ConcentricRingControl),
            new FrameworkPropertyMetadata(Colors.DeepSkyBlue, FrameworkPropertyMetadataOptions.AffectsRender));

    public static readonly DependencyProperty InnerColorProperty =
        DependencyProperty.Register(nameof(InnerColor), typeof(System.Windows.Media.Color), typeof(ConcentricRingControl),
            new FrameworkPropertyMetadata(Colors.MediumPurple, FrameworkPropertyMetadataOptions.AffectsRender));

    public double OuterPercent { get => (double)GetValue(OuterPercentProperty); set => SetValue(OuterPercentProperty, value); }
    public double? InnerPercent { get => (double?)GetValue(InnerPercentProperty); set => SetValue(InnerPercentProperty, value); }
    public System.Windows.Media.Color OuterColor { get => (System.Windows.Media.Color)GetValue(OuterColorProperty); set => SetValue(OuterColorProperty, value); }
    public System.Windows.Media.Color InnerColor { get => (System.Windows.Media.Color)GetValue(InnerColorProperty); set => SetValue(InnerColorProperty, value); }

    protected override void OnRender(DrawingContext dc)
    {
        base.OnRender(dc);
        double size = Math.Min(ActualWidth, ActualHeight);
        if (size <= 4) return;
        var center = new System.Windows.Point(ActualWidth / 2, ActualHeight / 2);

        double outerStroke = Math.Max(2.0, size * 0.13);
        double outerR = size / 2 - outerStroke / 2 - 1;
        DrawArc(dc, center, outerR, outerStroke, OuterPercent, PickColor(OuterPercent, OuterColor));

        if (InnerPercent is double inner)
        {
            double innerStroke = Math.Max(1.8, size * 0.11);
            double innerR = outerR - outerStroke / 2 - innerStroke / 2 - Math.Max(1.4, size * 0.08);
            if (innerR > 2)
            {
                DrawArc(dc, center, innerR, innerStroke, inner, PickColor(inner, InnerColor));
            }
        }
    }

    private static System.Windows.Media.Color PickColor(double pct, System.Windows.Media.Color normal)
    {
        if (pct <= 15) return System.Windows.Media.Color.FromRgb(239, 68, 68);
        if (pct <= 35) return System.Windows.Media.Color.FromRgb(245, 158, 11);
        return normal;
    }

    private static void DrawArc(DrawingContext dc, System.Windows.Point center, double r, double stroke, double pct, System.Windows.Media.Color color)
    {
        var trackPen = new System.Windows.Media.Pen(new SolidColorBrush(System.Windows.Media.Color.FromArgb(42, 255, 255, 255)), stroke);
        dc.DrawEllipse(null, trackPen, center, r, r);

        double clamped = Math.Clamp(pct, 0, 100);
        if (clamped <= 0.5) return;

        if (clamped >= 99.5)
        {
            dc.DrawEllipse(null, new System.Windows.Media.Pen(new SolidColorBrush(color), stroke), center, r, r);
            return;
        }

        double angleRad = (clamped / 100.0) * 2.0 * Math.PI - Math.PI / 2.0;
        var start = new System.Windows.Point(center.X, center.Y - r);
        var end = new System.Windows.Point(center.X + r * Math.Cos(angleRad), center.Y + r * Math.Sin(angleRad));

        var geom = new StreamGeometry();
        using (var ctx = geom.Open())
        {
            ctx.BeginFigure(start, false, false);
            ctx.ArcTo(end, new System.Windows.Size(r, r), 0, clamped > 50, SweepDirection.Clockwise, true, false);
        }
        var pen = new System.Windows.Media.Pen(new SolidColorBrush(color), stroke)
        {
            StartLineCap = PenLineCap.Round,
            EndLineCap = PenLineCap.Round
        };
        dc.DrawGeometry(null, pen, geom);
    }
}

public static class TrayIconRenderer
{
    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool DestroyIcon(IntPtr hIcon);

    public static Icon CreateIcon(WinAppConfig config, Dictionary<ProviderKind, ProviderSnapshot> snapshots)
    {
        using var bmp = new Bitmap(32, 32);
        using var g = Graphics.FromImage(bmp);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.Clear(System.Drawing.Color.Transparent);

        var primary = config.EnabledProviders.Count > 0 ? config.EnabledProviders[0] : ProviderKind.Antigravity;
        snapshots.TryGetValue(primary, out var snap);
        float outer = (float)(snap?.OuterPercent ?? 100);
        float? inner = snap?.InnerPercent is double i ? (float)i : null;

        DrawRing(g, new RectangleF(3, 3, 26, 26), 4.2f, outer, System.Drawing.Color.FromArgb(14, 165, 233));
        if (inner.HasValue)
        {
            DrawRing(g, new RectangleF(9, 9, 14, 14), 3.4f, inner.Value, System.Drawing.Color.FromArgb(245, 158, 11));
        }

        IntPtr hIcon = bmp.GetHicon();
        var cloned = (Icon)Icon.FromHandle(hIcon).Clone();
        DestroyIcon(hIcon);
        return cloned;
    }

    private static void DrawRing(Graphics g, RectangleF rect, float stroke, float pct, System.Drawing.Color normal)
    {
        var col = pct <= 15 ? System.Drawing.Color.IndianRed : (pct <= 35 ? System.Drawing.Color.Orange : normal);
        using var trackPen = new System.Drawing.Pen(System.Drawing.Color.FromArgb(70, 200, 200, 200), stroke);
        g.DrawEllipse(trackPen, rect);

        if (pct > 0.5f)
        {
            using var arcPen = new System.Drawing.Pen(col, stroke) { StartCap = LineCap.Round, EndCap = LineCap.Round };
            g.DrawArc(arcPen, rect, -90f, (pct / 100f) * 360f);
        }
    }
}
