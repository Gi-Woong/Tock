using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;

namespace Tock
{
    /// 한국어·영어 문장에서 일정 이름과 시작 시각을 찾음 (맥의 AgendaParser.swift 와 같은 규칙). 기기 안에서 규칙으로만 처리하고 어디에도 보내지 않음.
    /// 시각은 모두 시계에 맞춘 시간대의 벽시계 시각
    sealed class AgendaParser
    {
        readonly DateTime now;
        readonly bool monthFirst, guessPM;   // 12/20 을 월/일로 읽음 · "3:30" 을 오후로 봄
        string s = "";
        /// Parse 뒤에 읽음: 끝나는 시각을 적었으면 ("3시부터 5시까지", "3~5시", "1시간 동안")
        public DateTime? End { get; private set; }
        /// Parse 뒤에 읽음: 오전/오후를 안 적어서 다르게도 읽을 수 있는 시각 (제안용)
        public List<DateTime> Others { get; private set; } = new List<DateTime>();
        (int h, int m, bool exact)? endHour;   // exact: 24시간제나 오전/오후로 적음
        int? length;   // 분

        /// 앱 언어로 쓴 오늘·내일·모레
        public static Func<string, string> Word = k => k;

        public AgendaParser(DateTime now, bool monthFirst, bool guessPM) { this.now = now; this.monthFirst = monthFirst; this.guessPM = guessPM; }

        const RegexOptions Opt = RegexOptions.IgnoreCase | RegexOptions.CultureInvariant;
        static bool Has(string t, string p) => Regex.IsMatch(t, p, Opt);

        /// 반복 일정 (지원하지 않으므로 한 번짜리로 잘못 넣지 않게 거절)
        public static bool Repeats(string raw) =>
            Has(raw, @"(?<!\p{L})(매일|매주|매달|매월|매년|격주)(?!\p{L})|(?<!\p{L})every\s+(other\s+)?(day|week|month|year|morning|afternoon|evening|night|weekday|mon|tue|wed|thu|fri|sat|sun)");

        // ---- 찾기 도구 ----

        static readonly Dictionary<string, Regex> cache = new Dictionary<string, Regex>();
        const string M = "\u0001";   // 시각이 있던 자리

        /// 처음 맞는 곳을 떼어 내고 그룹을 돌려줌
        string[] Take(string pattern, string leaving = " ")
        {
            if (!cache.TryGetValue(pattern, out var re)) cache[pattern] = re = new Regex(pattern, Opt);
            var m = re.Match(s);
            if (!m.Success) return null;
            s = s.Substring(0, m.Index) + leaving + s.Substring(m.Index + m.Length);
            return m.Groups.Cast<Group>().Select(g => g.Value).ToArray();
        }
        bool Cut(string pattern, string leaving = " ") => Take(pattern, leaving) != null;

        /// 앞뒤 빈칸을 빼고, 전각(１５：００)이나 다른 문자 체계의 숫자를 0–9 로
        static string Plain(string raw)
        {
            var b = new StringBuilder();
            foreach (var c in raw.Trim())
                if (c == '\u0001') continue;
                else if (c == '：') b.Append(':');
                else if (c > 127 && CharUnicodeInfo.GetDecimalDigitValue(c) >= 0 && char.IsDigit(c)) b.Append((char)('0' + CharUnicodeInfo.GetDecimalDigitValue(c)));
                else b.Append(c);
            return b.ToString();
        }

        // ---- 숫자와 낱말 ----

        static Dictionary<string, int> Map(string t) => t.Split(' ').Select(x => x.Split(':')).ToDictionary(x => x[0], x => int.Parse(x[1]));
        static readonly Dictionary<string, int>
            koHours = Map("한:1 두:2 세:3 네:4 다섯:5 여섯:6 일곱:7 여덟:8 아홉:9 열:10 열한:11 열두:12"),
            koMinutes = Map("오:5 십:10 십오:15 이십:20 이십오:25 삼십:30 삼십오:35 사십:40 사십오:45 오십:50 오십오:55"),
            koDays = Map("하루:1 이틀:2 사흘:3 나흘:4 닷새:5 엿새:6 이레:7 여드레:8 아흐레:9 열흘:10 보름:15 일주일:7 이일:2 삼일:3 사일:4 오일:5 육일:6 칠일:7 팔일:8 구일:9 십일:10"),
            enNumbers = Map("a:1 an:1 one:1 two:2 three:3 four:4 five:5 six:6 seven:7 eight:8 nine:9 ten:10 eleven:11 twelve:12 fifteen:15 twenty:20 thirty:30 forty:40 forty-five:45 fifty:50"),
            ones = Map("일:1 이:2 삼:3 사:4 오:5 육:6 칠:7 팔:8 구:9");
        static readonly string[] months = "jan feb mar apr may jun jul aug sep oct nov dec".Split(' '), days = "mon tue wed thu fri sat sun".Split(' ');
        const string koWeek = "월화수목금토일";

        /// 영어가 아닌 앱 언어의 달 이름 (앞에 날짜가 있을 때만 봄)
        static readonly Dictionary<string, int> otherMonths = new[]
        {
            "januar jänner enero janvier gennaio janeiro января", "februar febrero février febbraio fevereiro февраля", "märz marzo mars março марта", "abril avril aprile апреля",
            "mai mayo maggio maio мая", "juni junio juin giugno junho июня", "juli julio juillet luglio julho июля", "agosto août августа", "septiembre septembre settembre setembro сентября",
            "oktober octubre octobre ottobre outubro октября", "noviembre novembre novembro ноября", "dezember diciembre décembre dicembre dezembro декабря",
        }.SelectMany((l, i) => l.Split(' ').Select(w => (w, i + 1))).ToDictionary(x => x.w, x => x.Item2);

        static int? Int(string t) => int.TryParse(t, NumberStyles.None, CultureInfo.InvariantCulture, out var v) ? v : (int?)null;
        static double? Dbl(string t) => double.TryParse(t, NumberStyles.AllowDecimalPoint, CultureInfo.InvariantCulture, out var v) ? v : (double?)null;
        static int? Number(string t)
        {
            var k = t.ToLowerInvariant();
            if (Int(k) is int n) return n;
            foreach (var m in new[] { koHours, koMinutes, enNumbers }) if (m.TryGetValue(k, out var v)) return v;
            return null;
        }
        static string Longest(IEnumerable<string> l) => string.Join("|", l.OrderByDescending(x => x.Length));

