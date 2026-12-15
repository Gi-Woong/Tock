using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Effects;

namespace Tock
{
    // ---- 글꼴·글자 윤곽 ----

    static class Glyphs
    {
        static string baseDir;
        static string FontDir
        {
            get
            {
                if (baseDir != null) return baseDir;
                // WPF 는 내장 리소스의 OTF 를 바로 못 읽으므로 사용자 폴더에 풀어 둠
                var dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Tock", "Fonts");
                Directory.CreateDirectory(dir);
                foreach (var f in new[] { "Pretendard-Medium.otf", "Pretendard-SemiBold.otf" })
                    using (var s = Res.Open(f))
                    {
                        var path = Path.Combine(dir, f);
                        if (File.Exists(path) && new FileInfo(path).Length == s.Length) continue;
                        using (var o = File.Create(path)) s.CopyTo(o);
                    }
                return baseDir = dir + Path.DirectorySeparatorChar;
            }
        }

        static readonly Dictionary<string, FontFamily> families = new Dictionary<string, FontFamily>();
        public static FontFamily Family(Lang l)
        {
            if (!families.TryGetValue(l.Fonts, out var f))
                families[l.Fonts] = f = new FontFamily(new Uri(FontDir), "./#Pretendard, " + l.Fonts + ", Segoe UI");
            return f;
        }

        public sealed class Outline { public Geometry Geo; public double Width; public Rect Box; }
        static readonly Dictionary<string, Outline> cache = new Dictionary<string, Outline>();

        /// 베이스라인이 y=0 인 윤곽과 폭
        public static Outline Make(string s, double size, FontWeight weight, Lang l)
        {
            var key = l.Id + "|" + weight.ToOpenTypeWeight() + "|" + size.ToString("R") + "|" + s;
            if (cache.TryGetValue(key, out var o)) return o;
            var ft = new FormattedText(s, l.Info, FlowDirection.LeftToRight,
                new Typeface(Family(l), FontStyles.Normal, weight, FontStretches.Normal), Math.Max(size, 1), Brushes.Black, 1.0);
            var g = ft.BuildGeometry(new Point(0, -ft.Baseline)) ?? Geometry.Empty;
            g = g.GetFlattenedPathGeometry(Math.Max(size, 1) * 0.002, ToleranceType.Absolute);
            g.Freeze();
            o = new Outline { Geo = g, Width = ft.WidthIncludingTrailingWhitespace, Box = g.Bounds };
            if (cache.Count > 400) cache.Clear();
            return cache[key] = o;
        }

        static double capRatio;
        public static double SizeForCap(double cap)
        {
            if (capRatio == 0) capRatio = Make("H", 100, FontWeights.SemiBold, Lang.Find("en")).Box.Height / 100;
            return cap / capRatio;
        }

        /// 숫자 폭을 모두 같게 놓은 글자열 (1 이 바뀌어도 시계가 흔들리지 않음)
        public static double Digits(string s, double cap, FontWeight w, double kern, double x, double y, GeometryGroup into)
        {
            var size = SizeForCap(cap);
            var en = Lang.Find("en");
            var cell = "0123456789".Max(c => Make(c.ToString(), size, w, en).Width);
            var x0 = x;
            foreach (var ch in s)
            {
                var o = Make(ch.ToString(), size, w, en);
                var cw = char.IsDigit(ch) ? cell : o.Width;
                into?.Children.Add(Moved(o.Geo, x + (cw - o.Width) / 2, y));
                x += cw + kern;
            }
            return Math.Max(0, x - x0 - (s.Length > 0 ? kern : 0));
        }

        public static Geometry Moved(Geometry g, double dx, double dy)
        {
            var c = g.Clone();
            c.Transform = new MatrixTransform(1, 0, 0, 1, dx, dy);
            c.Freeze();
            return c;
        }
    }

    static class Icons
    {
        static readonly Dictionary<string, Geometry> map = Res.Tsv("icons.tsv").ToDictionary(r => r[0], r => { var g = Geometry.Parse(r[1]); g.Freeze(); return g; });
        public static Geometry Get(string n) => map[n];

        /// 56 단위 글리프를 size 로 줄인 아이콘. fit 이면 여백을 빼고 실제 윤곽을 size 에 맞춤
        public static FrameworkElement View(string name, double size, Brush brush, bool fit = false)
        {
            var g = Get(name);
            var k = fit ? Math.Min(size / g.Bounds.Height, size * 1.25 / g.Bounds.Width) : size / 56;
            var l = new Layer { Width = size * (fit ? 1.25 : 1), Height = size, IsHitTestVisible = false };
            l.Draw = dc =>
            {
                dc.PushTransform(new MatrixTransform(k, 0, 0, k, l.Width / 2, l.Height / 2));
                dc.DrawGeometry(brush, null, g);
                dc.Pop();
            };
            return l;
        }
    }

    // ---- 7-세그먼트 ----

    static class Seg
    {
        public const double T = .10, W = .58, Gap = .10, Lean = .12, Sp = .30, Colon = .42;
        static readonly Dictionary<char, string> map = new Dictionary<char, string>
        {
            ['0'] = "abcdef", ['1'] = "bc", ['2'] = "abged", ['3'] = "abgcd", ['4'] = "fgbc", ['5'] = "afgcd",
            ['6'] = "afgedc", ['7'] = "abc", ['8'] = "abcdefg", ['9'] = "abcdfg", [' '] = "",
            ['-'] = "g", ['d'] = "bcdeg",   // 초과 시간(−), 일 단위(d)
        };

