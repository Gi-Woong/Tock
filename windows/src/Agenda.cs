using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text;
using System.Windows;
using System.Windows.Threading;

namespace Tock
{
    /// 일정. 시각은 1970년부터의 초 (시간대를 바꿔도 같은 순간을 가리킴)
    sealed class AgendaItem
    {
        public string Id, Title;
        public double Start;
        public double? End;
    }

    /// 시계 아래에 쓸 한 줄
    sealed class AgendaLine
    {
        public string Label, Time, Title;   // "다음" / "지금" · "16:00", 진행 중이면 "~17:00"
        public string Left;                 // "52분 후". 막 시작했으면 null
        public string Key => Label + "\t" + Time + "\t" + Title + "\t" + Left;
    }

    /// 직접 적은 일정 (settings.ini 에 저장)
    sealed class Agenda
    {
        public static readonly Agenda I = new Agenda();
        /// 이 시간 안에 시작하는 일정만 시계에 표시 · 시작한 뒤 이만큼은 "지금"으로 남김 · 지운 것을 되돌릴 수 있는 시간 (초)
        public const double Horizon = 24 * 3600, Grace = 5 * 60, UndoTime = 5;

        public List<AgendaItem> Items { get; private set; } = new List<AgendaItem>();
        public AgendaItem Removed { get; private set; }
        public event Action Changed;
        readonly Prefs p = Prefs.I;
        readonly DispatcherTimer undo = new DispatcherTimer { Interval = TimeSpan.FromSeconds(UndoTime) };

        Agenda()
        {
            AgendaParser.Word = L10n.Get;
            undo.Tick += (s, e) => { undo.Stop(); Removed = null; Changed?.Invoke(); };
        }

        // ---- 저장 ("시작|끝|이름" 을 ; 로 이음) ----

        static string Escape(string s) => s.Replace("\\", "\\\\").Replace("|", "\\p").Replace(";", "\\s").Replace("\r", " ").Replace("\n", " ");
        static string Unescape(string s)
        {
            var b = new StringBuilder();
            for (int i = 0; i < s.Length; i++)
                if (s[i] == '\\' && i + 1 < s.Length) { i++; b.Append(s[i] == 'p' ? '|' : s[i] == 's' ? ';' : s[i]); }
                else b.Append(s[i]);
            return b.ToString();
        }
        static string Num(double v) => v.ToString("R", CultureInfo.InvariantCulture);
        static double? Num(string s) => double.TryParse(s, NumberStyles.Float, CultureInfo.InvariantCulture, out var v) && v > 0 && v < 2e11 ? v : (double?)null;

        public void Load()
        {
            Items = (p.Raw("agenda.items") ?? "").Split(';').Select(x => x.Split('|')).Where(x => x.Length == 3 && Num(x[0]) != null)
                .Select(x => new AgendaItem { Id = NewId(), Start = Num(x[0]).Value, End = Num(x[1]), Title = Unescape(x[2]) }).OrderBy(e => e.Start).ToList();
            Prune();
        }
        void Store(IEnumerable<AgendaItem> l)
        {
            Items = l.OrderBy(e => e.Start).ToList();
            p.SetRaw("agenda.items", string.Join(";", Items.Select(e => Num(e.Start) + "|" + (e.End is double x ? Num(x) : "") + "|" + Escape(e.Title))));
            Changed?.Invoke();
        }
        static string NewId() => Guid.NewGuid().ToString("N");

        /// 전에 적은 이름 (최근 것부터, 제안용)
        public List<string> Recent => (p.Raw("agenda.titles") ?? "").Split(';').Where(x => x != "").Select(Unescape).ToList();
        void Remember(string t) => p.SetRaw("agenda.titles", string.Join(";", new[] { t }.Concat(Recent.Where(x => x != t)).Take(20).Select(Escape)));