        // 정규식 조각
        const string koH = "열한|열두|다섯|여섯|일곱|여덟|아홉|한|두|세|네|열",
            koM = "오십오|사십오|삼십오|이십오|십오|오십|사십|삼십|이십|십|오",
            enN = "forty-five|fifteen|eleven|twelve|twenty|thirty|three|seven|eight|forty|fifty|four|five|nine|one|two|six|ten",
            koPart = @"(?:(새벽|아침|오전|정오|낮|점심|오후|저녁|밤|午前|午後|上午|下午)에?\s*)?",
            koClock = @"[시時时点點](?!간|間|리즈|즌)(?:\s*(?:(\d{1,2}|" + koM + @")\s*[분分]|([반半])(?!\p{L}(?<!에|부|쯤|까|으|로)))?)?(?:\s*정각)?",
            koParticle = @"(?:(?:쯤|경)?(?:에는|에|으로|로|부터|까지)?(?!\p{L}))?",
            ampm = @"(?:\s*(a\.m\.|p\.m\.|am|pm)(?!\p{L}))",
            At = @"(?:(?<!\p{L})(?:at|by|from|around|for)\s+|@\s*)?",
            enWeek = @"(monday|tuesday|wednesday|thursday|friday|saturday|sunday|tues|thurs|thur|mon|tue|wed|thu|fri|(?-i:Sat|Sun)(?=\s*(?:$|[\d,@]|(?:at|noon|from|midnight)(?!\p{L})))|(?<=on |this |next )(?:sat|sun))(?!\p{L})",
            enMonth = @"(january|february|march|april|june|july|august|september|october|november|december|jan|feb|mar|apr|may|jun|jul|aug|sept|sep|oct|nov|dec)\.?";

        enum Half { None, Am, Pm, Night, Noon }

        static Half HalfOf(string w)
        {
            switch (w.ToLowerInvariant().Replace(".", ""))
            {
                case "새벽": case "아침": case "오전": case "午前": case "上午": case "am": case "morning": case "breakfast": return Half.Am;
                case "오후": case "저녁": case "午後": case "下午": case "pm": case "afternoon": case "evening": case "dinner": return Half.Pm;
                case "낮": case "점심": case "lunch": return Half.Noon;
                case "밤": case "night": case "tonight": return Half.Night;
                default: return Half.None;
            }
        }

        // ---- 본체 ----

        static DateTime? On(DateTime d, int h, int m) => h >= 0 && h < 24 && m >= 0 && m < 60 ? d.Date.AddHours(h).AddMinutes(m) : (DateTime?)null;

        public (string title, DateTime start)? Parse(string raw)
        {
            if (Repeats(raw)) return null;
            s = Plain(raw);
            TakeLength();
            if (TakeOffset() is DateTime off) { SetEnd(off); return Finish(off); }

            DateTime today = now.Date; DateTime? day = null; string dayWord = ""; var isFixed = false;   // isFixed: 지났어도 다음 주로 미루지 않음
            // tomorrow morning, Friday night
            if (Take(@"(?<=tomorrow|today|(?:mon|tues|wednes|thurs|fri|satur|sun)day)\s+(morning|afternoon|evening|night)(?!\p{L})") is string[] w) dayWord = w[1];
            var f = TakeDay(today);
            if (f.bad) return null;
            if (f.day != null) { day = f.day; isFixed = f.isFixed; }
            if (Take(@"(?<!\p{L})tonight(?!\p{L})") is string[] g) { dayWord = g[0]; day = day ?? today; isFixed = true; }
            Cut(@"(?<!\p{L})(?:이따가?|있다가)(?!\p{L})");

            var clock = TakeClock(day != null, dayWord);
            if (clock == null || clock.Hour >= 24 || clock.Minute >= 60) return null;
            TakeEnd();

            // 오전/오후를 안 적었으면 1–6시는 오후, 7–11시는 오전이 먼저. 지났으면 같은 날 반대쪽
            DateTime? Make(DateTime d, int h) => On(d.AddDays(clock.NextDay ? 1 : 0), h, clock.Minute);
            var hours = new[] { clock.Hour };
            if (clock.Open && clock.Hour >= 1 && clock.Hour <= 11)
                hours = clock.Hour <= 6 ? new[] { clock.Hour + 12 } : clock.CanFlip || isFixed && day == today ? new[] { clock.Hour, clock.Hour + 12 } : hours;
            var from = day ?? today;
            if (clock.Open && clock.Hour >= 1 && clock.Hour <= 11)   // 새벽은 일부러 적을 때가 많아 뺌
                Others = new[] { clock.Hour, clock.Hour + 12 }.Where(h => h >= 6).Select(h => Make(from, h)).Where(t => t > now).Select(t => t.Value).ToList();
            foreach (var h in hours) if (Make(from, h) is DateTime t && t > now) { SetEnd(t); return Finish(t, clock.Word); }
            if (isFixed) return null;
            // 날짜가 없으면 내일, 요일만 적었으면 다음 주
            if (!(Make(from.AddDays(day == null ? 1 : 7), hours[0]) is DateTime next) || next <= now) return null;
            SetEnd(next);
            return Finish(next, clock.Word);
        }

        /// 날짜, 시각, 이름이 적혀 있는지 따로 봄 (제안용). 시각이 없어도 됨
        public (DateTime? day, int? clock, bool named) Parts(string raw)
        {
            s = Plain(raw);
            bool Named() => Finish(now) is (string title, DateTime _) && title.Any(char.IsLetter) && !new[] { "오전", "오후", "아침", "저녁" }.Contains(title);
            if (TakeOffset() is DateTime t) return (t.Date, 0, Named());
            var f = TakeDay(now.Date);
            var day = f.bad ? now.Date : f.day;
            var clock = TakeClock(false, "")?.Hour;
            if (clock != null) TakeEnd();
            return (day, clock, Named());
        }

        // ---- 지금부터 ("30분 뒤", "in 2 hours") ----