        public static double Width(string s, double h, double track = 0)
        {
            if (s.Length == 0) return 0;
            double sp = Math.Max(Sp + track, .02), colon = Math.Max(Colon + track / 2, .2), w = 0;
            foreach (var c in s) if (c != '.') w += c == ':' ? h * colon : h * W + h * sp;
            if (s[s.Length - 1] != ':') w -= h * sp;
            return w + h * Lean;
        }

        static Dictionary<char, Point[]> Polys(double h)
        {
            double t = h * T, w = h * W, g = t * Gap;
            Point[] Hz(double y)
            {
                double a = t / 2 + g, b = w - t / 2 - g;
                return new[] { new Point(a, y), new Point(a + t / 2, y - t / 2), new Point(b - t / 2, y - t / 2), new Point(b, y), new Point(b - t / 2, y + t / 2), new Point(a + t / 2, y + t / 2) };
            }
            Point[] Vt(double x, double y1, double y2)
            {
                double a = y1 + g, b = y2 - g;
                return new[] { new Point(x, a), new Point(x + t / 2, a + t / 2), new Point(x + t / 2, b - t / 2), new Point(x, b), new Point(x - t / 2, b - t / 2), new Point(x - t / 2, a + t / 2) };
            }
            return new Dictionary<char, Point[]>
            {
                ['a'] = Hz(t / 2), ['g'] = Hz(h / 2), ['d'] = Hz(h - t / 2),
                ['f'] = Vt(t / 2, t / 2, h / 2), ['b'] = Vt(w - t / 2, t / 2, h / 2),
                ['e'] = Vt(t / 2, h / 2, h - t / 2), ['c'] = Vt(w - t / 2, h / 2, h - t / 2),
            };
        }

        static void Poly(StreamGeometryContext c, IList<Point> p)
        {
            c.BeginFigure(p[0], true, true);
            c.PolyLineTo(p.Skip(1).ToList(), false, false);
        }
        static void Box(StreamGeometryContext c, double x, double y, double d) =>
            Poly(c, new[] { new Point(x, y), new Point(x + d, y), new Point(x + d, y + d), new Point(x, y + d) });

        public static void Paths(string s, double x, double y, double h, GeometryGroup lit, GeometryGroup ghost, bool colonOn = true, double track = 0, GeometryGroup colonLit = null)
        {
            double sp = Math.Max(Sp + track, .02), colon = Math.Max(Colon + track / 2, .2), cx = x;
            var polys = Polys(h);
            StreamGeometry gl = new StreamGeometry { FillRule = FillRule.Nonzero }, gg = new StreamGeometry { FillRule = FillRule.Nonzero }, gc = new StreamGeometry();
            using (var cl = gl.Open())
            using (var cg = gg.Open())
            using (var cc = gc.Open())
                foreach (var ch in s)
                {
                    if (ch == ':')
                    {
                        var d = h * T * .95;
                        foreach (var fy in new[] { .32, .68 })
                            Box(colonOn ? colonLit != null ? cc : cl : cg, cx + h * colon / 2 + (h - h * fy) * Lean - d / 2, y + h * fy - d / 2, d);
                        cx += h * colon;
                    }
                    else if (ch == '.')
                    {
                        var d = h * T * 1.05;
                        Box(cl, cx - h * sp / 2 - d / 2 + d / 2 * Lean, y + h - d, d);
                    }
                    else
                    {
                        map.TryGetValue(ch, out var on);
                        foreach (var p in polys)
                            Poly((on ?? "").IndexOf(p.Key) >= 0 ? cl : cg, p.Value.Select(q => new Point(cx + q.X + (h - q.Y) * Lean, y + q.Y)).ToList());
                        cx += h * W + h * sp;
                    }
                }
            lit.Children.Add(gl); ghost.Children.Add(gg); colonLit?.Children.Add(gc);
        }

        public static double PercentWidth(double h) => h * .5 + h * Lean;
        public static void Percent(double x, double y, double h, GeometryGroup into)
        {
            double t = h * T, w = h * .5, d = t * 1.35;
            Point P(double a, double b) => new Point(x + a + (h - b) * Lean, y + b);
            var g = new StreamGeometry();
            using (var c = g.Open())
            {
                Poly(c, new[] { P(0, 0), P(d, 0), P(d, d), P(0, d) });
                Poly(c, new[] { P(w - d, h - d), P(w, h - d), P(w, h), P(w - d, h) });
                Poly(c, new[] { P(w - t * .9, 0), P(w, 0), P(t * .9, h), P(0, h) });
            }
            into.Children.Add(g);
        }
    }

    // ---- 14-세그먼트 (날짜). 세그먼트로 못 쓰는 문자는 일반 서체를 같은 높이에 맞춤 ----