        public string Add(string title, double start, double? end = null)
        {
            var e = new AgendaItem { Id = NewId(), Title = title, Start = start, End = end };
            Remember(title);
            Store(Items.Concat(new[] { e }));
            return e.Id;
        }
        public void Update(string id, string title, double start, double? end = null)
        {
            if (Items.Any(e => e.Id == id)) Store(Items.Where(e => e.Id != id).Concat(new[] { new AgendaItem { Id = id, Title = title, Start = start, End = end } }).ToList());
        }
        public void Remove(string id)
        {
            var e = Items.FirstOrDefault(x => x.Id == id);
            if (e == null) return;
            Removed = e;
            undo.Stop(); undo.Start();
            Store(Items.Where(x => x.Id != id));
        }
        public void UndoRemove()
        {
            var e = Removed;
            if (e == null) return;
            Removed = null; undo.Stop();
            Store(Items.Concat(new[] { e }));
        }
        /// 지난 일정도 오늘 것은 목록에서 볼 수 있게 남김
        public void Prune()
        {
            var limit = Math.Min(Unix(ClockTime.Now(p).Date), Clk.Now() - 3600);
            if (Items.Any(e => e.Start < limit)) Store(Items.Where(e => e.Start >= limit));
        }

        // ---- 시계에 맞춘 시간대 ----

        static TimeZoneInfo Tz => Prefs.I.Zone?.Info ?? TimeZoneInfo.Local;
        public static DateTime Wall(double at) => TimeZoneInfo.ConvertTimeFromUtc(Clk.Utc(at), Tz);
        public static double Unix(DateTime wall)
        {
            var w = DateTime.SpecifyKind(wall, DateTimeKind.Unspecified);
            if (Tz.IsInvalidTime(w)) w = w.AddHours(1);   // 서머타임으로 건너뛴 시각
            return (TimeZoneInfo.ConvertTimeToUtc(w, Tz) - new DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc)).TotalSeconds;
        }

        // ---- 목록 ----

        public sealed class Row { public AgendaItem Item; public bool Gone; }

        /// 오늘 일정(지난 것 포함)과 그 뒤의 일정. 방금 지운 것은 되돌릴 수 있게 제자리에 남김
        public (List<Row> today, List<Row> later) Rows(double now)
        {
            var all = Items.Select(e => new Row { Item = e }).Concat(Removed == null ? new Row[0] : new[] { new Row { Item = Removed, Gone = true } }).OrderBy(r => r.Item.Start).ToList();
            var day = Wall(now).Date;
            bool Today(Row r) => Wall(r.Item.Start).Date == day;
            return (all.Where(Today).ToList(), all.Where(r => !Today(r) && r.Item.Start > now).ToList());
        }

        // ---- 시계에 쓸 줄 ----

        AgendaItem Coming(double now) => Items.FirstOrDefault(e => e.Start > now && e.Start <= now + Horizon);
        public AgendaItem Next(double now)
        {
            var coming = Coming(now);
            var current = Items.LastOrDefault(e => e.Start <= now && now - e.Start < Grace);
            // 막 시작한 일정을 잠깐 보여 주되, 곧 다른 일정이 있으면 그쪽이 먼저
            return current != null && (coming == null || coming.Start - now > Grace) ? current : coming;
        }
        /// 끝나는 시각을 아는 진행 중 일정 (겹치면 나중에 시작한 것)
        public AgendaItem Current(double now) => Items.LastOrDefault(e => e.Start <= now && e.End > now);

        public List<AgendaLine> Lines(double now)
        {
            var o = new List<AgendaLine>();
            if (!p.ShowAgenda) return o;
            AgendaLine Line(AgendaItem e) => new AgendaLine { Label = L10n.Get(e.Start > now ? "다음" : "지금"), Time = ClockTime.EndText(e.Start, p), Title = Name(e), Left = e.Start > now ? LeftText(e.Start - now) : null };
            var c = p.AgendaCurrent ? Current(now) : null;
            if (c == null) { if (Next(now) is AgendaItem n) o.Add(Line(n)); return o; }
            o.Add(new AgendaLine { Label = L10n.Get("지금"), Time = "~" + ClockTime.EndText(c.End.Value, p), Title = Name(c), Left = LeftText(c.End.Value - now, "%@ 남음") });
            if (Coming(now) is AgendaItem x) o.Add(Line(x));
            return o;
        }