        DateTime? TakeOffset()
        {
            int? minutes = null; string[] g;
            const string after = @"\s*(?:뒤|후|있다가|이따가?)(?:에)?(?!\p{L})";
            if ((g = Take(@"(?<![\p{L}\d])(\d{1,2}|" + koH + @")\s*시간\s*(?:(\d{1,3}|" + koM + @")\s*분|(반))?" + after)) != null)
                minutes = (Number(g[1]) ?? 0) * 60 + (g[3] == "" ? Number(g[2]) ?? 0 : 30);
            else if ((g = Take(@"(?<![\p{L}\d])(?<!시 )(\d{1,3}|" + koM + @")\s*분" + after)) != null) minutes = Number(g[1]);
            else if (Cut(@"(?<!\p{L})(?:in\s+half\s+an?\s+hour|half\s+an?\s+hour\s+from\s+now)(?!\p{L})")) minutes = 30;
            else if (Cut(@"(?<!\p{L})in\s+an?\s+hour\s+and\s+a\s+half(?!\p{L})")) minutes = 90;
            else
            {
                const string n = @"(\d{1,3}(?:\.\d)?|an?|" + enN + ")",
                    hour = n + @"\s*(?:hours?|hrs?|h)(?:\s*(?:and\s+)?(?:(a\s+half)|(\d{1,2})\s*(?:minutes?|mins?|m)))?", minute = n + @"\s*(?:minutes?|mins?|m)";
                foreach (var (a, b) in new[] { (@"(?<!\p{L})in\s+", @"(?!\p{L})"), (@"(?<![\p{L}\d.])", @"\s+from\s+now(?!\p{L})") })
                {
                    if ((g = Take(a + hour + b)) != null) minutes = (int)((Dbl(g[1]) ?? Number(g[1]) ?? 0) * 60) + (g[2] == "" ? Int(g[3]) ?? 0 : 30);
                    else if ((g = Take(a + minute + b)) != null) minutes = Number(g[1]);
                    if (minutes != null) break;
                }
            }
            if (!(minutes is int m) || m <= 0) return null;
            var t = now.AddMinutes(m);
            return t.Date.AddHours(t.Hour).AddMinutes(t.Minute);
        }

        // ---- 날짜 ----

        struct Found { public bool bad, isFixed; public DateTime? day; }
        static Found Got(DateTime d, bool isFixed = true) => new Found { day = d, isFixed = isFixed };
        static readonly Found Bad = new Found { bad = true };

        static DateTime? Make(int y, int m, int d) => y >= 1 && y <= 9000 && m >= 1 && m <= 12 && d >= 1 && d <= DateTime.DaysInMonth(y, m) ? new DateTime(y, m, d) : (DateTime?)null;

