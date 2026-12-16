using System;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Shapes;
using System.Windows.Threading;

namespace Tock
{
    /// 시계 위아래에 뜨는 작은 창의 공통 설정
    class FloatingWindow : Window
    {
        public FloatingWindow()
        {
            WindowStyle = WindowStyle.None; AllowsTransparency = true; Background = Brushes.Transparent;
            ResizeMode = ResizeMode.NoResize; ShowInTaskbar = false; ShowActivated = false; Topmost = true; Focusable = false;
            WindowStartupLocation = WindowStartupLocation.Manual; Title = "Tock";
            SourceInitialized += (s, e) => this.MakeFloating(false);
        }
    }

    static class Parts
    {
        public const double RowHeight = 30;

        static Border Round(double w, double h, double r, UIElement child, Action click, string tip)
        {
            var b = new Border { Width = w, Height = h, CornerRadius = new CornerRadius(r), Background = Brushes.Transparent, Child = child, ToolTip = tip, Cursor = Cursors.Arrow };
            b.MouseLeftButtonUp += (s, e) => { e.Handled = true; click(); };
            b.MouseLeftButtonDown += (s, e) => e.Handled = true;
            return b;
        }

        /// 신호등 캡슐: 빨강 숨기기 · 노랑 트레이로 최소화 · 초록 전체화면
        public static FrameworkElement Capsule(Theme th, Action red, Action yellow, Action green)
        {
            var row = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
            var marks = new System.Collections.Generic.List<UIElement>();
            void Light(uint c, string icon, Action a, string tip)
            {
                var g = new Grid();
                g.Children.Add(new Ellipse { Fill = U.Hex(c).Brush(), Stroke = U.Hex(0, .15).Brush(), StrokeThickness = .5 });
                var m = Icons.View(icon, 8, U.Hex(0, .55).Brush());
                m.HorizontalAlignment = HorizontalAlignment.Center; m.VerticalAlignment = VerticalAlignment.Center; m.Visibility = Visibility.Hidden;
                marks.Add(m); g.Children.Add(m);
                var b = Round(12, 12, 6, g, a, tip);
                if (row.Children.Count > 0) b.Margin = new Thickness(8, 0, 0, 0);
                row.Children.Add(b);
            }
            Light(0xFF5F57, "xmark", red, L10n.Get("시계 숨기기"));
            Light(0xFEBC2E, "minus", yellow, L10n.Get("트레이로 최소화"));
            Light(0x28C840, "plus", green, L10n.Get("전체화면 시계"));
            var box = new Border
            {
                Height = RowHeight, CornerRadius = new CornerRadius(RowHeight / 2), Padding = new Thickness(12, 0, 12, 0), BorderThickness = new Thickness(1), Child = row,
                Background = (th.IsLight ? Colors.White : U.Hex(0x0B0B0C)).Brush(), BorderBrush = (th.IsLight ? U.Hex(0, .1) : U.Hex(0xFFFFFF, .12)).Brush(),
            };
            box.MouseEnter += (s, e) => marks.ForEach(m => m.Visibility = Visibility.Visible);
            box.MouseLeave += (s, e) => marks.ForEach(m => m.Visibility = Visibility.Hidden);
            return box;
        }

