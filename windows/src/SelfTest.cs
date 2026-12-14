using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;

namespace Tock
{
    /// `Tock.exe --selftest 폴더`: 13개 언어의 시계와 설정 화면을 그림으로 저장하고 배치를 검사한다. 실패가 있으면 1 을 반환.
    static class SelfTest
    {
        static readonly List<string> log = new List<string>();
        static int failed;
        static void Check(bool ok, string what) { if (!ok) { failed++; log.Add("FAIL " + what); } }

        public static int Run(string dir)
        {
            Directory.CreateDirectory(dir);
            try { All(dir); }
            catch (Exception e) { failed++; log.Add("CRASH " + e); }
            log.Add(failed == 0 ? "PASS" : failed + " failed");
            File.WriteAllLines(Path.Combine(dir, "log.txt"), log);
            return failed == 0 ? 0 : 1;
        }

        static void Pump(int ms)
        {
            var f = new DispatcherFrame();
            var t = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(ms) };
            t.Tick += (s, e) => { t.Stop(); f.Continue = false; };
            t.Start(); Dispatcher.PushFrame(f);
        }

        static void Save(FrameworkElement v, string path, double scale)
        {
            var b = new RenderTargetBitmap((int)Math.Ceiling(v.ActualWidth * scale), (int)Math.Ceiling(v.ActualHeight * scale), 96 * scale, 96 * scale, PixelFormats.Pbgra32);
            b.Render(v);
            var e = new PngBitmapEncoder(); e.Frames.Add(BitmapFrame.Create(b));
            using (var f = File.Create(path)) e.Save(f);
        }

        static void All(string dir)
        {
            var app = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
            var p = Prefs.I; p.Persist = false;
            foreach (var z in Zone.All)
                try { TimeZoneInfo.FindSystemTimeZoneById(z.Windows); } catch (Exception) { Check(false, "time zone " + z.Id + " " + z.Windows); }

            p.ShowDate = true; p.H12 = true; p.LocalAmPm = true; p.ZoneId = "America/New_York"; p.Seconds = true; p.BlinkColon = false;
            var when = new DateTime(2026, 12, 14, 16, 42, 16);
            foreach (var digital in new[] { true, false })
            {
                p.Digital = digital;
                var grid = new WrapPanel { Width = 1000, Background = Brushes.Gray };
                foreach (var l in Lang.All)
                {
                    p.AppLang = l.Id;
                    var t = new ClockTime(when, p);
                    var lay = new ClockLayout(p, t, 40);
                    var v = new ClockView(); v.Update(p, t, lay);
                    var s = new StackPanel { Margin = new Thickness(10), Width = 310 };
                    s.Children.Add(new TextBlock { Text = l.Native, FontFamily = new FontFamily(l.Fonts) }); s.Children.Add(v);
                    grid.Children.Add(s);
                    log.Add(l.Id + (digital ? " digital " : " text ") + string.Join("/", t.AmPm) + " | " + t.DateText + " | " + p.Zone.Label(l));
                    Check(lay.DateW <= lay.Width - lay.Px * 2 + .5, l.Id + " date width");
                    if (!digital) continue;
                    // 글자 몸통이 세그먼트 위아래와 맞는지
                    var body = new Dictionary<string, string> { ["ko"] = "월", ["ja"] = "月", ["zh-Hans"] = "月", ["zh-Hant"] = "月", ["ru"] = "ПН", ["hi"] = "म", ["th"] = "น" };
                    if (body.TryGetValue(l.Id, out var ch))
                    {
                        var o = Seg14.Fallback(ch, 100, l, out var bl);
                        log.Add("  body top " + (o.Box.Top + bl).ToString("0.0") + " bottom " + (o.Box.Bottom + bl).ToString("0.0"));
                        Check(Math.Abs(o.Box.Top + bl) < 12 && Math.Abs(o.Box.Bottom + bl - 100) < 12, l.Id + " body height");
                    }
                    Check(Seg14.Overhang(t.DateText, lay.DateSegH, l) < lay.DateH - lay.DateSegH, l.Id + " overhang");
                }
                var w = new Window { Content = grid, SizeToContent = SizeToContent.WidthAndHeight, WindowStyle = WindowStyle.None, ShowInTaskbar = false };
                w.Show(); Pump(400);
                Save(grid, Path.Combine(dir, digital ? "clock-digital.png" : "clock-text.png"), 2);
                w.Close();
            }

            // 테마·진행률·밀리초
            p.Digital = true; p.AppLang = "en"; p.ZoneId = ""; p.H12 = false; p.Progress = true; p.Millis = true;
            var tg = new WrapPanel { Width = 900, Background = Brushes.Gray };
            foreach (var th in Theme.All) { p.ThemeName = th.Name; var t = new ClockTime(when, p); var v = new ClockView { Margin = new Thickness(10) }; v.Update(p, t, new ClockLayout(p, t, 48)); tg.Children.Add(v); }
            var tw = new Window { Content = tg, SizeToContent = SizeToContent.WidthAndHeight, WindowStyle = WindowStyle.None, ShowInTaskbar = false };
            tw.Show(); Pump(400); Save(tg, Path.Combine(dir, "themes.png"), 2); tw.Close();

            // 설정 화면: 잘리는 글자가 없는지
            p.ThemeName = "Red LED"; p.H12 = true; p.Millis = false;
            foreach (var l in Lang.All)
                for (int tab = 0; tab < 5; tab++)
                {
                    p.AppLang = l.Id;
                    var s = new SettingsWindow(l.Id == "en") { Height = 1150 };
                    s.Select(tab); s.Show(); Pump(120);
                    Trimmed((DependencyObject)s.Content, l.Id + " tab " + tab);
                    if (new[] { "ko", "en", "de", "ru", "hi", "th" }.Contains(l.Id)) Save((FrameworkElement)s.Content, Path.Combine(dir, "settings-" + l.Id + "-" + tab + ".png"), 1);
                    s.Close();
                }
            app.Shutdown();
        }

        static void Trimmed(DependencyObject o, string where)
        {
            if (o is TextBlock t && t.IsVisible && t.Text.Length > 0 && t.TextWrapping == TextWrapping.NoWrap)
            {
                var ft = new FormattedText(t.Text, t.Language.GetEquivalentCulture(), FlowDirection.LeftToRight, new Typeface(t.FontFamily, t.FontStyle, t.FontWeight, t.FontStretch), t.FontSize, Brushes.Black, 1);
                Check(ft.Width <= t.ActualWidth + 1.5, where + " clipped: " + t.Text);
            }
            for (int i = 0; i < VisualTreeHelper.GetChildrenCount(o); i++) Trimmed(VisualTreeHelper.GetChild(o, i), where);
        }
    }
}