        /// "1시간 32분 후", "1:32 후", 초까지면 "1:32:05 후". 초가 없으면 분 단위로 올림
        public static string LeftText(double t, string format = "%@ 후")
        {
            var p = Prefs.I; var sec = p.AgendaSeconds;
            var n = sec ? Math.Max(1, (long)Math.Ceiling(t - .0005)) : Math.Max(1, (long)Math.Ceiling(t / 60 - .00001)) * 60;
            string s;
            if (!p.AgendaDigits) s = TimeFormat.Spoken(n);
            else
            {
                long h = n / 3600, m = n / 60 % 60, x = n % 60;
                s = !sec ? h + ":" + m.ToString("00") : h > 0 ? h + ":" + m.ToString("00") + ":" + x.ToString("00") : m + ":" + x.ToString("00");
            }
            return L10n.Get(format).Replace("%@", s);
        }

        /// 줄바꿈과 그림 문자를 뺌 (시계는 글자 윤곽으로 그려서 컬러 그림 문자를 그릴 수 없음)
        public static string Clean(string s)
        {
            var b = new StringBuilder();
            for (int i = 0; i < s.Length; i++)
            {
                if (char.IsHighSurrogate(s[i]) && i + 1 < s.Length && char.IsLowSurrogate(s[i + 1]))
                {
                    var u = char.ConvertToUtf32(s[i], s[i + 1]);
                    if (u < 0x1F000 || u > 0x1FAFF) b.Append(s, i, 2);
                    i++;
                }
                else if (!char.IsSurrogate(s[i]) && s[i] != '\uFE0F' && s[i] != '\u200D') b.Append(s[i]);
            }
            return string.Join(" ", b.ToString().Split((char[])null, StringSplitOptions.RemoveEmptyEntries));
        }
        public static string Name(AgendaItem e) { var t = Clean(e.Title); return t == "" ? L10n.Get("제목 없는 일정") : t; }

        // ---- 한 줄 입력 ----

        static bool Spoken => Prefs.I.UiLang.Id == "ko" || Prefs.I.UiLang.Id == "en";
        /// 12/20 을 월/일로 읽는 언어 (그 밖에는 일/월)
        static bool MonthFirst => new[] { "ko", "en", "ja", "zh-Hans", "zh-Hant" }.Contains(Prefs.I.UiLang.Id);

        public sealed class Parsed { public string Title; public double Start; public double? End; }
        public static Parsed Parse(string raw)
        {
            var q = new AgendaParser(ClockTime.Now(Prefs.I), MonthFirst, Spoken);
            if (!(q.Parse(raw) is (string title, DateTime start))) return null;
            return new Parsed { Title = title, Start = Unix(start), End = q.End is DateTime e ? Unix(e) : (double?)null };
        }
        public List<Suggestion> Suggest(string raw) => new AgendaSuggest
        {
            Now = ClockTime.Now(p), Lang = p.UiLang.Id, H24 = !p.H12, GuessPM = Spoken, MonthFirst = MonthFirst, Recent = Recent, L = L10n.Get, Short = ShortDay,
        }.For(raw);
        public static string Why(string raw) => L10n.Get(AgendaParser.Repeats(raw) ? "반복 일정은 아직 지원하지 않습니다." : "시각과 이름이 모두 필요합니다.");
        public static string Example => L10n.Get(Spoken ? "예: 오후 3시에 선우와 회의" : MonthFirst ? "예: 16:00 세미나, 12/20 9:30 회의" : "예: 16:00 세미나, 20/12 9:30 회의");