        Found TakeDay(DateTime today)
        {
            var thisYear = today.Year; int? yearHint = null;   // "내년 3월 5일"
            // 연도가 없으면 올해, 지난 날짜면 내년. 두 자리 연도는 2000년대
            DateTime? Date(int? y, int m, int d)
            {
                if ((y ?? yearHint) is int v) return Make(v < 100 ? 2000 + v : v, m, d);
                var r = Make(thisYear, m, d);
                return r == null || r < today ? Make(thisYear + 1, m, d) : r;
            }
            // n달 뒤의 d일 (d 가 없으면 말일)
            DateTime? InMonth(int n, int? d)
            {
                var first = new DateTime(today.Year, today.Month, 1).AddMonths(n);
                return Make(first.Year, first.Month, d ?? DateTime.DaysInMonth(first.Year, first.Month));
            }
            int Months(string w) => w.StartsWith("다다음", StringComparison.Ordinal) ? 2 : w.StartsWith("이", StringComparison.Ordinal) ? 0 : 1;
            const string p = @"(?:에는|에|은|날|로|으로)?(?!\p{L})", on = @"(?:(?<!\p{L})(?:on|for|by)\s+)?(?:the\s+)?",
                tail = @"(?:\s*[일日号號])?(?:날)?(?:에(?!\p{L}))?", Y = @"((?:19|20)\d{2})", start = @"(?<![\p{L}\d.:/-])",
                // 점이나 하이픈으로 쓴 짧은 날짜는 바로 뒤에 요일이나 시각이 올 때만 날짜로 봄 ("3-4명", "1.5 버전")
                thenTime = @"(?=\s*\.?\s*(?:\(?[월화수목금토일](?:요일|욜|\))|(?:(?:새벽|아침|오전|낮|점심|오후|저녁|밤|at|um|à|a\s+las|às|alle|в|@)\s*)?\d{1,2}(?::\d|\s*[시時时点](?!즌|리즈|간)|\s*(?:am|pm)(?!\p{L}))|정오|자정|noon|midnight))",
                thisOrNext = @"(?<!\p{L})(이번\s*달|이달|다다음\s*달|다음\s*달|담\s*달|내달)\s*";
            string[] g;
            if ((g = Take(@"(?<!\p{L})(올해|금년|내년|명년|후년)(?:에)?\s*(?=\d{1,2}\s*(?:[월月/.-]))")) != null)
                yearHint = thisYear + (g[1] == "올해" || g[1] == "금년" ? 0 : g[1] == "후년" ? 2 : 1);
            TakeSpokenDate();

            int N(int i) => Int(g[i]) ?? 0;
            DateTime? exact = null; var hit = true;
            if ((g = Take(start + Y + @"\s?([-/.])\s?(\d{1,2})\s?\2\s?(\d{1,2})(?!\d)(?:T(?=\d)|\.(?!\d)|" + tail + ")")) != null) exact = Date(N(1), N(3), N(4));   // 2026-12-20, 2026. 12. 20.
            else if ((g = Take(@"(?<!\d)['’‘]?((?:20)?\d{2})\s*[년年]\s*(\d{1,2})\s*[월月]\s*(\d{1,2})(?!\d|:|\s*[시時时点])" + tail)) != null) exact = Date(N(1), N(2), N(3));
            else if ((g = Take(start + @"(\d{1,2})\s?([-/.])\s?(\d{1,2})\s?\2\s?" + Y + @"(?!\d)(?:에(?!\p{L}))?")) != null)   // 20.12.2026, 12/20/2026
            {
                int a = N(1), b = N(3), y = N(4);
                exact = monthFirst ? Make(y, a, b) ?? Make(y, b, a) : Make(y, b, a) ?? Make(y, a, b);
            }
            else if ((g = Take(start + @"(\d{1,2})\s?([-/.])\s?(\d{1,2})\s?\2\s?(\d{1,2})(?![\d:]|[-/]\d)(?:\.(?!\d)|" + tail + ")")) != null)   // 26.12.20, 12/20/26, 20.12.26
            {
                int a = N(1), b = N(3), c = N(4);
                // 자리만으로는 알 수 없으므로 언어의 순서대로 보고 앞으로 올 날짜가 되는 것을 고름
                var orders = monthFirst ? new[] { (a, b, c), (c, a, b), (c, b, a) } : new[] { (c, b, a), (a, b, c), (c, a, b) };
                exact = orders.Select(o => Date(o.Item1, o.Item2, o.Item3)).FirstOrDefault(d => d >= today && d < today.AddYears(20));
            }
            else if (TakeDigits(today) is DateTime dd) exact = dd;   // 20261220, 261220
            else if ((g = Take(@"(?<!\d)(\d{1,2})\s*[월月]\s*(\d{1,2})(?:\s*[일日号號](?:날)?(?:에(?!\p{L}))?|(?![\p{L}\d:./-]|\s*[시時时点]))")) != null) exact = Date(null, N(1), N(2));   // 12월 20일, 12월 20
            else if ((g = Take(@"(?<!\d)(\d{1,2})\s*월\s*말일" + p)) != null)
            {
                int m = N(1), y = yearHint ?? (m < today.Month ? thisYear + 1 : thisYear);
                exact = m >= 1 && m <= 12 ? Make(y, m, DateTime.DaysInMonth(y, m)) : null;
            }
            else if ((g = Take(thisOrNext + "말일" + p)) != null) exact = InMonth(Months(g[1]), null);
            else if (Cut(@"(?<!\p{L})(?:말일" + p + @"|월말(?:에)?" + thenTime + ")")) exact = InMonth(0, null);
            else if ((g = Take(@"(?<![\d/])(\d{1,2})/(\d{1,2})(?![\d/])" + tail)) != null) exact = monthFirst ? Date(null, N(1), N(2)) : Date(null, N(2), N(1));
            else if (monthFirst && (g = Take(@"(?<![\p{L}\d.])(1[0-2]|0?[1-9])\.\s?([0-3]\d)(?![\d%]|\.\d)\.?")   // 12.25
                    ?? Take(start + @"(1[0-2]|0?[1-9])(?:\.\s?|-)([0-3]?\d)(?!\d|[.-]\d)\.?" + thenTime)) != null) exact = Date(null, N(1), N(2));   // 1.5 15:00, 12-20 오후 3시
            else if (!monthFirst && (g = Take(start + @"([0-3]?\d)\.\s?(1[0-2]|0?[1-9])\.(?!\d)") ?? Take(start + @"([0-3]?\d)[.-](1[0-2]|0?[1-9])(?![\d.-])" + thenTime)) != null) exact = Date(null, N(2), N(1));   // 20.12.
            else if ((g = Take(on + @"(?<!\p{L})" + enMonth + @"\s+(\d{1,2})(?:st|nd|rd|th)?(?!\d|:|\s*(?:am|pm|a\.m|p\.m)(?!\p{L}))(?:,?\s+(20\d{2})(?!\d))?")) != null)
                exact = Date(Int(g[3]), Array.IndexOf(months, g[1].ToLowerInvariant().Substring(0, 3)) + 1, N(2));
            else if ((g = Take(on + @"(?<![\d:/])(\d{1,2})(?:st|nd|rd|th)?(?:\s+|-)(?:of\s+)?" + enMonth + @"(?!\p{L})(?:(?:,?\s+|-)(20\d{2})(?!\d))?")) != null)
                exact = Date(Int(g[3]), Array.IndexOf(months, g[2].ToLowerInvariant().Substring(0, 3)) + 1, N(1));
            else if ((g = Take(@"(?<![\d:/])(\d{1,2})(?:\.|er|º|°)?\s+(?:de\s+)?(" + Longest(otherMonths.Keys) + @")(?!\p{L})(?:\s+(?:de\s+)?(20\d{2})(?!\d))?")) != null)   // 20. Dezember, 20 de diciembre de 2026
                exact = Date(Int(g[3]), otherMonths[g[2].ToLowerInvariant()], N(1));
            else if ((g = Take(thisOrNext + @"(\d{1,2})일" + p)) != null) exact = InMonth(Months(g[1]), N(2));
            else if ((g = Take(@"(?<![\p{L}\d])(\d{1,2})일" + p + @"(?!\s*(?:뒤|후|간|동안|차))") ?? Take(@"(?<!\p{L})(?:on|for|by)\s+the\s+(\d{1,2})(?:st|nd|rd|th)(?!\p{L})")) != null)
                exact = Enumerable.Range(0, 3).Select(n => InMonth(n, N(1))).FirstOrDefault(d => d >= today);
            else hit = false;
            if (hit)
            {
                if (!(exact is DateTime d) || d < today) return Bad;
                DropWeekday(d);
                return Got(d);
            }

            // N일 뒤, N주 뒤
            const string later = @"\s*(?:뒤|후|있다가?|이따가?|지나서)";
            if ((g = Take(@"(?<![\p{L}\d])(?:(\d{1,3})\s*일|(" + Longest(koDays.Keys) + "))" + later + p)) != null)
            {
                var d = today.AddDays(Int(g[1]) ?? koDays[g[2]]);
                DropWeekday(d);
                return Got(d);
            }
            const string count = @"(\d{1,3}|(?:a\s+)?couple(?:\s+of)?|an?|" + enN + @")\s+(day|week|month)s?";
            if ((g = Take(@"(?<!\p{L})in\s+" + count + @"(?!\p{L})") ?? Take(@"(?<![\p{L}\d])" + count + @"\s+(?:from\s+(?:now|today)|later)(?!\p{L})")) != null)
            {
                var n = g[1].ToLowerInvariant().Contains("couple") ? 2 : Number(g[1]) ?? 0; var u = g[2].ToLowerInvariant();
                return Got(u == "day" ? today.AddDays(n) : u == "week" ? today.AddDays(n * 7) : today.AddMonths(n));
            }
            if ((g = Take(@"(?<![\p{L}\d])(\d{1,2}|한|두|세)\s*(?:달|개월)" + later + p)) != null) return Got(today.AddMonths(Number(g[1]) ?? 0));

            // 주 (월요일 시작) + 요일
            int? week = null;
            if (Cut(@"(?<!\p{L})(?:다다음|다담)\s*주" + p) || Cut(@"(?<!\p{L})(?:the\s+)?week\s+after\s+next(?!\p{L})")) week = 2;
            else if (Cut(@"(?<!\p{L})(?:다음\s*주|담\s*주|내주|차주)" + p) || Cut(@"(?<!\p{L})next\s+week(?!\p{L})")) week = 1;
            else if (Cut(@"(?<!\p{L})(?:이번\s*주|금주)" + p) || Cut(@"(?<!\p{L})this\s+week(?!\p{L})")) week = 0;
            else if ((g = Take(@"(?<![\p{L}\d])(\d{1,2}|한|두|세)\s*주(?:일)?" + later + p)) != null) week = Number(g[1]);

            int? weekday = null;   // 월 0 … 일 6
            if ((g = Take(@"(?:(이번|다음|오는)\s*)?(?<!\p{L})([월화수목금토일])(?:요일|욜)" + p) ?? Take(@"()\(([월화수목금토일])\)")) != null)
            {
                weekday = koWeek.IndexOf(g[2], StringComparison.Ordinal);
                if (g[1] == "다음" && week == null) week = 1;
            }
            else if ((g = Take(@"(?:(?<!\p{L})(?:on|for|by)\s+)?(?:(?<!\p{L})(next|this|coming)\s+)?(?<!\p{L})" + enWeek)) != null)
            {
                weekday = Array.IndexOf(days, g[2].ToLowerInvariant().Substring(0, 3));
                if (g[1].ToLowerInvariant() == "next" && week == null) week = 1;
            }
            var index = WeekIndex(today);
            if (weekday is int wd)
            {
                if (!(week is int n)) return Got(today.AddDays((wd - index + 7) % 7), false);
                var d = today.AddDays(n * 7 + wd - index);
                return d < today ? Bad : Got(d);
            }
            if (week is int wk) return wk == 0 ? default(Found) : Got(today.AddDays(wk * 7));

            // 오늘, 내일
            if (Cut(@"(?<!\p{L})(?:on\s+)?(?:the\s+)?day\s+after\s+tomorrow(?!\p{L})")) return Got(today.AddDays(2));
            foreach (var (word, n) in new[] { ("그글피", 4), ("글피", 3), ("내일 모레", 2), ("낼 모레", 2), (Word("모레"), 2), ("내일모레", 2), ("낼모레", 2), ("모레", 2), (Word("내일"), 1), ("내일", 1), ("낼", 1), ("명일", 1), ("익일", 1), ("tomorrow", 1), ("tmrw", 1), (Word("오늘"), 0), ("오늘", 0), ("today", 0) })
                if (Cut(@"(?:(?<!\p{L})(?:for|by)\s+)?(?<!\p{L})" + string.Join(@"\s+", word.Split(' ').Select(Regex.Escape)) + p))
                {
                    DropWeekday(today.AddDays(n));
                    return Got(today.AddDays(n));
                }
            return default(Found);
        }

