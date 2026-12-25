using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Text;
using System.Windows.Media;
using System.Windows.Threading;

namespace Tock
{
    static class Res
    {
        public static Stream Open(string name) => Assembly.GetExecutingAssembly().GetManifestResourceStream(name);
        public static IEnumerable<string[]> Tsv(string name)
        {
            using (var r = new StreamReader(Open(name), Encoding.UTF8))
                for (string l; (l = r.ReadLine()) != null;)
                    if (l.Length > 0) yield return l.Split('\t');
        }
    }

    static class U
    {
        public static double Clamp(double v, double lo, double hi) => Math.Max(lo, Math.Min(hi, v));
        public static Color Hex(uint v, double a = 1) =>
            Color.FromArgb((byte)Math.Round(Clamp(a, 0, 1) * 255), (byte)(v >> 16), (byte)(v >> 8), (byte)v);
        public static Color Alpha(this Color c, double a) => Color.FromArgb((byte)Math.Round(Clamp(a, 0, 1) * 255), c.R, c.G, c.B);
        public static SolidColorBrush Brush(this Color c) { var b = new SolidColorBrush(c); b.Freeze(); return b; }
    }

    // ---- 언어 (13개) ----

    sealed class Lang
    {
        public readonly string Id, Native, Culture;
        public readonly string DayPattern, DateOnly;   // 월·일 글자 형식 (요일 있음 / 없음)
        public readonly string Am, Pm, Fonts;
        public int Column;

        Lang(string id, string native, string culture, string day, string date, string fonts, string am = "AM", string pm = "PM")
        { Id = id; Native = native; Culture = culture; DayPattern = day; DateOnly = date; Fonts = fonts; Am = am; Pm = pm; }

        public bool WeekdayAfter => Id == "ko" || Id == "ja" || Id.StartsWith("zh");
        public bool IsLatin => !WeekdayAfter && Id != "ru" && Id != "hi" && Id != "th";

        public static readonly Lang[] All =
        {
            new Lang("ko", "한국어", "ko-KR", "M월 d일 (ddd)", "M월 d일", "Malgun Gothic", "오전", "오후"),
            new Lang("en", "English", "en-US", "ddd MMM d", "MMM d", "Segoe UI"),
            new Lang("ja", "日本語", "ja-JP", "M月d日(ddd)", "M月d日", "Yu Gothic UI, Meiryo UI", "午前", "午後"),
            new Lang("zh-Hans", "简体中文", "zh-CN", "M月d日 ddd", "M月d日", "Microsoft YaHei UI", "上午", "下午"),
            new Lang("zh-Hant", "繁體中文", "zh-TW", "M月d日 ddd", "M月d日", "Microsoft JhengHei UI", "上午", "下午"),
            new Lang("es", "Español", "es-ES", "ddd d MMM", "d MMM", "Segoe UI", "a. m.", "p. m."),
            new Lang("fr", "Français", "fr-FR", "ddd d MMM", "d MMM", "Segoe UI"),
            new Lang("de", "Deutsch", "de-DE", "ddd d. MMM", "d. MMM", "Segoe UI"),
            new Lang("it", "Italiano", "it-IT", "ddd d MMM", "d MMM", "Segoe UI"),
            new Lang("pt-BR", "Português (Brasil)", "pt-BR", "ddd d 'de' MMM", "d 'de' MMM", "Segoe UI"),
            new Lang("ru", "Русский", "ru-RU", "ddd d MMM", "d MMM", "Segoe UI"),
            new Lang("hi", "हिन्दी", "hi-IN", "ddd d MMM", "d MMM", "Nirmala UI", "पू", "अ"),
            new Lang("th", "ไทย", "th-TH", "ddd d MMM", "d MMM", "Leelawadee UI"),
        };
        static Lang() { for (int i = 0; i < All.Length; i++) All[i].Column = i; }

        public static Lang Find(string id) => All.FirstOrDefault(l => l.Id == id);

        static Lang system;
        public static Lang System => system ?? (system = Detect(CultureInfo.InstalledUICulture, CultureInfo.CurrentUICulture));
        static Lang Detect(CultureInfo installed, CultureInfo current)
        {
            var n = (current.Name.Length > 0 ? current : installed).Name.ToLowerInvariant();
            if (n.StartsWith("zh"))
                return Find(n.Contains("hant") || n.Contains("-tw") || n.Contains("-hk") || n.Contains("-mo") ? "zh-Hant" : "zh-Hans");
            if (n.StartsWith("pt")) return Find("pt-BR");
            return All.FirstOrDefault(l => n.StartsWith(l.Id.ToLowerInvariant())) ?? Find("en");
        }