        /// 수정할 때 입력란에 넣는 시각. 다시 읽을 수 있는 꼴: "17:30", "12/20 15:00"
        public static string Editable(double at)
        {
            var d = Wall(at); var time = d.ToString("HH:mm", CultureInfo.InvariantCulture);
            return d.Date == ClockTime.Now(Prefs.I).Date ? time : (MonthFirst ? d.Month + "/" + d.Day : d.Day + "/" + d.Month) + " " + time;
        }
        /// 좁은 자리에 쓰는 날짜: "12.17(목)", "12/17 (Thu)", "17/12 (Do)"
        public static string ShortDay(DateTime d) { var l = Prefs.I.UiLang; return d.ToString(l.Id == "ko" ? "M'.'d'('ddd')'" : MonthFirst ? "M'/'d '('ddd')'" : "d'/'M '('ddd')'", l.Info); }
        /// "오늘", "내일", 그 밖에는 날짜
        public static string Day(double at, bool brief)
        {
            var p = Prefs.I; var d = Wall(at); var n = (d.Date - ClockTime.Now(p).Date).Days;
            return n == 0 ? L10n.Get("오늘") : n == 1 ? L10n.Get("내일") : brief ? ShortDay(d) : ClockTime.FormatDate(d, "monthDay", p.UiLang, true, false);
        }
        public static string When(double at) => Day(at, false) + " " + ClockTime.EndText(at, Prefs.I);
        public static string Describe(Parsed q) => When(q.Start) + (q.End is double e ? "–" + ClockTime.EndText(e, Prefs.I) : "") + "  " + q.Title;
    }

    /// 시계에 그릴 글자 (시계 폭에 맞춤)
    static class AgendaText
    {
        public sealed class Fitted { public List<string> Lines = new List<string>(); public double Size, Width; }
        static double W(string t, double s) => Glyphs.Make(t, s, FontWeights.Medium, Prefs.I.UiLang).Width;

        static string key; static Fitted last;
        /// 여러 줄이면 가장 작은 글자에 맞춰 크기를 같게
        public static Fitted Fit(List<AgendaLine> list, double size, double width)
        {
            var k = string.Join("\n", list.Select(a => a.Key)) + "\n" + Num(size) + " " + Num(width) + Prefs.I.UiLang.Id;
            if (k == key) return last;
            var all = list.Select(a => One(a, size, width, true)).ToList();
            var small = all.Min(f => f.Size);
            if (all.Any(f => f.Size > small)) all = list.Select(a => One(a, small, width, false)).ToList();
            key = k;
            return last = new Fitted { Lines = all.SelectMany(f => f.Lines).ToList(), Size = small, Width = all.Max(f => f.Width) };
        }
        static string Num(double v) => v.ToString("R", CultureInfo.InvariantCulture);

        /// 한 줄에 안 들어가면 글자를 조금 줄임 → 앞말 빼기 → 70%까지 더 줄임 → 남은 시간을 둘째 줄로 → 제목 줄임
        static Fitted One(AgendaLine a, double size, double width, bool shrink)
        {
            double Scaled(double k) => shrink ? Math.Max(size * k, Math.Min(size, 9)) : size;
            var small = Scaled(.85);
            foreach (var (s, label) in new[] { (size, true), (small, true), (small, false), (Scaled(.78), false), (Scaled(.7), false) })
            {
                var t = (label ? a.Label + ": " : "") + a.Time + " " + a.Title + (a.Left != null ? " (" + a.Left + ")" : "");
                if (W(t, s) <= width) return new Fitted { Lines = { t }, Size = s, Width = W(t, s) };
            }
            var c = new StringInfo(a.Title);   // 조합 글자나 서러게이트 가운데를 자르지 않게
            var n = c.LengthInTextElements;
            string Short(int k) => k >= n ? a.Title : c.SubstringByTextElements(0, k).Trim() + "…";
            int lo = Math.Min(2, n), hi = n;
            while (lo < hi) { var mid = (lo + hi + 1) / 2; if (W(a.Time + " " + Short(mid), small) <= width) lo = mid; else hi = mid - 1; }
            var f = new Fitted { Lines = { a.Time + " " + Short(lo) }, Size = small };
            if (a.Left != null) f.Lines.Add(a.Left);
            f.Width = f.Lines.Max(x => W(x, small));
            return f;
        }
    }
}