        static int WeekIndex(DateTime d) => ((int)d.DayOfWeek + 6) % 7;

        /// 붙여 쓴 날짜: 20261220, 261220. 사번이나 전화번호와 헷갈리지 않게 올 날짜일 때만
        DateTime? TakeDigits(DateTime today)
        {
            var keep = s;
            var g = Take(@"(?<![\p{L}\d.:/-])(20)?(\d{2})(\d{2})(\d{2})(?![\d:/-]|\.\d)(?:에(?!\p{L}))?");
            if (g == null) return null;
            if (Make(2000 + int.Parse(g[2]), int.Parse(g[3]), int.Parse(g[4])) is DateTime d && (g[1] != "" || d >= today && d < today.AddYears(5))) return d;
            s = keep;
            return null;
        }

        /// "십이월 이십일" → "12월 20일"
        void TakeSpokenDate()
        {
            int One(string w, int none) => ones.TryGetValue(w, out var v) ? v : none;
            int Value(string w)
            {
                var i = w.IndexOf('십');
                return i < 0 ? One(w, 0) : One(w.Substring(0, i), 1) * 10 + One(w.Substring(i + 1), 0);
            }
            var g = Take(@"(?<!\p{L})(십[일이]?|[일이삼사오칠팔구]|유|시)월\s*([이삼]?십[일이삼사오육칠팔구]?|[일이삼사오육칠팔구])일(?=에?(?!\p{L}))", "\u0002");
            if (g != null) s = s.Replace("\u0002", (g[1] == "유" ? 6 : g[1] == "시" ? 10 : Value(g[1])) + "월 " + Value(g[2]) + "일");
        }

        /// "12월 20일 (일)", "Sunday, Dec 20" 처럼 같은 날의 요일을 함께 적었으면 뺌
        void DropWeekday(DateTime d)
        {
            var i = WeekIndex(d); var ko = koWeek[i];
            Cut(@"\(\s*" + ko + @"(?:요일)?\s*\)|(?<!\p{L})" + ko + @"(?:요일|욜)(?:에)?(?!\p{L})|(?:(?<!\p{L})on\s+)?(?<!\p{L})" + days[i] + @"(?:day|sday|nesday|rsday|urday|s|rs|r)?(?!\p{L}),?");
        }

        // ---- 시각 ----

        sealed class Clock
        {
            public int Hour, Minute;
            public bool Open, NextDay, CanFlip = true;   // 오전/오후를 모름 · 밤 12시, 자정 · 지났으면 같은 날 오후로
            public string Word = "";                     // 이름이 없을 때 쓸 말 ("저녁 7시" → 저녁)
        }