        CultureInfo info;
        public CultureInfo Info
        {
            get
            {
                if (info != null) return info;
                var c = (CultureInfo)new CultureInfo(Culture, false).Clone();
                // 태국어의 불기 연도를 피하고 그레고리력으로 통일
                var g = c.OptionalCalendars.OfType<GregorianCalendar>().FirstOrDefault();
                if (g != null) c.DateTimeFormat.Calendar = g;
                return info = c;
            }
        }
    }

    static class L10n
    {
        static readonly Dictionary<string, string[]> table = new Dictionary<string, string[]>();
        static readonly Dictionary<string, string[]> countries = new Dictionary<string, string[]>();

        static L10n()
        {
            foreach (var r in Res.Tsv("strings.tsv").Skip(1)) table[r[0]] = r;
            foreach (var r in Res.Tsv("countries.tsv")) countries[r[0]] = r.Skip(1).ToArray();
            // 윈도우에만 있는 문구
            Add("트레이로 최소화", "Minimize to Tray", "トレイにしまう", "最小化到托盘", "縮到系統匣", "Minimizar en la bandeja", "Réduire dans la zone de notification", "In den Infobereich minimieren", "Riduci nell’area di notifica", "Minimizar na bandeja", "Свернуть в область уведомлений", "ट्रे में छोटा करें", "ย่อไปที่ถาดระบบ");
            Add("시계가 보이지 않으면 Ctrl+Alt+T를 누르세요. Tock을 다시 실행하면 이 설정이 열립니다.",
                "If the clock is hidden, press Ctrl+Alt+T. Running Tock again opens these settings.",
                "時計が見えないときはCtrl+Alt+Tを押してください。Tockをもう一度起動するとこの設定が開きます。",
                "如果看不到时钟，请按 Ctrl+Alt+T。再次运行 Tock 会打开此设置。",
                "如果看不到時鐘，請按 Ctrl+Alt+T。再次執行 Tock 會開啟此設定。",
                "Si el reloj está oculto, pulsa Ctrl+Alt+T. Al volver a ejecutar Tock se abren estos ajustes.",
                "Si l’horloge est masquée, appuyez sur Ctrl+Alt+T. Relancer Tock ouvre ces réglages.",
                "Ist die Uhr ausgeblendet, drücke Ctrl+Alt+T. Ein erneuter Start von Tock öffnet diese Einstellungen.",
                "Se l’orologio è nascosto, premi Ctrl+Alt+T. Riavviando Tock si aprono queste impostazioni.",
                "Se o relógio estiver oculto, pressione Ctrl+Alt+T. Executar o Tock novamente abre estes ajustes.",
                "Если часы скрыты, нажмите Ctrl+Alt+T. Повторный запуск Tock открывает эти настройки.",
                "घड़ी न दिखे तो Ctrl+Alt+T दबाएँ। Tock फिर से चलाने पर ये सेटिंग्स खुलती हैं।",
                "หากไม่เห็นนาฬิกา ให้กด Ctrl+Alt+T การเปิด Tock อีกครั้งจะเปิดการตั้งค่านี้");
            Add("24시간 안에 시작하는 일정을 시계 아래에 표시합니다. 일정은 이 PC에만 저장됩니다.",
                "Shows events starting within 24 hours below the clock. Events are stored only on this PC.",
                "24時間以内に始まる予定を時計の下に表示します。予定はこのPCにのみ保存されます。",
                "在时钟下方显示24小时内开始的日程。日程仅保存在这台电脑上。",
                "在時鐘下方顯示24小時內開始的行程。行程只儲存在這台電腦上。",
                "Muestra debajo del reloj los eventos que empiezan en 24 horas. Los eventos se guardan solo en este PC.",
                "Affiche sous l’horloge les événements commençant dans les 24 heures. Ils sont enregistrés uniquement sur ce PC.",
                "Zeigt unter der Uhr Termine, die in den nächsten 24 Stunden beginnen. Termine werden nur auf diesem PC gespeichert.",
                "Mostra sotto l’orologio gli eventi che iniziano entro 24 ore. Gli eventi sono salvati solo su questo PC.",
                "Mostra abaixo do relógio os eventos que começam em até 24 horas. Os eventos ficam salvos apenas neste PC.",
                "Показывает под часами события, которые начнутся в течение 24 часов. События хранятся только на этом компьютере.",
                "24 घंटे के भीतर शुरू होने वाले कार्यक्रम घड़ी के नीचे दिखाता है। कार्यक्रम केवल इसी PC पर सहेजे जाते हैं।",
                "แสดงกิจกรรมที่จะเริ่มภายใน 24 ชั่วโมงใต้นาฬิกา กิจกรรมจะบันทึกไว้ในพีซีเครื่องนี้เท่านั้น");
            Add("트레이 아이콘", "Tray Icon", "トレイアイコン", "托盘图标", "系統匣圖示", "Icono de la bandeja", "Icône de notification", "Infobereichssymbol", "Icona di notifica", "Ícone da bandeja", "Значок в области уведомлений", "ट्रे आइकन", "ไอคอนถาดระบบ");
            Add("트레이 아이콘에 남은 시간 표시", "Show Remaining Time in Tray Icon", "トレイアイコンに残り時間を表示", "在托盘图标中显示剩余时间", "在系統匣圖示顯示剩餘時間",
                "Mostrar tiempo restante en el icono de la bandeja", "Afficher le temps restant dans l’icône de notification", "Restzeit im Infobereichssymbol anzeigen",
                "Mostra tempo rimanente nell’icona di notifica", "Mostrar tempo restante no ícone da bandeja", "Показывать оставшееся время на значке", "ट्रे आइकन में शेष समय दिखाएँ", "แสดงเวลาที่เหลือบนไอคอนถาดระบบ");
        }
        static void Add(string ko, params string[] v) => table[ko] = new[] { ko }.Concat(v).ToArray();