    static class Seg14
    {
        public const double T = .10, W = .60, Sp = .24, Space = .40;
        static readonly Dictionary<char, string> map = new Dictionary<char, string>
        {
            ['0'] = "abcdefkl", ['1'] = "bck", ['2'] = "abghed", ['3'] = "abghcd", ['4'] = "fghbc", ['5'] = "afghcd", ['6'] = "afedcgh",
            ['7'] = "abc", ['8'] = "abcdefgh", ['9'] = "abcdfgh", ['A'] = "abcefgh", ['B'] = "abcdhjm", ['C'] = "adef", ['D'] = "abcdjm",
            ['E'] = "adefg", ['F'] = "aefg", ['G'] = "acdefh", ['H'] = "bcefgh", ['I'] = "adjm", ['J'] = "bcde", ['K'] = "efgkn",
            ['L'] = "def", ['M'] = "bcefik", ['N'] = "bcefin", ['O'] = "abcdef", ['P'] = "abefgh", ['Q'] = "abcdefn", ['R'] = "abefghn",
            ['S'] = "acdfgh", ['T'] = "ajm", ['U'] = "bcdef", ['V'] = "efkl", ['W'] = "bcefln", ['X'] = "ikln", ['Y'] = "ikm", ['Z'] = "adkl",
            ['-'] = "gh", ['/'] = "kl", ['.'] = "", [','] = "", [':'] = "",
        };

        static IEnumerable<string> Runs(string s)
        {
            var buf = "";
            foreach (var ch in s)
            {
                if (ch != ' ' && !map.ContainsKey(ch)) { buf += ch; continue; }
                if (buf != "") { yield return buf; buf = ""; }
                yield return ch.ToString();
            }
            if (buf != "") yield return buf;
        }
        static bool IsSeg(string r) => r.Length == 1 && map.ContainsKey(r[0]);

        /// 문자 체계별 기준 글자: 부호를 뺀 글자 몸통 높이를 세그먼트 높이에 맞춘다
        static string Reference(string s)
        {
            foreach (int u in s)
            {
                if (u >= 0xAC00 && u <= 0xD7A3) return "월일가";
                if (u >= 0x3040 && u <= 0x9FFF) return "月日年";
                if (u >= 0x0400 && u <= 0x04FF) return "ПНЕ";
                if (u >= 0x0E00 && u <= 0x0E7F) return "กนม";
                if (u >= 0x0900 && u <= 0x097F) return "कमन";
            }
            return "HXE";
        }
        public static Glyphs.Outline Fallback(string s, double h, Lang l, out double baseline)
        {
            var box = Glyphs.Make(Reference(s), 100, FontWeights.Medium, l).Box;
            var size = 100 * h / Math.Max(box.Height, 1);
            baseline = -box.Top * size / 100;
            return Glyphs.Make(s, size, FontWeights.Medium, l);
        }

        public static double Width(string s, double h, Lang l)
        {
            double x = 0, last = 0;
            foreach (var r in Runs(s))
            {
                if (r == ".") { x += h * .16; last = h * .04; }
                else if (r == ":") { x += h * .24; last = h * .04; }
                else if (r == " ") { x += h * Space; last = 0; }
                else if (IsSeg(r)) { x += h * (W + Sp); last = h * Sp; }
                else { x += Fallback(r, h, l, out _).Width + h * .12; last = h * .12; }
            }
            return Math.Max(0, x - last) + h * Seg.Lean;
        }

        /// 글자 몸통 위로 솟는 부호(태국어 성조 등)의 높이
        public static double Overhang(string s, double h, Lang l) => Runs(s).Where(r => r != " " && !IsSeg(r))
            .Select(r => { var o = Fallback(r, h, l, out var b); return o.Box.IsEmpty ? 0 : -(o.Box.Top + b); }).DefaultIfEmpty(0).Max(v => Math.Max(0, v));