        Clock TakeClock(bool day, string hint)
        {
            const string l = @"(?<![\d:.])", P = koPart;
            string[] g;
            // 3-5pm, from 3 to 5, 오후 3~5시
            if ((g = Take(At + l + @"(\d{1,2})(?::(\d{2}))?\s*(?:-|–|~|to|until)\s*(\d{1,2})(?::(\d{2}))?" + ampm, M)) != null)
            {
                int h = int.Parse(g[1]), e = int.Parse(g[3]);
                if (h < 1 || h > 12 || e < 1 || e > 12) return null;
                endHour = (e, Int(g[4]) ?? 0, false);
                var pm = g[5].StartsWith("p", StringComparison.OrdinalIgnoreCase);
                return Set(h, Int(g[2]) ?? 0, h % 12 <= e % 12 == pm ? Half.Pm : Half.Am, "");
            }
            if ((g = Take(P + l + @"(\d{1,2})\s*[~–-]\s*(\d{1,2})\s*시(?!간|즌|리즈)" + koParticle, M)) != null) { endHour = (int.Parse(g[3]), 0, false); return Set(int.Parse(g[2]), 0, HalfOf(g[1]), g[1], hint); }
            if ((g = Take(@"(?<!\p{L})from\s+(\d{1,2})(?::(\d{2}))?\s+(?:to|until)\s+\d{1,2}(?::\d{2})?(?!\d|\s*[ap]\.?m)", M)) != null) return Set(int.Parse(g[1]), Int(g[2]) ?? 0, Half.None, "", hint);

            // 16:00, 오후 4:30, 4:30 pm
            if ((g = Take(P + At + l + @"(\d{1,2}):(\d{2})(?!\d)" + ampm + "?" + koParticle, M)) != null)
            {
                var half = HalfOf(g[1] + g[4]);
                var c = Set(int.Parse(g[2]), int.Parse(g[3]), half, g[1], hint);
                if (c == null) return null;
                if (half == Half.None && c.Open) { c.CanFlip = false; if (g[2][0] == '0' || !guessPM) c.Open = false; }
                return c;
            }
            // 4시, 오후 4시 반, 세 시 삼십 분
            if ((g = Take(P + @"(?<!\d)(\d{1,2})\s*" + koClock + koParticle, M)
                ?? Take(P + @"(?<!\p{L})(" + koH + @")\s*" + koClock + @"(?:(?:쯤|경)?(?:에는|에|으로|로|부터|까지)?(?!\p{L}))", M)) != null)
                return Set(Number(g[2]) ?? 99, g[4] == "" ? Number(g[3]) ?? 0 : 30, HalfOf(g[1]), g[1], hint);
            // 4pm
            if ((g = Take(At + l + @"(\d{1,2}|" + enN + ")" + ampm, M)) != null) return Set(Number(g[1]) ?? 99, 0, HalfOf(g[2]), "");
            // half past three, quarter to 5
            if ((g = Take(At + @"(?<!\p{L})(half|(?:a\s+)?quarter|\d{1,2}|five|ten|twenty)\s+(past|to)\s+(\d{1,2}|" + enN + @")(?![\p{L}\d:])" + ampm + "?", M)) != null)
            {
                var w = g[1].ToLowerInvariant(); int n = w == "half" ? 30 : w.EndsWith("quarter", StringComparison.Ordinal) ? 15 : Number(w) ?? 0, h = Number(g[3]) ?? 0;
                if (h < 1 || h > 12 || n < 1 || n > 59) return null;
                var before = g[2].ToLowerInvariant() == "to";
                if (before) h = h == 1 ? 12 : h - 1;
                return Set(h, before ? 60 - n : n, HalfOf(g[4]), "", hint);
            }
            // 3 o'clock, at 3, at seven thirty
            if ((g = Take(At + l + @"(?<!\p{L})(\d{1,2}|" + enN + @")()\s*o['’]?clock(?!\p{L})", M)
                ?? Take(@"(?:(?<!\p{L})(?:at|by|around)\s+|@\s*)(\d{1,2}|" + enN + @")(?:[\s-]+(fifteen|thirty|forty-five))?(?![\p{L}\d:/%-]|\.\d)", M)) != null)
                return Set(Number(g[1]) ?? 99, Number(g[2]) ?? 0, Half.None, "", hint);
            // 정오, 자정
            if (Cut(@"(?<!\p{L})정오(?:에|쯤|부터|까지)?(?!\p{L})", M) || Cut(At + @"(?<!\p{L})(?:noon|midday)(?!\p{L})", M)) return new Clock { Hour = 12 };
            if (Cut(@"(?<!\p{L})자정(?:에|쯤|부터|까지)?(?!\p{L})", M) || Cut(At + @"(?<!\p{L})midnight(?!\p{L})", M)) return new Clock { NextDay = true };
            // "내일 점심 약속": 날짜가 있을 때만 때를 시각으로 (아침 9시, 점심 12시, 저녁 6시). 이름에는 남김
            if (!day) return null;
            var word = hint == "" ? PartWord() : hint;
            switch (HalfOf(word))
            {
                case Half.Am: return new Clock { Hour = 9, Word = word };
                case Half.Noon: return new Clock { Hour = 12, Word = word };
                case Half.Pm when word.ToLowerInvariant() == "afternoon": return null;
                case Half.Pm: case Half.Night: return new Clock { Hour = 18, Word = word };
                default: return null;
            }
        }

        /// 이름 안에 있는 때: "저녁 약속 7시", "dinner at 7"
        string PartWord() => Regex.Match(s, @"(?<!\p{L})(?:아침|점심|저녁|breakfast|morning|lunch|afternoon|dinner|evening)(?!\p{L})", Opt).Value;

        Clock Set(int h, int m, Half half, string word, string hint = "")
        {
            var c = new Clock { Hour = h, Minute = m, Word = word == "아침" || word == "점심" || word == "저녁" ? word : "" };
            if (h > 23) return null;
            var told = half != Half.None;
            // in the morning, this evening, tomorrow afternoon
            if (!told && Take(@"(?<!\p{L})(?:in\s+the\s+|this\s+)(morning|afternoon|evening)(?!\p{L})|(?<!\p{L})at\s+night(?!\p{L})") is string[] g) half = g[1] == "" ? Half.Night : HalfOf(g[1]);
            if (half == Half.None) half = HalfOf(hint);
            if (half == Half.None) half = HalfOf(PartWord());
            if (h == 0 || h > 12) return word == "오전" || word == "오후" || told && word == "" ? null : c;
            switch (half)
            {
                case Half.Am: c.Hour = h % 12; break;
                case Half.Pm: c.Hour = h % 12 + 12; break;
                case Half.Noon: c.Hour = h <= 5 ? h + 12 : h; break;
                case Half.Night: if (h == 12) { c.Hour = 0; c.NextDay = true; } else if (h <= 4) c.NextDay = true; else c.Hour = h + 12; break;
                default: c.Open = true; break;
            }
            return c;
        }

        /// "3시부터 5시까지", "15:00-16:00"
        void TakeEnd()
        {
            const string K = koPart + @"(?:\d{1,2}|" + koH + @")\s*" + koClock, T = koPart + @"\d{1,2}:\d{2}(?!\d)" + ampm + "?";
            var g = Take(M + @"\s*(?:(?:[~–-]|to|until|till)\s*(?:" + K + "|" + T + @"|\d{1,2}" + ampm + ")(?:까지)?|(?:" + K + "|" + T + ")까지)", " " + M + " ");
            if (g == null) return;
            // 떼어 낸 글만 따로 읽음
            var sub = new AgendaParser(now, monthFirst, guessPM) { s = Regex.Replace(g[0].Replace(M, ""), @"^\s*(?:[~–-]|to|until|till)\s*", "", Opt) };
            if (sub.TakeClock(false, "") is Clock c) endHour = (c.Hour, c.Minute, !c.Open);
        }

        /// "1시간 동안", "90분간", "for 2 hours"
        void TakeLength()
        {
            var g = Take(@"(?<![\p{L}\d])(?:(\d{1,2}|" + koH + @")\s*시간\s*(반)?\s*)?(?:(\d{1,3})\s*분\s*)?(?<=[간반분]|[간반분]\s)동안(?!\p{L})");
            if (g != null && g[1] + g[3] != "") length = (Number(g[1]) ?? 0) * 60 + (g[2] == "" ? 0 : 30) + (Int(g[3]) ?? 0);
            else if ((g = Take(@"(?<!\p{L})for\s+(\d{1,3}(?:\.5)?|an?|" + enN + @")\s*(hours?|hrs?|h|minutes?|mins?|m)(?!\p{L})")) != null)
                length = (int)((Dbl(g[1]) ?? Number(g[1]) ?? 0) * (g[2].StartsWith("h", StringComparison.OrdinalIgnoreCase) ? 60 : 1));
        }

        void SetEnd(DateTime start)
        {
            if (length is int n && n > 0) { End = start.AddMinutes(n); return; }
            if (!(endHour is (int h, int m, bool exact))) return;
            var hours = exact || h > 12 || h == 0 ? new[] { h } : new[] { h % 12, h % 12 + 12 };
            End = new[] { 0, 1 }.SelectMany(d => hours.Select(x => On(start.AddDays(d), x, m))).Where(t => t > start && t - start <= TimeSpan.FromHours(16)).Min();
        }

