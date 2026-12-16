using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Markup;
using System.Windows.Media;
using System.Windows.Threading;

namespace Tock
{
    /// 시계 아래 일정 입력란과 펼침 목록. 글을 쓸 때만 키보드를 받고, 다 쓰면 쓰던 앱에 돌려줌
    sealed class AgendaInput : FloatingWindow
    {
        public const double MinWidthOpen = 240, MaxRows = 6.5;   // 시계가 작아도 이름이 보이게 · 더 있으면 반쯤 보이는 줄로 알림
        readonly Prefs p = Prefs.I;
        readonly Agenda agenda = Agenda.I;
        readonly Border plate = new Border { BorderThickness = new Thickness(1) };
        readonly StackPanel header = new StackPanel(), caps = new StackPanel { Orientation = Orientation.Horizontal }, rows = new StackPanel();
        readonly TextBox field = new TextBox();
        readonly TextBlock hint = new TextBlock { IsHitTestVisible = false, VerticalAlignment = VerticalAlignment.Center, TextTrimming = TextTrimming.CharacterEllipsis },
            count = new TextBlock { VerticalAlignment = VerticalAlignment.Center }, note = new TextBlock { TextWrapping = TextWrapping.Wrap, TextTrimming = TextTrimming.CharacterEllipsis };
        readonly Border arrow = new Border { Background = Brushes.Transparent, CornerRadius = new CornerRadius(5), Cursor = Cursors.Arrow }, rule = new Border { Height = 1 };
        readonly ScrollViewer scroll = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Hidden, Focusable = false };
        readonly DispatcherTimer tick = new DispatcherTimer(), noteTimer = new DispatcherTimer(), freshTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(2) };
        readonly List<(TextBlock text, Func<string> value)> lefts = new List<(TextBlock, Func<string>)>();

        IntPtr back;             // 키보드를 쓰던 창
        string said, fresh;      // 저장됨 · 왜 안 되는지, 방금 저장한 줄
        (AgendaItem item, string stamp)? editing;
        string headKey, listKey;
        double size = 11, width;
        FrameworkElement freshRow, nextRow;

        public bool Opened { get; private set; }
        public bool Typing { get; private set; }
        public double BaseHeight { get; private set; }
        public double ListHeight { get; private set; }
        public double SmallestList { get; private set; }
        /// 크기나 내용이 바뀌어 다시 놓아야 함
        public event Action Resized;

        public AgendaInput()
        {
            field.Template = (ControlTemplate)XamlReader.Parse("<ControlTemplate xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation' xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml' TargetType='TextBox'><ScrollViewer x:Name='PART_ContentHost' Background='Transparent' Focusable='False' HorizontalScrollBarVisibility='Hidden' VerticalScrollBarVisibility='Hidden'/></ControlTemplate>");
            field.Background = Brushes.Transparent; field.BorderThickness = new Thickness(0); field.Padding = new Thickness(0); field.VerticalContentAlignment = VerticalAlignment.Center; field.MaxLength = 300;
            field.ContextMenu = null;
            var box = new Grid { Background = Brushes.Transparent, Cursor = Cursors.IBeam };
            box.Children.Add(field); box.Children.Add(hint);
            // 누르는 순간 윈도우가 직접 이 창을 앞으로 가져오게, 마우스가 글 쓰는 자리에 있는 동안만 활성화를 허용
            box.MouseEnter += (s, e) => this.MakeFloating(false, true);
            box.MouseLeave += (s, e) => { if (!Typing) this.MakeFloating(false); };
            box.PreviewMouseLeftButtonDown += (s, e) => TakeKeyboard();
            SourceInitialized += (s, e) => System.Windows.Interop.HwndSource.FromHwnd(this.Handle()).AddHook(Watch);

            var line = new DockPanel();
            DockPanel.SetDock(arrow, Dock.Right); DockPanel.SetDock(count, Dock.Right);
            line.Children.Add(arrow); line.Children.Add(count); line.Children.Add(box);
            header.Children.Add(line); header.Children.Add(note); header.Children.Add(caps);
            scroll.Content = rows;
            var all = new DockPanel { LastChildFill = true };
            DockPanel.SetDock(header, Dock.Top); DockPanel.SetDock(rule, Dock.Top);
            all.Children.Add(header); all.Children.Add(rule); all.Children.Add(scroll);
            plate.Child = all; Content = plate;

            Press(arrow, () => { Opened = !Opened; listKey = null; Changed(); if (Opened) Later(() => { if (scroll.ScrollableHeight > 0) nextRow?.BringIntoView(); }); });
            arrow.MouseEnter += (s, e) => arrow.Background = p.Theme.Fg.Alpha(.14).Brush();
            arrow.MouseLeave += (s, e) => arrow.Background = Brushes.Transparent;
            field.TextChanged += (s, e) => { if (field.Text != "") said = null; Changed(); };
            field.PreviewKeyDown += (s, e) =>
            {
                if (Keyboard.Modifiers == ModifierKeys.Control && ZoomStep(e.Key == Key.ImeProcessed ? e.ImeProcessedKey : e.Key) is int step) { Zoom(step); e.Handled = true; return; }
                // 한글을 조합하는 동안의 키는 ImeProcessed 로 오므로 건드리지 않음
                if (e.Key == Key.Enter) Commit();
                else if (e.Key == Key.Escape) Cancel();
                else if (e.Key == Key.Tab) { var g = Suggestions(); if (g.Count > 0) Take(g[0]); }
                else return;
                e.Handled = true;
            };
            Activated += (s, e) => { Typing = true; Changed(); };
            Deactivated += (s, e) => Release();
            tick.Tick += (s, e) => Changed();
            noteTimer.Tick += (s, e) => { noteTimer.Stop(); said = null; Changed(); };
            freshTimer.Tick += (s, e) => { freshTimer.Stop(); fresh = null; Changed(); };
            agenda.Changed += () =>
            {
                if (editing is (AgendaItem item, string _) && agenda.Items.All(x => x.Id != item.Id)) { editing = null; field.Text = ""; }
                Changed();
            };
            IsVisibleChanged += (s, e) => tick.IsEnabled = IsVisible;
        }

        // ---- 글자 크기 ----

        const double SmallestFont = 9;
        double baseSize = 11;
        static int? ZoomStep(Key k) => k == Key.OemPlus || k == Key.Add ? 1 : k == Key.OemMinus || k == Key.Subtract ? -1 : k == Key.D0 || k == Key.NumPad0 ? 0 : (int?)null;
        /// 10%씩, 0이면 기본 크기. 더 줄어들지 않는 크기 아래로는 내려가지 않음
        internal void Zoom(int step)
        {
            if (step < 0 && baseSize * p.AgendaScale <= SmallestFont) return;
            p.AgendaScale = step == 0 ? 1 : (Math.Round(p.AgendaScale * 10) + step) / 10;
        }
        public double WidthOpen => MinWidthOpen * Math.Max(1, p.AgendaScale);

        void Changed() { if (IsVisible) Resized?.Invoke(); }
        void Later(Action a) => Dispatcher.BeginInvoke(a, DispatcherPriority.Loaded);
        static void Press(UIElement u, Action a)
        {
            u.MouseLeftButtonDown += (s, e) => e.Handled = true;
            u.MouseLeftButtonUp += (s, e) => { e.Handled = true; a(); };
        }

        // ---- 키보드 ----

        IntPtr Watch(IntPtr h, int msg, IntPtr w, IntPtr l, ref bool handled)
        {
            if (msg == 0x21) Remember();   // WM_MOUSEACTIVATE: 아직 쓰던 창이 앞에 있음
            return IntPtr.Zero;
        }
        void Remember() { var f = Native.GetForegroundWindow(); if (f != this.Handle()) back = f; }

        public void TakeKeyboard()
        {
            if (Native.GetForegroundWindow() != this.Handle())
            {
                Remember();
                this.MakeFloating(false, true);
                Activate(); Native.TakeForeground(this.Handle());
            }
            field.Focus();
        }
        void Release()
        {
            Typing = false;
            this.MakeFloating(false);
            Keyboard.ClearFocus();
            Changed();
        }
        void GiveBack()
        {
            if (!IsActive) return;
            Keyboard.ClearFocus();
            if (back != IntPtr.Zero && back != this.Handle()) Native.SetForegroundWindow(back);
            back = IntPtr.Zero;
            // 쓰던 창을 모르거나 이미 닫혔으면, 잠깐 숨겨서 윈도우가 다음 창을 고르게 함
            if (Native.GetForegroundWindow() == this.Handle()) { Hide(); Resized?.Invoke(); }
            if (Typing) Release();
        }

        // ---- 동작 ----

        Agenda.Parsed Parsed()
        {
            var t = field.Text;
            if (editing is (AgendaItem item, string stamp) && t.StartsWith(stamp + " ", StringComparison.Ordinal))   // 시각을 건드리지 않았으면 원래 시각 그대로
            {
                var name = t.Substring(stamp.Length).Trim();
                return name == "" ? null : new Agenda.Parsed { Title = name, Start = item.Start, End = item.End };
            }
            return Agenda.Parse(t);
        }
        List<Suggestion> Suggestions() =>
            editing is (AgendaItem _, string stamp) && field.Text.StartsWith(stamp, StringComparison.Ordinal) ? new List<Suggestion>() : agenda.Suggest(field.Text);

        void Put(string t) { field.Text = t; field.CaretIndex = t.Length; }
        void Take(Suggestion g)
        {
            var t = g.ReplacesAll ? "" : field.Text;
            string DropLast(string x) { var n = x.Length; while (n > 0 && !char.IsWhiteSpace(x[n - 1])) n--; return x.Substring(0, n); }
            if (g.ReplacesLast) t = DropLast(t.Length > 0 && char.IsWhiteSpace(t[t.Length - 1]) ? t.TrimEnd() : t);   // "오후 " 다음의 "오후 3시"
            if (t != "" && !char.IsWhiteSpace(t[t.Length - 1])) t += " ";
            Put(t + g.Insert + " ");
            TakeKeyboard();
        }
        void Edit(AgendaItem e)
        {
            var stamp = Agenda.Editable(e.Start);
            editing = (e, stamp); said = null;
            TakeKeyboard();
            Put(stamp + " " + e.Title);
        }
        /// 쓰던 것을 먼저 지우고, 쓰던 것이 없으면 목록을 닫음
        void Cancel()
        {
            if (field.Text == "" && editing == null) Opened = false;
            editing = null; said = null; field.Text = "";
            Changed(); GiveBack();
        }
        void Commit()
        {
            if (field.Text.Trim() == "") { editing = null; field.Text = ""; GiveBack(); return; }
            var q = Parsed();
            if (q == null) { Say(Agenda.Why(field.Text), 4); return; }
            string id;
            if (editing is (AgendaItem item, string _))
            {
                id = item.Id;
                agenda.Update(id, q.Title, q.Start, q.End ?? (item.End is double e ? q.Start + e - item.Start : (double?)null));
            }
            else { id = agenda.Add(q.Title, q.Start, q.End); p.ShowAgenda = true; }
            editing = null; field.Text = "";
            fresh = id; freshTimer.Stop(); freshTimer.Start();
            Say("✓ " + Agenda.Describe(q), 3);
            if (!Opened) GiveBack();   // 목록을 펼쳐 놓았으면 이어서 적을 수 있게 키보드를 그대로 둠
            else Later(() => freshRow?.BringIntoView());
        }
        void Say(string s, double seconds)
        {
            said = s;
            noteTimer.Stop(); noteTimer.Interval = TimeSpan.FromSeconds(seconds); noteTimer.Start();
            Changed();
        }

        // ---- 그리기 ----

        double W(string s, double f) => Glyphs.Make(s, f, FontWeights.Medium, p.UiLang).Width;
        static TextBlock Text(string s, double f, Brush b) => new TextBlock { Text = s, FontSize = f, Foreground = b, VerticalAlignment = VerticalAlignment.Center };

        /// 내용을 다시 만들고 BaseHeight · ListHeight 를 잼. clockFont: 시계에 실제로 쓰인 글자 크기
        public void Update(double w, double clockFont)
        {
            var now = Clk.Now(); var th = p.Theme;
            width = w; baseSize = U.Clamp(clockFont * .27, 11, 22); size = Math.Max(baseSize * p.AgendaScale, SmallestFont);
            var (today, later) = agenda.Rows(now);
            var left = today.Count(r => !r.Gone && r.Item.Start > now);
            tick.Interval = TimeSpan.FromSeconds(Opened && p.AgendaSeconds ? 1 : 15);

            var q = said == null && field.Text != "" ? Parsed() : null;
            var message = said ?? (q != null ? "= " + Agenda.Describe(q) : "");
            var sug = Typing ? Suggestions() : new List<Suggestion>();
            var look = string.Join("|", width, size, p.ThemeName, p.Opacity, p.UiLang.Id, Opened, Typing);
            var hk = look + "|" + left + "|" + message + "|" + (field.Text == "") + "|" + string.Join(",", sug.Select(g => g.Label));
            if (hk != headKey) { headKey = hk; Header(th, left, message, sug); }

            double font = Math.Max(size * .92, Math.Min(size, 10.5)), row = Math.Round(font * 1.75), head = Math.Round(font * 1.55), gap = Math.Round(font * 1.5), pad = Math.Round(size * .4);
            var content = head + row * Math.Max(today.Count, 1) + (later.Count > 0 ? gap + head + row * later.Count : 0);
            ListHeight = Opened ? 1 + pad * 2 + Math.Min(content, head * 2 + gap + row * MaxRows) : 0;
            SmallestList = 1 + pad * 2 + head + row;
            rule.Visibility = scroll.Visibility = Opened ? Visibility.Visible : Visibility.Collapsed;
            if (!Opened) return;
            rule.Background = th.Fg.Alpha(.22).Brush(); rule.Margin = new Thickness(size * .9, 0, size * .9, 0);
            string State(Agenda.Row r) => r.Item.Id + r.Item.Title + r.Item.Start + r.Gone + (r.Item.Start > now) + (r.Item.End > now) + (now - r.Item.Start >= Agenda.Grace);
            var lk = look + "|" + p.H12 + p.LocalAmPm + p.AgendaDigits + p.AgendaSeconds + fresh + (editing?.item.Id) + Agenda.Wall(now).Date.Ticks + "|" + string.Join("|", today.Concat(later).Select(State));
            if (lk != listKey) { listKey = lk; List(th, today, later, font, row, head, gap, pad, now); }
            else foreach (var (t, v) in lefts) { var s = v(); if (t.Text != s) t.Text = s; }
        }

        /// 창 높이가 정해진 뒤 모서리를 시계와 맞춤
        public void Shape(double height, double clockFont)
        {
            var th = p.Theme; var r = ClockLayout.RadiusFor(p, clockFont, height);
            plate.CornerRadius = new CornerRadius(r);
            plate.Background = th.Bg.Alpha(Math.Max(p.Opacity, Opened ? .92 : .6)).Brush();
            plate.BorderBrush = (Typing ? th.Fg.Alpha(.6) : th.Stroke.Alpha(th.StrokeOpacity)).Brush();
            plate.Child.Clip = new RectangleGeometry(new Rect(0, 0, Math.Max(0, width - 2), Math.Max(0, height - 2)), Math.Max(0, r - 1), Math.Max(0, r - 1));
        }

        void Header(Theme th, int left, string message, List<Suggestion> sug)
        {
            Brush fg = th.Fg.Brush(), dim = th.Date.Brush();
            FontFamily = Glyphs.Family(p.UiLang); FontWeight = FontWeights.Medium; Foreground = fg;
            Language = XmlLanguage.GetLanguage(p.UiLang.Culture);
            double aw = Math.Max(size * 1.7, 22), h = Math.Round(size * 1.25) + 2;
            header.Margin = new Thickness(size * .9, size * .5, size * .45, size * .5);
            field.FontSize = size; field.Height = h; field.Foreground = fg; field.CaretBrush = fg; field.SelectionBrush = fg; field.SelectionOpacity = .3;
            System.Windows.Automation.AutomationProperties.SetName(field, L10n.Get("일정 적기…"));
            count.Text = left > 0 && !Opened ? left.ToString() : ""; count.FontSize = size * .9; count.Foreground = fg;
            count.Margin = new Thickness(count.Text == "" ? 0 : size * .3, 0, size * .15, 0);
            var room = width - size * 1.6 - aw - (count.Text == "" ? 0 : size * 1.4);
            hint.Text = W(Agenda.Example, size) <= room ? Agenda.Example : L10n.Get("일정 적기…");
            hint.FontSize = size; hint.Foreground = dim; hint.Margin = new Thickness(2, 0, 0, 0); hint.Visibility = field.Text == "" ? Visibility.Visible : Visibility.Collapsed;
            var chev = Icons.View("chevron_down", size * .8, fg); chev.HorizontalAlignment = HorizontalAlignment.Center; chev.VerticalAlignment = VerticalAlignment.Center;
            if (Opened) { chev.RenderTransformOrigin = new Point(.5, .5); chev.RenderTransform = new RotateTransform(180); }
            arrow.Child = chev; arrow.Width = aw; arrow.Height = h;
            var tip = L10n.Get(Opened ? "오늘 일정 닫기" : "오늘 일정 보기");
            arrow.ToolTip = tip; System.Windows.Automation.AutomationProperties.SetName(arrow, tip);

            var f = Math.Max(size * .8, 10);
            note.Text = message; note.FontSize = f; note.Foreground = th.Sec.Brush(); note.Margin = new Thickness(2, size * .3, size * .4, 0); note.MaxHeight = f * 4.2;
            note.Visibility = message == "" ? Visibility.Collapsed : Visibility.Visible;

            caps.Children.Clear();
            caps.Visibility = sug.Count > 0 ? Visibility.Visible : Visibility.Collapsed;
            caps.Margin = new Thickness(0, size * .45, 0, size * .05);
            double space = width - size * 1.8, sep = f * .4;
            foreach (var g in sug)   // 한 줄에 들어가는 만큼만
            {
                var w = W(g.Label, f) + f * 1.4 + 2 + sep;
                if (w > space && caps.Children.Count > 0) break;
                space -= w;
                var first = caps.Children.Count == 0; var t = Text(g.Label, f, fg); t.TextTrimming = TextTrimming.CharacterEllipsis;
                Brush rest = th.Fg.Alpha(.14).Brush(), over = th.Fg.Alpha(.28).Brush();
                var b = new Border { Height = Math.Round(f * 1.75), CornerRadius = new CornerRadius(Math.Round(f * 1.75) / 2), Padding = new Thickness(f * .7, 0, f * .7, 0), Margin = new Thickness(0, 0, sep, 0), Background = rest, BorderThickness = new Thickness(1),
                    BorderBrush = th.Fg.Alpha(first ? .55 : 0).Brush(), Child = t, ToolTip = first ? "Tab" : null };   // 테두리: Tab 으로 들어갈 것
                b.MouseEnter += (s, e) => b.Background = over; b.MouseLeave += (s, e) => b.Background = rest;
                Press(b, () => Take(g));
                caps.Children.Add(b);
            }
            header.Measure(new Size(Math.Max(0, width - 2), double.PositiveInfinity));
            BaseHeight = header.DesiredSize.Height + 2;
        }

        void List(Theme th, List<Agenda.Row> today, List<Agenda.Row> later, double font, double row, double head, double gap, double pad, double now)
        {
            rows.Children.Clear(); lefts.Clear(); rows.Margin = new Thickness(0, pad, 0, pad); freshRow = nextRow = null;
            Brush fg = th.Fg.Brush(), dim = th.Date.Brush();
            double inset = size * .9, small = Math.Max(font * .88, 10);
            // 날짜 · 시각 · 이름이 줄마다 같은 자리에서 시작하게
            double timeW = Math.Ceiling(today.Concat(later).Select(r => W(ClockTime.EndText(r.Item.Start, p), font)).DefaultIfEmpty(0).Max()) + 2,
                dayW = Math.Ceiling(later.Where(r => !r.Gone).Select(r => W(Agenda.Day(r.Item.Start, true), font)).DefaultIfEmpty(0).Max()) + 2;

            void Head(string title, List<Agenda.Row> l) => rows.Children.Add(new Border { Height = head, Padding = new Thickness(inset, 0, inset, 0), Child = Text(L10n.Get(title) + "  " + l.Count(r => !r.Gone), Math.Max(font * .78, 9.5), dim) });

            void Add(Agenda.Row r, bool dated)
            {
                var e = r.Item; var until = e.Start - now; var running = until <= 0 && e.End > now; var past = !running && -until >= Agenda.Grace; var on = editing?.item.Id == e.Id; var isFresh = fresh == e.Id;
                var d = new DockPanel { LastChildFill = true };
                void Put(FrameworkElement u, Dock k, double l, double rt) { u.Margin = new Thickness(l, 0, rt, 0); DockPanel.SetDock(u, k); d.Children.Add(u); }
                var box = new Border { Height = row - 2, Margin = new Thickness(inset * .45, 1, inset * .45, 1), Padding = new Thickness(inset * .55, 0, inset * .55, 0), CornerRadius = new CornerRadius(6), Child = d };
                Brush rest = on || isFresh ? th.Fg.Alpha(.22).Brush() : (Brush)Brushes.Transparent;
                box.Background = rest;
                var name = Text(Agenda.Name(e), font, fg); name.TextTrimming = TextTrimming.CharacterEllipsis;
                if (r.Gone)
                {
                    var undo = new Border { Background = Brushes.Transparent, Child = Text(L10n.Get("되돌리기"), small, fg) };
                    Press(undo, agenda.UndoRemove);
                    Put(undo, Dock.Right, font * .6, 0);
                    name.Text = L10n.Get("‘%@’ 지움").Replace("%@", Agenda.Name(e)); name.Foreground = dim;
                    d.Children.Add(name);
                }
                else
                {
                    var x = new Border { Width = font * 1.6, Background = Brushes.Transparent, Child = Icons.View("xmark", font * .8, fg), ToolTip = L10n.Get("삭제"), Visibility = Visibility.Collapsed };
                    ((FrameworkElement)x.Child).HorizontalAlignment = HorizontalAlignment.Center; ((FrameworkElement)x.Child).VerticalAlignment = VerticalAlignment.Center;
                    System.Windows.Automation.AutomationProperties.SetName(x, L10n.Get("삭제"));
                    Press(x, () => agenda.Remove(e.Id));
                    Put(x, Dock.Right, font * .6, -font * .4);
                    Func<string> value = () => { var n = Clk.Now(); return e.Start > n ? Agenda.LeftText(e.Start - n) : e.End > n ? Agenda.LeftText(e.End.Value - n, "%@ 남음") : L10n.Get(n - e.Start < Agenda.Grace ? "지금" : "지남"); };
                    var tail = Text(on ? L10n.Get("수정 중") : dated ? "" : value(), small, on || past ? fg : dim);
                    if (!on && !dated) lefts.Add((tail, value));
                    Put(tail, Dock.Right, tail.Text == "" ? 0 : font * .6, 0);
                    if (dated) { var t = Text(Agenda.Day(e.Start, true), font, dim); t.Width = dayW; Put(t, Dock.Left, 0, font * .6); }
                    var time = Text(ClockTime.EndText(e.Start, p), font, fg); time.Width = timeW; time.TextAlignment = TextAlignment.Right;   // 3:00PM 과 10:00AM 의 쌍점을 맞춤
                    Put(time, Dock.Left, 0, font * .6);
                    d.Children.Add(name);
                    d.Opacity = past && !on ? .5 : 1;
                    box.MouseEnter += (s, a) => { if (on) return; box.Background = isFresh ? rest : th.Fg.Alpha(.12).Brush(); d.Opacity = 1; tail.Visibility = Visibility.Collapsed; x.Visibility = Visibility.Visible; };
                    box.MouseLeave += (s, a) => { box.Background = rest; d.Opacity = past && !on ? .5 : 1; tail.Visibility = Visibility.Visible; x.Visibility = Visibility.Collapsed; };
                    Press(box, () => Edit(e));
                    if (isFresh) freshRow = box;
                    if (nextRow == null && !dated && until > 0) nextRow = box;
                }
                rows.Children.Add(box);
            }

            Head("오늘", today);
            if (today.Count == 0) { var t = Text(L10n.Get("오늘 일정이 없습니다"), font, dim); t.TextTrimming = TextTrimming.CharacterEllipsis; rows.Children.Add(new Border { Height = row, Padding = new Thickness(inset, 0, inset, 0), Child = t }); }
            foreach (var r in today) Add(r, false);
            if (later.Count == 0) return;
            rows.Children.Add(new Border { Height = gap, Padding = new Thickness(inset, 0, inset, 0), Child = new Border { Height = 1, Background = th.Fg.Alpha(.22).Brush(), VerticalAlignment = VerticalAlignment.Center } });
            Head("이후", later);
            foreach (var r in later) Add(r, true);
        }

        // ---- 자체 검사용 ----
        internal void Test(string text, bool opened, bool typing) { Opened = opened; Typing = typing; editing = null; said = null; field.Text = text; headKey = listKey = null; }
        internal int Capsules => caps.Children.Count;
        internal string Message => note.Text;
        internal string Value => this.field.Text;
        internal void Key1(Key k) { if (k == Key.Enter) Commit(); else if (k == Key.Escape) Cancel(); else if (k == Key.Tab) Take(Suggestions()[0]); }
        internal void EditFirst() => Edit(agenda.Items[0]);
    }

    /// 잠근 시계의 오른쪽 위에 뜨는 작은 자물쇠. 시계는 클릭을 통과시키므로 따로 작은 창에 두고, 두 번 연속 클릭하면 풀림
    sealed class LockBadge : FloatingWindow
    {
        readonly Border box = new Border { Background = U.Hex(0, 1 / 255.0).Brush() };   // 완전히 투명하면 클릭이 뒤로 통과
        bool twice;

        public LockBadge(Action unlock)
        {
            Content = box;
            box.MouseEnter += (s, e) => box.Child.Opacity = 1;
            box.MouseLeave += (s, e) => box.Child.Opacity = .65;
            box.MouseLeftButtonDown += (s, e) => { twice = e.ClickCount == 2; e.Handled = true; };
            box.MouseLeftButtonUp += (s, e) => { e.Handled = true; if (twice) { twice = false; unlock(); } };
        }

        /// 한 변의 길이
        public double Update(Prefs p, double font, double clockHeight)
        {
            double icon = U.Clamp(font * .22, 8, 16), inset = U.Clamp(font * .12, 3, 9);
            var v = Icons.View("lock_fill", icon, p.Theme.Fg.Brush());
            v.HorizontalAlignment = HorizontalAlignment.Right; v.VerticalAlignment = VerticalAlignment.Top; v.Margin = new Thickness(0, inset, inset, 0);
            v.Opacity = box.IsMouseOver ? 1 : .65;
            box.Child = v;
            box.ToolTip = L10n.Get("두 번 클릭하면 잠금 해제");
            System.Windows.Automation.AutomationProperties.SetName(box, L10n.Get("두 번 클릭하면 잠금 해제"));
            return Math.Min(Math.Max(icon + inset * 2, 20), clockHeight);
        }
    }
}