        public static void Paths(string s, double x, double y, double h, Lang lang, GeometryGroup lit, GeometryGroup ghost, GeometryGroup text)
        {
            double tt = h * T, w = h * W, x0 = tt / 2, x1 = w - tt / 2, y0 = tt / 2, y1 = h - tt / 2, ym = h / 2, xc = w / 2, cx = x;
            var lines = new Dictionary<char, (Point, Point)>
            {
                ['a'] = (new Point(x0, y0), new Point(x1, y0)), ['d'] = (new Point(x0, y1), new Point(x1, y1)),
                ['f'] = (new Point(x0, y0), new Point(x0, ym)), ['e'] = (new Point(x0, ym), new Point(x0, y1)),
                ['b'] = (new Point(x1, y0), new Point(x1, ym)), ['c'] = (new Point(x1, ym), new Point(x1, y1)),
                ['g'] = (new Point(x0, ym), new Point(xc, ym)), ['h'] = (new Point(xc, ym), new Point(x1, ym)),
                ['j'] = (new Point(xc, y0), new Point(xc, ym)), ['m'] = (new Point(xc, ym), new Point(xc, y1)),
                ['i'] = (new Point(x0, y0), new Point(xc, ym)), ['k'] = (new Point(x1, y0), new Point(xc, ym)),
                ['l'] = (new Point(xc, ym), new Point(x0, y1)), ['n'] = (new Point(xc, ym), new Point(x1, y1)),
            };
            Point P(Point p) => new Point(cx + p.X + (h - p.Y) * Seg.Lean, y + p.Y);
            StreamGeometry gl = new StreamGeometry(), gg = new StreamGeometry();
            using (var cl = gl.Open())
            using (var cg = gg.Open())
                foreach (var r in Runs(s))
                {
                    if (r == ".")
                    {
                        // 길이 0 에 가까운 둥근 획 = 점
                        var p = P(new Point(h * .02, h - tt * .55));
                        cl.BeginFigure(p, false, false); cl.LineTo(new Point(p.X + .01, p.Y), true, false);
                        cx += h * .16;
                    }
                    else if (r == ":")
                    {
                        foreach (var fy in new[] { .3, .75 })
                        {
                            var p = P(new Point(h * .04, h * fy));
                            cl.BeginFigure(p, false, false); cl.LineTo(new Point(p.X + .01, p.Y), true, false);
                        }
                        cx += h * .24;
                    }
                    else if (r == " ") cx += h * Space;
                    else if (IsSeg(r))
                    {
                        foreach (var k in lines)
                        {
                            Point a = k.Value.Item1, b = k.Value.Item2;
                            var v = b - a; var len = v.Length;
                            var g = tt * (v.X != 0 && v.Y != 0 ? 1.25 : .85);
                            v /= len;
                            var c = map[r[0]].IndexOf(k.Key) >= 0 ? cl : cg;
                            c.BeginFigure(P(a + v * g), false, false);
                            c.LineTo(P(b - v * g), true, false);
                        }
                        cx += h * (W + Sp);
                    }
                    else
                    {
                        var o = Fallback(r, h, lang, out var bl);
                        text.Children.Add(Glyphs.Moved(o.Geo, cx + h * .02, y + bl));
                        cx += o.Width + h * .12;
                    }
                }
            var pen = new Pen(Brushes.Black, tt) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round };
            lit.Children.Add(gl.GetWidenedPathGeometry(pen, h * .005, ToleranceType.Absolute));
            ghost.Children.Add(gg.GetWidenedPathGeometry(pen, h * .005, ToleranceType.Absolute));
        }
    }

    /// 오전/오후 라벨: 실제 윤곽을 재어 세로 가운데(y=0)에 맞춤
    static class AmPmLabels
    {
        public static (Geometry[] geos, double width) Make(string[] labels, double size, Lang l)
        {
            Glyphs.Outline[] Build(double s) => labels.Select(t => Glyphs.Make(t, s, FontWeights.SemiBold, l)).ToArray();
            var made = Build(size);
            var k = Math.Min(1, Math.Min(size * 4 / Math.Max(made.Max(m => m.Width), 1), size * 1.15 / Math.Max(made.Max(m => m.Box.Height), 1)));
            if (k < 1) made = Build(size * k);
            return (made.Select(m => Glyphs.Moved(m.Geo, 0, -(m.Box.Top + m.Box.Height / 2))).ToArray(), made.Max(m => m.Width));
        }
    }

    // ---- 배치 ----

    sealed class ClockLayout
    {
        public double Fs, H, Hs, Px, Py, AmPmW, DayW, HmW, SecW, DateH, DateW, DateSegH, ProgH, Width, Height, Radius, AgendaH;
        public AgendaText.Fitted Agenda;     // 일정 줄
        public double RowH, IconW, ExtraX;   // 아래 줄: 글자 높이, 앞 아이콘 칸, 뒤(아이콘+글자) 시작 위치
        public bool Row, Bar;

        public ClockLayout(Prefs p, ClockTime t, double fontSize)
        {
            Fs = fontSize;
            H = p.Digital ? Fs * .85 : Fs * .78;
            Hs = H * (p.Digital ? .5 : .55);
            Px = Math.Max(H * .42, 12); Py = Math.Max(H * .36, 8);
            if (p.Digital)
            {
                HmW = Seg.Width(t.Main, H, p.LetterSpacing);
                SecW = t.Small != null ? Seg.Width(t.Small, Hs, p.LetterSpacing) : 0;
            }
            else
            {
                HmW = Glyphs.Digits(t.Main, H, FontWeights.SemiBold, p.LetterSpacing * H * .6, 0, 0, null);
                SecW = t.Small != null ? Glyphs.Digits(t.Small, Hs, FontWeights.Medium, p.LetterSpacing * Hs * .6, 0, 0, null) : 0;
            }
            if (t.Day != null) DayW = DayNum(p, t.Day) + H * .10 + (p.Digital ? Seg.Width("d", Hs * .8) : Glyphs.Make("d", Glyphs.SizeForCap(Hs * .8), FontWeights.Medium, Lang.Find("en")).Width) + H * .34;
            if (t.AmPm.Length > 0) AmPmW = AmPmLabels.Make(t.AmPm, Math.Max(H * .30, 10) * (p.Digital ? 1 : 1.1), p.UiLang).width + H * .22;
            Row = t.Mode != Mode.Clock || p.ShowsDateRow || t.Extra != null;
            if (Row)
            {
                if (p.Digital)
                {
                    RowH = DateSegH = Math.Max(Fs * .24, 8);
                    var gap = Math.Max(Fs * .16, 6);
                    DateH = DateSegH + Math.Max(gap, Seg14.Overhang(t.DateText, DateSegH, t.RowLang) + gap * .6);
                }
                else { RowH = Math.Round(Fs * .3) * .72; DateH = Fs * .34 + 8; }
                double W(string s) => string.IsNullOrEmpty(s) ? 0 : p.Digital ? Seg14.Width(s, DateSegH, t.RowLang) : Glyphs.Make(s, Math.Round(Fs * .3), FontWeights.Medium, t.RowLang).Width;
                IconW = t.LabelIcon != null ? RowH * 1.9 : 0;
                var label = W(t.DateText);
                ExtraX = IconW + label + (label > 0 ? RowH * 1.2 : 0);
                DateW = t.Extra != null ? ExtraX + (t.ExtraIcon != null ? RowH * 1.7 : 0) + W(t.Extra) : IconW + label;
            }
            Bar = t.Mode == Mode.Timer || t.Mode == Mode.Clock && p.Progress;
            if (Bar) ProgH = t.Mode == Mode.Timer ? H * .2 + Math.Max(H * .12, 4) + H * .06 : H * .32 + Math.Max(H * .30, 11);
            var inner = Math.Max(AmPmW + DayW + HmW + (t.Small != null ? H * .22 + SecW : 0), DateW);
            if (t.Agenda.Count > 0)
            {
                // 시계 폭은 그대로 두고 글자를 맞춤. 짧은 제목도 못 들어갈 때만 넓어짐
                var size = Math.Max(Fs * .27, 9);
                Agenda = AgendaText.Fit(t.Agenda, size, inner);
                AgendaH = size * .74 + Math.Max(Fs * .24, 7) + Agenda.Size * 1.35 * (Agenda.Lines.Count - 1);
                inner = Math.Max(inner, Agenda.Width);
            }
            Width = Math.Ceiling(Px * 2 + inner);
            Height = Math.Ceiling(Py * 2 + H + DateH + AgendaH + ProgH);
            Radius = RadiusFor(p, Fs);
        }

        /// 시계와 위아래에 붙는 판이 함께 쓰는 모서리. 높이가 낮은 판은 반원까지만
        public static double RadiusFor(Prefs p, double clockFont, double height = double.PositiveInfinity) => Math.Min(Math.Max(.28 * clockFont * (p.Digital ? .85 : .78), 8), height / 2);

        public double DayNum(Prefs p, string day) => p.Digital ? Seg.Width(day, H, p.LetterSpacing) : Glyphs.Digits(day, H, FontWeights.SemiBold, 0, 0, 0, null);
    }

    // ---- 그리기 ----

    sealed class Layer : FrameworkElement
    {
        public Action<DrawingContext> Draw;
        protected override void OnRender(DrawingContext dc) => Draw?.Invoke(dc);
    }

    /// 번지는 빛. 작게 그려 흐리게 한 뒤 확대해서, 전체화면에서도 흐림 반경 한도(100)와 부하에 걸리지 않게 한다.
    sealed class GlowLayer : Decorator
    {
        readonly Layer inner = new Layer();
        readonly BlurEffect blur = new BlurEffect { KernelType = KernelType.Gaussian, RenderingBias = RenderingBias.Performance };
        readonly MatrixTransform at = new MatrixTransform();
        readonly Canvas host = new Canvas { IsHitTestVisible = false };

        public GlowLayer()
        {
            host.Width = host.Height = inner.Width = inner.Height = 0;   // 첫 그리기 전에도 배치가 되도록
            inner.Effect = blur;
            host.Children.Add(inner);
            host.CacheMode = new BitmapCache(1);
            host.RenderTransform = at;
            host.HorizontalAlignment = HorizontalAlignment.Left; host.VerticalAlignment = VerticalAlignment.Top;
            Child = host;
            IsHitTestVisible = false;
        }

        string shown;

        /// key 가 같으면 다시 그리지 않음. area 는 빛을 내는 도형의 범위
        public void Set(string key, Rect area, double sigma, Action<DrawingContext> draw)
        {
            if (key == shown) return;
            shown = key;
            Visibility = draw == null || area.IsEmpty ? Visibility.Collapsed : Visibility.Visible;
            if (Visibility != Visibility.Visible) { inner.Draw = null; return; }
            var radius = sigma * 2.6;
            var k = Math.Max(1, Math.Ceiling(radius / 36));
            area.Inflate(radius + 2, radius + 2);
            at.Matrix = new Matrix(k, 0, 0, k, area.X, area.Y);
            blur.Radius = radius / k;
            host.Width = inner.Width = area.Width / k; host.Height = inner.Height = area.Height / k;
            inner.Draw = dc => { dc.PushTransform(new MatrixTransform(1 / k, 0, 0, 1 / k, -area.X / k, -area.Y / k)); draw(dc); dc.Pop(); };
            inner.InvalidateVisual(); InvalidateArrange();
        }
        protected override Size MeasureOverride(Size s) { Child.Measure(new Size(double.PositiveInfinity, double.PositiveInfinity)); return new Size(0, 0); }
        protected override Size ArrangeOverride(Size s) { Child.Arrange(new Rect(0, 0, host.Width, host.Height)); return s; }
    }

    sealed class ClockView : Grid
    {
        readonly Layer back = new Layer(), main = new Layer();
        readonly Grid glows = new Grid { IsHitTestVisible = false };
        readonly GlowLayer ambient = new GlowLayer();
        readonly GlowLayer[] wide = Enumerable.Range(0, 7).Select(_ => new GlowLayer()).ToArray(), near = Enumerable.Range(0, 7).Select(_ => new GlowLayer()).ToArray();
        string dateKey; GeometryGroup dateLit, dateOffCached;
        public bool Chrome = true, Active;
        public double BackgroundOpacity = 1;

        public ClockView()
        {
            foreach (var g in new[] { ambient }.Concat(wide).Concat(near)) glows.Children.Add(g);
            Children.Add(back); Children.Add(glows); Children.Add(main);
            main.IsHitTestVisible = false;
            SnapsToDevicePixels = false;
        }

        static GeometryGroup Group() => new GeometryGroup { FillRule = FillRule.Nonzero };

        public void Update(Prefs p, ClockTime t, ClockLayout L)
        {
            Width = L.Width; Height = L.Height;
            var th = p.Theme;
            var neon = p.GlowStrength * (th.Glow ? 1 : th.IsLight ? .3 : .5);
            var rect = new Rect(.5, .5, L.Width - 1, L.Height - 1);

            back.Draw = dc =>
            {
                if (!Chrome) return;
                // 둥근 모서리 바깥도 거의 투명하게 칠해, 모서리를 잡아 크기를 바꿀 수 있게 함 (완전히 투명하면 클릭이 뒤로 통과)
                dc.DrawRectangle(U.Hex(0, 1 / 255.0).Brush(), null, new Rect(0, 0, L.Width, L.Height));
                dc.DrawRoundedRectangle(th.Bg.Alpha(BackgroundOpacity).Brush(), new Pen(th.Stroke.Alpha(th.StrokeOpacity).Brush(), 1), rect, L.Radius, L.Radius);
                if (Active)
                {
                    var r = rect; r.Inflate(-1, -1);
                    dc.DrawRoundedRectangle(null, new Pen(U.Hex(0x0A84FF, .75).Brush(), 2), r, L.Radius - 1, L.Radius - 1);
                }
            };

            GeometryGroup fg = Group(), fgOff = Group(), sec = Group(), secOff = Group(), amOff = Group(), amPlain = Group(), unit = Group(),
                date = Group(), dateOff = Group(), extra = Group(), extraOff = Group(), prog = Group(), progOff = Group(), progGhost = Group(), progText = Group(), marks = Group(), colonDim = Group(), colon = Group();
            double x = L.Px, y = L.Py;

            if (t.AmPm.Length > 0)
            {
                var s = Math.Max(L.H * .30, 10);
                var (geos, _) = AmPmLabels.Make(t.AmPm, p.Digital ? s : s * 1.1, p.UiLang);
                if (p.Digital)
                    for (int i = 0; i < 2; i++)
                        (i == 1 == t.IsPm ? fg : amOff).Children.Add(Glyphs.Moved(Plain(geos[i]), x, y + L.H / 2 + (i - .5) * s * 1.3));
                else amPlain.Children.Add(Glyphs.Moved(Plain(geos[t.IsPm ? 1 : 0]), x, y + s * .6));
                x += L.AmPmW;
            }

            var lit = new Rect(x, y, L.DayW + L.HmW + (t.Small != null ? L.H * .22 + L.SecW : 0), L.H);
            // 일 (큰 숫자 + 작은 d)
            if (t.Day != null)
            {
                double ux = x + L.DayNum(p, t.Day) + L.H * .10, uh = L.Hs * .8;
                if (p.Digital)
                {
                    Seg.Paths(t.Day, x, y, L.H, fg, fgOff, true, p.LetterSpacing);
                    Seg.Paths("d", ux, y + L.H - uh, uh, unit, Group());
                }
                else
                {
                    Glyphs.Digits(t.Day, L.H, FontWeights.SemiBold, 0, x, y + L.H, fg);
                    unit.Children.Add(Glyphs.Moved(Glyphs.Make("d", Glyphs.SizeForCap(uh), FontWeights.Medium, Lang.Find("en")).Geo, ux, y + L.H));
                }
                x += L.DayW;
            }

            var sx = x + L.HmW + L.H * .22;
            if (p.Digital)
            {
                Seg.Paths(t.Main, x, y, L.H, fg, fgOff, t.ColonOn, p.LetterSpacing, colon);
                if (t.Small != null) Seg.Paths(t.Small, sx, y + L.H - L.Hs, L.Hs, sec, secOff, true, p.LetterSpacing);
            }
            else
            {
                double b = y + L.H, k = p.LetterSpacing * L.H * .6, cx = x;
                var parts = t.Main.Split(':');
                for (int i = 0; i < parts.Length; i++)
                {
                    if (i > 0) cx += Glyphs.Digits(":", L.H, FontWeights.SemiBold, k, cx, b, t.ColonOn ? colon : colonDim) + k;
                    cx += Glyphs.Digits(parts[i], L.H, FontWeights.SemiBold, k, cx, b, fg) + k;
                }
                if (t.Small != null) Glyphs.Digits(t.Small, L.Hs, FontWeights.Medium, p.LetterSpacing * L.Hs * .6, sx, b, sec);
            }

            var by = y + L.H;
            if (L.Row)
            {
                var top = p.Digital ? by + L.DateH - L.RowH : by + L.Fs * .34 + 4 - L.RowH;
                void Icon(string name, double x0, GeometryGroup into)
                {
                    var g = Icons.Get(name).Clone(); var k = L.RowH * 1.35 / 56;
                    g.Transform = new MatrixTransform(k, 0, 0, k, x0 + L.RowH * .65, top + L.RowH / 2);
                    into.Children.Add(g);
                }
                void Text(string s, double x0, GeometryGroup on, GeometryGroup off)
                {
                    if (string.IsNullOrEmpty(s)) return;
                    if (p.Digital) Seg14.Paths(s, x0, top, L.RowH, t.RowLang, on, off, on);
                    else on.Children.Add(Glyphs.Moved(Glyphs.Make(s, Math.Round(L.Fs * .3), FontWeights.Medium, t.RowLang).Geo, x0, top + L.RowH));
                }
                var dk = string.Join("|", t.DateText, t.LabelIcon, p.Digital, t.RowLang.Id, L.Fs, by, L.DateH);
                if (dk == dateKey) { date = dateLit; dateOff = dateOffCached; }
                else
                {
                    if (t.LabelIcon != null) Icon(t.LabelIcon, L.Px, date);
                    Text(t.DateText, L.Px + L.IconW, date, dateOff);
                }
                dateKey = dk; dateLit = date; dateOffCached = dateOff;
                if (t.Extra != null)
                {
                    var ex = L.Px + L.ExtraX;
                    if (t.ExtraIcon != null) { Icon(t.ExtraIcon, ex, extra); ex += L.RowH * 1.7; }
                    Text(t.Extra, ex, extra, extraOff);
                }
                by += L.DateH;
            }
            var plan = Group();
            if (L.Agenda != null)
            {
                for (int i = 0; i < L.Agenda.Lines.Count; i++)
                    plan.Children.Add(Glyphs.Moved(Glyphs.Make(L.Agenda.Lines[i], L.Agenda.Size, FontWeights.Medium, p.UiLang).Geo, L.Px, by + L.AgendaH - L.Agenda.Size * 1.35 * (L.Agenda.Lines.Count - 1 - i)));
                by += L.AgendaH;
            }
            if (L.Bar)
            {
                if (t.Mode == Mode.Timer) TimerBar(p, t, L, by + L.H * .2, prog, progOff, marks);
                else Progress(p, t, L, by, prog, progOff, progGhost, progText);
            }

            var dateColor = th.Glow && p.Digital ? th.Fg : th.Date;
            var dateOpacity = th.Glow && p.Digital ? .85 : 1;
            var extraColor = t.Mode == Mode.Clock ? th.Fg : th.Sec;
            Brush bFg = th.Fg.Alpha(t.Dim).Brush(), bSec = th.Sec.Alpha(t.Dim).Brush(), full = th.Fg.Brush();
            foreach (var g in new[] { fg, fgOff, sec, secOff, amOff, amPlain, unit, date, dateOff, extra, extraOff, prog, progOff, progGhost, progText, marks, colonDim, colon, plan }) if (!g.IsFrozen) g.Freeze();

            main.Draw = dc =>
            {
                dc.DrawGeometry(th.Fg.Alpha(Math.Min(.6, .16 * p.GhostScale)).Brush(), null, amOff);
                dc.DrawGeometry(th.Fg.Alpha(th.Ghost).Brush(), null, fgOff);
                dc.DrawGeometry(th.Sec.Alpha(th.Ghost).Brush(), null, secOff);
                dc.DrawGeometry(dateColor.Alpha(th.Ghost * .8).Brush(), null, dateOff);
                dc.DrawGeometry(extraColor.Alpha(th.Ghost * .8).Brush(), null, extraOff);
                dc.DrawGeometry(th.Fg.Alpha(p.Digital ? th.Ghost * 1.4 : .14).Brush(), null, progOff);
                dc.DrawGeometry(th.Fg.Alpha(th.Ghost).Brush(), null, progGhost);
                dc.DrawGeometry(th.Fg.Alpha(.2).Brush(), null, colonDim);
                dc.DrawGeometry(bSec, null, amPlain);
                dc.DrawGeometry(bFg, null, fg);
                dc.DrawGeometry(bFg, null, colon);
                dc.DrawGeometry(bSec, null, unit);
                dc.DrawGeometry(bSec, null, sec);
                dc.DrawGeometry(dateColor.Alpha(dateOpacity).Brush(), null, date);
                dc.DrawGeometry(extraColor.Brush(), null, extra);
                dc.DrawGeometry(dateColor.Alpha(th.Glow && p.Digital ? .9 : 1).Brush(), null, plan);
                dc.DrawGeometry(full, null, prog);
                dc.DrawGeometry(th.Sec.Brush(), null, progText);
                dc.DrawGeometry(th.Date.Brush(), null, marks);
                // 끝남: 판 전체 깜빡임 · 미리 알림: 테두리
                void Ring(Brush fill, double a, double w, double inset)
                {
                    var r = rect; r.Inflate(-inset, -inset);
                    if (fill != null) dc.DrawRoundedRectangle(fill, null, rect, L.Radius, L.Radius);
                    dc.DrawRoundedRectangle(null, new Pen(th.Fg.Alpha(a).Brush(), w), r, L.Radius - inset, L.Radius - inset);
                }
                if (t.Flash) Ring(th.Fg.Alpha(.22).Brush(), .8, 3, 1.5);
                else if (t.Pulse) Ring(null, .6, 2, 1);
            };

            glows.Clip = Chrome ? new RectangleGeometry(rect, L.Radius, L.Radius) : null;
            // 빛은 부분별로 나눠, 초가 바뀌면 초만, 콜론이 깜빡이면 콜론만 다시 흐리게 계산한다
            var look = string.Join("|", neon, p.ThemeName, p.Digital, p.LetterSpacing, t.Mode, L.Row, L.Bar, L.Width, L.Height, L.AmPmW, L.DayW, L.HmW, L.Fs);
            void Glow(int i, string key, double sigma, double wideA, double nearA, params (Geometry g, Color c)[] parts)
            {
                var area = Rect.Empty;
                foreach (var q in parts) area.Union(q.g.Bounds);
                Action<DrawingContext> Paint(double a) => dc => { foreach (var q in parts) dc.DrawGeometry(q.c.Alpha(a).Brush(), null, q.g); };
                wide[i].Set(look + "|" + key, area, sigma * (2.5 + 1.5 * neon), neon > 0 ? Paint(wideA) : null);
                near[i].Set(look + "|" + key, area, sigma * (.7 + .3 * neon), neon > 0 ? Paint(nearA) : null);
            }
            double ra = Math.Max(L.H * .09, 1.5), rb = Math.Max(L.Hs * .09, 1.5), wa = Math.Min(.95, .45 * neon), na = Math.Min(.9, .6 * neon), dim = t.Dim;
            ambient.Set(look + dim, lit, L.H * .75, neon > 0 ? dc => dc.DrawRoundedRectangle(th.Fg.Alpha(Math.Min(.35, .11 * neon) * dim).Brush(), null, lit, L.H * .3, L.H * .3) : (Action<DrawingContext>)null);
            Glow(0, t.Day + "/" + t.Main + string.Join("/", t.AmPm) + t.IsPm + dim, ra, wa * dim, na * dim, (fg, th.Fg), (unit, th.Sec));
            Glow(1, (t.ColonOn ? "on" : "off") + dim, ra, wa * dim, na * dim, (colon, th.Fg));
            Glow(2, t.Small + "/" + dim, rb, wa * dim, na * dim, (sec, th.Sec));
            Glow(3, dateKey, rb, wa, na, (p.Digital ? date : Geometry.Empty, dateColor));
            Glow(4, t.Extra, rb, wa, na, (p.Digital ? extra : Geometry.Empty, extraColor));
            Glow(5, !L.Bar ? "" : t.Mode == Mode.Timer ? Math.Round(t.Bar * 500).ToString() : Math.Round(t.DayFraction * 1000).ToString(), rb, wa, na, (p.Digital ? prog : Geometry.Empty, th.Fg));

            Glow(6, L.Agenda == null ? "" : string.Join("\n", L.Agenda.Lines), Math.Max((L.Agenda?.Size ?? 0) * .05, .5), wa, na, (p.Digital ? plan : Geometry.Empty, dateColor));

            back.InvalidateVisual(); main.InvalidateVisual();
        }

        /// 타이머 막대: 20칸(디지털) 또는 얇은 바. 남은 만큼 켜지고 미리 알림 시점에 눈금
        static void TimerBar(Prefs p, ClockTime t, ClockLayout L, double y, GeometryGroup on, GeometryGroup off, GeometryGroup marks)
        {
            double x = L.Px, w = L.Width - L.Px * 2, ch = Math.Max(L.H * .12, 4);
            void Box(GeometryGroup g, double bx, double by, double bw, double bh, double r) { if (bw > 0) g.Children.Add(new RectangleGeometry(new Rect(bx, by, bw, bh), r, r)); }
            if (p.Digital)
            {
                const int n = 20;
                double g = Math.Max(1.5, w * .008), cw = (w - g * (n - 1)) / n;
                for (int i = 0; i < n; i++)
                {
                    Box(off, x + i * (cw + g), y, cw, ch, .6);
                    Box(on, x + i * (cw + g), y, cw * U.Clamp(t.Bar * n - i, 0, 1), ch, .6);
                }
            }
            else
            {
                var bh = Math.Max(L.H * .09, 3);
                Box(off, x, y + (ch - bh) / 2, w, bh, bh / 2); Box(on, x, y + (ch - bh) / 2, w * t.Bar, bh, bh / 2);
            }
            foreach (var m in t.Marks) Box(marks, x + w * m - .75, y - ch * .6, 1.5, ch * 2.2, .75);
        }

        /// 이미 옮긴 도형을 한 번 더 옮길 수 있게 묶음
        static Geometry Plain(Geometry g) { var q = new GeometryGroup { FillRule = FillRule.Nonzero }; q.Children.Add(g); return q; }

        static void Progress(Prefs p, ClockTime t, ClockLayout L, double y, GeometryGroup on, GeometryGroup off, GeometryGroup ghost, GeometryGroup label)
        {
            double pct = t.DayFraction * 100, fs = Math.Max(L.H * .30, 11), lh = fs * .78, w = L.Width - L.Px * 2, x = L.Px;
            var num = ((int)pct).ToString(CultureInfo.InvariantCulture);
            var cy = y + L.H * .32 + fs * .5;
            void Bar(GeometryGroup g, double bx, double bw, double bh, double r)
            { if (bw > 0) g.Children.Add(new RectangleGeometry(new Rect(bx, cy - bh / 2, bw, bh), r, r)); }
            if (p.Digital)
            {
                var lw = Seg.Width(num, lh) + lh * .18 + Seg.PercentWidth(lh);
                var bw = w - lw - Math.Max(L.H * .25, 8);
                const int n = 24;
                double g = Math.Max(1.5, bw * .008), cw = (bw - g * (n - 1)) / n, ch = Math.Max(L.H * .12, 4);
                for (int i = 0; i < n; i++)
                {
                    Bar(off, x + i * (cw + g), cw, ch, .6);
                    Bar(on, x + i * (cw + g), cw * U.Clamp(pct / 100 * n - i, 0, 1), ch, .6);
                }
                Seg.Paths(num, x + w - lw, cy - lh / 2, lh, on, ghost);
                Seg.Percent(x + w - lw + Seg.Width(num, lh) + lh * .18, cy - lh / 2, lh, on);
            }
            else
            {
                var o = Glyphs.Make(num + "%", fs, FontWeights.SemiBold, Lang.Find("en"));
                double bw = w - o.Width - Math.Max(L.H * .25, 8), bh = Math.Max(L.H * .09, 3);
                Bar(off, x, bw, bh, bh / 2);
                Bar(on, x, bw * pct / 100, bh, bh / 2);
                label.Children.Add(Glyphs.Moved(o.Geo, x + w - o.Width, cy + fs * .36));
            }
        }
    }
}
