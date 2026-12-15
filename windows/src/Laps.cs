using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Threading;

namespace Tock
{
    /// LAP 시간 한 칸. 일 단위는 시계처럼 숫자 + 작은 d + 좁은 틈 (99d 23:59:59.99)
    sealed class LapTime
    {
        readonly bool digital; readonly FontWeight weight;
        public LapTime(bool digital, FontWeight weight) { this.digital = digital; this.weight = weight; }

        double W(string t, double h) => digital ? Seg.Width(t, h) : Glyphs.Digits(t, h, weight, 0, 0, 0, null);

        (List<(string text, double h, double x)> items, double width) Pieces(string s, double h)
        {
            var i = s.IndexOf("d ", StringComparison.Ordinal);
            if (i < 0) return (new List<(string, double, double)> { (s, h, 0) }, W(s, h));
            string day = s.Substring(0, i), rest = s.Substring(i + 2);
            double ux = W(day, h) + h * .12, rx = ux + W("d", h * .6) + h * .36;
            return (new List<(string, double, double)> { (day, h, 0), ("d", h * .6, ux), (rest, h, rx) }, rx + W(rest, h));
        }
        public double Width(string s, double h) => Pieces(s, h).width;

        /// 오른쪽 끝 right, 아래선 y 에 맞춤
        public void Paths(string s, double right, double y, double h, GeometryGroup lit, GeometryGroup ghost)
        {
            var (items, width) = Pieces(s, h);
            foreach (var i in items)
            {
                var x = right - width + i.x;
                if (digital) Seg.Paths(i.text, x, y - i.h, i.h, lit, i.text == "d" ? new GeometryGroup() : ghost);
                else Glyphs.Digits(i.text, i.h, weight, 0, x, y, lit);
            }
        }
    }

    /// LAP 목록 배치. 폭은 항상 시계와 같고, 열 폭은 목록 전체에서 가장 긴 값으로 재서 스크롤해도 흔들리지 않는다.
    /// 자리가 모자라면 차례로 줄임: LAP 12 → L12 → 총 시간(1시간 이상)의 1/100초 → 총 시간의 1/100초 → 숫자 크기.
    sealed class LapsMetrics
    {
        public const int MaxRows = 6;
        public readonly double H, Px, Py, D1, D2, Pitch, Gap, LabelRight, SplitRight, SplitLeft, TotalLeft, FootH, Width, Height, MaxOffset;
        public readonly int Rows, Count, Stage;
        readonly bool word, mark; readonly int frac, totalFrac; readonly double lo, hi;