        /// 맥 문구 속 단축키 표기를 윈도우에서 실제로 쓰는 조합으로
        public static string Get(string key)
        {
            var s = Find(key);
            foreach (var k in "TE") s = s.Replace("⌥⌘" + k, HotKeys.Label(k)).Replace("Ctrl+Alt+" + k, HotKeys.Label(k));
            return s;
        }
        static string Find(string key) => table.TryGetValue(key, out var r) ? r[Prefs.I.UiLang.Column] : key;
        public static string Country(string code, Lang l) => countries.TryGetValue(code, out var r) ? r[l.Column] : code;
        public static bool Has(string key) => table.ContainsKey(key);
    }

    // ---- 국가별 시간대 ----

    sealed class Zone
    {
        public readonly string Id, Region, Code, Windows;
        Zone(string id, string region, string code, string win) { Id = id; Region = region; Code = code; Windows = win; }

        public TimeZoneInfo Info
        {
            get { try { return TimeZoneInfo.FindSystemTimeZoneById(Windows); } catch (Exception) { return TimeZoneInfo.Utc; } }
        }

        public static readonly Zone[] All =
        {
            new Zone("Pacific/Auckland", "NZ", "AKL", "New Zealand Standard Time"),
            new Zone("Australia/Sydney", "AU", "SYD", "AUS Eastern Standard Time"),
            new Zone("Asia/Seoul", "KR", "SEL", "Korea Standard Time"),
            new Zone("Asia/Tokyo", "JP", "TYO", "Tokyo Standard Time"),
            new Zone("Asia/Shanghai", "CN", "BJS", "China Standard Time"),
            new Zone("Asia/Taipei", "TW", "TPE", "Taipei Standard Time"),
            new Zone("Asia/Hong_Kong", "HK", "HKG", "China Standard Time"),
            new Zone("Asia/Singapore", "SG", "SIN", "Singapore Standard Time"),
            new Zone("Asia/Manila", "PH", "MNL", "Singapore Standard Time"),
            new Zone("Asia/Bangkok", "TH", "BKK", "SE Asia Standard Time"),
            new Zone("Asia/Ho_Chi_Minh", "VN", "SGN", "SE Asia Standard Time"),
            new Zone("Asia/Jakarta", "ID", "JKT", "SE Asia Standard Time"),
            new Zone("Asia/Kolkata", "IN", "DEL", "India Standard Time"),
            new Zone("Asia/Dubai", "AE", "DXB", "Arabian Standard Time"),
            new Zone("Europe/Moscow", "RU", "MOW", "Russian Standard Time"),
            new Zone("Europe/Istanbul", "TR", "IST", "Turkey Standard Time"),
            new Zone("Africa/Cairo", "EG", "CAI", "Egypt Standard Time"),
            new Zone("Africa/Johannesburg", "ZA", "JNB", "South Africa Standard Time"),
            new Zone("Europe/Berlin", "DE", "BER", "W. Europe Standard Time"),
            new Zone("Europe/Paris", "FR", "PAR", "Romance Standard Time"),
            new Zone("Europe/Madrid", "ES", "MAD", "Romance Standard Time"),
            new Zone("Europe/Rome", "IT", "ROM", "W. Europe Standard Time"),
            new Zone("Europe/Amsterdam", "NL", "AMS", "W. Europe Standard Time"),
            new Zone("Europe/Zurich", "CH", "ZRH", "W. Europe Standard Time"),
            new Zone("Europe/Stockholm", "SE", "STO", "W. Europe Standard Time"),
            new Zone("Europe/London", "GB", "LON", "GMT Standard Time"),
            new Zone("UTC", "", "UTC", "UTC"),
            new Zone("America/Sao_Paulo", "BR", "SAO", "E. South America Standard Time"),
            new Zone("America/Argentina/Buenos_Aires", "AR", "BUE", "Argentina Standard Time"),
            new Zone("America/Toronto", "CA", "YTO", "Eastern Standard Time"),
            new Zone("America/Vancouver", "CA", "YVR", "Pacific Standard Time"),
            new Zone("America/New_York", "US", "NYC", "Eastern Standard Time"),
            new Zone("America/Chicago", "US", "CHI", "Central Standard Time"),
            new Zone("America/Denver", "US", "DEN", "Mountain Standard Time"),
            new Zone("America/Los_Angeles", "US", "LAX", "Pacific Standard Time"),
            new Zone("Pacific/Honolulu", "US", "HNL", "Hawaiian Standard Time"),
            new Zone("America/Mexico_City", "MX", "MEX", "Central Standard Time (Mexico)"),
        };