        public static FrameworkElement Toolbar(Prefs p, double clockFont, Action settings, Action hide, Action<UIElement> modeMenu, Action setup)
        {
            var th = p.Theme;
            var fg = (th.IsLight ? U.Hex(0x1D1D1F) : U.Hex(0xF5F5F7)).Brush();
            var row = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
            void Btn(string icon, bool on, string tip, Action a, double size = 16)
            {
                var i = Icons.View(icon, size, fg);
                i.HorizontalAlignment = HorizontalAlignment.Center; i.VerticalAlignment = VerticalAlignment.Center;
                var b = Round(26, 24, 6, i, a, tip);
                Brush rest = on ? (th.IsLight ? U.Hex(0, .12) : U.Hex(0xFFFFFF, .16)).Brush() : Brushes.Transparent, over = (th.IsLight ? U.Hex(0, .08) : U.Hex(0xFFFFFF, .10)).Brush();
                b.Background = rest;
                if (!on) { b.MouseEnter += (s, e) => b.Background = over; b.MouseLeave += (s, e) => b.Background = rest; }
                if (row.Children.Count > 0) b.Margin = new Thickness(4, 0, 0, 0);
                row.Children.Add(b);
            }
            string Tip(string key, char k) => L10n.Get(key) + " (" + HotKeys.Label(k) + ")";
            // 모드: 아이콘 + 펼침 표시 → 모드 메뉴
            var pair = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center };
            pair.Children.Add(Icons.View(Modes.Icon(p.Mode), 15, fg));
            var down = Icons.View("chevron_down", 7, fg); down.Opacity = .6; down.Margin = new Thickness(2, 0, 0, 0);
            pair.Children.Add(down);
            Border mode = null;
            mode = Round(34, 24, 6, pair, () => modeMenu(mode), Tip("모드", 'M'));
            Brush lit = (th.IsLight ? U.Hex(0, .08) : U.Hex(0xFFFFFF, .10)).Brush();
            mode.MouseEnter += (s, e) => mode.Background = lit; mode.MouseLeave += (s, e) => mode.Background = Brushes.Transparent;
            row.Children.Add(mode);
            row.Children.Add(new Border { Width = 1, Height = 16, Background = fg, Opacity = .18, Margin = new Thickness(4, 0, 1, 0), VerticalAlignment = VerticalAlignment.Center });
            var eng = TimerEngine.I;
            if (p.Mode == Mode.Clock) Btn(p.Seconds ? "stopwatch_fill" : "stopwatch", p.Seconds, Tip("초 표시", 'S'), () => p.Seconds = !p.Seconds);
            else if (p.Mode == Mode.Timer)
            {
                var on = eng.Phase == Phase.Running;
                if (eng.Phase == Phase.Idle) Btn("slider_horizontal_3", false, L10n.Get("타이머 설정…"), setup);
                Btn(on ? "pause_fill" : "play_fill", false, Tip(on ? "일시 정지" : eng.Phase == Phase.Paused ? "계속" : eng.Phase == Phase.Finished ? "알림 끄기" : "시작", 'G'), eng.StartPause, 14);
                Btn("arrow_counterclockwise", false, Tip("초기화", 'E'), eng.Reset, 14);
            }
            else
            {
                Btn(eng.SwRunning ? "pause_fill" : "play_fill", false, Tip(eng.SwRunning ? "일시 정지" : eng.SwActive ? "계속" : "시작", 'G'), eng.SwStartPause, 14);
                Btn(eng.SwRunning ? "flag_fill" : "arrow_counterclockwise", false, Tip(eng.SwRunning ? "LAP" : "초기화", 'E'), eng.SwLapReset, 14);
            }
            Btn(p.Locked ? "lock_fill" : "lock", p.Locked, Tip("위치 고정 (클릭 통과)", 'L'), () => p.Locked = !p.Locked);
            Btn("gear_alt", false, L10n.Get("설정"), settings);
            Btn("xmark", false, Tip("시계 숨기기", 'T'), hide, 13);
            return new Border
            {
                Height = RowHeight, CornerRadius = new CornerRadius(ClockLayout.RadiusFor(p, clockFont, RowHeight)), Padding = new Thickness(5, 0, 5, 0), BorderThickness = new Thickness(1), Child = row,
                Background = th.Bg.Alpha(.96).Brush(), BorderBrush = th.Stroke.Alpha(Math.Max(th.StrokeOpacity, .1)).Brush(),
            };
        }
    }

    sealed class ClockWindow : FloatingWindow
    {
        readonly App app;
        readonly Prefs p = Prefs.I;
        readonly ClockView view = new ClockView();
        readonly FloatingWindow island = new FloatingWindow(), toolbar = new FloatingWindow(), laps = new FloatingWindow();
        readonly LapsView lapsView = new LapsView();
        readonly AgendaInput input = new AgendaInput();
        readonly LockBadge badge;
        readonly StashTab tab = new StashTab();
        readonly DispatcherTimer tick = new DispatcherTimer(DispatcherPriority.Render), hideTool = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(600) }, checkTool = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(300) };
        bool active, placed, dismissed;
        double shownFont = 40;
        string lapsKey;

        // 드래그·크기 조절 상태 (모두 물리 픽셀)
        Native.POINT startMouse;
        Native.RECT startFrame;
        bool pressed, dragged;
        int edgeX, edgeY;   // -1 왼/위, 1 오른/아래
        double startFont;
        (bool right, bool bottom)? anchor;

        public ClockWindow(App app)
        {
            this.app = app;
            Content = view;
            tick.Tick += (s, e) => Draw();
            hideTool.Tick += (s, e) => { hideTool.Stop(); toolbar.Hide(); };
            checkTool.Tick += (s, e) => CheckHover();
            toolbar.IsVisibleChanged += (s, e) => checkTool.IsEnabled = toolbar.IsVisible;
            view.MouseEnter += (s, e) => Hover(true);
            view.MouseLeave += (s, e) => { Hover(false); if (!pressed) Cursor = Cursors.Arrow; };
            toolbar.MouseEnter += (s, e) => Hover(true);
            toolbar.MouseLeave += (s, e) => Hover(false);
            laps.Content = lapsView;
            laps.MouseEnter += (s, e) => Hover(true);
            laps.MouseLeave += (s, e) => Hover(false);
            laps.MouseRightButtonUp += (s, e) => app.ShowMenu(false);
            badge = new LockBadge(() => p.Locked = false);
            tab.Release += () => Unstash();
            tab.Moved += MoveTab;
            slide.Tick += (s, e) => SlideStep();
            input.MouseEnter += (s, e) => Hover(true);
            input.MouseLeave += (s, e) => Hover(false);
            input.MouseRightButtonUp += (s, e) => app.ShowMenu(false);
            input.Resized += () => Dispatcher.BeginInvoke((Action)PlaceRow);
            Agenda.I.Changed += () => { if (IsVisible) { Draw(); PlaceRow(); } };
            DpiChanged += (s, e) => Dispatcher.BeginInvoke((Action)(() => { if (!pressed) Draw(true); }));
            LocationChanged += (s, e) => PlaceRow();
        }

        // ---- 표시 ----

        public void Apply()
        {
            var show = p.ClockVisible && !app.Minimized && !app.IsFullscreen;
            this.MakeFloating(p.Locked); laps.MakeFloating(p.Locked);
            foreach (var w in new Window[] { this, island, toolbar, laps, input, badge, tab }) w.ExcludeFromCapture(p.HideInShare);
            if (p.Locked) active = false;
            if (!show)
            {
                FinishSlide();
                if (!app.IsFullscreen) stash = 0;   // 숨기거나 최소화했다가 다시 켜면 시계가 바로 나오게
                Conceal(); PlaceTab();
                return;
            }
            if (Stashed && !sliding) { Conceal(); PlaceTab(); return; }
            island.Content = Parts.Capsule(p.Theme, app.HideClock, app.Minimize, app.ToggleFullscreen);
            lapsKey = null;
            if (!IsVisible) Show();
            Draw(true);
            BuildToolbar();   // 모서리를 방금 정한 시계 크기에 맞춤
            UpdateRow();
        }

        void Conceal()
        {
            active = false; tick.Stop(); Native.WatchPresses(null);
            island.Hide(); toolbar.Hide(); laps.Hide(); input.Hide(); badge.Hide(); Hide();
        }

        // ---- 옆으로 던져 숨기기 ----

        readonly FlickMeter flick = new FlickMeter();
        readonly System.Diagnostics.Stopwatch clockwork = System.Diagnostics.Stopwatch.StartNew();
        readonly DispatcherTimer slide = new DispatcherTimer(DispatcherPriority.Render) { Interval = TimeSpan.FromMilliseconds(10) };
        int stash;                    // 숨어 있는 쪽. 숨은 동안 시계 창은 닫혀 있고, 창 위치는 다시 나올 자리
        bool sliding;                 // 숨거나 나오는 중
        double slideStart; int slideFrom, slideTo; Native.RECT home;
        int? tabStart;
        public bool Stashed => stash != 0;
        /// 시계가 제자리에 보이는지. 아래위에 붙는 창들은 이때만 보임
        bool Shown => IsVisible && stash == 0 && !sliding;
        double Seconds => clockwork.Elapsed.TotalSeconds;

        void StashTo(int side, double vy)
        {
            var a = Native.WorkArea(this.Handle()); var f = this.Frame(); var m = (int)(16 * this.Dpi());
            home = f;
            home.L = side > 0 ? Math.Max(a.R - m - f.W, a.L) : a.L + m; home.R = home.L + f.W;
            home.T = Math.Max(a.T + m, Math.Min(f.T + (int)(vy * .1), a.B - m - f.H)); home.B = home.T + f.H;
            stash = side; active = false;
            hideTool.Stop(); toolbar.Hide(); UpdateRow();
            p.Position = (home.L, home.T);   // 다시 켜면 보이는 자리에서 시작
            Slide(f.L, side > 0 ? a.R : a.L - f.W);
        }

        public void Unstash(bool animated = true)
        {
            if (stash == 0) { if (!animated) FinishSlide(); return; }
            FinishSlide();
            var side = stash; stash = 0;
            PlaceTab();
            if (!p.ClockVisible || app.Minimized || app.IsFullscreen) return;
            Draw(true);   // 숨은 동안 크기가 바뀌었으면 화면 안에 맞춤
            home = this.Frame();
            if (animated)
            {
                Opacity = 0; sliding = true;
                var from = home.L + side * (int)(home.W * .6 + 16 * this.Dpi());
                this.MoveTo(from, home.T);
                Apply();
                Slide(from, home.L);
            }
            else Apply();
        }

        void Slide(int from, int to)
        {
            sliding = true; slideFrom = from; slideTo = to; slideStart = Seconds;
            if (!SystemParameters.ClientAreaAnimation) { FinishSlide(); return; }
            slide.Start(); SlideStep();
        }
        void SlideStep()
        {
            var k = Math.Min(1, (Seconds - slideStart) / .22);
            if (k >= 1) { FinishSlide(); return; }
            var e = 1 - Math.Pow(1 - k, 3);
            Opacity = stash != 0 ? 1 - e : e;
            this.MoveTo((int)Math.Round(slideFrom + (slideTo - slideFrom) * e), home.T);
        }
        /// 움직이는 중이면 바로 끝 상태로
        void FinishSlide()
        {
            if (!sliding) return;
            slide.Stop(); sliding = false;
            if (stash != 0) Conceal();
            this.MoveTo(home.L, home.T); Opacity = 1;
            PlaceTab();
            if (stash == 0) { Draw(true); UpdateRow(); SavePosition(); }
        }

        void PlaceTab()
        {
            if (stash == 0 || sliding || !p.ClockVisible || app.Minimized || app.IsFullscreen) { tab.Hide(); return; }
            var d = this.Dpi(); var f = this.Frame(); var a = Native.WorkArea(this.Handle());
            int w = (int)Math.Ceiling(StashTab.TabWidth * d), h = (int)U.Clamp(f.H * .8, 44 * d, 84 * d);
            tab.Update(stash);
            if (!tab.IsVisible) tab.Show();
            tab.RaiseTopmost();
            tab.SetFrame(stash > 0 ? a.R - w : a.L, Math.Max(a.T, Math.Min((f.T + f.B - h) / 2, a.B - h)), w, h);
        }
        void MoveTab(int dy, bool done)
        {
            if (stash == 0) return;
            var f = this.Frame(); var a = Native.WorkArea(this.Handle()); var m = (int)(16 * this.Dpi());
            var y0 = tabStart ?? f.T; tabStart = done ? (int?)null : y0;
            this.MoveTo(f.L, Math.Max(a.T + m, Math.Min(y0 + dy, a.B - m - f.H)));
            if (done) SavePosition();
            PlaceTab();
        }

        void BuildToolbar() => toolbar.Content = Parts.Toolbar(p, shownFont, () => app.OpenSettings(0), app.HideClock, app.ShowModeMenu, app.ShowTimerSetup);

        /// 타이머·스톱워치 상태가 바뀜
        public void EngineChanged()
        {
            if (!IsVisible) return;
            BuildToolbar();
            Draw(); PlaceRow();
        }

        /// 시계를 그리고, 다음에 바뀔 때까지만 기다림
        void Draw(bool force = false)
        {
            var now = ClockTime.Now(p);
            var t = new ClockTime(now, p);
            var font = Math.Min(p.FontSize, MaxFont(t));
            var layout = new ClockLayout(p, t, font);
            shownFont = font;
            view.Active = active; view.BackgroundOpacity = p.Opacity;
            view.Update(p, t, layout);
            Resize(layout);
            tick.Interval = NextTick(p, now);
            if (!tick.IsEnabled) tick.Start();
        }

        public static TimeSpan NextTick(Prefs p, DateTime now)
        {
            var eng = TimerEngine.I;
            var fast = TimeSpan.FromMilliseconds(33);
            // 남은 시간·잰 시간의 초가 바뀌는 순간은 벽시계와 어긋나므로 따로 계산
            TimeSpan Until(double v, bool down) { var f = v - Math.Floor(v); return TimeSpan.FromMilliseconds(Math.Max(5, (down ? f : 1 - f) * 1000 + 2)); }
            TimeSpan Blink() { var f = Clk.Now() % .5; return TimeSpan.FromMilliseconds((.5 - f) * 1000 + 2); }
            TimeSpan timer = eng.Phase == Phase.Running || eng.Phase == Phase.Finished ? Until(eng.Remaining(), true) : TimeSpan.FromSeconds(1),
                watch = eng.SwRunning ? Until(eng.Elapsed(), false) : TimeSpan.FromSeconds(1);
            if (p.Mode == Mode.Timer)
                return eng.Phase == Phase.Paused || eng.Phase == Phase.Finished ? Blink() : eng.Phase == Phase.Running && p.TimerMillis ? fast : timer;
            if (p.Mode == Mode.Stopwatch)
                return eng.SwRunning ? p.StopwatchCentis ? fast : watch : Blink();
            if (p.Seconds && p.Millis) return fast;
            var clock = NextClock(p, now);
            if (eng.TimerActive && timer < clock) return timer;
            if (!eng.TimerActive && eng.SwActive && watch < clock) return watch;
            // 일정의 남은 초
            return p.AgendaSeconds && clock.TotalSeconds > 1.01 && Agenda.I.Lines(Clk.Now()).Count > 0 ? TimeSpan.FromMilliseconds(1002 - now.Millisecond) : clock;
        }

        static TimeSpan NextClock(Prefs p, DateTime now)
        {
            var ms = now.Millisecond;
            if (p.BlinkColon) return TimeSpan.FromMilliseconds(ms < 500 ? 502 - ms : 1002 - ms);
            return TimeSpan.FromMilliseconds(1002 - ms + (p.Seconds ? 0 : (59 - now.Second) * 1000));
        }

        double MaxFont(ClockTime t)
        {
            var a = Native.WorkArea(this.Handle());
            var d = this.Dpi();
            var probe = new ClockLayout(p, t, 100);
            return Math.Max(16, Math.Floor(100 * Math.Min(a.W / d / probe.Width, a.H / d / probe.Height)));
        }

        void Resize(ClockLayout l)
        {
            var d = this.Dpi();
            int w = (int)Math.Ceiling(l.Width * d), h = (int)Math.Ceiling(l.Height * d);
            var f = this.Frame();
            if (!placed)
            {
                placed = true;
                var a = Native.WorkArea(this.Handle());
                var m = (int)(16 * d);
                var pos = p.Position ?? (a.R - m - w, a.T + m);
                if (!OnAnyScreen(pos.x, pos.y, w, h)) pos = (a.R - m - w, a.T + m);
                this.SetFrame(pos.x, pos.y, w, h);
                return;
            }
            if (f.W == w && f.H == h) return;
            var area = Native.WorkArea(this.Handle());
            var keepRight = anchor?.right ?? (f.L + f.R) / 2 > (area.L + area.R) / 2;
            var keepBottom = anchor?.bottom ?? false;
            int x = keepRight ? f.R - w : f.L, y = keepBottom ? f.B - h : f.T;
            x = Math.Max(area.L, Math.Min(x, area.R - w)); y = Math.Max(area.T, Math.Min(y, area.B - h));
            this.SetFrame(x, y, w, h);
            PlaceRow();
        }

        static bool OnAnyScreen(int x, int y, int w, int h)
        {
            foreach (var s in System.Windows.Forms.Screen.AllScreens)
                if (s.WorkingArea.IntersectsWith(new System.Drawing.Rectangle(x + w / 4, y + h / 4, Math.Max(1, w / 2), Math.Max(1, h / 2)))) return true;
            return false;
        }

        public void ResetPosition()
        {
            Unstash(false);
            var a = System.Windows.Forms.Screen.PrimaryScreen.WorkingArea;
            var f = this.Frame(); var m = (int)(16 * this.Dpi());
            this.MoveTo(a.Right - m - f.W, a.Top + m);
            SavePosition();
        }
        void SavePosition() { var f = this.Frame(); p.Position = (f.L, f.T); }

        // ---- 캡슐·툴바 줄 ----

        void SetActive(bool v)
        {
            if (active == v) return;
            active = v;
            Draw(true); UpdateRow();
        }

        void UpdateRow()
        {
            if (active && Shown && !p.Locked)
            {
                if (!island.IsVisible) island.Show();
                island.RaiseTopmost();
                Native.WatchPresses(PressedAt);
            }
            else { island.Hide(); Native.WatchPresses(null); }
            if (p.Locked) toolbar.Hide();
            PlaceRow();
        }

        void Hover(bool on)
        {
            hideTool.Stop();
            if (!on) { hideTool.Start(); return; }
            if (p.Locked || !Shown) return;
            if (!toolbar.IsVisible) toolbar.Show();
            toolbar.RaiseTopmost();
            PlaceRow();
        }

        /// 메뉴가 닫힐 때 늦은 MouseEnter 만 오고 MouseLeave 는 안 오는 일이 있어, 툴바가 보이는 동안 실제 마우스 위치도 확인
        void CheckHover()
        {
            if (hideTool.IsEnabled || pressed || Mouse.Captured != null) return;
            var c = Native.Cursor();
            foreach (var w in new Window[] { this, toolbar, laps, input }) if (w.IsVisible && w.Frame().Has(c)) return;
            hideTool.Start();
        }

        /// 시계 바로 위(공간이 없으면 아래) 한 줄: 왼쪽 캡슐, 오른쪽 툴바
        void PlaceRow()
        {
            if (!(island.Content is FrameworkElement ic) || !(toolbar.Content is FrameworkElement tc)) return;
            var inf = new Size(double.PositiveInfinity, double.PositiveInfinity);
            ic.Measure(inf); tc.Measure(inf);
            var d = this.Dpi();
            int Px(double v) => (int)Math.Ceiling(v * d);
            PlaceLaps(); PlaceInput(); PlaceBadge();
            int iw = Px(ic.DesiredSize.Width), tw = Px(tc.DesiredSize.Width), h = Px(Parts.RowHeight), gap = Px(4), sp = Px(6);
            var f = this.Frame(); var a = Native.WorkArea(this.Handle());
            var y = f.T - gap - h;
            if (y < a.T)
            {
                // 아래에 LAP 목록이나 일정 입력란이 붙어 있으면 덮지 않고 그 밑으로
                var bottom = f.B;
                foreach (var w in new Window[] { laps, input }) if (w.IsVisible && w.Frame().T >= f.B) bottom = w.Frame().B;
                y = Math.Min(bottom + gap, a.B - gap - h);
            }
            var ix = Math.Max(Math.Min(f.L, a.R - gap - iw - sp - tw), a.L + gap);
            var tx = Math.Max(Math.Min(f.R, a.R - gap) - tw, ix + iw + sp);
            if (island.IsVisible) island.SetFrame(ix, y, iw, h);
            if (toolbar.IsVisible) toolbar.SetFrame(tx, y, tw, h);
        }

        /// LAP 목록: 시계 바로 아래, 자리가 없으면 위(툴바 위). 둘 다 모자라면 넓은 쪽에 들어가는 줄만 보이고 나머지는 스크롤
        void PlaceLaps()
        {
            var eng = TimerEngine.I;
            if (p.Mode != Mode.Stopwatch || !p.LapsVisible || eng.Laps.Count == 0 || !Shown) { laps.Hide(); lapsKey = null; return; }
            var d = this.Dpi(); int gap = (int)Math.Ceiling(4 * d), row = (int)Math.Ceiling(Parts.RowHeight * d);
            var f = this.Frame(); var a = Native.WorkArea(this.Handle());
            int roomBelow = a.B - f.B - gap, aboveY = f.T - gap * 2 - row, roomAbove = aboveY - a.T;
            if (f.T - gap - row < a.T) { roomBelow -= row + gap * 2; roomAbove = 0; }   // 툴바도 아래에 놓이므로 그 자리를 남김

            var list = eng.LapSplits(); var width = f.W / d;
            var m = new LapsMetrics(p, list, shownFont, width);
            int H() => (int)Math.Ceiling(m.Height * d);
            var below = H() <= roomBelow || H() > roomAbove && roomBelow >= roomAbove;
            var room = below ? roomBelow : roomAbove;
            if (H() > room)
            {
                m = new LapsMetrics(p, list, shownFont, width, Math.Max(0, room - 1) / d);
                if (H() > room) { laps.Hide(); lapsKey = null; return; }   // 한 줄도 안 들어가면 숨김
            }
            var key = string.Join("|", m.Count, list[0].Total, m.Width, m.Height, m.Rows, shownFont);
            if (key != lapsKey) { lapsKey = key; lapsView.Update(list, m); }
            if (!laps.IsVisible) { laps.Show(); laps.RaiseTopmost(); }
            laps.SetFrame(f.L, below ? f.B + gap : aboveY - H(), f.W, H());
        }

        /// 일정 입력란: 시계 바로 아래, 자리가 없으면 위(툴바 위). 펼친 목록은 남은 자리에 맞춰 줄이고(안에서 스크롤) 입력 줄은 항상 다 보이게
        void PlaceInput()
        {
            if (p.Mode != Mode.Clock || !p.AgendaInput || p.Locked || !Shown) { input.Hide(); return; }
            var d = this.Dpi(); int gap = (int)Math.Ceiling(4 * d), row = (int)Math.Ceiling(Parts.RowHeight * d);
            var f = this.Frame(); var a = Native.WorkArea(this.Handle());
            var w = Math.Min(input.Opened ? Math.Max(f.W, (int)Math.Ceiling(input.WidthOpen * d)) : f.W, a.W);
            input.Update(w / d, shownFont);
            int top = (int)Math.Ceiling(input.BaseHeight * d), list = (int)Math.Ceiling(input.ListHeight * d);
            var above = f.T - gap - row >= a.T;
            int roomBelow = a.B - f.B - gap - (above ? 0 : row + gap * 2), aboveY = f.T - gap * 2 - row, roomAbove = above ? aboveY - a.T : 0;
            var below = top + list <= roomBelow || roomAbove < top || input.Opened && top + list > roomAbove && roomBelow >= roomAbove;
            if (input.Opened) list = Math.Min(list, Math.Max((below ? roomBelow : roomAbove) - top, (int)Math.Ceiling(input.SmallestList * d)));
            var h = top + list;
            var x = f.L + w > a.R ? Math.Max(f.R - w, a.L) : f.L;   // 오른쪽에 붙은 시계는 오른쪽 끝을 맞춤
            var y = Math.Max(a.T, Math.Min(below ? f.B + gap : aboveY - h, a.B - h));
            input.Shape(h / d, shownFont);
            if (!input.IsVisible) { input.Show(); input.RaiseTopmost(); }
            input.SetFrame(x, y, w, h);
        }

        /// 잠근 시계의 오른쪽 위 자물쇠
        void PlaceBadge()
        {
            if (!p.Locked || !Shown) { badge.Hide(); return; }
            var d = this.Dpi(); var f = this.Frame();
            var side = (int)Math.Ceiling(badge.Update(p, shownFont, f.H / d) * d);
            if (!badge.IsVisible) badge.Show();
            badge.RaiseTopmost();
            badge.SetFrame(f.R - side, f.T, side, side);
        }

        /// 메뉴의 "일정 적기…"
        public void WriteAgenda() { Unstash(false); PlaceRow(); if (input.IsVisible) input.TakeKeyboard(); }

        /// 시계 밖을 클릭하면 캡슐을 닫음
        void PressedAt(Native.POINT c)
        {
            foreach (var w in new Window[] { this, island, toolbar, laps, input }) if (w.IsVisible && w.Frame().Has(c)) return;
            SetActive(false);
        }

        // ---- 마우스 ----

        (int x, int y) EdgeAt(Point q)
        {
            const double band = 9;
            double w = ActualWidth, h = ActualHeight, corner = Math.Min(22, Math.Min(w, h) / 3);
            bool l = q.X < band, r = q.X > w - band, t = q.Y < band, b = q.Y > h - band;
            bool nl = q.X < corner, nr = q.X > w - corner, nt = q.Y < corner, nb = q.Y > h - corner;
            if ((l || t) && nl && nt) return (-1, -1);
            if ((r || t) && nr && nt) return (1, -1);
            if ((l || b) && nl && nb) return (-1, 1);
            if ((r || b) && nr && nb) return (1, 1);
            return (l ? -1 : r ? 1 : 0, t ? -1 : b ? 1 : 0);
        }

        protected override void OnMouseLeftButtonDown(MouseButtonEventArgs e)
        {
            var eng = TimerEngine.I;
            if (e.ClickCount >= 2 && dismissed) return;   // 끈 클릭에 이어진 클릭으로 다시 시작하지 않게
            dismissed = false;
            if (e.ClickCount == 2)
            {
                if (p.Mode == Mode.Clock) p.Seconds = !p.Seconds; else if (p.Mode == Mode.Timer) eng.StartPause(); else eng.SwStartPause();
                return;
            }
            if (eng.Phase == Phase.Finished && p.Mode != Mode.Stopwatch) { dismissed = true; eng.Reset(); return; }   // 끝난 타이머: 클릭으로 끄기
            (edgeX, edgeY) = EdgeAt(e.GetPosition(this));
            startMouse = Native.Cursor(); startFrame = this.Frame(); startFont = shownFont;
            pressed = true; dragged = false; flick.Reset();
            CaptureMouse();
        }

        protected override void OnMouseMove(MouseEventArgs e)
        {
            if (!pressed)
            {
                var (ex, ey) = EdgeAt(e.GetPosition(this));
                Cursor = ex == 0 && ey == 0 ? Cursors.Arrow : ex == 0 ? Cursors.SizeNS : ey == 0 ? Cursors.SizeWE : ex == ey ? Cursors.SizeNWSE : Cursors.SizeNESW;
                return;
            }
            var c = Native.Cursor();
            int dx = c.X - startMouse.X, dy = c.Y - startMouse.Y;
            if (!dragged && Math.Abs(dx) + Math.Abs(dy) < 4) return;
            dragged = true;
            if (edgeX == 0 && edgeY == 0) { flick.Add(c.X, c.Y, Seconds); this.MoveTo(startFrame.L + dx, startFrame.T + dy); return; }
            double kx = (startFrame.W + dx * edgeX) / (double)startFrame.W, ky = (startFrame.H + dy * edgeY) / (double)startFrame.H;
            var k = edgeX == 0 ? ky : edgeY == 0 ? kx : Math.Max(kx, ky);
            var now = new ClockTime(ClockTime.Now(p), p);
            anchor = (edgeX < 0, edgeY < 0);
            p.FontSize = Math.Round(U.Clamp(startFont * k, 16, MaxFont(now)), 1);
        }

        protected override void OnMouseLeftButtonUp(MouseButtonEventArgs e)
        {
            if (!pressed) return;
            pressed = false; ReleaseMouseCapture();
            if (!dragged) { SetActive(true); return; }
            if (edgeX == 0 && edgeY == 0 && p.FlickHide && !Native.Down(0x11))
            {
                var v = flick.Velocity(Seconds);
                var side = Stash.Side(this.Frame(), Native.WorkArea(this.Handle()), v.x, v.y, this.Dpi());
                if (side != 0) { StashTo(side, v.y); return; }
            }
            if (edgeX == 0 && edgeY == 0 && p.Snap && !Native.Down(0x11)) SnapToEdges();
            SavePosition();
            Dispatcher.BeginInvoke((Action)(() => { anchor = null; Draw(true); PlaceRow(); SavePosition(); }));
        }

        protected override void OnLostMouseCapture(MouseEventArgs e) { pressed = false; }

        void SnapToEdges()
        {
            var d = this.Dpi(); int inset = (int)(16 * d), range = (int)(28 * d);
            var f = this.Frame(); var a = Native.WorkArea(this.Handle());
            int x = f.L, y = f.T;
            if (f.L < a.L + inset + range) x = a.L + inset;
            else if (f.R > a.R - inset - range) x = a.R - inset - f.W;
            if (f.T < a.T + inset + range) y = a.T + inset;
            else if (f.B > a.B - inset - range) y = a.B - inset - f.H;
            this.MoveTo(x, y);
        }

        protected override void OnMouseWheel(MouseWheelEventArgs e)
        {
            var up = e.Delta > 0;
            var eng = TimerEngine.I;
            if (Native.Down(0x12)) p.Opacity += up ? .1 : -.1;
            else if (p.Mode == Mode.Timer && eng.Phase == Phase.Idle)
            {
                // 대기 중인 타이머: 1분(Shift 10초)씩
                var step = Native.Down(0x10) ? 10 : 60;
                eng.SetDuration(Math.Max(step, Math.Round((eng.Duration + (up ? step : -step)) / step) * step));
            }
            else p.FontSize = Math.Round(U.Clamp(shownFont * (up ? 1.1 : 1 / 1.1), 16, MaxFont(new ClockTime(ClockTime.Now(p), p))), 1);
        }

        protected override void OnMouseRightButtonUp(MouseButtonEventArgs e) => app.ShowMenu(false);
    }

    // ---- 전체화면 시계 ----

    sealed class FullscreenWindow : Window
    {
        readonly App app;
        readonly Prefs p = Prefs.I;
        readonly ClockView view = new ClockView { Chrome = false };
        readonly TextBlock hint = new TextBlock(), hud = new TextBlock();
        readonly Grid root = new Grid();
        readonly ContentControl capsule = new ContentControl();
        readonly DispatcherTimer tick = new DispatcherTimer(DispatcherPriority.Render), idle = new DispatcherTimer { Interval = TimeSpan.FromSeconds(2.5) }, hudTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1) };
        Native.POINT last;
        bool dismissed;

        public FullscreenWindow(App app, IntPtr near)
        {
            this.app = app;
            Title = "Tock"; WindowStyle = WindowStyle.None; ResizeMode = ResizeMode.NoResize; Topmost = true; ShowInTaskbar = false;
            WindowStartupLocation = WindowStartupLocation.Manual; FontFamily = Glyphs.Family(p.UiLang);
            view.HorizontalAlignment = HorizontalAlignment.Center; view.VerticalAlignment = VerticalAlignment.Center;
            hint.FontSize = 13; hint.HorizontalAlignment = HorizontalAlignment.Center; hint.VerticalAlignment = VerticalAlignment.Bottom; hint.Margin = new Thickness(0, 0, 0, 24);
            hud.FontSize = 22; hud.HorizontalAlignment = HorizontalAlignment.Center; hud.VerticalAlignment = VerticalAlignment.Top; hud.Margin = new Thickness(0, 40, 0, 0);
            capsule.HorizontalAlignment = HorizontalAlignment.Left; capsule.VerticalAlignment = VerticalAlignment.Top; capsule.Margin = new Thickness(20, 18, 0, 0); capsule.Focusable = false;
            foreach (UIElement u in new UIElement[] { view, hint, hud, capsule }) root.Children.Add(u);
            root.ClipToBounds = true;
            Content = root;
            var b = System.Windows.Forms.Screen.FromHandle(near).Bounds;
            SourceInitialized += (s, e) => { this.SetFrame(b.X, b.Y, b.Width, b.Height); this.ExcludeFromCapture(p.HideInShare); };
            Loaded += (s, e) => { this.SetFrame(b.X, b.Y, b.Width, b.Height); Draw(); Wake(); Activate(); };
            SizeChanged += (s, e) => Draw();
            tick.Tick += (s, e) => Draw();
            hudTimer.Tick += (s, e) => { hudTimer.Stop(); hud.Text = ""; };
            idle.Tick += (s, e) => { idle.Stop(); hint.Visibility = capsule.Visibility = Visibility.Hidden; Cursor = Cursors.None; };
            MouseMove += (s, e) => { var c = Native.Cursor(); if (c.X != last.X || c.Y != last.Y) { last = c; Wake(); } };
            MouseDoubleClick += (s, e) => { if (!dismissed) app.ToggleFullscreen(); };
            p.Changed += OnPrefs; TimerEngine.I.Changed += Draw;
            MouseLeftButtonDown += (s, e) => { if (TimerEngine.I.Phase == Phase.Finished && p.Mode != Mode.Stopwatch) { TimerEngine.I.Reset(); dismissed = true; } else if (e.ClickCount == 1) dismissed = false; };
            Closed += (s, e) => { p.Changed -= OnPrefs; TimerEngine.I.Changed -= Draw; tick.Stop(); idle.Stop(); hudTimer.Stop(); };
            OnPrefs();
        }

        void OnPrefs()
        {
            capsule.Content = Parts.Capsule(p.Theme, app.HideClock, app.Minimize, app.ToggleFullscreen);
            hint.Text = "Ctrl +/−  " + L10n.Get("크기 조절") + "   ·   Ctrl 0  " + L10n.Get("기본") + "   ·   Esc  " + L10n.Get("돌아가기");
            this.ExcludeFromCapture(p.HideInShare);
            Draw();
        }
        void Wake() { hint.Visibility = capsule.Visibility = Visibility.Visible; Cursor = Cursors.Arrow; idle.Stop(); idle.Start(); }

        void Draw()
        {
            var th = p.Theme;
            Background = th.Bg.Brush(); hint.Foreground = th.Fg.Alpha(.5).Brush(); hud.Foreground = th.Fg.Brush();
            if (root.ActualWidth < 10) return;
            var now = ClockTime.Now(p); var t = new ClockTime(now, p);
            var probe = new ClockLayout(p, t, 100);
            var scale = Math.Min(root.ActualWidth * .995 / (probe.Width - probe.Px * 2), root.ActualHeight * .995 / (probe.Height - probe.Py * 2)) * p.FullscreenScale;
            var l = new ClockLayout(p, t, Math.Max(24, Math.Floor(100 * scale / 4) * 4));
            view.Update(p, t, l);
            // 최대 크기에서는 여백만큼 화면 밖으로 나가므로 음수 여백으로 가운데를 유지
            double ox = Math.Min(0, (root.ActualWidth - l.Width) / 2), oy = Math.Min(0, (root.ActualHeight - l.Height) / 2);
            view.Margin = new Thickness(ox, oy, ox, oy);
            tick.Interval = ClockWindow.NextTick(p, now); tick.Start();
        }

        void Zoom(double v)
        {
            v = U.Clamp(v, .2, 1);
            p.FullscreenScale = v > .97 ? 1 : v;
            hud.Text = p.FullscreenScale >= 1 ? L10n.Get("최대") : Math.Round(p.FullscreenScale * 100) + "%";
            hudTimer.Stop(); hudTimer.Start();
        }

        protected override void OnPreviewKeyDown(KeyEventArgs e)
        {
            var ctrl = (Keyboard.Modifiers & (ModifierKeys.Control | ModifierKeys.Alt)) == ModifierKeys.Control;
            if (e.Key == Key.Escape) app.ToggleFullscreen();
            else if (ctrl && (e.Key == Key.OemPlus || e.Key == Key.Add)) Zoom(p.FullscreenScale * 1.1);
            else if (ctrl && (e.Key == Key.OemMinus || e.Key == Key.Subtract)) Zoom(p.FullscreenScale / 1.1);
            else if (ctrl && (e.Key == Key.D0 || e.Key == Key.NumPad0)) Zoom(.8);
            else return;
            e.Handled = true;
        }
        protected override void OnMouseWheel(MouseWheelEventArgs e) { if (Keyboard.Modifiers == ModifierKeys.Control) Zoom(p.FullscreenScale * (e.Delta > 0 ? 1.1 : 1 / 1.1)); }
    }
}