        /// laps: 최근이 앞. font: 시계에 실제로 쓰인 글자 크기. maxHeight: 시계 위아래로 남은 자리 (넘치면 줄 수를 줄임)
        public LapsMetrics(Prefs p, List<Lap> laps, double font, double clockWidth, double maxHeight = double.PositiveInfinity)
        {
            var digital = p.Digital;
            H = font * (digital ? .85 : .78);
            Px = Math.Max(H * .42, 12); Py = Math.Max(H * .30, 8);
            double lineGap = Math.Max(H * .30, 7), base1 = Math.Max(H * .36, 9), base2 = Math.Max(H * .26, 7);
            var fit = double.IsInfinity(maxHeight) ? MaxRows : (int)((maxHeight - Py * 2 - base2 - lineGap) / (base1 + lineGap));
            Rows = Math.Min(Math.Min(MaxRows, Math.Max(1, fit)), laps.Count);
            Count = laps.Count;
            frac = p.StopwatchCentis ? 2 : 0;
            lo = laps.Min(l => l.Split); hi = laps.Max(l => l.Split);
            mark = laps.Count >= 3 && lo < hi;   // 모두 같으면 표시하지 않음
            LapTime t1 = new LapTime(digital, FontWeights.SemiBold), t2 = new LapTime(digital, FontWeights.Medium);

            // 고정폭 숫자라서 번호·구간·총 시간이 가장 큰 값만 재면 된다
            double maxTotal = laps[0].Total, avail = clockWidth - Px * 2, lw = 0, sw = 0, tw = 0;
            var stages = new (bool word, bool centis)[] { (true, true), (false, true), (false, maxTotal < 3600), (false, false) };
            for (int i = 0; i < stages.Length; i++)
            {
                var st = stages[i];
                string label = Label(laps[0].N, st.word), split = TimeFormat.Text(hi, frac), total = TimeFormat.Text(maxTotal, st.centis ? frac : 0);
                void Measure(double a, double b) { lw = LabelWidth(label, b, digital); sw = t1.Width(split, a); tw = t2.Width(total, b); }
                Measure(base1, base2);
                // 두 틈은 ▲▼(작은 숫자 높이의 0.84배)와 양옆 여유가 들어갈 만큼
                var k = Math.Min(1, avail / (lw + sw + tw + base2 * 3.6));
                if (k < .85 && i < stages.Length - 1) continue;
                D1 = base1 * k; D2 = base2 * k; Measure(D1, D2);
                word = st.word; totalFrac = st.centis ? frac : 0; Stage = i;
                break;
            }
            Width = clockWidth;
            Gap = (avail - lw - sw - tw) / 2;
            LabelRight = Px + lw; SplitLeft = LabelRight + Gap; SplitRight = SplitLeft + sw; TotalLeft = SplitRight + Gap;
            Pitch = D1 + lineGap; FootH = D2 + lineGap;
            Height = Py * 2 + Rows * Pitch + FootH;
            MaxOffset = (Count - Rows) * Pitch;
        }

        public (string label, string split, string total, bool best, bool worst) Row(Lap l) =>
            (Label(l.N, word), TimeFormat.Text(l.Split, frac), TimeFormat.Text(l.Total, totalFrac), mark && l.Split == lo, mark && l.Split == hi);
        static string Label(int n, bool word) => (word ? "LAP " : "L") + n;
        static double LabelWidth(string s, double h, bool digital) => digital ? Seg14.Width(s, h, Lang.Find("en")) : Glyphs.Make(s, Glyphs.SizeForCap(h), FontWeights.Medium, Lang.Find("en")).Width;
    }