        public static Zone Find(string id) => string.IsNullOrEmpty(id) ? null : All.FirstOrDefault(z => z.Id == id);

        public TimeSpan Offset => Info.GetUtcOffset(DateTimeOffset.UtcNow);

        public static List<Zone> Sorted(Lang l) => All
            .OrderBy(z => z.Region == "" ? 0 : 1)
            .ThenBy(z => L10n.Country(z.Region, l), StringComparer.Create(l.Info, true))
            .ThenByDescending(z => z.Offset).ToList();

        public string Label(Lang l)
        {
            if (Region == "") return "UTC";
            var s = L10n.Country(Region, l);
            if (All.Count(z => z.Region == Region) > 1) s += " · " + Id.Split('/').Last().Replace('_', ' ');
            var m = (int)Offset.TotalMinutes;
            return s + " (UTC" + (m < 0 ? "−" : "+") + Math.Abs(m) / 60 + (m % 60 == 0 ? "" : ":" + (Math.Abs(m) % 60).ToString("00")) + ")";
        }
    }

    // ---- 테마 ----

    sealed class Theme
    {
        public string Name;
        public Color Bg, Stroke, Fg, Sec, Date;
        public double StrokeOpacity, BaseGhost;
        public bool Glow, IsLight;
        public double Ghost => Math.Min(0.6, BaseGhost * Prefs.I.GhostScale);

        public static readonly Theme[] All =
        {
            new Theme { Name = "Red LED", Bg = U.Hex(0x070707), Stroke = Colors.White, StrokeOpacity = .08, Fg = U.Hex(0xFF2A1F), Sec = U.Hex(0xFF2A1F), Date = U.Hex(0xB23A33), BaseGhost = .14, Glow = true },
            new Theme { Name = "Graphite", Bg = U.Hex(0x1C1C1E), Stroke = Colors.White, StrokeOpacity = .10, Fg = U.Hex(0xF5F5F7), Sec = U.Hex(0xA1A1A6), Date = U.Hex(0xA1A1A6), BaseGhost = .05 },
            new Theme { Name = "Paper", Bg = Colors.White, Stroke = Colors.Black, StrokeOpacity = .08, Fg = U.Hex(0x1D1D1F), Sec = U.Hex(0x6E6E73), Date = U.Hex(0x6E6E73), BaseGhost = .05, IsLight = true },
            new Theme { Name = "Amber", Bg = U.Hex(0x17130A), Stroke = U.Hex(0xFFB020), StrokeOpacity = .22, Fg = U.Hex(0xFFB020), Sec = U.Hex(0xFFB020), Date = U.Hex(0xB98A2A), BaseGhost = .12, Glow = true },
        };
        public static Theme Find(string n) => All.FirstOrDefault(t => t.Name == n) ?? All[0];
    }