        // ---- 이름 다듬기 ----

        static string Join(string t) => string.Join(" ", t.Split((char[])null, StringSplitOptions.RemoveEmptyEntries));

        (string title, DateTime start)? Finish(DateTime start, string fallback = "")
        {
            var t = Join(s.Replace(M, " "));
            void Trim(string p) { var r = Regex.Replace(t, p, "", Opt).Trim(); if (r != "") t = r; }
            const string edge = @"^[\s,.;:~–-]+|[\s,;:~–-]+$|(?<!\p{L})(?:at|@)$";
            Trim(edge);
            // 부탁하는 말: "회의 일정 추가해줘", "약속이 있어"
            Trim(@"[\s.!?]+$");
            Trim(@"(?:(?<=\p{L})[을를]|\s+일정(?:을|으로)?|\s+알림(?:을)?)?\s*(?:(?:추가|등록|저장|예약)\s*해\s*(?:줘|주세요|줄래)요?|(?:잡아|넣어|적어|알려)\s*(?:줘|주세요|줄래)요?)$");
            Trim(@"(?:(?<=\p{L})(?:이|가))?\s+(?:있어요?|있음|있습니다|있다|있어서|예정|예정이야|예정입니다)$");
            Trim(@"^(?:please\s+)?(?:remind\s+me\s+(?:to|about|of)|add|(?:schedule|create|set\s+up)\s+(?:an?|the|(?=(?:meeting|call)(?!\p{L})))|i(?:\s+have|['’]ve\s+got|['’]ve)(?:\s+(?:an?|the|to))?|there(?:\s+is|['’]s)(?:\s+an?)?)(?:\s+|(?<=\s))");
            Trim(@"^(?:an?|the)\s+(?=\p{L})");
            Trim(@"\s+(?:to|in|on)\s+my\s+calendar$|\s+please$");
            Trim(edge);
            if (!Has(t, @"[\p{L}\p{N}]")) t = fallback;
            return t == "" ? null : ((string, DateTime)?)(t, start);
        }
    }

    // ---- 제안 캡슐 ----

    struct Suggestion
    {
        public string Label, Insert;   // 보이는 글 · 입력란에 들어갈 글 (모든 언어에서 다시 읽을 수 있는 꼴)
        public bool ReplacesLast;      // 쓰다 만 마지막 말을 바꿈
        public bool ReplacesAll;       // 적은 글 전체를 바꿈
    }

    /// 일정을 적는 동안 보여 줄 제안. 빠진 것을 날짜 → 시각 → 이름 순서로, 쓰다 만 말은 이어서 완성함
    sealed class AgendaSuggest
    {
        public DateTime Now;
        public string Lang;
        public bool H24, GuessPM, MonthFirst;
        public IEnumerable<string> Recent = new string[0];   // 전에 적었던 이름 (최근 것부터)
        public Func<string, string> L = k => k;
        public Func<DateTime, string> Short;                 // "12.18(금)"

        static Suggestion Of(string label, string insert = null, bool last = false) => new Suggestion { Label = label, Insert = insert ?? label, ReplacesLast = last };

        public List<Suggestion> For(string raw)
        {
            var (day, clock, named) = new AgendaParser(Now, MonthFirst, GuessPM).Parts(raw);
            var tokens = raw.Split((char[])null, StringSplitOptions.RemoveEmptyEntries);
            var last = tokens.LastOrDefault();
            IEnumerable<Suggestion> r;
            if (last != null && !char.IsWhiteSpace(raw[raw.Length - 1]))
            {
                var c = Complete(last, tokens.Length > 1 ? tokens[tokens.Length - 2] : null, day, clock).ToList();
                if (c.Count > 0) return Unique(c);
            }
            else if (last != null && clock == null && halfWords.TryGetValue(last, out var pm)) return Unique(Hours(pm).Select(h => Of(Clock(h), null, true)));
            var half = clock == null ? new List<Suggestion>() : OtherHalf(raw);
            if (day == null)
            {
                // 이미 적은 시각이 오늘은 다 지났으면 "오늘"을 뺌
                var today = clock == null || Read(raw + " " + L("오늘") + " x") != null;
                r = half.Concat(new[] { Of(L("오늘")), Of(L("내일")) }.Skip(today ? 0 : 1)).Concat(Enumerable.Range(2, 5).Select(n => Dated(Now.Date.AddDays(n))));
            }
            else if (clock == null) r = Times(day.Value);
            else r = half.Concat(named ? new Suggestion[0] : Names.Select(n => Of(n)));
            return Unique(r);
        }
        static List<Suggestion> Unique(IEnumerable<Suggestion> l) { var seen = new HashSet<string>(); return l.Where(x => seen.Add(x.Label)).ToList(); }

        // ---- 오전/오후를 안 적은 시각 ----

        sealed class Reading { public string Title; public DateTime Start; public DateTime? End; public List<DateTime> Others; }
        Reading Read(string raw)
        {
            var q = new AgendaParser(Now, MonthFirst, GuessPM);
            return q.Parse(raw) is (string t, DateTime s) ? new Reading { Title = t, Start = s, End = q.End, Others = q.Others } : null;
        }

        /// "11:30 회의"가 내일 오전으로 읽혔어도 오늘 오후 11시 30분을 고를 수 있게. 다시 읽어 뜻이 같은 것만 냄
        List<Suggestion> OtherHalf(string raw)
        {
            var o = new List<Suggestion>();
            var full = Read(raw); var r = full ?? Read(raw + " x");
            if (r == null) return o;
            foreach (var t in r.Others.Where(t => t != r.Start))
            {
                var n = (t.Date - Now.Date).Days;
                var word = n == 0 ? L("오늘") : n == 1 ? L("내일") : Date(t);
                var end = r.End == null ? null : t + (r.End - r.Start);
                var range = end is DateTime e ? Lang == "ko" ? Clock(t) + "부터 " + Clock(e) + "까지" : Clock(t) + "-" + Clock(e) : Clock(t);
                var text = word + " " + range + (full == null ? "" : " " + r.Title);
                var again = Read(full == null ? text + " x" : text);
                if (again != null && again.Start == t && again.End == end && again.Title == r.Title)
                    o.Add(new Suggestion { Label = (n < 2 ? word : Short(t)) + " " + Clock(t), Insert = text, ReplacesAll = true });
            }
            return o;
        }
        string Clock(DateTime t)
        {
            var h12 = t.Hour % 12 == 0 ? 12 : t.Hour % 12;
            if (t.Minute == 0) return Clock(t.Hour);
            if (Lang == "ko") return Clock(t.Hour) + " " + t.Minute + "분";
            return Lang == "en" && !H24 ? h12 + ":" + t.Minute.ToString("00", CultureInfo.InvariantCulture) + (t.Hour < 12 ? " AM" : " PM") : t.ToString("HH:mm", CultureInfo.InvariantCulture);
        }