    /// LAP 목록 그림과 스크롤
    sealed class LapsView : FrameworkElement
    {
        readonly Prefs p = Prefs.I;
        readonly DispatcherTimer snap = new DispatcherTimer(), back = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1.2) };
        List<Lap> laps = new List<Lap>();
        LapsMetrics m;
        bool copied;
        public double Offset { get; private set; }
        public LapsMetrics Metrics => m;

        public LapsView()
        {
            snap.Tick += (s, e) =>
            {
                snap.Interval = TimeSpan.FromMilliseconds(16);
                if (m == null) { snap.Stop(); return; }
                var goal = Math.Round(Offset / m.Pitch) * m.Pitch;
                if (Math.Abs(goal - Offset) < .4) { snap.Stop(); Set(goal); } else Set(Offset + (goal - Offset) * .3);
            };
            back.Tick += (s, e) => { back.Stop(); copied = false; InvalidateVisual(); };
        }

        /// 새 LAP 이 생기거나 초기화하면 맨 위(최근)로, 크기만 바뀌면 같은 줄에 머묾
        public void Update(List<Lap> list, LapsMetrics metrics)
        {
            var x = m != null && m.Count == metrics.Count ? Offset / m.Pitch * metrics.Pitch : 0;
            laps = list; m = metrics; Width = m.Width; Height = m.Height;
            Offset = U.Clamp(x, 0, m.MaxOffset);
            ToolTip = L10n.Get("모든 LAP 복사");
            InvalidateVisual();
        }

        void Set(double x) { x = U.Clamp(x, 0, m.MaxOffset); if (x != Offset) { Offset = x; InvalidateVisual(); } }

        /// 휠 한 칸(120)에 한 줄, 터치패드의 잔 움직임은 부드럽게 움직이고 멈추면 줄에 맞춤
        public void Scroll(int delta)
        {
            if (m == null || m.MaxOffset <= 0 || delta == 0) return;
            snap.Stop();
            if (delta % 120 == 0) { Set((Math.Round(Offset / m.Pitch) - delta / 120) * m.Pitch); return; }
            Set(Offset - delta / 120.0 * m.Pitch);
            snap.Interval = TimeSpan.FromMilliseconds(120); snap.Start();
        }
        protected override void OnMouseWheel(MouseWheelEventArgs e) { e.Handled = true; Scroll(e.Delta); }

        protected override void OnMouseLeftButtonUp(MouseButtonEventArgs e)
        {
            e.Handled = true;
            if (!Copy(TimerEngine.I.LapsText())) return;
            copied = true; InvalidateVisual(); back.Stop(); back.Start();
        }
        /// 다른 앱이 클립보드를 잡고 있으면 실패할 수 있음
        public static bool Copy(string s)
        {
            try { Clipboard.SetDataObject(s, true); return true; }
            catch (System.Runtime.InteropServices.COMException) { return false; }
        }

        static GeometryGroup Group() => new GeometryGroup { FillRule = FillRule.Nonzero };

        protected override void OnRender(DrawingContext dc)
        {
            if (m == null) return;
            var th = p.Theme; var digital = p.Digital; var en = Lang.Find("en");
            double r = Math.Min(Math.Max(m.H * .28, 8), m.Height / 2), right = m.Width - m.Px, off = Math.Min(Offset, m.MaxOffset);
            dc.DrawRoundedRectangle(th.Bg.Alpha(Math.Max(p.Opacity, .6)).Brush(), new Pen(th.Stroke.Alpha(th.StrokeOpacity).Brush(), 1), new Rect(.5, .5, m.Width - 1, m.Height - 1), r, r);
            var sep = (th.IsLight ? U.Hex(0, .08) : U.Hex(0xFFFFFF, .10)).Brush();
            void Line(double y) => dc.DrawRectangle(sep, null, new Rect(m.Px, y - .375, m.Width - m.Px * 2, .75));

            // 보이는 줄만 그림. 스크롤 중에는 목록 자리 밖으로 나가지 않게 자름
            double half = (m.Pitch - m.D1) / 2, top = m.Py - half, bottom = m.Py + m.Rows * m.Pitch - half;
            GeometryGroup lab = Group(), labOff = Group(), tot = Group(), totOff = Group();
            var first = Math.Max(0, (int)(off / m.Pitch));
            LapTime t1 = new LapTime(digital, FontWeights.SemiBold), t2 = new LapTime(digital, FontWeights.Medium);
            dc.PushClip(new RectangleGeometry(new Rect(0, top, m.Width, bottom - top)));
            for (int i = first; i < Math.Min(laps.Count, first + m.Rows + 1); i++)
            {
                var row = m.Row(laps[i]);
                var y = m.Py + i * m.Pitch - off + m.D1;
                if (digital) Seg14.Paths(row.label, m.Px, y - m.D2, m.D2, en, lab, labOff, lab);
                else lab.Children.Add(Glyphs.Moved(Glyphs.Make(row.label, Glyphs.SizeForCap(m.D2), FontWeights.Medium, en).Geo, m.Px, y));
                var c = row.best ? U.Hex(0x34C759) : row.worst ? U.Hex(0xFF6961) : th.Fg;
                GeometryGroup a = Group(), b = Group();
                t1.Paths(row.split, m.SplitRight, y, m.D1, a, b);
                dc.DrawGeometry(c.Alpha(th.Ghost).Brush(), null, b); dc.DrawGeometry(c.Brush(), null, a);
                t2.Paths(row.total, right, y, m.D2, tot, totOff);
                if (row.best || row.worst)   // ▲ 가장 빠름 / ▼ 가장 느림: 두 번째 틈 가운데
                {
                    double cx = m.SplitRight + m.Gap / 2, cy = y - m.D2 / 2, k = m.D2 * .42, d = row.best ? -1 : 1;
                    var g = new StreamGeometry();
                    using (var q = g.Open()) { q.BeginFigure(new Point(cx, cy + d * k), true, true); q.LineTo(new Point(cx + k, cy - d * k * .8), false, false); q.LineTo(new Point(cx - k, cy - d * k * .8), false, false); }
                    dc.DrawGeometry(c.Brush(), null, g);
                }
                Line(y + half);
            }
            dc.DrawGeometry(th.Date.Alpha(th.Ghost * .8).Brush(), null, labOff); dc.DrawGeometry(th.Date.Brush(), null, lab);
            dc.DrawGeometry(th.Sec.Alpha(th.Ghost).Brush(), null, totOff); dc.DrawGeometry(th.Sec.Brush(), null, tot);
            dc.Pop();
            Line(bottom);

            if (m.MaxOffset > 0)   // 스크롤 막대: 오른쪽 여백 안에
            {
                double track = bottom - m.Py, len = Math.Max(track * m.Rows / m.Count, Math.Min(14, track * .5)), w = Math.Min(3, m.Px * .25);
                dc.DrawRoundedRectangle(th.Date.Alpha(.55).Brush(), null, new Rect(m.Width - m.Px / 2 - w / 2, m.Py + (track - len) * off / m.MaxOffset, w, len), w / 2, w / 2);
            }

            // 바닥줄: 모든 LAP 복사 (+ 아래에 더 있는 수). 긴 언어에서 서로 닿으면 글자를 줄임
            var fb = m.Py + m.Rows * m.Pitch + m.D2 + (m.FootH - m.D2) * .3;
            var below = m.Count - m.Rows - (int)Math.Round(off / m.Pitch);
            string left = L10n.Get(copied ? "복사됨" : "모든 LAP 복사"), more = below > 0 ? "+" + below : "";
            double sz = m.D2 * 1.35, icon = sz * .86;
            Glyphs.Outline A(double s) => Glyphs.Make(left, s, FontWeights.Medium, p.UiLang);
            Glyphs.Outline B(double s) => Glyphs.Make(more, s, FontWeights.Medium, en);
            double All(double s) => A(s).Width + (more != "" ? B(s).Width + s * .45 : 0) + icon * s / sz + s;
            var room = m.Width - m.Px * 2;
            if (All(sz) > room) { var k = room / All(sz); sz *= k; icon *= k; }
            var date = th.Date.Brush();
            dc.DrawGeometry(date, null, Glyphs.Moved(A(sz).Geo, m.Px, fb));
            if (more != "") dc.DrawGeometry(date, null, Glyphs.Moved(B(sz).Geo, right - icon - sz * .45 - B(sz).Width, fb));
            // 겹친 두 사각형 (복사)
            double e = icon * .68, pw = Math.Max(icon * .09, .7), ix = right - icon, iy = fb - icon * .92;
            var pen = new Pen(date, pw);
            dc.DrawRoundedRectangle(null, pen, new Rect(ix + icon - e - pw / 2, iy + icon - e - pw / 2, e, e), e * .2, e * .2);
            var o2 = new StreamGeometry();
            using (var q = o2.Open())
            {
                double x0 = ix + pw / 2, y0 = iy + pw / 2, x1 = x0 + e, y1 = y0 + e, gx = ix + icon - e - pw * 1.2, gy = iy + icon - e - pw * 1.2;
                q.BeginFigure(new Point(x1, gy), false, false);
                q.PolyLineTo(new[] { new Point(x1, y0), new Point(x0, y0), new Point(x0, y1), new Point(gx, y1) }, true, true);
            }
            dc.DrawGeometry(null, pen, o2);
        }
    }
}
