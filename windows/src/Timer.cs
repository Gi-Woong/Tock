using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Media;
using System.Runtime.InteropServices;
using System.Windows.Threading;

namespace Tock
{
    enum Mode { Clock, Timer, Stopwatch }
    enum Phase { Idle, Running, Paused, Finished }

    static class Modes
    {
        public static readonly Mode[] All = { Mode.Clock, Mode.Timer, Mode.Stopwatch };
        public static string Icon(Mode m) => m == Mode.Clock ? "clock" : m == Mode.Timer ? "timer" : "stopwatch";
        public static string Label(Mode m) => L10n.Get(m == Mode.Clock ? "시계" : m == Mode.Timer ? "타이머" : "스톱워치");
    }

    /// 지금 시각 (1970년부터 초). 1/100초까지 재야 하므로 정밀 시계를 쓴다
    static class Clk
    {
        [DllImport("kernel32.dll")] static extern void GetSystemTimePreciseAsFileTime(out long t);
        public static Func<double> Now = () => { GetSystemTimePreciseAsFileTime(out var t); return (t - 116444736000000000L) / 1e7; };
        public static DateTime Utc(double s) => new DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc).AddTicks((long)(s * 1e7));
    }

    // ---- 시간 표시 (일 · 시 · 분 · 초 · 밀리초) ----

    static class TimeFormat
    {
        static readonly CultureInfo inv = CultureInfo.InvariantCulture;

        /// 1일 이상 → 일 + 시:분:초, 1시간 이상 → 시:분:초, 그 밖 → 분:초. frac: 작은 숫자 자릿수(0·2·3), up: 초 올림(타이머)
        public static (string day, string main, string small) Parts(double seconds, int frac, bool up)
        {
            var t = Math.Max(0, seconds);
            long whole, f = 0;
            if (frac > 0)
            {
                long scale = frac == 3 ? 1000 : 100;
                var units = (long)Math.Floor(t * scale + 1e-6);
                whole = units / scale; f = units % scale;
            }
            else whole = (long)(up ? Math.Ceiling(t - .0005) : Math.Floor(t));
            whole = Math.Max(0, whole);
            long d = whole / 86400, h = whole / 3600 % 24, m = whole / 60 % 60, s = whole % 60;
            var small = frac > 0 ? f.ToString(frac == 3 ? "000" : "00", inv) : null;
            if (d > 0) return (d.ToString(inv), string.Format(inv, "{0:00}:{1:00}:{2:00}", h, m, s), small);
            if (h > 0) return (null, string.Format(inv, "{0}:{1:00}:{2:00}", h, m, s), small);
            return (null, string.Format(inv, "{0:00}:{1:00}", m, s), small);
        }

        public static string Text(double seconds, int frac = 0, bool up = false)
        {
            var (d, main, small) = Parts(seconds, frac, up);
            return (d != null ? d + "d " : "") + main + (small != null ? "." + small : "");
        }

        static string F(string key, long n) => L10n.Get(key).Replace("%d", n.ToString(inv));

        /// 사람이 읽는 길이: "5분", "1시간 30분", "45초"
        public static string Spoken(long sec)
        {
            long d = sec / 86400, h = sec / 3600 % 24, m = sec / 60 % 60, s = sec % 60;
            var o = new List<string>();
            if (d > 0) o.Add(F("%d일", d));
            if (h > 0) o.Add(F("%d시간", h));
            if (m > 0) o.Add(F("%d분", m));
            if (s > 0 || o.Count == 0) o.Add(F("%d초", s));
            return string.Join(" ", o);
        }
        public static string Before(int s) => s % 60 == 0 ? F("%d분 전", s / 60) : F("%d초 전", s);
        public static string Left(int s) => s % 60 == 0 ? F("%d분 남음", s / 60) : F("%d초 남음", s);
        public static string LeftSentence(int s) => s % 60 == 0 ? F("%d분 남았습니다.", s / 60) : F("%d초 남았습니다.", s);

        static double? Num(string s) =>
            double.TryParse(s.Replace(',', '.'), NumberStyles.AllowDecimalPoint, inv, out var v) ? v : (double?)null;

        /// 90 → 90분, 1:30 → 1분 30초, 1:24:37, 2:03:24:37(일:시:분:초), 1h30, 2d3h, 45s, 1시간 30분
        public static double? Parse(string raw)
        {
            var s = raw.ToLowerInvariant().Replace(" ", "").Replace("일", "d").Replace("시간", "h").Replace("분", "m").Replace("초", "s");
            if (s == "") return null;
            double total = 0;
            if (s.IndexOfAny("dhms".ToCharArray()) >= 0)
            {
                var num = "";
                foreach (var c in s)
                {
                    if (c >= '0' && c <= '9' || c == '.' || c == ',') { num += c; continue; }
                    var i = "dhms".IndexOf(c);
                    if (i < 0 || !(Num(num) is double v)) return null;
                    total += v * new[] { 86400, 3600, 60, 1 }[i];
                    num = "";
                }
                if (num != "") { if (!(Num(num) is double v)) return null; total += v * 60; }   // 1h30 → 30분
            }
            else
            {
                var v = s.Split(':').Select(Num).ToArray();
                if (v.Any(x => x == null)) return null;
                switch (v.Length)
                {
                    case 1: total = v[0].Value * 60; break;
                    case 2: total = v[0].Value * 60 + v[1].Value; break;
                    case 3: total = v[0].Value * 3600 + v[1].Value * 60 + v[2].Value; break;
                    case 4: total = v[0].Value * 86400 + v[1].Value * 3600 + v[2].Value * 60 + v[3].Value; break;
                    default: return null;
                }
            }
            return total > 0 ? Math.Min(total, TimerEngine.Max) : (double?)null;
        }
    }

    struct Lap { public int N; public double Split, Total; }

    // ---- 엔진: 타이머 1개 + 스톱워치 1개. 시각을 저장해 절전·재시작 뒤에도 실제 시각 기준으로 이어 감 ----

    sealed class TimerEngine
    {
        public static readonly TimerEngine I = new TimerEngine();
        public const double Max = 99 * 86400 + 86399.999;
        static readonly CultureInfo inv = CultureInfo.InvariantCulture;
        static Prefs P => Prefs.I;

        public Phase Phase { get; private set; }
        public double Duration { get; private set; } = 300;
        double end, pausedLeft, finishedAt;
        HashSet<int> fired = new HashSet<int>();
        /// 미리 알림이 울린 뒤 5초 동안 테두리·문구 (0 = 없음)
        public int PreAlert { get; private set; }
        double preUntil;

        public bool SwRunning { get; private set; }
        double swStart, swAccum;
        public List<double> Laps { get; private set; } = new List<double>();   // 누른 순간의 누적 시간

        public event Action Changed, Finished, Dismissed;
        public event Action<int> PreAlerted;

        DispatcherTimer ticker;

        // ---- 타이머 ----

        public double Remaining()
        {
            switch (Phase)
            {
                case Phase.Running: return end - Clk.Now();
                case Phase.Paused: return pausedLeft;
                case Phase.Finished: return finishedAt - Clk.Now();
                default: return Duration;
            }
        }
        public bool TimerActive => Phase != Phase.Idle;

        void Clear() { Phase = Phase.Idle; fired.Clear(); PreAlert = 0; }

        public void SetDuration(double s, bool start = false)
        {
            var was = Phase == Phase.Finished;
            Duration = U.Clamp(s, 1, Max);
            Clear();
            if (was) Dismissed?.Invoke();
            if (start) StartPause(); else Commit();
        }

        public void StartPause()
        {
            switch (Phase)
            {
                case Phase.Idle:
                    var v = (int)Math.Round(Duration);   // 실제로 시작한 시간만 최근 목록에
                    if (!P.Presets.Contains(v)) P.Recents = new[] { v }.Concat(P.Recents.Where(x => x != v)).Take(3).ToArray();
                    end = Clk.Now() + Duration;
                    fired = new HashSet<int>(P.PreAlerts.Where(x => x >= Duration));   // 설정 시간보다 긴 알림은 건너뜀
                    Phase = Phase.Running;
                    break;
                case Phase.Running: pausedLeft = Math.Max(0, Remaining()); Phase = Phase.Paused; break;
                case Phase.Paused: end = Clk.Now() + pausedLeft; Phase = Phase.Running; break;
                case Phase.Finished: Reset(); return;
            }
            Commit();
        }

        /// 대기 상태로. 끝난 뒤라면 알림도 끔
        public void Reset()
        {
            var was = Phase == Phase.Finished;
            Clear(); Commit();
            if (was) Dismissed?.Invoke();
        }

        public void AddMinute()
        {
            switch (Phase)
            {
                case Phase.Idle: Duration = Math.Min(Duration + 60, Max); break;
                case Phase.Running: end += 60; break;
                case Phase.Paused: pausedLeft += 60; break;
                case Phase.Finished: Dismissed?.Invoke(); end = Clk.Now() + 60; Phase = Phase.Running; break;
            }
            Commit();
        }

        // ---- 스톱워치 ----

        public double Elapsed() => swAccum + (SwRunning ? Math.Max(0, Clk.Now() - swStart) : 0);
        public bool SwActive => SwRunning || swAccum > 0;

        public void SwStartPause()
        {
            if (SwRunning) { swAccum = Elapsed(); SwRunning = false; }
            else { swStart = Clk.Now(); SwRunning = true; }
            Commit();
        }
        /// 실행 중이면 LAP, 멈췄으면 초기화
        public void SwLapReset()
        {
            if (SwRunning) Laps.Add(Elapsed());
            else { swAccum = 0; Laps.Clear(); }
            Commit();
        }
        /// 최근이 앞
        public List<Lap> LapSplits()
        {
            var o = new List<Lap>(Laps.Count); var prev = 0.0;
            for (int i = 0; i < Laps.Count; i++) { o.Add(new Lap { N = i + 1, Split = Laps[i] - prev, Total = Laps[i] }); prev = Laps[i]; }
            o.Reverse();
            return o;
        }
        public string LapsText()
        {
            var f = P.StopwatchCentis ? 2 : 0;
            return string.Join("\r\n", Enumerable.Reverse(LapSplits()).Select(l => "LAP " + l.N + "\t" + TimeFormat.Text(l.Split, f) + "\t" + TimeFormat.Text(l.Total, f)));
        }

        // ---- 점검 ----

        /// 할 일이 있을 때만 0.1초마다 확인
        void Arm()
        {
            var need = Phase == Phase.Running || Phase == Phase.Finished || PreAlert > 0;
            if (need && ticker == null) { ticker = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(100) }; ticker.Tick += (s, e) => Tick(); }
            if (ticker != null && ticker.IsEnabled != need) ticker.IsEnabled = need;
        }

        public void Tick()
        {
            var now = Clk.Now();
            if (PreAlert > 0 && preUntil < now) { PreAlert = 0; Arm(); Changed?.Invoke(); }
            if (Phase == Phase.Running)
            {
                var left = Remaining();
                // 절전에서 깨어나 여러 개를 한꺼번에 지났으면 가장 가까운 것만 울림
                var due = P.PreAlerts.Where(s => !fired.Contains(s) && left <= s).ToArray();
                if (due.Length > 0 && left > 0)
                {
                    foreach (var s in due) fired.Add(s);
                    PreAlert = due.Min(); preUntil = now + 5;
                    Commit(); PreAlerted?.Invoke(PreAlert);
                }
                if (left <= 0)
                {
                    Phase = Phase.Finished; finishedAt = end; PreAlert = 0;
                    Commit(); Finished?.Invoke();
                }
            }
            else if (Phase == Phase.Finished && now - finishedAt > 60 && !P.TimerOvertime) Reset();   // 초과 표시를 끄면 1분 뒤 대기 상태로
        }

        // ---- 저장 ----

        void Commit()
        {
            string N(double v) => v.ToString("R", inv);
            P.SetRaw("tm.phase", Phase.ToString()); P.SetRaw("tm.duration", N(Duration)); P.SetRaw("tm.end", N(end));
            P.SetRaw("tm.paused", N(pausedLeft)); P.SetRaw("tm.finished", N(finishedAt)); P.SetRaw("tm.fired", string.Join(",", fired));
            P.SetRaw("sw.running", SwRunning ? "1" : "0"); P.SetRaw("sw.start", N(swStart)); P.SetRaw("sw.accum", N(swAccum));
            P.SetRaw("sw.laps", string.Join(",", Laps.Select(N)));
            Arm(); Changed?.Invoke();
        }

        static double Read(string k, double def, double lo, double hi) =>
            double.TryParse(P.Raw(k), NumberStyles.Float, inv, out var v) && v >= lo && v <= hi ? v : def;

        public void Load()
        {
            const double T = 1e11;
            Enum.TryParse(P.Raw("tm.phase"), out Phase ph);
            Phase = Enum.IsDefined(typeof(Phase), ph) ? ph : Phase.Idle;
            Duration = Read("tm.duration", 300, 1, Max);
            end = Read("tm.end", 0, 0, T); pausedLeft = Read("tm.paused", 0, 0, Max * 2); finishedAt = Read("tm.finished", 0, 0, T);
            fired = new HashSet<int>(Prefs.Ints(P.Raw("tm.fired")));
            var now = Clk.Now();
            if (Phase == Phase.Running && end == 0) Phase = Phase.Idle;
            // 꺼져 있는 동안 끝난 타이머는 끝난 상태로 (다시 울리지는 않음)
            if (Phase == Phase.Running && end < now) { Phase = Phase.Finished; finishedAt = end; }
            if (Phase == Phase.Finished && now - finishedAt > 60) Phase = Phase.Idle;
            swStart = Read("sw.start", 0, 0, T); swAccum = Read("sw.accum", 0, 0, T);
            SwRunning = P.Raw("sw.running") == "1" && swStart > 0;
            Laps = (P.Raw("sw.laps") ?? "").Split(',').Select(x => double.TryParse(x, NumberStyles.Float, inv, out var v) ? v : -1).Where(v => v >= 0 && v < T).ToList();
            Arm();
        }
    }

    // ---- 소리: 윈도우 판마다 들어 있는 파일이 달라서 직접 합성한다 ----

    static class Sounds
    {
        public static readonly (string id, string label)[] All =
            { ("chime", "차임"), ("bell", "벨"), ("digital", "디지털 알람"), ("soft", "부드럽게"), ("system", "시스템 기본"), ("none", "없음") };

        const int Rate = 44100;
        static readonly Dictionary<string, SoundPlayer> cache = new Dictionary<string, SoundPlayer>();
        static double cached = 1;   // cache 에 든 소리의 크기

        /// 시스템 기본 소리의 크기는 윈도우 설정을 따르므로 앱에서 바꿀 수 없음
        public static bool HasVolume(string id) => id != "none" && id != "system";

        /// volume: 0...1, 1 = 원래 크기
        public static void Play(string id, double volume)
        {
            try
            {
                if (id == "none") return;
                if (id == "system") { SystemSounds.Exclamation.Play(); return; }
                // SoundPlayer 에는 크기 조절이 없어 파형을 다시 만든다. 울리는 중인 소리의 메모리를 버리지 않게 먼저 멈춤
                if (volume != cached) { Stop(); cache.Clear(); cached = volume; }
                if (!cache.TryGetValue(id, out var p)) { cache[id] = p = new SoundPlayer(new MemoryStream(Wave(id, volume))); p.Load(); }
                p.Play();
            }
            catch (Exception e) when (e is InvalidOperationException || e is TimeoutException || e is IOException) { }   // 소리 장치가 없어도 타이머는 계속
        }
        public static void Stop() { foreach (var p in cache.Values) p.Stop(); }

        /// 음 하나 = 시작(초), 높이(Hz), 크기, 줄어드는 시간(초), 배음
        public static byte[] Wave(string id, double volume = 1)
        {
            (double at, double hz, double amp, double decay)[] n;
            double[] harm = { 1, .35, .12 }; var len = 1.8; var square = false;
            switch (id)
            {
                case "bell": n = new[] { (0.0, 880.0, .5, .55) }; harm = new[] { 1, .6, .4, .25 }; break;
                case "digital": n = new[] { 0, .14, .28, .42 }.Select(t => (t, 2093.0, .8, .09)).ToArray(); harm = new[] { 1.0 }; len = .7; square = true; break;
                case "soft": n = new[] { (0.0, 392.0, .45, .5), (.22, 523.25, .4, .6) }; harm = new[] { 1, .08 }; break;
                case "tick": n = new[] { (0.0, 1567.98, .4, .12) }; harm = new[] { 1, .2 }; len = .5; break;
                default: n = new[] { (0.0, 1046.5, .45, .45), (.16, 1318.5, .4, .5), (.32, 1568.0, .4, .6) }; break;
            }
            var count = (int)(Rate * len);
            var pcm = new short[count];
            for (int i = 0; i < count; i++)
            {
                double t = i / (double)Rate, v = 0;
                foreach (var (at, hz, amp, decay) in n)
                {
                    var q = t - at;
                    if (q < 0) continue;
                    double w = 0;
                    for (int k = 0; k < harm.Length; k++) w += harm[k] * Math.Sin(2 * Math.PI * hz * (k + 1) * q) * Math.Exp(-q * k * 3);
                    if (square) { w = Math.Sign(w) * .7; if (q > decay) w = 0; else v += w * amp; continue; }
                    v += w * amp * Math.Min(1, q / .004) * Math.Exp(-q / decay * 2.2);
                }
                v *= Math.Min(1, (len - t) / .03);   // 끝에서 딱 소리가 나지 않게
                pcm[i] = (short)(U.Clamp(v * .6, -1, 1) * U.Clamp(volume, 0, 1) * 32000);
            }
            using (var m = new MemoryStream())
            using (var w = new BinaryWriter(m))
            {
                void S(string s) { foreach (var c in s) w.Write((byte)c); }
                S("RIFF"); w.Write(36 + count * 2); S("WAVEfmt "); w.Write(16); w.Write((short)1); w.Write((short)1);
                w.Write(Rate); w.Write(Rate * 2); w.Write((short)2); w.Write((short)16); S("data"); w.Write(count * 2);
                foreach (var s in pcm) w.Write(s);
                w.Flush();
                return m.ToArray();
            }
        }
    }
}
