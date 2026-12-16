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
        readonly DispatcherTimer trayTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1) }, alarm = new DispatcherTimer { Interval = TimeSpan.FromSeconds(2) }, agendaTimer = new DispatcherTimer { Interval = TimeSpan.FromMinutes(5) };
        TimerSetupWindow setup;
        double alarmUntil;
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
                Prefs.I.Load(); TimerEngine.I.Load(); Agenda.I.Load();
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
            agendaTimer.Tick += (s, e) => Agenda.I.Prune();
            agendaTimer.Start();

            // 단축키와 메뉴 포커스를 받는 보이지 않는 창
            sink = new HwndSource(new HwndSourceParameters("TockSink") { Width = 0, Height = 0, WindowStyle = unchecked((int)0x80000000), ExtendedWindowStyle = 0x80 });
            sink.AddHook(Hook);
            int id = 1;
            foreach (var k in "TSLPFMGE") HotKeys.Register(sink.Handle, id++, k);

            clock = new ClockWindow(this);
            p.Changed += Refresh;
            var eng = TimerEngine.I;
            eng.Changed += () => { clock.EngineChanged(); UpdateTray(); };
            eng.Finished += TimerFinished; eng.PreAlerted += PreAlert; eng.Dismissed += StopAlarm;
            alarm.Tick += (s, e) => { if (Clk.Now() > alarmUntil || eng.Phase != Phase.Finished) alarm.Stop(); else Sounds.Play(p.TimerSound); };
            tray.BalloonTipClicked += (s, e) => ShowClock();
            SessionEnding += (s, e) => p.Save();
            ThreadPool.RegisterWaitForSingleObject(reopen, (o, t) => Dispatcher.BeginInvoke((Action)(() => OpenSettings(0))), null, -1, false);
            clock.Apply(); UpdateTray();
            if (args.Contains("--fullscreen")) ToggleFullscreen();
            if (args.Contains("--settings")) OpenSettings(0);
            if (args.Contains("--watchdog")) Watchdog.Start();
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
                case 6: p.Mode = Modes.All[((int)p.Mode + 1) % 3]; if (!IsFullscreen) ShowClock(); break;
                case 7: StartPause(); break;
                case 8: LapResetDismiss(); break;
            }
            return IntPtr.Zero;
        }

        // ---- 동작 ----

        public void ToggleClock()
        {
            if (IsFullscreen) { HideClock(); return; }
            if (clock.Stashed && p.ClockVisible && !Minimized) { clock.Unstash(); return; }   // 옆에 숨어 있으면 꺼냄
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
        /// 숨기거나 최소화한 시계를 다시 보이게
        public void ShowClock()
        {
            clock.Unstash();
            if (p.ClockVisible && !Minimized) return;
            Minimized = false; p.ClockVisible = true; Refresh();
        }

        /// 시계 아래 입력란에서 바로 적음. 잠근 시계에는 입력란이 없으므로 설정에서
        public void WriteAgenda()
        {
            if (p.Locked) { OpenSettings(4); return; }
            if (IsFullscreen) ToggleFullscreen();
            p.Mode = Mode.Clock; p.AgendaInput = true;
            ShowClock();
            clock.WriteAgenda();
        }

        // ---- 타이머·스톱워치 ----

        public void StartPause()
        {
            var eng = TimerEngine.I;
            if (p.Mode == Mode.Timer || p.Mode == Mode.Clock && eng.TimerActive) eng.StartPause();
            else if (p.Mode == Mode.Stopwatch || eng.SwActive) eng.SwStartPause();
        }
        public void LapResetDismiss()
        {
            var eng = TimerEngine.I;
            if (eng.Phase == Phase.Finished || p.Mode == Mode.Timer) eng.Reset();   // 끝난 알림은 어느 모드에서든 먼저 끔
            else if (p.Mode == Mode.Stopwatch) eng.SwLapReset();
        }
        public void ShowTimerSetup()
        {
            p.Mode = Mode.Timer;
            if (IsFullscreen) ToggleFullscreen();
            ShowClock();
            setup?.Close();
            setup = new TimerSetupWindow();
            setup.Closed += (s, e) => { if (setup == s) setup = null; };
            setup.ShowNear(clock);
        }

        void TimerFinished()
        {
            Sounds.Play(p.TimerSound);
            if (p.SoundRepeat && p.TimerSound != "none") { alarmUntil = Clk.Now() + 60; alarm.Stop(); alarm.Start(); }
            var t = L10n.Get("타이머가 끝났습니다.");
            var body = TimeFormat.Spoken((long)Math.Round(TimerEngine.I.Duration));
            Notify(L10n.Get("타이머 끝"), body + (t.StartsWith(":") ? "" : " ") + t);
            // 끝났다는 걸 볼 수 있게, 숨겨 두었으면 보이고 타이머 모드로
            if (p.Mode != Mode.Stopwatch) p.Mode = Mode.Timer;
            if (!IsFullscreen) ShowClock();
        }
        void PreAlert(int s)
        {
            if (p.TimerSound != "none") Sounds.Play("tick");
            Notify(L10n.Get("타이머"), TimeFormat.LeftSentence(s));
        }
        void StopAlarm() { alarm.Stop(); Sounds.Stop(); Native.Balloon(tray, "", ""); }
        void Notify(string title, string body) { if (p.TimerNotify) Native.Balloon(tray, title, body); }

        void Quit() { p.Save(); tray.Visible = false; tray.Dispose(); Shutdown(); }

        // ---- 트레이 ----

        void UpdateTray()
        {
            var t = new ClockTime(ClockTime.Now(p), p);
            var hm = t.Hour.Trim() + ":" + t.Minute;
            string top = t.Hour.Trim(), low = t.Minute, text = Minimized ? hm : "", tip = (p.H12 ? ClockTime.AmPmText(ClockTime.Now(p), p) + " " : "") + hm;
            // 타이머나 스톱워치가 돌면 아이콘에 두 단위(분:초, 시:분, 일:시)로 표시
            var eng = TimerEngine.I;
            var active = eng.TimerActive || eng.SwRunning;
            trayTimer.Interval = TimeSpan.FromMilliseconds(active ? 200 : 1000);
            if (active)
            {
                var left = eng.TimerActive ? eng.Remaining() : eng.Elapsed();
                var v = (long)(eng.TimerActive && left > 0 ? Math.Ceiling(left - .0005) : Math.Floor(Math.Abs(left)));
                tip = (left < 0 ? "-" : "") + TimeFormat.Text(v) + "  ·  " + tip;
                if (p.TrayRemaining)
                {
                    (top, low) = v >= 86400 ? (v / 86400 + "d", (v / 3600 % 24).ToString("00")) : v >= 3600 ? (v / 3600 + "h", (v / 60 % 60).ToString("00")) : ((v / 60).ToString("00"), (v % 60).ToString("00"));
                    text = top + low;
                }
            }
            tray.Text = "Tock  " + tip;
            if (text == trayText) return;
            trayText = text;
            var old = timeIcon; timeIcon = null;
            if (text != "") timeIcon = DrawTime(top, low);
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

        MenuItem Item(string title, Action a, string key = null, bool check = false, bool enabled = true)
        {
            var i = new MenuItem { Header = new TextBlock { Text = title }, InputGestureText = key ?? "", IsChecked = check, IsEnabled = enabled };
            i.Click += (s, e) => { e.Handled = true; Dispatcher.BeginInvoke(a); };
            return i;
        }
        ContextMenu NewMenu() => new ContextMenu { FontFamily = Glyphs.Family(p.UiLang), FontSize = 13 };

        /// 툴바의 모드 버튼 아래에 뜨는 메뉴
        public void ShowModeMenu(UIElement button)
        {
            Native.SetForegroundWindow(sink.Handle);
            var m = NewMenu();
            foreach (var md in Modes.All) { var v = md; m.Items.Add(Item(Modes.Label(v), () => p.Mode = v, v == Mode.Clock ? HotKeys.Label('M') : null, p.Mode == v)); }
            if (p.Mode == Mode.Timer) { m.Items.Add(new Separator()); m.Items.Add(Item(L10n.Get("타이머 설정…"), ShowTimerSetup)); }
            m.PlacementTarget = button; m.Placement = System.Windows.Controls.Primitives.PlacementMode.Bottom; m.VerticalOffset = 4;
            m.IsOpen = true;
        }

        public ContextMenu BuildMenu(bool fromTray)
        {
            string T(string k) => L10n.Get(k);
            string K(char k) => HotKeys.Label(k);
            var m = NewMenu();
            var eng = TimerEngine.I;
            void Sub(string title, IEnumerable<(string label, bool on, Action act)> opts)
            {
                var s = new MenuItem { Header = new TextBlock { Text = title } };
                foreach (var o in opts) s.Items.Add(Item(o.label, o.act, null, o.on));
                m.Items.Add(s);
            }
            void Add(string title, Action a, string key = null, bool check = false, bool enabled = true) => m.Items.Add(Item(title, a, key, check, enabled));
            void Line() => m.Items.Add(new Separator());
            bool Near(double a, double b, double e) => Math.Abs(a - b) < e;

            if (fromTray) { Add(T("시계 표시"), ToggleClock, K('T'), p.ClockVisible && !Minimized && !(clock?.Stashed ?? false)); Line(); }
            foreach (var md in Modes.All) { var v = md; Add(Modes.Label(v), () => p.Mode = v, null, p.Mode == v); }
            Line();
            if (p.Mode == Mode.Timer)
            {
                if (eng.Phase == Phase.Finished) Add(T("알림 끄기"), eng.Reset, K('E'));
                else
                {
                    Add(T(eng.Phase == Phase.Running ? "일시 정지" : eng.Phase == Phase.Paused ? "계속" : "시작"), eng.StartPause, K('G'));
                    Add(T("초기화"), eng.Reset, K('E'), false, eng.Phase != Phase.Idle);
                }
                if (eng.Phase != Phase.Idle) Add(T("1분 더"), eng.AddMinute);
                Add(T("타이머 설정…"), ShowTimerSetup);
                Sub(T("프리셋"), p.Presets.Select(v => (TimeFormat.Spoken(v), false, (Action)(() => eng.SetDuration(v, true)))));
                Line();
            }
            else if (p.Mode == Mode.Stopwatch)
            {
                Add(T(eng.SwRunning ? "일시 정지" : eng.SwActive ? "계속" : "시작"), eng.SwStartPause, K('G'));
                Add(eng.SwRunning ? "LAP" : T("초기화"), eng.SwLapReset, K('E'), false, eng.SwActive);
                Add(T("모든 LAP 복사"), () => LapsView.Copy(eng.LapsText()), null, false, eng.Laps.Count > 0);
                Add(T("LAP 목록 표시"), () => p.LapsVisible = !p.LapsVisible, null, p.LapsVisible);
                Line();
            }
            else if (eng.TimerActive)   // 시계 모드에서도 돌아가는 타이머는 바로 멈추거나 끌 수 있게
            {
                Add(T("타이머") + " — " + T(eng.Phase == Phase.Finished ? "알림 끄기" : "초기화"), eng.Reset);
                Line();
            }
            Add(T("초 표시"), () => p.Seconds = !p.Seconds, K('S'), p.Seconds);
            Add(T("밀리초 표시"), () => { p.Millis = !p.Millis; if (p.Millis) p.Seconds = true; }, null, p.Millis);
            Add(T("날짜 표시"), () => p.ShowDate = !p.ShowDate, null, p.ShowDate);
            Sub(T("날짜 형식"), ClockTime.Styles.Select(s => (ClockTime.StyleLabel(s.id) + "  —  " + ClockTime.FormatDate(ClockTime.Now(p), s.id, p.DateAppLang, p.ShowWeekday, false), p.DateStyle == s.id, (Action)(() => p.DateStyle = s.id))));
            Sub(T("날짜 언어"), new[] { (T("앱 언어와 같게"), p.DateLang == "app", (Action)(() => p.DateLang = "app")) }.Concat(Lang.All.Select(l => (l.Native, p.DateLang == l.Id, (Action)(() => p.DateLang = l.Id)))));
            Sub(T("시간대"), new[] { (T("시스템 설정 따름"), p.Zone == null, (Action)(() => p.ZoneId = "")) }.Concat(Zone.Sorted(p.UiLang).Select(z => (z.Label(p.UiLang), p.ZoneId == z.Id, (Action)(() => p.ZoneId = z.Id)))));
            Sub(T("앱 언어"), new[] { (T("시스템 설정 따름"), p.AppLang == "system", (Action)(() => p.AppLang = "system")) }.Concat(Lang.All.Select(l => (l.Native, p.AppLang == l.Id, (Action)(() => p.AppLang = l.Id)))));
            Add(T("다음 일정"), () => p.ShowAgenda = !p.ShowAgenda, null, p.ShowAgenda);
            Add(T("시계 아래 일정 입력란"), () => p.AgendaInput = !p.AgendaInput, null, p.AgendaInput);
            Add(T("일정 적기…"), WriteAgenda);
            Add(T("하루 진행률"), () => p.Progress = !p.Progress, K('P'), p.Progress);
            Add(T("콜론 깜빡임"), () => p.BlinkColon = !p.BlinkColon, null, p.BlinkColon);
            Add(T("12시간제 (AM/PM)"), () => p.H12 = !p.H12, null, p.H12);
            Line();
            Sub(T("크기"), new[] { ("S", 24.0), ("M", 40.0), ("L", 64.0) }.Select(s => (s.Item1 + " · " + s.Item2, p.FontSize == s.Item2, (Action)(() => p.FontSize = s.Item2))));
            Add(T(IsFullscreen ? "전체화면 끝내기" : "전체화면 시계"), ToggleFullscreen, K('F'));
            Sub(T("테마"), Theme.All.Select(t => (t.Name, p.Theme == t, (Action)(() => p.ThemeName = t.Name))));
            Sub(T("네온"), new[] { ("끔", 0.0), ("약하게", .5), ("기본", 1), ("강하게", 1.5), ("최대", 2) }.Select(o => (T(o.Item1), Near(p.GlowStrength, o.Item2, .05), (Action)(() => p.GlowStrength = o.Item2))));
            Sub(T("꺼진 세그먼트"), new[] { ("숨김", 0.0), ("약하게", .25), ("기본", .5), ("진하게", 1), ("아주 진하게", 2) }.Select(o => (T(o.Item1), Near(p.GhostScale, o.Item2, .05), (Action)(() => p.GhostScale = o.Item2))));
            Sub(T("자간"), new[] { ("좁게", -.2), ("조금 좁게", -.15), ("기본", -.1), ("조금 넓게", 0.0), ("넓게", .14) }.Select(o => (T(o.Item1), Near(p.LetterSpacing, o.Item2, .005), (Action)(() => p.LetterSpacing = o.Item2))));
            Sub(T("숫자 스타일"), new[] { (T("디지털"), p.Digital, (Action)(() => p.Digital = true)), ("Pretendard", !p.Digital, (Action)(() => p.Digital = false)) });
            Sub(T("불투명도"), new[] { .2, .4, .6, .84, .94, 1 }.Select(o => (Math.Round(o * 100) + "%", Near(p.Opacity, o, .02), (Action)(() => p.Opacity = o))));
            Line();
            Add(T("위치 고정 (클릭 통과)"), () => p.Locked = !p.Locked, K('L'), p.Locked);
            Add(T("우상단으로 이동"), clock == null ? (Action)(() => { }) : clock.ResetPosition);
            Line();
            Add(T("설정…"), () => OpenSettings(0));
            if (!fromTray) Add(T("시계 숨기기"), HideClock, K('T'));
            else { Add(T("Tock 정보"), () => OpenSettings(6)); }
            Add(T("Tock 종료"), Quit);   // 트레이 아이콘이 가려져도 종료할 수 있게 우클릭 메뉴에도
            return m;
        }
    }
}
