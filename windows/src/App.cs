using System;
using System.Collections.Generic;
using System.Drawing;
using System.Globalization;
using System.Linq;
using System.Threading;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Interop;
using System.Windows.Threading;
using Forms = System.Windows.Forms;

namespace Tock
{
    sealed class App : Application
    {
        readonly Prefs p = Prefs.I;
        ClockWindow clock;
        FullscreenWindow full;
        SettingsWindow settings;
        Forms.NotifyIcon tray;
        Icon appIcon, timeIcon;
        HwndSource sink;
        readonly DispatcherTimer trayTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1) };
        string trayText;
        bool applying;

        public bool Minimized { get; private set; }
        public bool IsFullscreen => full != null;

        [STAThread]
        static int Main(string[] args)
        {
            var i = Array.IndexOf(args, "--selftest");
            if (i >= 0) return SelfTest.Run(args[i + 1]);
            using (var only = new Mutex(true, "Tock.FloatingClock", out var first))
            using (var reopen = new EventWaitHandle(false, EventResetMode.AutoReset, "Tock.FloatingClock.Reopen"))
            {
                if (!first) { reopen.Set(); return 0; }   // 이미 실행 중이면 설정 창을 열게 함
                // 예기치 않은 오류는 %APPDATA%\\Tock\\crash.log 에 남김
                AppDomain.CurrentDomain.UnhandledException += (s, e) =>
                {
                    try { System.IO.Directory.CreateDirectory(Prefs.Dir); System.IO.File.WriteAllText(System.IO.Path.Combine(Prefs.Dir, "crash.log"), DateTime.Now + "\r\n" + e.ExceptionObject); }
                    catch (Exception) { }
                };
                Prefs.I.Load();
                var app = new App { ShutdownMode = ShutdownMode.OnExplicitShutdown };
                app.Startup += (s, e) => app.Begin(reopen, args);
                app.Run();
                GC.KeepAlive(only);
                return 0;
            }
        }

        void Begin(EventWaitHandle reopen, string[] args)
        {
            using (var s = Res.Open("Tock.ico")) appIcon = new Icon(s, Forms.SystemInformation.SmallIconSize);
            tray = new Forms.NotifyIcon { Icon = appIcon, Text = "Tock", Visible = true };
            tray.MouseUp += (s, e) => { if (e.Button == Forms.MouseButtons.Left) ToggleClock(); else if (e.Button == Forms.MouseButtons.Right) ShowMenu(true); };
            trayTimer.Tick += (s, e) => UpdateTray();
            trayTimer.Start();

            // 단축키와 메뉴 포커스를 받는 보이지 않는 창
            sink = new HwndSource(new HwndSourceParameters("TockSink") { Width = 0, Height = 0, WindowStyle = unchecked((int)0x80000000), ExtendedWindowStyle = 0x80 });
            sink.AddHook(Hook);
            uint mods = 1 | 2 | 0x4000;   // Alt + Ctrl, 누르고 있을 때 반복 안 함
            int id = 1;
            foreach (var k in "TSLPF") Native.RegisterHotKey(sink.Handle, id++, mods, k);

            clock = new ClockWindow(this);
            p.Changed += Refresh;
            SessionEnding += (s, e) => p.Save();
            ThreadPool.RegisterWaitForSingleObject(reopen, (o, t) => Dispatcher.BeginInvoke((Action)(() => OpenSettings(0))), null, -1, false);
            clock.Apply(); UpdateTray();
            if (args.Contains("--fullscreen")) ToggleFullscreen();
            if (args.Contains("--settings")) OpenSettings(0);
        }

        void Refresh()
        {
            if (applying) return;
            applying = true;
            try { clock.Apply(); } finally { applying = false; }
            UpdateTray();
        }

        IntPtr Hook(IntPtr h, int msg, IntPtr w, IntPtr l, ref bool handled)
        {
            if (msg != 0x0312) return IntPtr.Zero;
            handled = true;
            switch (w.ToInt32())
            {
                case 1: ToggleClock(); break;
                case 2: p.Seconds = !p.Seconds; break;
                case 3: p.Locked = !p.Locked; break;
                case 4: p.Progress = !p.Progress; break;
                case 5: ToggleFullscreen(); break;
            }
            return IntPtr.Zero;
        }

        // ---- 동작 ----

        public void ToggleClock()
        {
            if (IsFullscreen) { HideClock(); return; }
            if (Minimized) { Minimized = false; if (p.ClockVisible) Refresh(); else p.ClockVisible = true; }
            else p.ClockVisible = !p.ClockVisible;
        }
        public void HideClock()
        {
            if (IsFullscreen) ToggleFullscreen();
            Minimized = false; p.ClockVisible = false; Refresh();
        }
        /// 노랑: 시계를 숨기고 트레이 아이콘에 시각을 표시
        public void Minimize()
        {
            if (IsFullscreen) ToggleFullscreen();
            Minimized = true; Refresh();
        }
        public void ToggleFullscreen()
        {
            if (full != null) { var f = full; full = null; f.Close(); }
            else { full = new FullscreenWindow(this, clock.Handle()); full.Show(); }
            Refresh();
        }
        public void OpenSettings(int tab)
        {
            if (settings == null)
            {
                settings = new SettingsWindow();
                settings.Closed += (s, e) => settings = null;
            }
            settings.Select(tab);
            settings.Show();
            if (settings.WindowState == WindowState.Minimized) settings.WindowState = WindowState.Normal;
            settings.Activate();
        }
        void Quit() { p.Save(); tray.Visible = false; tray.Dispose(); Shutdown(); }

        // ---- 트레이 ----

        void UpdateTray()
        {
            var t = new ClockTime(ClockTime.Now(p), p);
            var hm = t.Hour.Trim() + ":" + t.Minute;
            var text = Minimized ? hm : "";
            tray.Text = "Tock  " + (t.AmPm.Length > 0 ? t.AmPm[t.IsPm ? 1 : 0] + " " : "") + hm;
            if (text == trayText) return;
            trayText = text;
            var old = timeIcon; timeIcon = null;
            if (Minimized) timeIcon = DrawTime(t.Hour.Trim(), t.Minute);
            tray.Icon = timeIcon ?? appIcon;
            if (old != null) { Native.DestroyIcon(old.Handle); old.Dispose(); }
        }
        static Icon DrawTime(string h, string m)
        {
            var size = Forms.SystemInformation.SmallIconSize.Width * 2;
            using (var b = new Bitmap(size, size))
            using (var g = Graphics.FromImage(b))
            using (var font = new Font("Segoe UI", size * .46f, System.Drawing.FontStyle.Bold, GraphicsUnit.Pixel))
            using (var bg = new SolidBrush(Color.FromArgb(7, 7, 7)))
            using (var fg = new SolidBrush(Color.FromArgb(255, 80, 70)))
            using (var fmt = new StringFormat(StringFormat.GenericTypographic) { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center })
            {
                g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.AntiAliasGridFit;
                g.FillRectangle(bg, 0, 0, size, size);
                g.DrawString(h, font, fg, new RectangleF(0, 0, size, size * .52f), fmt);
                g.DrawString(m, font, fg, new RectangleF(0, size * .48f, size, size * .52f), fmt);
                return Icon.FromHandle(b.GetHicon());
            }
        }

        // ---- 메뉴 (트레이·우클릭 공용) ----

        public void ShowMenu(bool fromTray)
        {
            Native.SetForegroundWindow(sink.Handle);   // 바깥을 클릭하면 닫히도록 포커스를 가져옴
            var m = BuildMenu(fromTray);
            m.Placement = System.Windows.Controls.Primitives.PlacementMode.MousePoint;
            m.IsOpen = true;
        }

        public ContextMenu BuildMenu(bool fromTray)
        {
            string T(string k) => L10n.Get(k);
            var m = new ContextMenu { FontFamily = Glyphs.Family(p.UiLang), FontSize = 13 };
            MenuItem Item(string title, Action a, string key = null, bool check = false)
            {
                var i = new MenuItem { Header = new TextBlock { Text = title }, InputGestureText = key ?? "", IsChecked = check };
                i.Click += (s, e) => { e.Handled = true; Dispatcher.BeginInvoke(a); };
                return i;
            }
            void Sub(string title, IEnumerable<(string label, bool on, Action act)> opts)
            {
                var s = new MenuItem { Header = new TextBlock { Text = title } };
                foreach (var o in opts) s.Items.Add(Item(o.label, o.act, null, o.on));
                m.Items.Add(s);
            }
            void Add(string title, Action a, string key = null, bool check = false) => m.Items.Add(Item(title, a, key, check));
            void Line() => m.Items.Add(new Separator());
            bool Near(double a, double b, double e) => Math.Abs(a - b) < e;

            if (fromTray) { Add(T("시계 표시"), ToggleClock, "Ctrl+Alt+T", p.ClockVisible && !Minimized); Line(); }
            Add(T("초 표시"), () => p.Seconds = !p.Seconds, "Ctrl+Alt+S", p.Seconds);
            Add(T("밀리초 표시"), () => { p.Millis = !p.Millis; if (p.Millis) p.Seconds = true; }, null, p.Millis);
            Add(T("날짜 표시"), () => p.ShowDate = !p.ShowDate, null, p.ShowDate);
            Sub(T("날짜 형식"), ClockTime.Styles.Select(s => (ClockTime.StyleLabel(s.id) + "  —  " + ClockTime.FormatDate(ClockTime.Now(p), s.id, p.DateAppLang, p.ShowWeekday, false), p.DateStyle == s.id, (Action)(() => p.DateStyle = s.id))));
            Sub(T("날짜 언어"), new[] { (T("앱 언어와 같게"), p.DateLang == "app", (Action)(() => p.DateLang = "app")) }.Concat(Lang.All.Select(l => (l.Native, p.DateLang == l.Id, (Action)(() => p.DateLang = l.Id)))));
            Sub(T("시간대"), new[] { (T("시스템 설정 따름"), p.Zone == null, (Action)(() => p.ZoneId = "")) }.Concat(Zone.Sorted(p.UiLang).Select(z => (z.Label(p.UiLang), p.ZoneId == z.Id, (Action)(() => p.ZoneId = z.Id)))));
            Sub(T("앱 언어"), new[] { (T("시스템 설정 따름"), p.AppLang == "system", (Action)(() => p.AppLang = "system")) }.Concat(Lang.All.Select(l => (l.Native, p.AppLang == l.Id, (Action)(() => p.AppLang = l.Id)))));
            Add(T("하루 진행률"), () => p.Progress = !p.Progress, "Ctrl+Alt+P", p.Progress);
            Add(T("콜론 깜빡임"), () => p.BlinkColon = !p.BlinkColon, null, p.BlinkColon);
            Add(T("12시간제 (AM/PM)"), () => p.H12 = !p.H12, null, p.H12);
            Line();
            Sub(T("크기"), new[] { ("S", 24.0), ("M", 40.0), ("L", 64.0) }.Select(s => (s.Item1 + " · " + s.Item2, p.FontSize == s.Item2, (Action)(() => p.FontSize = s.Item2))));
            Add(T(IsFullscreen ? "전체화면 끝내기" : "전체화면 시계"), ToggleFullscreen, "Ctrl+Alt+F");
            Sub(T("테마"), Theme.All.Select(t => (t.Name, p.Theme == t, (Action)(() => p.ThemeName = t.Name))));
            Sub(T("네온"), new[] { ("끔", 0.0), ("약하게", .5), ("기본", 1), ("강하게", 1.5), ("최대", 2) }.Select(o => (T(o.Item1), Near(p.GlowStrength, o.Item2, .05), (Action)(() => p.GlowStrength = o.Item2))));
            Sub(T("꺼진 세그먼트"), new[] { ("숨김", 0.0), ("약하게", .5), ("기본", 1), ("진하게", 2), ("아주 진하게", 3) }.Select(o => (T(o.Item1), Near(p.GhostScale, o.Item2, .05), (Action)(() => p.GhostScale = o.Item2))));
            Sub(T("자간"), new[] { ("좁게", -.12), ("조금 좁게", -.06), ("기본", 0.0), ("조금 넓게", .1), ("넓게", .24) }.Select(o => (T(o.Item1), Near(p.LetterSpacing, o.Item2, .005), (Action)(() => p.LetterSpacing = o.Item2))));
            Sub(T("숫자 스타일"), new[] { (T("디지털"), p.Digital, (Action)(() => p.Digital = true)), ("Pretendard", !p.Digital, (Action)(() => p.Digital = false)) });
            Sub(T("불투명도"), new[] { .2, .4, .6, .84, .94, 1 }.Select(o => (Math.Round(o * 100) + "%", Near(p.Opacity, o, .02), (Action)(() => p.Opacity = o))));
            Line();
            Add(T("위치 고정 (클릭 통과)"), () => p.Locked = !p.Locked, "Ctrl+Alt+L", p.Locked);
            Add(T("우상단으로 이동"), clock == null ? (Action)(() => { }) : clock.ResetPosition);
            Line();
            Add(T("설정…"), () => OpenSettings(0));
            if (!fromTray) Add(T("시계 숨기기"), HideClock, "Ctrl+Alt+T");
            else { Add(T("Tock 정보"), () => OpenSettings(4)); Add(T("Tock 종료"), Quit); }
            return m;
        }
    }
}
