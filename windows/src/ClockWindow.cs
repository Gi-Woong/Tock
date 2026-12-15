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

        public static FrameworkElement Toolbar(Prefs p, Action settings, Action hide)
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
            Btn(p.Seconds ? "stopwatch_fill" : "stopwatch", p.Seconds, L10n.Get("초 표시") + " (Ctrl+Alt+S)", () => p.Seconds = !p.Seconds);
            Btn(p.Locked ? "pin_fill" : "pin", p.Locked, L10n.Get("위치 고정 (클릭 통과)") + " (Ctrl+Alt+L)", () => p.Locked = !p.Locked);
            Btn("gear_alt", false, L10n.Get("설정"), settings);
            Btn("xmark", false, L10n.Get("시계 숨기기") + " (Ctrl+Alt+T)", hide, 13);
            return new Border
            {
                Height = RowHeight, CornerRadius = new CornerRadius(10), Padding = new Thickness(5, 0, 5, 0), BorderThickness = new Thickness(1), Child = row,
                Background = th.Bg.Alpha(.96).Brush(), BorderBrush = th.Stroke.Alpha(Math.Max(th.StrokeOpacity, .1)).Brush(),
            };
        }
    }

    sealed class ClockWindow : FloatingWindow
    {
        readonly App app;
        readonly Prefs p = Prefs.I;
        readonly ClockView view = new ClockView();
        readonly FloatingWindow island = new FloatingWindow(), toolbar = new FloatingWindow();
        readonly DispatcherTimer tick = new DispatcherTimer(DispatcherPriority.Render), hideTool = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(600) },
            outside = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(60) };
        bool active, placed;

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
            outside.Tick += (s, e) => CheckOutside();
            view.MouseEnter += (s, e) => Hover(true);
            view.MouseLeave += (s, e) => { Hover(false); if (!pressed) Cursor = Cursors.Arrow; };
            toolbar.MouseEnter += (s, e) => Hover(true);
            toolbar.MouseLeave += (s, e) => Hover(false);
            DpiChanged += (s, e) => Dispatcher.BeginInvoke((Action)(() => { if (!pressed) Draw(true); }));
            LocationChanged += (s, e) => PlaceRow();
        }

        // ---- 표시 ----

        public void Apply()
        {
            var show = p.ClockVisible && !app.Minimized && !app.IsFullscreen;
            this.MakeFloating(p.Locked);
            foreach (var w in new Window[] { this, island, toolbar }) w.ExcludeFromCapture(p.HideInShare);
            if (p.Locked) active = false;
            if (!show)
            {
                active = false; tick.Stop(); outside.Stop();
                island.Hide(); toolbar.Hide(); Hide();
                return;
            }
            island.Content = Parts.Capsule(p.Theme, app.HideClock, app.Minimize, app.ToggleFullscreen);
            toolbar.Content = Parts.Toolbar(p, () => app.OpenSettings(0), app.HideClock);
            if (!IsVisible) Show();
            Draw(true);
            UpdateRow();
        }

        /// 시계를 그리고, 다음에 바뀔 때까지만 기다림
        void Draw(bool force = false)
        {
            var now = ClockTime.Now(p);
            var t = new ClockTime(now, p);
            var font = Math.Min(p.FontSize, MaxFont(t));
            var layout = new ClockLayout(p, t, font);
            view.Active = active; view.BackgroundOpacity = p.Opacity;
            view.Update(p, t, layout);
            Resize(layout);
            tick.Interval = NextTick(p, now);
            if (!tick.IsEnabled) tick.Start();
        }

        public static TimeSpan NextTick(Prefs p, DateTime now)
        {
            if (p.Seconds && p.Millis) return TimeSpan.FromMilliseconds(33);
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
            if (active && IsVisible && !p.Locked)
            {
                if (!island.IsVisible) island.Show();
                island.RaiseTopmost();
                if (!outside.IsEnabled) { Native.Clicked(1); Native.Clicked(2); outside.Start(); }   // 예전 클릭 기록을 비우고 시작
            }
            else { island.Hide(); outside.Stop(); }
            if (p.Locked) toolbar.Hide();
            PlaceRow();
        }

        void Hover(bool on)
        {
            hideTool.Stop();
            if (!on) { hideTool.Start(); return; }
            if (p.Locked || !IsVisible) return;
            if (!toolbar.IsVisible) toolbar.Show();
            toolbar.RaiseTopmost();
            PlaceRow();
        }

        /// 시계 바로 위(공간이 없으면 아래) 한 줄: 왼쪽 캡슐, 오른쪽 툴바
        void PlaceRow()
        {
            if (!(island.Content is FrameworkElement ic) || !(toolbar.Content is FrameworkElement tc)) return;
            var inf = new Size(double.PositiveInfinity, double.PositiveInfinity);
            ic.Measure(inf); tc.Measure(inf);
            var d = this.Dpi();
            int Px(double v) => (int)Math.Ceiling(v * d);
            int iw = Px(ic.DesiredSize.Width), tw = Px(tc.DesiredSize.Width), h = Px(Parts.RowHeight), gap = Px(4), sp = Px(6);
            var f = this.Frame(); var a = Native.WorkArea(this.Handle());
            var y = f.T - gap - h;
            if (y < a.T) y = Math.Min(f.B + gap, a.B - gap - h);
            var ix = Math.Max(Math.Min(f.L, a.R - gap - iw - sp - tw), a.L + gap);
            var tx = Math.Max(Math.Min(f.R, a.R - gap) - tw, ix + iw + sp);
            if (island.IsVisible) island.SetFrame(ix, y, iw, h);
            if (toolbar.IsVisible) toolbar.SetFrame(tx, y, tw, h);
        }

        /// 시계 밖을 클릭하면 캡슐을 닫음
        void CheckOutside()
        {
            // | 로 둘 다 호출해 양쪽 버튼의 '눌린 적 있음' 표시를 함께 비움
            if (!(Native.Clicked(1) | Native.Clicked(2))) return;
            var c = Native.Cursor();
            foreach (var w in new Window[] { this, island, toolbar }) if (w.IsVisible && w.Frame().Has(c)) return;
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
            if (e.ClickCount == 2) { p.Seconds = !p.Seconds; return; }
            (edgeX, edgeY) = EdgeAt(e.GetPosition(this));
            startMouse = Native.Cursor(); startFrame = this.Frame(); startFont = p.FontSize;
            pressed = true; dragged = false;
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
            if (edgeX == 0 && edgeY == 0) { this.MoveTo(startFrame.L + dx, startFrame.T + dy); return; }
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
            if (Native.Down(0x12)) p.Opacity += up ? .1 : -.1;
            else p.FontSize = Math.Round(U.Clamp(p.FontSize * (up ? 1.1 : 1 / 1.1), 16, MaxFont(new ClockTime(ClockTime.Now(p), p))), 1);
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
            MouseDoubleClick += (s, e) => app.ToggleFullscreen();
            p.Changed += OnPrefs;
            Closed += (s, e) => { p.Changed -= OnPrefs; tick.Stop(); idle.Stop(); hudTimer.Stop(); };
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