    // ---- 설정 (%APPDATA%\Tock\settings.ini) ----

    sealed class Prefs
    {
        public static Prefs I = new Prefs();
        public static string Dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Tock");
        static string FilePath => Path.Combine(Dir, "settings.ini");

        readonly Dictionary<string, string> d = new Dictionary<string, string>();
        DispatcherTimer saver;
        public bool Persist = true;
        public event Action Changed;

        public void Load()
        {
            try
            {
                foreach (var l in File.ReadAllLines(FilePath))
                {
                    var i = l.IndexOf('=');
                    if (i > 0) d[l.Substring(0, i)] = l.Substring(i + 1);
                }
            }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }
        public void Save()
        {
            saver?.Stop();
            if (!Persist) return;
            try
            {
                // 쓰다가 꺼져도 적어 둔 일정이 사라지지 않게, 다른 이름으로 다 쓴 뒤 바꿔 놓음
                Directory.CreateDirectory(Dir);
                var tmp = FilePath + ".tmp";
                File.WriteAllLines(tmp, d.Select(p => p.Key + "=" + p.Value));
                if (File.Exists(FilePath)) File.Replace(tmp, FilePath, null); else File.Move(tmp, FilePath);
            }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }
        void Set(string k, string v, bool notify = true)
        {
            if (d.TryGetValue(k, out var o) && o == v) return;
            d[k] = v;
            if (saver == null) { saver = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(400) }; saver.Tick += (s, e) => Save(); }
            saver.Stop(); saver.Start();
            if (notify) Changed?.Invoke();
        }
        /// 타이머 상태처럼 화면 갱신과 무관한 값
        public string Raw(string k) => d.TryGetValue(k, out var v) ? v : null;
        public void SetRaw(string k, string v) => Set(k, v, false);
        public static int[] Ints(string s) => (s ?? "").Split(',').Select(x => int.TryParse(x, out var v) ? v : -1).Where(v => v > 0 && v <= TimerEngine.Max).Distinct().ToArray();
        int[] L(string k, params int[] def) => d.TryGetValue(k, out var v) ? Ints(v) : def;
        void SetL(string k, int[] v) => Set(k, string.Join(",", v));
        string S(string k, string def) => d.TryGetValue(k, out var v) ? v : def;
        bool B(string k, bool def) => d.TryGetValue(k, out var v) ? v == "1" : def;
        double N(string k, double def, double lo, double hi) =>
            d.TryGetValue(k, out var v) && double.TryParse(v, NumberStyles.Float, CultureInfo.InvariantCulture, out var x) && !double.IsNaN(x) ? U.Clamp(x, lo, hi) : def;
        void SetB(string k, bool v) => Set(k, v ? "1" : "0");
        void SetN(string k, double v) => Set(k, v.ToString("R", CultureInfo.InvariantCulture));

        public const double DefaultSpacing = -.1, DefaultGhost = .5;

        // 타이머·스톱워치
        public Mode Mode { get => Enum.TryParse(S("mode", "Clock"), out Mode m) && Enum.IsDefined(typeof(Mode), m) ? m : Mode.Clock; set => Set("mode", value.ToString()); }
        public bool TimerMillis { get => B("timerMillis", false); set => SetB("timerMillis", value); }
        /// 끝나기 전 알림 (초)
        public int[] PreAlerts { get => L("preAlerts", 60); set => SetL("preAlerts", value); }
        public string TimerSound { get => Sounds.All.Any(x => x.id == S("timerSound", "")) ? S("timerSound", "") : "chime"; set => Set("timerSound", value); }
        /// 타이머 소리 크기 (0...1)
        public double TimerVolume { get => N("timerVolume", 1, 0, 1); set => SetN("timerVolume", value); }
        public bool SoundRepeat { get => B("soundRepeat", true); set => SetB("soundRepeat", value); }
        public bool TimerNotify { get => B("timerNotify", true); set => SetB("timerNotify", value); }
        public bool TimerFlash { get => B("timerFlash", true); set => SetB("timerFlash", value); }
        public bool TimerOvertime { get => B("timerOvertime", true); set => SetB("timerOvertime", value); }
        public int[] Presets { get => L("presets", 60, 180, 300, 600, 900, 1500, 1800, 3600); set => SetL("presets", value); }
        public int[] Recents { get => L("recentDurations"); set => SetL("recentDurations", value); }
        public bool StopwatchCentis { get => B("stopwatchCentis", true); set => SetB("stopwatchCentis", value); }
        public bool LapsVisible { get => B("lapsVisible", true); set => SetB("lapsVisible", value); }
        public bool TrayRemaining { get => B("trayRemaining", true); set => SetB("trayRemaining", value); }

