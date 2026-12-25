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
            AppDomain.CurrentDomain.UnhandledException += (s, e) => { log.Add("CRASH " + e.ExceptionObject); File.WriteAllLines(Path.Combine(dir, "log.txt"), log); };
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

            p.Progress = false; p.Millis = false;
            Timers(dir, p);
            Plans(dir, p);

            // 설정 화면: 잘리는 글자가 없는지
            p.ThemeName = "Red LED"; p.H12 = true; p.Millis = false;
            foreach (var l in Lang.All)
                for (int tab = 0; tab < 7; tab++)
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

        // ---- 타이머·스톱워치 ----

        static double now = 1.8e9;
        /// 창 없이 그려 화면 크기에 잘리지 않게 함
        static RenderTargetBitmap Snap(FrameworkElement v, double scale)
        {
            v.Measure(new Size(double.PositiveInfinity, double.PositiveInfinity)); v.Arrange(new Rect(v.DesiredSize)); v.UpdateLayout();
            var b = new RenderTargetBitmap((int)Math.Ceiling(v.DesiredSize.Width * scale), (int)Math.Ceiling(v.DesiredSize.Height * scale), 96 * scale, 96 * scale, PixelFormats.Pbgra32);
            b.Render(v); b.Freeze();
            return b;
        }
        /// 설정값이 바뀌기 전에 지금 모습을 그림으로 굳힘
        static FrameworkElement Still(FrameworkElement v) { var b = Snap(v, 1.5); return new Image { Source = b, Width = b.Width, Height = b.Height, Stretch = Stretch.Fill }; }
        static void Show(FrameworkElement v, string path, double scale)
        {
            var e = new PngBitmapEncoder(); e.Frames.Add(BitmapFrame.Create(Snap(v, scale)));
            using (var f = File.Create(path)) e.Save(f);
        }
        static void Eq(object got, object want, string what) => Check(Equals(got, want), what + ": " + (got ?? "null") + " != " + (want ?? "null"));

        static void Timers(string dir, Prefs p)
        {
            var eng = TimerEngine.I;
            var real = Clk.Now; Clk.Now = () => now;
            // 입력 해석
            foreach (var (s, v) in new (string, double?)[] { ("5", 300), ("90", 5400), ("1:30", 90), ("1:24:37", 5077), ("2:03:24:37", 185077), ("1h30", 5400), ("2d3h", 183600), ("45s", 45), ("1시간 30분", 5400),
                ("5:00.5", 300.5), ("0,5", 30), ("99999d", TimerEngine.Max), ("", null), ("0", null), ("abc", null), ("1:2:3:4:5", null), ("1::2", null), ("-5", null), ("h", null) })
                Eq(TimeFormat.Parse(s), v, "parse '" + s + "'");
            // 표시
            Eq(TimeFormat.Text(0), "00:00", "text"); Eq(TimeFormat.Text(59.999, 2), "00:59.99", "text"); Eq(TimeFormat.Text(3600, 2), "1:00:00.00", "text"); Eq(TimeFormat.Text(TimerEngine.Max, 2), "99d 23:59:59.99", "text");
            Eq(TimeFormat.Text(4.2, 0, true), "00:05", "round up"); Eq(TimeFormat.Text(86400, 3), "1d 00:00:00.000", "text");

            // 엔진: 미리 알림, 끝남, 초과, 1분 더, 다시 시작한 뒤 이어 감
            var log2 = new List<string>();
            Action<int> pre = s => log2.Add("pre" + s); Action fin = () => log2.Add("fin"), dis = () => log2.Add("dis");
            eng.PreAlerted += pre; eng.Finished += fin; eng.Dismissed += dis;
            p.PreAlerts = new[] { 60, 30, 600 };
            eng.SetDuration(90, true);
            Eq(string.Join(",", p.Recents), "90", "recent");
            now += 20; eng.Tick(); Eq(log2.Count, 0, "no early alert"); now += 11; eng.Tick(); eng.Tick(); Eq(string.Join(",", log2), "pre60", "alert once"); Eq(eng.PreAlert, 60, "alert label");
            now += 6; eng.Tick(); Eq(eng.PreAlert, 0, "alert label ends");
            eng.StartPause(); now += 500; eng.Tick(); Eq(Math.Round(eng.Remaining(), 3), 53.0, "paused"); eng.StartPause();
            now += 24; eng.Tick(); now += 30; eng.Tick(); Eq(string.Join(",", log2), "pre60,pre30,fin", "finish"); Eq(eng.Phase, Phase.Finished, "phase");
            now += 70; eng.Tick(); Eq(eng.Phase, Phase.Finished, "overtime"); Eq(new ClockTime(DateTime.Now, p) != null, true, "");
            p.Mode = Mode.Timer; Check(new ClockTime(DateTime.Now, p).Main.StartsWith("-01:"), "overtime text");
            eng.AddMinute(); Eq(eng.Phase, Phase.Running, "one more minute"); Eq(log2.Last(), "dis", "alarm off"); Eq(Math.Round(eng.Remaining()), 60.0, "one more minute left");
            eng.Load(); Eq(eng.Phase, Phase.Running, "reload"); Eq(Math.Round(eng.Remaining()), 60.0, "reload left");
            now += 80; eng.Load(); Eq(eng.Phase, Phase.Finished, "ended while closed"); now += 100; eng.Load(); Eq(eng.Phase, Phase.Idle, "ended long ago");
            log2.Clear(); p.PreAlerts = new[] { 600, 300, 60 }; eng.SetDuration(3600, true); now += 3560; eng.Tick(); Eq(string.Join(",", log2), "pre60", "after sleep only the nearest alert");
            eng.Reset(); p.TimerOvertime = false; eng.SetDuration(10, true); now += 11; eng.Tick(); now += 61; eng.Tick(); Eq(eng.Phase, Phase.Idle, "returns without overtime"); p.TimerOvertime = true;
            eng.PreAlerted -= pre; eng.Finished -= fin; eng.Dismissed -= dis;
            foreach (var s in Sounds.All) if (s.id != "system" && s.id != "none") Check(Sounds.Wave(s.id).Length > 20000, "sound " + s.id);
            // 소리 크기: 파형의 최댓값이 비율대로 줄고, 0 이면 무음. 저장값은 0...1 로 제한
            int Peak(string id, double vol) { var w = Sounds.Wave(id, vol); var m = 0; for (int i = 44; i + 1 < w.Length; i += 2) m = Math.Max(m, Math.Abs((int)BitConverter.ToInt16(w, i))); return m; }
            foreach (var id in new[] { "chime", "bell", "digital", "soft", "tick" })
            {
                var full = Peak(id, 1);
                Check(full > 3000, "full volume " + id); Check(Math.Abs(Peak(id, .5) - full / 2.0) <= 1, "half volume " + id); Eq(Peak(id, 0), 0, "muted " + id);
            }
            Eq(p.TimerVolume, 1.0, "default volume"); p.TimerVolume = .35; Eq(p.TimerVolume, .35, "volume saved"); p.TimerVolume = 7; Eq(p.TimerVolume, 1.0, "volume limit"); p.TimerVolume = 1;
            foreach (var vol in new[] { 1, .5, 0 }) Sounds.Play("tick", vol);
            Sounds.Stop();

            // 모든 상태를 두 서체로
            p.PreAlerts = new[] { 60, 300 };
            var all = new WrapPanel { Width = 1500, Background = Brushes.Gray };
            void Add(string what, double size = 40)
            {
                var t = new ClockTime(new DateTime(2026, 12, 14, 16, 42, 16), p); var l = new ClockLayout(p, t, size);
                Check(l.DateW <= l.Width - l.Px * 2 + .5, what + " row width");
                Check(l.DayW + l.HmW + (t.Small != null ? l.H * .22 + l.SecW : 0) <= l.Width - l.Px * 2 + .5, what + " digits width");
                var v = new ClockView { Margin = new Thickness(8) }; v.Update(p, t, l); all.Children.Add(Still(v));
            }
            foreach (var digital in new[] { true, false })
            {
                p.Digital = digital;
                p.Mode = Mode.Timer; p.TimerMillis = false;
                eng.SetDuration(300); Add("idle");
                eng.SetDuration(600, true); now += 323; Add("running");
                now += 218; eng.Tick(); Add("alert");
                eng.StartPause(); Add("paused"); eng.StartPause(); now += 60; now = Math.Floor(now); eng.Tick(); Add("finished"); now += 100; Add("over");
                p.TimerMillis = true; eng.SetDuration(TimerEngine.Max, true); Add("max"); now += 99 * 86400 - 3600; Add("1d");
                p.Mode = Mode.Clock; Add("clock+timer"); p.ShowDate = true; Add("clock+date+timer"); p.ShowDate = false; eng.Reset();
                p.Mode = Mode.Stopwatch; Add("sw idle"); eng.SwStartPause(); now += 12.34; Add("sw"); eng.SwLapReset(); now += 3590; Add("sw lap"); now += 86400 * 12.5; Add("sw days");
                eng.SwStartPause(); Add("sw paused"); eng.SwLapReset();
            }
            Show(all, Path.Combine(dir, "timer-states.png"), 1.5);

            // LAP 목록: 최소·최대 값 × 크기 × 서체에서 열이 겹치지 않는지
            var cases = new (string name, double[] splits)[]
            {
                ("zero", new[] { .01, .02, .03 }), ("one", new[] { 5.5 }), ("same", new[] { 10.0, 10, 10 }), ("min", new[] { 12.34, 59.99, 8.07, 31.2 }), ("hour", new[] { 3599.0, 1, 1800 }),
                ("10h", new[] { 35999.0, 1, 7 }), ("day", new[] { 80000.0, 6400, 12.3 }), ("99d", new[] { 86400 * 98.0, 86399.99, 5 }), ("120 laps", Enumerable.Range(0, 120).Select(i => 10 + i * 7 % 13 / 3.0).ToArray()),
                ("1000 laps", Enumerable.Range(0, 1000).Select(i => 30 + i * 7 % 13 / 3.0).ToArray()), ("40 long", Enumerable.Range(0, 40).Select(i => 4000.0 + i).ToArray()),
            };
            var sheet = new WrapPanel { Width = 1700, Background = Brushes.Gray };
            int n = 0; var least = new SortedDictionary<double, double>();   // 크기별 가장 작은 글자 높이
            foreach (var digital in new[] { true, false })
                foreach (var size in new[] { 16.0, 24, 40, 64, 108 })
                    foreach (var centis in new[] { true, false })
                        foreach (var c in cases)
                        {
                            p.Digital = digital; p.StopwatchCentis = centis;
                            eng.SwStartPause(); foreach (var x in c.splits) { now += x; eng.SwLapReset(); }
                            var t = new ClockTime(DateTime.Now, p); var l = new ClockLayout(p, t, size); var list = eng.LapSplits();
                            var m = new LapsMetrics(p, list, size, l.Width);
                            var id = string.Join(" ", "laps", c.name, digital ? "digital" : "text", size, centis);
                            Check(m.Gap >= m.D2 * 1.7, id + " gap " + m.Gap.ToString("0.0") + " d2 " + m.D2.ToString("0.0"));
                            least[size] = Math.Min(least.TryGetValue(size, out var q) ? q : 99, m.D2);
                            Check(size < 24 || m.D2 >= 4.5, id + " too small " + m.D2.ToString("0.0"));
                            Check(m.Rows == Math.Min(6, list.Count), id + " rows");
                            var small = new LapsMetrics(p, list, size, l.Width, m.Height * .6); Check(small.Height <= m.Height * .6 + .01 || small.Rows == 1, id + " fits the room");
                            n++;
                            if (centis && (size == 40 || size == 16 && digital))
                            {
                                var v = new LapsView(); v.Update(list, m);
                                var cv = new ClockView(); cv.Update(p, t, l);
                                var s = new StackPanel { Margin = new Thickness(8) }; s.Children.Add(cv); v.Margin = new Thickness(0, 4, 0, 0); s.Children.Add(v);
                                if (c.name == "120 laps") Scrolling(v, list, p, size, l.Width);
                                sheet.Children.Add(Still(s));
                            }
                            eng.SwStartPause(); eng.SwLapReset();
                        }
            log.Add("laps cases " + n + ", smallest text: " + string.Join(", ", least.Select(x => x.Key + "pt " + x.Value.ToString("0.0"))));
            Show(sheet, Path.Combine(dir, "laps.png"), 1.5);

            // 13개 언어: 아래 줄 문구, LAP 바닥줄, 시간 입력 창
            var langs = new WrapPanel { Width = 1700, Background = Brushes.Gray };
            foreach (var l in Lang.All)
            {
                p.AppLang = l.Id; p.Digital = true; p.StopwatchCentis = true; p.TimerMillis = false; p.PreAlerts = new[] { 60, 300 };
                var s = new StackPanel { Margin = new Thickness(8) };
                void Put() { var t = new ClockTime(DateTime.Now, p); var lay = new ClockLayout(p, t, 36); Check(lay.DateW <= lay.Width - lay.Px * 2 + .5, l.Id + " label"); var v = new ClockView { Margin = new Thickness(0, 0, 0, 4), HorizontalAlignment = HorizontalAlignment.Left }; v.Update(p, t, lay); s.Children.Add(v); }
                p.Mode = Mode.Timer; eng.SetDuration(300); Put(); eng.SetDuration(120, true); Put(); now += 61; eng.Tick(); Put(); now = Math.Floor(now) + 60; eng.Tick(); Put(); eng.Reset();
                p.Mode = Mode.Stopwatch; eng.SwStartPause(); for (int i = 0; i < 9; i++) { now += 7 + i * 3 % 5; eng.SwLapReset(); }
                Put(); var lv = new LapsView(); var wide = new ClockLayout(p, new ClockTime(DateTime.Now, p), 36).Width; lv.Update(eng.LapSplits(), new LapsMetrics(p, eng.LapSplits(), 36, wide)); lv.HorizontalAlignment = HorizontalAlignment.Left; s.Children.Add(lv);
                eng.SwStartPause(); eng.SwLapReset();
                langs.Children.Add(Still(s));

                p.Recents = new[] { 5077, 90061, 45 };
                var w = new TimerSetupWindow(l.Id == "en"); w.Show(); Pump(120);
                Trimmed((DependencyObject)w.Content, l.Id + " setup");
                if (new[] { "ko", "en", "de", "ru", "hi", "th" }.Contains(l.Id)) Save((FrameworkElement)w.Content, Path.Combine(dir, "setup-" + l.Id + ".png"), 1.5);
                w.Close();
            }
            Show(langs, Path.Combine(dir, "timer-languages.png"), 1.5);
            eng.Reset(); p.Mode = Mode.Clock; p.Digital = true; Clk.Now = real;
        }

        // ---- 일정 ----

        static void Plans(string dir, Prefs p)
        {
            // 맥 버전이 내놓은 답과 같은지 (windows/tests/agenda.tsv: 언어, 시, 글, 답, 제안)
            var cases = Path.Combine("windows", "tests", "agenda.tsv");
            Check(File.Exists(cases), "agenda cases missing");
            int n = 0, wrong = 0;
            if (File.Exists(cases))
                foreach (var r in File.ReadAllLines(cases).Select(x => x.Split('\t')))
                {
                    p.AppLang = r[0]; AgendaParser.Word = L10n.Get;
                    bool first = r[0] != "de", pm = r[0] == "ko" || r[0] == "en"; var at = new DateTime(2026, 12, 15, int.Parse(r[1]), 40, 12);
                    var q = new AgendaParser(at, first, pm); var a = q.Parse(r[2]); const string f = "yyyy-MM-dd HH:mm"; var inv = System.Globalization.CultureInfo.InvariantCulture;
                    var got = a is (string t, DateTime d) ? d.ToString(f, inv) + "|" + (q.End is DateTime e ? e.ToString(f, inv) : "-") + "|" + t : "nil";
                    var sug = string.Join(",", new AgendaSuggest { Now = at, Lang = r[0], H24 = r[1] == "20", GuessPM = pm, MonthFirst = first, Recent = new[] { "회고" }, L = L10n.Get, Short = x => x.ToString("yyMMdd", inv) }.For(r[2]).Select(x => x.Insert + (x.ReplacesLast ? "<" : x.ReplacesAll ? "=" : "")));
                    n++;
                    if (got == r[3] && sug == r[4]) continue;
                    if (++wrong <= 20) log.Add("  " + string.Join(" ", r) + " -> " + got + " " + sug);
                }
            Eq(wrong, 0, "agenda parser"); log.Add("agenda cases " + n);

            // 저장 · 수정 · 삭제 · 되돌리기
            var real = Clk.Now; Clk.Now = () => now; now = 1797310800;   // 2026-12-15 05:00 UTC
            p.AppLang = "ko"; p.ZoneId = "Asia/Seoul"; p.Mode = Mode.Clock; p.H12 = false; p.ShowAgenda = true; p.ShowDate = false;
            var g = Agenda.I; double At(int h, int m = 0) => Agenda.Unix(new DateTime(2026, 12, 15, h, m, 0));
            foreach (var x in g.Items.ToList()) g.Remove(x.Id);
            g.UndoRemove();
            Eq(g.Items.Count, 0, "no events");
            Eq(Agenda.Wall(now).ToString("yyyy-MM-dd HH:mm"), "2026-12-15 14:00", "wall clock");
            var odd = "a|b;c\\p 회의"; var id = g.Add(odd, At(16), At(17)); g.Add("점심", At(12)); g.Add("출장", At(16) + 2 * 86400);
            g.Load();
            Eq(string.Join(",", g.Items.Select(x => x.Title)), "점심," + odd + ",출장", "titles survive saving"); Eq(g.Items[1].End, (double?)At(17), "end survives saving");
            var (today, later) = g.Rows(now); Eq(today.Count + " " + later.Count, "2 1", "today and later");
            id = g.Items[1].Id; g.Remove(id); Eq(g.Items.Count, 2, "removed"); Check(g.Rows(now).today.Any(r => r.Gone), "removed row stays for undo"); g.UndoRemove(); Eq(g.Items.Count, 3, "undo");
            g.Update(id, "주간 회의", At(15, 32), At(16, 30));
            string Lines() => string.Join(" / ", g.Lines(now).Select(l => l.Label + " " + l.Time + " " + l.Title + " " + l.Left));
            Eq(Lines(), "다음 15:32 주간 회의 1시간 32분 후", "next event");
            p.AgendaDigits = true; Eq(Lines(), "다음 15:32 주간 회의 1:32 후", "digits"); p.AgendaSeconds = true; now += 5; Eq(Lines(), "다음 15:32 주간 회의 1:31:55 후", "seconds");
            now = At(15, 45); Eq(Lines(), "지금 ~16:30 주간 회의 45:00 남음", "running event"); p.AgendaDigits = p.AgendaSeconds = false;
            now = At(14); Eq(Agenda.Editable(At(16) + 2 * 86400), "12/17 16:00", "editable"); Eq(Agenda.ShortDay(new DateTime(2026, 12, 17)), "12.17(목)", "short day");
            foreach (var x in g.Items.ToList()) { g.Remove(x.Id); }
            Eq(g.Lines(now).Count, 0, "empty");

            // 시계에 그린 줄과 입력란: 언어 × 서체
            var all = new WrapPanel { Width = 1700, Background = Brushes.Gray };
            foreach (var digital in new[] { true, false })
                foreach (var l in Lang.All)
                    foreach (var size in new[] { 24.0, 48, 90 })
                    {
                        p.AppLang = l.Id; p.Digital = digital;
                        foreach (var x in g.Items.ToList()) g.Remove(x.Id);
                        g.Add("Weekly design review with the whole team", At(13, 30), At(15)); g.Add(L10n.Get("회의"), At(16));
                        var t = new ClockTime(new DateTime(2026, 12, 15, 14, 0, 0), p); var lay = new ClockLayout(p, t, size);
                        var what = l.Id + " agenda " + size;
                        Check(lay.Agenda != null && lay.Agenda.Lines.Count >= 2, what + " lines"); Check(lay.Agenda.Width <= lay.Width - lay.Px * 2 + 1, what + " width");
                        if (size != 48) continue;
                        var v = new ClockView { Margin = new Thickness(8) }; v.Update(p, t, lay); all.Children.Add(Still(v));
                    }
            Show(all, Path.Combine(dir, "agenda-clock.png"), 1.5);

            p.Digital = true;
            foreach (var l in Lang.All)
            {
                p.AppLang = l.Id;
                foreach (var x in g.Items.ToList()) g.Remove(x.Id);
                g.Add("Standup", At(9)); g.Add("Weekly design review with the whole team", At(13, 30), At(15)); g.Add(L10n.Get("회의"), At(16)); g.Add("Trip", At(8) + 2 * 86400); g.Add("Gym", At(19) + 5 * 86400);
                g.Remove(g.Items[2].Id);
                foreach (var (name, text, open, typing, w) in new[] { ("closed", "", false, false, 300.0), ("typing", "15:00 Sam", false, true, 300.0), ("start", "", false, true, 300.0), ("open", "", true, false, 300.0), ("narrow", "16:00", true, true, AgendaInput.MinWidthOpen) })
                {
                    var s = new AgendaInput(); s.Show(); s.Test(text, open, typing); s.Update(w, 48);
                    var h = s.BaseHeight + s.ListHeight; s.Shape(h, 48); s.Width = w; s.Height = h; Pump(60);
                    var what = l.Id + " input " + name;
                    Check(h > 20 && h < 500, what + " height " + h); Check(!typing || s.Capsules > 0 || name == "typing", what + " capsules");
                    if (name == "typing") Check(s.Message.StartsWith("= ") && s.Message.Contains("Sam"), what + " preview: " + s.Message);
                    if (new[] { "ko", "en", "de", "th" }.Contains(l.Id)) Save((FrameworkElement)s.Content, Path.Combine(dir, "agenda-" + l.Id + "-" + name + ".png"), 2);
                    s.Close();
                }
            }

            // 입력란 동작
            p.AppLang = "ko"; p.ShowAgenda = false;
            foreach (var x in g.Items.ToList()) g.Remove(x.Id);
            var box = new AgendaInput(); box.Show(); box.Resized += () => box.Update(300, 48);
            box.Test("오후 3시에 선우와 회의", true, true); box.Key1(System.Windows.Input.Key.Enter);
            Eq(g.Items.Count, 1, "enter saves"); Eq(g.Items[0].Title, "선우와 회의", "saved title"); Eq(g.Items[0].Start, At(15), "saved time"); Check(p.ShowAgenda, "saving shows events on the clock"); Eq(box.Value, "", "field cleared"); Check(box.Message.StartsWith("✓"), "saved message");
            box.EditFirst(); Eq(box.Value, "15:00 선우와 회의", "edit fills the field"); box.Key1(System.Windows.Input.Key.Escape); Eq(box.Value, "", "escape clears"); Eq(g.Items[0].Title, "선우와 회의", "escape keeps the event");
            box.Test("회의", true, true); box.Key1(System.Windows.Input.Key.Enter); Eq(g.Items.Count, 1, "no time, not saved"); Check(box.Message.Length > 3, "reason shown");
            box.Test("내", true, true); box.Key1(System.Windows.Input.Key.Tab); Eq(box.Value, "내일 ", "tab completes");
            box.Update(300, 48); var tall = box.BaseHeight; box.Zoom(1); box.Zoom(1); box.Update(300, 48); Eq(p.AgendaScale, 1.2, "bigger text"); Check(box.BaseHeight > tall, "bigger text is taller");
            for (var k = 0; k < 20; k++) { box.Zoom(1); box.Update(300, 48); } Eq(p.AgendaScale, 2.0, "largest text"); Save((FrameworkElement)box.Content, Path.Combine(dir, "agenda-largest.png"), 2);
            for (var k = 0; k < 30; k++) { box.Zoom(-1); box.Update(300, 48); } Check(p.AgendaScale >= .6 && p.AgendaScale < .8, "smallest text " + p.AgendaScale); box.Zoom(0); Eq(p.AgendaScale, 1.0, "default text");
            box.Close();

            // 옆으로 던지기
            var area = new Native.RECT { L = 0, T = 0, R = 1500, B = 900 }; Native.RECT At2(int x) => new Native.RECT { L = x, T = 400, R = x + 300, B = 490 };
            (double x, double y) Flick(double vx, double vy, double wait) { var m = new FlickMeter(); for (var k = 0; k <= 12; k++) m.Add((int)(vx * k / 120), (int)(vy * k / 120), k / 120.0); return m.Velocity(.1 + wait); }
            int Side(int x, double vx, double vy = 0, double wait = .005, double dpi = 1) { var v = Flick(vx, vy, wait); return Stash.Side(At2(x), area, v.x, v.y, dpi); }
            Eq(Side(600, 3500), 1, "flick right"); Eq(Side(600, -3500), -1, "flick left"); Eq(Side(600, 600), 0, "slow move"); Eq(Side(600, 3000, 4000), 0, "flick up"); Eq(Side(600, 3500, 0, .3), 0, "stop before letting go");
            Eq(Side(1150, 1000), 1, "short flick near the edge"); Eq(Side(1150, 1000, 0, .005, 2), 0, "same flick at 200%"); Eq(Side(1250, 0), 0, "a little over the edge"); Eq(Side(1380, 0), 1, "pushed more than half out");
            foreach (var x in g.Items.ToList()) g.Remove(x.Id);
            g.UndoRemove(); foreach (var x in g.Items.ToList()) g.Remove(x.Id);
            p.ShowAgenda = false; p.ZoneId = ""; Clk.Now = real;
        }

        static void Scrolling(LapsView v, List<Lap> list, Prefs p, double size, double width)
        {
            var m = v.Metrics; int Row() => (int)Math.Round(v.Offset / m.Pitch);
            v.Scroll(120); Eq(Row(), 0, "scroll stops at the top");
            v.Scroll(-120); v.Scroll(-240); Eq(Row(), 3, "one notch is one row"); v.Scroll(120); Eq(Row(), 2, "scroll up");
            v.Scroll(-40); Check(v.Offset > 2 * m.Pitch && v.Offset < 3 * m.Pitch, "smooth touchpad"); Pump(600); Check(Math.Abs(v.Offset - Row() * m.Pitch) < .01, "snaps to a row");
            v.Scroll(-120 * 500); Check(Math.Abs(v.Offset - m.MaxOffset) < .01, "scroll stops at the bottom");
            v.Scroll(120 * 60); var keep = Row(); v.Update(list, new LapsMetrics(p, list, size * 1.5, width * 1.5)); Eq((int)Math.Round(v.Offset / v.Metrics.Pitch), keep, "resize keeps the row");
            var one = list.Skip(1).ToList(); v.Update(one, new LapsMetrics(p, one, size, width)); Eq(v.Offset, 0.0, "a new lap goes to the top"); v.Update(list, m); v.Scroll(-120 * 3);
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