        string Date(DateTime d) => Lang == "ko" ? d.Month + "월 " + d.Day + "일" : MonthFirst ? d.Month + "/" + d.Day : d.Day + "/" + d.Month;
        Suggestion Dated(DateTime d, bool last = false) => Of(Short(d), Date(d), last);

        string Clock(int h)
        {
            var h12 = h % 12 == 0 ? 12 : h % 12;
            if (Lang == "ko") return (h < 12 ? "오전 " : "오후 ") + h12 + "시";
            return Lang == "en" && !H24 ? h12 + (h < 12 ? " AM" : " PM") : h.ToString("00", CultureInfo.InvariantCulture) + ":00";
        }
        IEnumerable<Suggestion> Times(DateTime d)
        {
            var list = new[] { 9, 10, 14, 15, 18, 19 };
            if (d.Date == Now.Date) list = Enumerable.Range(Now.Hour + 1, 6).Where(h => h <= 23).ToArray();
            return list.Select(h => Of(Clock(h)));
        }
        static readonly Dictionary<string, bool> halfWords = new Dictionary<string, bool> { ["오전"] = false, ["오후"] = true, ["아침"] = false, ["저녁"] = true };
        static int[] Hours(bool pm) => pm ? new[] { 13, 14, 15, 16, 18, 19 } : new[] { 8, 9, 10, 11 };
        IEnumerable<string> Names => Recent.Concat(new[] { "회의", "점심 약속", "저녁 약속", "병원", "운동", "통화" }.Select(L));

        IEnumerable<Suggestion> Complete(string w, string before, DateTime? day, int? clock)
        {
            var o = new List<Suggestion>();
            void Add(IEnumerable<string> l) => o.AddRange(l.Select(t => Of(t, null, true)));
            if (clock == null && (w == "오전" || w == "오후")) { Add(Hours(halfWords[w]).Select(Clock)); return o; }
            if (w.Length <= 2 && int.TryParse(w, NumberStyles.None, CultureInfo.InvariantCulture, out var n))
            {
                if (clock == null && n >= 1 && n <= 12)
                {
                    if (before != null && halfWords.ContainsKey(before)) { Add(new[] { n + "시", n + "시 30분" }); return o; }
                    int am = n % 12, pm = am + 12;
                    Add((n <= 6 || n == 12 ? new[] { pm, am } : new[] { am, pm }).Select(Clock));
                }
                else if (clock == null && n >= 13 && n <= 23) Add(new[] { n + ":00" });
                if (day == null && n >= 1 && n <= 31) o.Add(Dated(Enumerable.Range(0, 63).Select(i => Now.Date.AddDays(i)).First(d => d.Day == n), true));
                return o;
            }
            if (day == null && Lang == "ko" && w.EndsWith("월", StringComparison.Ordinal) && int.TryParse(w.Substring(0, w.Length - 1), out var m) && m >= 1 && m <= 12)   // "12월" → 가까운 날들
                return Enumerable.Range(1, 366).Select(i => Now.Date.AddDays(i)).Where(d => d.Month == m).Take(5).Select(d => Dated(d, true));
            var key = Jamo(w);
            bool Starts(string t) { var j = Jamo(t); return j.Length > key.Length && j.StartsWith(key, StringComparison.Ordinal); }
            if (day == null)
            {
                Add(new[] { L("오늘"), L("내일") }.Where(Starts));
                if (Lang == "ko") Add(new[] { "모레", "글피" }.Concat("월화수목금토일".Select(c => c + "요일")).Concat(new[] { "이번 주", "다음 주" }).Where(Starts));
                if (Lang == "en") Add("Monday,Tuesday,Wednesday,Thursday,Friday,Saturday,Sunday,next week".Split(',').Where(Starts));
            }
            if (clock == null && (Lang == "ko" || Lang == "en")) Add((Lang == "ko" ? new[] { "오전", "오후", "정오", "자정" } : new[] { "noon", "midnight" }).Where(Starts));
            Add(Names.Where(Starts));
            return o;
        }

        static readonly string[] jong = { "", "ㄱ", "ㄲ", "ㄱㅅ", "ㄴ", "ㄴㅈ", "ㄴㅎ", "ㄷ", "ㄹ", "ㄹㄱ", "ㄹㅁ", "ㄹㅂ", "ㄹㅅ", "ㄹㅌ", "ㄹㅍ", "ㄹㅎ", "ㅁ", "ㅂ", "ㅂㅅ", "ㅅ", "ㅆ", "ㅇ", "ㅈ", "ㅊ", "ㅋ", "ㅌ", "ㅍ", "ㅎ" };
        static readonly Dictionary<char, string> split = new Dictionary<char, string>
        {
            ['ㅘ'] = "ㅗㅏ", ['ㅙ'] = "ㅗㅐ", ['ㅚ'] = "ㅗㅣ", ['ㅝ'] = "ㅜㅓ", ['ㅞ'] = "ㅜㅔ", ['ㅟ'] = "ㅜㅣ", ['ㅢ'] = "ㅡㅣ", ['ㄳ'] = "ㄱㅅ", ['ㄵ'] = "ㄴㅈ", ['ㄶ'] = "ㄴㅎ", ['ㄺ'] = "ㄹㄱ", ['ㄻ'] = "ㄹㅁ",
            ['ㄼ'] = "ㄹㅂ", ['ㄽ'] = "ㄹㅅ", ['ㄾ'] = "ㄹㅌ", ['ㄿ'] = "ㄹㅍ", ['ㅀ'] = "ㄹㅎ", ['ㅄ'] = "ㅂㅅ",
        };
        /// 조합 중인 글자도 견줄 수 있게 낱자로 풂: "회으" 는 "회의" 의 앞부분
        static string Jamo(string t)
        {
            var b = new StringBuilder();
            foreach (var c in t.ToLowerInvariant().Normalize(NormalizationForm.FormC))
            {
                var parts = c.ToString();
                if (c >= 0xAC00 && c <= 0xD7A3) { var i = c - 0xAC00; parts = "ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ"[i / 588].ToString() + "ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ"[i % 588 / 28] + jong[i % 28]; }
                foreach (var q in parts) b.Append(split.TryGetValue(q, out var x) ? x : q.ToString());
            }
            return b.ToString();
        }
    }
}