        // 일정
        public bool ShowAgenda { get => B("showAgenda", false); set => SetB("showAgenda", value); }
        public bool AgendaInput { get => B("agendaInput", true); set => SetB("agendaInput", value); }
        public bool AgendaCurrent { get => B("agendaCurrent", true); set => SetB("agendaCurrent", value); }
        public bool AgendaDigits { get => B("agendaDigits", false); set => SetB("agendaDigits", value); }
        /// 일정 입력란과 목록의 글자 크기 (시계 크기에서 정해지는 크기의 배율)
        public double AgendaScale { get => N("agendaScale", 1, .6, 2); set => SetN("agendaScale", U.Clamp(value, .6, 2)); }
        public bool AgendaSeconds { get => B("agendaSeconds", false); set => SetB("agendaSeconds", value); }

        public bool ClockVisible { get => B("clockVisible", true); set => SetB("clockVisible", value); }
        public bool Seconds { get => B("seconds", true); set => SetB("seconds", value); }
        public bool Millis { get => B("millis", false); set => SetB("millis", value); }
        public bool ShowDate { get => B("showDate", false); set => SetB("showDate", value); }
        public bool ShowWeekday { get => B("showWeekday", true); set => SetB("showWeekday", value); }
        public bool Progress { get => B("progress", false); set => SetB("progress", value); }
        public bool BlinkColon { get => B("blinkColon", true); set => SetB("blinkColon", value); }
        public bool H12 { get => B("h12", false); set => SetB("h12", value); }
        public bool LocalAmPm { get => B("localAmPm", false); set => SetB("localAmPm", value); }
        public bool Locked { get => B("locked", false); set => SetB("locked", value); }
        public bool Snap { get => B("snap", true); set => SetB("snap", value); }
        /// 시계를 화면 옆으로 던지면 숨김
        public bool FlickHide { get => B("flickHide", true); set => SetB("flickHide", value); }
        public bool HideInShare { get => B("hideInScreenShare", true); set => SetB("hideInScreenShare", value); }
        public bool Digital { get => B("digital", true); set => SetB("digital", value); }
        public string ThemeName { get => S("theme", "Red LED"); set => Set("theme", value); }
        public Theme Theme => Theme.Find(ThemeName);
        public string DateStyle { get => S("dateStyle", "monthDay"); set => Set("dateStyle", value); }
        public string AppLang { get => S("appLang", "system"); set => Set("appLang", value); }
        public string DateLang { get => S("dateLang", "app"); set => Set("dateLang", value); }
        public string ZoneId { get => S("timeZone", ""); set => Set("timeZone", value); }
        public Lang UiLang => Lang.Find(AppLang) ?? Lang.System;
        public Lang DateAppLang => Lang.Find(DateLang) ?? UiLang;
        public Zone Zone => Zone.Find(ZoneId);
        public bool ShowsDateRow => ShowDate || Zone != null;
        public double FontSize { get => N("fontSize", 40, 16, 1000); set => SetN("fontSize", value); }
        public double Opacity { get => N("opacity", .94, .2, 1); set => SetN("opacity", U.Clamp(value, .2, 1)); }
        public double LetterSpacing { get => N("letterSpacing", DefaultSpacing, -.2, .5); set => SetN("letterSpacing", value); }
        public double GhostScale { get => N("ghostScale", DefaultGhost, 0, 3); set => SetN("ghostScale", value); }
        public double GlowStrength { get => N("glowStrength", 1, 0, 2); set => SetN("glowStrength", value); }
        public double FullscreenScale { get => N("fullscreenScale", .8, .2, 1); set => SetN("fullscreenScale", value); }
        public (int x, int y)? Position
        {
            get => d.ContainsKey("posX") && d.ContainsKey("posY") ? ((int, int)?)((int)N("posX", 0, -1e6, 1e6), (int)N("posY", 0, -1e6, 1e6)) : null;
            set { if (value == null) return; Set("posX", value.Value.x.ToString(), false); Set("posY", value.Value.y.ToString(), false); }
        }
    }

    // ---- 시각 ----

    sealed class ClockTime
    {
        public string Hour, Minute, Second, DateText;
        public string[] AmPm = new string[0];
        public bool IsPm, ColonOn;
        public double DayFraction;

        // 그리기에 쓰는 값 (시계·타이머·스톱워치 공통)
        public Mode Mode;
        public string Main;                  // 큰 숫자: "14:27", "04:37", "1:24:37"
        public string Day;                   // 1일 이상일 때 일 수 (큰 숫자 앞, 작은 d)
        public string Small;                 // 작은 숫자: 초·밀리초·1/100초
        public string LabelIcon, ExtraIcon, Extra;   // 아래 줄 앞 아이콘, 뒤에 붙는 아이콘 + 글자
        public double Bar = 1;               // 타이머 남은 비율
        public double[] Marks = new double[0];   // 미리 알림 눈금
        public double Dim = 1;               // 숫자 밝기 (일시정지·초과)
        public bool Flash, Pulse;
        public Lang RowLang;                 // 아래 줄 글자의 언어
        public List<AgendaLine> Agenda = new List<AgendaLine>();   // 일정 (시계 모드)

        public static readonly (string id, string label, string pattern)[] Styles =
        {
            ("monthDay", null, null), ("ymdSlash", "YYYY/MM/DD", "yyyy'/'MM'/'dd"), ("mdySlash", "MM/DD/YYYY", "MM'/'dd'/'yyyy"),
            ("dmySlash", "DD/MM/YYYY", "dd'/'MM'/'yyyy"), ("ymdDash", "YYYY-MM-DD", "yyyy'-'MM'-'dd"),
            ("ymdDot", "YYYY.MM.DD", "yyyy'.'MM'.'dd"), ("mdSlash", "MM/DD", "MM'/'dd"),
        };
        public static string StyleLabel(string id) => Styles.First(s => s.id == id).label ?? L10n.Get("월 일 (글자)");

        public static DateTime Now(Prefs p) => TimeZoneInfo.ConvertTimeFromUtc(Clk.Utc(Clk.Now()), p.Zone?.Info ?? TimeZoneInfo.Local);

        public ClockTime(DateTime t, Prefs p)
        {
            IsPm = t.Hour >= 12;
            var inv = CultureInfo.InvariantCulture;
            if (p.H12)
            {
                var h = t.Hour % 12 == 0 ? 12 : t.Hour % 12;
                Hour = p.Digital ? h.ToString(inv).PadLeft(2) : h.ToString(inv);
                AmPm = p.LocalAmPm ? new[] { p.UiLang.Am, p.UiLang.Pm } : new[] { "AM", "PM" };
            }
            else Hour = t.Hour.ToString("00", inv);
            Minute = t.Minute.ToString("00", inv);
            Second = t.Second.ToString("00", inv) + (p.Millis ? "." + t.Millisecond.ToString("000", inv) : "");
            ColonOn = !p.BlinkColon || t.Millisecond < 500;
            DayFraction = t.TimeOfDay.TotalDays;
            var parts = new List<string>();
            if (p.Zone != null) parts.Add(p.Zone.Code);
            if (p.ShowDate) parts.Add(FormatDate(t, p.DateStyle, p.DateAppLang, p.ShowWeekday, p.Digital));
            DateText = string.Join("  ", parts);
            Mode = p.Mode; Main = Hour + ":" + Minute; Small = p.Seconds ? Second : null;
            RowLang = Mode == Mode.Clock ? p.DateAppLang : p.UiLang;

            var eng = TimerEngine.I;
            if (Mode == Mode.Clock)
            {
                Agenda = Tock.Agenda.I.Lines(Clk.Now());
                // 시계로 돌아와도 재던 시간은 아래 줄 뒤에 작게
                if (eng.TimerActive) { ExtraIcon = "timer"; var left = eng.Remaining(); Extra = (left < 0 ? "-" : "") + TimeFormat.Text(Math.Abs(left), 0, left >= 0); }
                else if (eng.SwActive) { ExtraIcon = "stopwatch"; Extra = TimeFormat.Text(eng.Elapsed()); }
                return;
            }
            AmPm = new string[0]; ColonOn = true;
            var still = !Motion;
            var blink = !still && Clk.Now() % 1 < .5;
            if (Mode == Mode.Timer) ForTimer(eng, p, blink, still); else ForStopwatch(eng, p, blink, still);
        }

        /// 윈도우의 "애니메이션 효과"를 끄면 깜빡이지 않음
        public static bool Motion => System.Windows.SystemParameters.ClientAreaAnimation;

        static string Label(string key, Prefs p) => Segment(L10n.Get(key), p);
        static string Segment(string s, Prefs p) => p.Digital ? Upper(s, p.UiLang) : s;

        void ForTimer(TimerEngine eng, Prefs p, bool blink, bool still)
        {
            var left = eng.Remaining();
            var (d, main, small) = TimeFormat.Parts(Math.Abs(left), p.TimerMillis ? 3 : 0, left >= 0);
            Main = (left < 0 ? "-" : "") + main; Day = d; Small = small; LabelIcon = "timer";
            switch (eng.Phase)
            {
                case Phase.Idle: DateText = Label("타이머", p); break;
                case Phase.Running:
                    if (eng.PreAlert > 0) { Pulse = true; LabelIcon = "alarm"; DateText = Segment(TimeFormat.Left(eng.PreAlert), p); }
                    else DateText = Label("종료", p) + " " + EndText(Clk.Now() + left, p);
                    break;
                case Phase.Paused: LabelIcon = "pause_fill"; DateText = Label("일시정지", p); Dim = blink || still ? 1 : .35; break;
                case Phase.Finished:
                    LabelIcon = "bell_fill";
                    if (-left < 60 || !p.TimerOvertime)
                    {
                        Main = "00:00"; Day = null; Small = p.TimerMillis ? "000" : null;
                        DateText = Label("시간 끝", p); Flash = p.TimerFlash && blink;
                    }
                    else { DateText = Label("초과", p); Dim = .6; }
                    break;
            }
            Bar = U.Clamp(left / eng.Duration, 0, 1);
            Marks = p.PreAlerts.Where(x => x < eng.Duration).Select(x => x / eng.Duration).ToArray();
        }

        void ForStopwatch(TimerEngine eng, Prefs p, bool blink, bool still)
        {
            var t = eng.Elapsed(); var f = p.StopwatchCentis ? 2 : 0;
            (Day, Main, Small) = TimeFormat.Parts(t, f, false);
            LabelIcon = "stopwatch";
            if (!eng.SwActive) DateText = Label("스톱워치", p);
            else if (!eng.SwRunning) { LabelIcon = "pause_fill"; DateText = Label("일시정지", p); Dim = blink || still ? 1 : .35; }
            else { DateText = "LAP " + (eng.Laps.Count + 1); Extra = TimeFormat.Text(t - (eng.Laps.Count > 0 ? eng.Laps[eng.Laps.Count - 1] : 0), f); }
        }

        public static string AmPmText(DateTime t, Prefs p) => p.LocalAmPm ? t.Hour >= 12 ? p.UiLang.Pm : p.UiLang.Am : t.Hour >= 12 ? "PM" : "AM";

        /// 끝나는 시각: 12시간제면 2:32PM
        public static string EndText(double at, Prefs p)
        {
            var u = Clk.Utc(at);
            var e = TimeZoneInfo.ConvertTimeFromUtc(u, p.Zone?.Info ?? TimeZoneInfo.Local);
            var inv = CultureInfo.InvariantCulture;
            if (!p.H12) return e.ToString("HH:mm", inv);
            return (e.Hour % 12 == 0 ? 12 : e.Hour % 12) + ":" + e.Minute.ToString("00", inv) + AmPmText(e, p);
        }

        public static string FormatDate(DateTime t, string style, Lang l, bool weekday, bool digital)
        {
            var num = Styles.FirstOrDefault(s => s.id == style).pattern;
            var pat = num == null ? (weekday ? l.DayPattern : l.DateOnly)
                : !weekday ? num : l.WeekdayAfter ? num + " (ddd)" : "ddd " + num;
            var s2 = t.ToString(pat.Length == 1 ? "%" + pat : pat, l.Info);
            return digital ? Upper(s2.Replace(",", ""), l) : s2;
        }

        static string Upper(string s2, Lang l)
        {
            if (l.IsLatin)   // 세그먼트에는 악센트가 없음 (DÉC. → DEC.)
                s2 = new string(s2.Normalize(NormalizationForm.FormD).Where(c => CharUnicodeInfo.GetUnicodeCategory(c) != UnicodeCategory.NonSpacingMark).ToArray());
            return s2.ToUpper(l.Info);
        }
    }
}
