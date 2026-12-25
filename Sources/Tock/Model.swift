import AppKit
import Combine
import SwiftUI

// MARK: - Colors

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

// MARK: - Theme

struct Theme {
    let bg: Color
    let stroke: Color
    let strokeOpacity: Double
    let fg: Color
    let sec: Color
    let date: Color
    let ghost: Double
    let glow: Bool
    let isLight: Bool
}

enum ThemeID: String, CaseIterable, Identifiable {
    case redLED = "Red LED", graphite = "Graphite", paper = "Paper", amber = "Amber"
    var id: String { rawValue }

    /// 꺼진 세그먼트(뒤에 비치는 8) 진하기는 사용자 설정(ghostScale)을 곱해서 적용
    var theme: Theme {
        let t = baseTheme
        let g = min(0.6, t.ghost * Prefs.shared.ghostScale)
        return Theme(bg: t.bg, stroke: t.stroke, strokeOpacity: t.strokeOpacity, fg: t.fg, sec: t.sec,
                     date: t.date, ghost: g, glow: t.glow, isLight: t.isLight)
    }

    var baseTheme: Theme {
        switch self {
        case .redLED:
            return Theme(bg: Color(hex: 0x070707), stroke: .white, strokeOpacity: 0.08, fg: Color(hex: 0xFF2A1F),
                         sec: Color(hex: 0xFF2A1F), date: Color(hex: 0xB23A33), ghost: 0.14, glow: true, isLight: false)
        case .graphite:
            return Theme(bg: Color(hex: 0x1C1C1E), stroke: .white, strokeOpacity: 0.10, fg: Color(hex: 0xF5F5F7),
                         sec: Color(hex: 0xA1A1A6), date: Color(hex: 0xA1A1A6), ghost: 0.05, glow: false, isLight: false)
        case .paper:
            return Theme(bg: .white, stroke: .black, strokeOpacity: 0.08, fg: Color(hex: 0x1D1D1F),
                         sec: Color(hex: 0x6E6E73), date: Color(hex: 0x6E6E73), ghost: 0.05, glow: false, isLight: true)
        case .amber:
            return Theme(bg: Color(hex: 0x17130A), stroke: Color(hex: 0xFFB020), strokeOpacity: 0.22, fg: Color(hex: 0xFFB020),
                         sec: Color(hex: 0xFFB020), date: Color(hex: 0xB98A2A), ghost: 0.12, glow: true, isLight: false)
        }
    }
}

enum Face: String, CaseIterable, Identifiable {
    case digital, pretendard
    var id: String { rawValue }
    var label: String { self == .digital ? L("디지털") : "Pretendard" }
}

enum ClockSize: String, CaseIterable, Identifiable {
    case S, M, L
    var id: String { rawValue }
    var fontSize: Double {
        switch self { case .S: return 24; case .M: return 40; case .L: return 64 }
    }
}

enum HourMode: String, CaseIterable, Identifiable {
    case h12, h24
    var id: String { rawValue }
}

enum AmPmStyle: String, CaseIterable, Identifiable {
    case en
    case local = "ko"   // 앱 언어의 표기 (이전 버전의 "ko" 값을 그대로 이어받음)
    var id: String { rawValue }
}

/// 날짜 형식
enum DateStyle: String, CaseIterable, Identifiable {
    case monthDay, ymdSlash, mdySlash, dmySlash, ymdDash, ymdDot, mdSlash
    var id: String { rawValue }
    var label: String {
        switch self {
        case .monthDay: return L("월 일 (글자)")
        case .ymdSlash: return "YYYY/MM/DD"
        case .mdySlash: return "MM/DD/YYYY"
        case .dmySlash: return "DD/MM/YYYY"
        case .ymdDash: return "YYYY-MM-DD"
        case .ymdDot: return "YYYY.MM.DD"
        case .mdSlash: return "MM/DD"
        }
    }
    var pattern: String? {
        switch self {
        case .monthDay: return nil
        case .ymdSlash: return "yyyy/MM/dd"
        case .mdySlash: return "MM/dd/yyyy"
        case .dmySlash: return "dd/MM/yyyy"
        case .ymdDash: return "yyyy-MM-dd"
        case .ymdDot: return "yyyy.MM.dd"
        case .mdSlash: return "MM/dd"
        }
    }
}

// MARK: - Preferences (UserDefaults 영구 저장)

final class Prefs: ObservableObject {
    static let shared = Prefs()
    private let d = UserDefaults.standard

    private static func load<T>(_ key: String, _ def: T) -> T {
        UserDefaults.standard.object(forKey: key) as? T ?? def
    }
    private static func loadEnum<T: RawRepresentable>(_ key: String, _ def: T) -> T where T.RawValue == String {
        (UserDefaults.standard.string(forKey: key)).flatMap(T.init(rawValue:)) ?? def
    }

    @Published var clockVisible: Bool = load("clockVisible", true) { didSet { d.set(clockVisible, forKey: "clockVisible") } }
    @Published var seconds: Bool = load("seconds", true) { didSet { d.set(seconds, forKey: "seconds") } }
    @Published var showDate: Bool = load("showDate", false) { didSet { d.set(showDate, forKey: "showDate") } }
    /// 자간: 숫자 사이 간격 조절(글자 높이 비율). -0.1 = 기본, -0.2(좁게) … +0.5(넓게)
    static let defaultLetterSpacing = -0.1
    static let defaultGhostScale = 0.5
    @Published var letterSpacing: Double = load("letterSpacing", Prefs.defaultLetterSpacing) { didSet { d.set(letterSpacing, forKey: "letterSpacing") } }
    static let letterSpacingRange: ClosedRange<Double> = -0.2...0.5
    /// 전체화면 시계 크기: 1.0 = 숫자가 화면 가장자리에 닿는 최대 크기
    @Published var fullscreenScale: Double = load("fullscreenScale", 0.8) { didSet { d.set(fullscreenScale, forKey: "fullscreenScale") } }
    static let fullscreenScaleRange: ClosedRange<Double> = 0.2...1.0
    /// 꺼진 세그먼트 대비: 0 = 안 보임, 1 = 테마 본래 진하기, 3 = 진하게 (기본 0.5)
    @Published var ghostScale: Double = load("ghostScale", Prefs.defaultGhostScale) { didSet { d.set(ghostScale, forKey: "ghostScale") } }
    static let ghostScaleRange: ClosedRange<Double> = 0...3
    /// 네온(빛 번짐) 강도: 0 = 끔, 1 = 기본, 2 = 최대
    @Published var glowStrength: Double = load("glowStrength", 1.0) { didSet { d.set(glowStrength, forKey: "glowStrength") } }
    static let glowStrengthRange: ClosedRange<Double> = 0...2
    @Published var millis: Bool = load("millis", false) { didSet { d.set(millis, forKey: "millis") } }
    @Published var dateStyle: DateStyle = loadEnum("dateStyle", .monthDay) { didSet { d.set(dateStyle.rawValue, forKey: "dateStyle") } }
    @Published var showWeekday: Bool = load("showWeekday", true) { didSet { d.set(showWeekday, forKey: "showWeekday") } }
    /// 날짜 언어: "app"(앱 언어와 같게) 또는 AppLang 값
    @Published var dateLang: String = Prefs.initialDateLang() { didSet { d.set(dateLang, forKey: "dateLang") } }
    var dateAppLang: AppLang { AppLang(rawValue: dateLang) ?? uiLang }
    /// 예전 버전에서 올라온 경우에는 기존 기본값(영문)을 유지하고, 새로 설치하면 앱 언어를 따른다.
    private static func initialDateLang() -> String {
        let d = UserDefaults.standard
        if let v = d.string(forKey: "dateLang") { return v }
        let v = d.bool(forKey: "onboarded") ? "en" : "app"
        d.set(v, forKey: "dateLang")
        return v
    }

    /// 앱 언어: "system" 또는 AppLang 값
    @Published var appLang: String = load("appLang", "system") { didSet { d.set(appLang, forKey: "appLang") } }
    var uiLang: AppLang { AppLang(rawValue: appLang) ?? .system }

    /// 시간대 식별자. 빈 문자열이면 시스템 시간대
    @Published var timeZoneID: String = load("timeZone", "") { didSet { d.set(timeZoneID, forKey: "timeZone") } }
    var zone: WorldZone? { WorldZone.find(timeZoneID) }
    var timeZone: TimeZone { zone?.timeZone ?? .autoupdatingCurrent }
    /// 날짜 줄을 그릴지 (날짜가 꺼져 있어도 다른 시간대면 도시 코드를 보여 줌)
    var showsDateRow: Bool { showDate || zone != nil }
    @Published var progress: Bool = load("progress", false) { didSet { d.set(progress, forKey: "progress") } }
    @Published var blinkColon: Bool = load("blinkColon", true) { didSet { d.set(blinkColon, forKey: "blinkColon") } }
    @Published var locked: Bool = load("locked", false) { didSet { d.set(locked, forKey: "locked") } }
    @Published var snap: Bool = load("snap", true) { didSet { d.set(snap, forKey: "snap") } }
    /// 시계를 화면 옆으로 던지면 숨김
    @Published var flickHide: Bool = load("flickHide", true) { didSet { d.set(flickHide, forKey: "flickHide") } }
    @Published var allSpaces: Bool = load("allSpaces", true) { didSet { d.set(allSpaces, forKey: "allSpaces") } }
    @Published var hideInScreenShare: Bool = load("hideInScreenShare", true) { didSet { d.set(hideInScreenShare, forKey: "hideInScreenShare") } }
    @Published var showMenuBarIcon: Bool = load("showMenuBarIcon", true) { didSet { d.set(showMenuBarIcon, forKey: "showMenuBarIcon") } }
    @Published var opacity: Double = load("opacity", 0.94) { didSet { d.set(opacity, forKey: "opacity") } }
    @Published var onboarded: Bool = load("onboarded", false) { didSet { d.set(onboarded, forKey: "onboarded") } }

    @Published var theme: ThemeID = loadEnum("theme", .redLED) { didSet { d.set(theme.rawValue, forKey: "theme") } }
    @Published var face: Face = loadEnum("face", .digital) { didSet { d.set(face.rawValue, forKey: "face") } }
    /// 시계 글자 크기(pt). S/M/L 은 24/40/64 프리셋, 드래그·스크롤로 그 사이 아무 값이나 가능.
    @Published var fontSize: Double = load("fontSize", loadEnum("size", ClockSize.M).fontSize) {
        didSet { d.set(fontSize, forKey: "fontSize") }
    }
    static let fontSizeRange: ClosedRange<Double> = 16...1000   // 실제 최대는 화면 크기로 제한

    /// 가장 가까운 프리셋(설정·메뉴 표시용). 대입하면 그 프리셋 크기로.
    var size: ClockSize {
        get { ClockSize.allCases.min(by: { abs($0.fontSize - fontSize) < abs($1.fontSize - fontSize) })! }
        set { fontSize = newValue.fontSize }
    }
    @Published var hourMode: HourMode = loadEnum("hourMode", .h24) { didSet { d.set(hourMode.rawValue, forKey: "hourMode") } }
    @Published var ampmStyle: AmPmStyle = loadEnum("ampmStyle", .en) { didSet { d.set(ampmStyle.rawValue, forKey: "ampmStyle") } }

    // MARK: 타이머 · 스톱워치
    @Published var mode: Mode = loadEnum("mode", .clock) { didSet { d.set(mode.rawValue, forKey: "mode") } }
    /// 밀리초 3자리 (타이머)
    @Published var timerMillis: Bool = load("timerMillis", false) { didSet { d.set(timerMillis, forKey: "timerMillis") } }
    /// 끝나기 전 알림 (초). 기본 1분 전
    @Published var preAlerts: [Int] = load("preAlerts", [60]) { didSet { d.set(preAlerts, forKey: "preAlerts") } }
    @Published var timerSound: TimerSound = loadEnum("timerSound", .chime) { didSet { d.set(timerSound.rawValue, forKey: "timerSound") } }
    /// 타이머 소리 크기 (0...1). 1 = 원래 크기
    @Published var timerVolume: Double = load("timerVolume", 1) { didSet { d.set(timerVolume, forKey: "timerVolume") } }
    /// 끝날 때 소리를 끌 때까지 반복(최대 1분)
    @Published var soundRepeat: Bool = load("soundRepeat", true) { didSet { d.set(soundRepeat, forKey: "soundRepeat") } }
    @Published var timerNotify: Bool = load("timerNotify", true) { didSet { d.set(timerNotify, forKey: "timerNotify") } }
    @Published var timerFlash: Bool = load("timerFlash", true) { didSet { d.set(timerFlash, forKey: "timerFlash") } }
    @Published var timerOvertime: Bool = load("timerOvertime", true) { didSet { d.set(timerOvertime, forKey: "timerOvertime") } }
    /// 프리셋 (초)
    @Published var presets: [Int] = load("presets", [60, 180, 300, 600, 900, 1500, 1800, 3600]) { didSet { d.set(presets, forKey: "presets") } }
    @Published var recentDurations: [Int] = load("recentDurations", []) { didSet { d.set(recentDurations, forKey: "recentDurations") } }
    /// 스톱워치 1/100초
    @Published var stopwatchCentis: Bool = load("stopwatchCentis", true) { didSet { d.set(stopwatchCentis, forKey: "stopwatchCentis") } }
    @Published var lapsVisible: Bool = load("lapsVisible", true) { didSet { d.set(lapsVisible, forKey: "lapsVisible") } }
    // MARK: 일정
    @Published var showAgenda: Bool = load("showAgenda", false) { didSet { d.set(showAgenda, forKey: "showAgenda") } }
    /// 시계 바로 아래 일정 입력란 (시계 모드)
    @Published var agendaInput: Bool = load("agendaInput", true) { didSet { d.set(agendaInput, forKey: "agendaInput") } }
    /// 진행 중인 일정이 끝나기까지 남은 시간도 표시
    @Published var agendaCurrent: Bool = load("agendaCurrent", true) { didSet { d.set(agendaCurrent, forKey: "agendaCurrent") } }
    /// 남은 시간을 "1시간 32분" 대신 "1:32" 로
    @Published var agendaDigits: Bool = load("agendaDigits", false) { didSet { d.set(agendaDigits, forKey: "agendaDigits") } }
    @Published var agendaSeconds: Bool = load("agendaSeconds", false) { didSet { d.set(agendaSeconds, forKey: "agendaSeconds") } }
    /// 일정 입력란과 목록의 글자 크기 (시계 크기에서 정해지는 크기의 배율)
    @Published var agendaScale: Double = load("agendaScale", 1) { didSet { d.set(agendaScale, forKey: "agendaScale") } }
    static let agendaScaleRange: ClosedRange<Double> = 0.6...2
    @Published var agendaCalendar: Bool = load("agendaCalendar", false) { didSet { d.set(agendaCalendar, forKey: "agendaCalendar") } }
    /// 표시하지 않을 캘린더
    @Published var agendaHidden: [String] = load("agendaHidden", []) { didSet { d.set(agendaHidden, forKey: "agendaHidden") } }

    /// 메뉴 막대 아이콘 옆에 남은 시간
    @Published var menuBarRemaining: Bool = load("menuBarRemaining", true) { didSet { d.set(menuBarRemaining, forKey: "menuBarRemaining") } }


    /// 시계 창 왼쪽 위 모서리(화면 좌표). nil이면 기본 위치(우상단).
    var savedTopLeft: CGPoint? {
        get {
            guard let x = d.object(forKey: "posX") as? Double, let y = d.object(forKey: "posY") as? Double else { return nil }
            return CGPoint(x: x, y: y)
        }
        set {
            if let p = newValue { d.set(Double(p.x), forKey: "posX"); d.set(Double(p.y), forKey: "posY") }
            else { d.removeObject(forKey: "posX"); d.removeObject(forKey: "posY") }
        }
    }
}

// MARK: - Time

struct ClockTime {
    var hourText: String      // "14" / " 2" (디지털 12시간제) / "2" (Pretendard 12시간제)
    var minuteText: String
    var secondText: String    // "27" 또는 밀리초 표시 시 "27.483"
    var ampm: String?         // "AM" / "PM" 또는 앱 언어 표기
    var ampmLabels: [String]  // [오전, 오후] 표기. 24시간제면 빈 배열
    var isPM: Bool
    var dateText: String
    var dayFraction: Double   // 0...1
    var colonOn: Bool

    // 그리기에 쓰는 일반화된 값 (시계 · 타이머 · 스톱워치 공통)
    var mode: Mode = .clock
    var mainText: String = ""         // 큰 숫자: "14:27", "04:37", "1:24:37"
    var dayText: String? = nil        // 1일 이상일 때 일 수 (큰 숫자 앞, 작은 d)
    var smallText: String? = nil      // 작은 숫자: 초 · 밀리초 · 1/100초
    var labelIcon: String? = nil      // 아래 줄 앞 아이콘
    var extraIcon: String? = nil      // 아래 줄 뒤에 붙는 아이콘 + 글자 (시계 모드에서 돌아가는 타이머)
    var extraText: String? = nil
    var bar: Double? = nil            // 타이머 남은 비율 (막대)
    var barMarks: [Double] = []       // 미리 알림 눈금 (막대 위치 0...1)
    var dim: Double = 1               // 숫자 밝기 (일시정지 깜빡임 · 초과)
    var flash = false                 // 끝남: 판 전체 깜빡임
    var pulse = false                 // 미리 알림: 테두리 한 번
    var agenda: [AgendaLine] = []     // 다음 일정 (시계 모드)
    var hasLabelRow: Bool { !dateText.isEmpty || extraText != nil }

    init(date: Date, prefs: Prefs, reduceMotion: Bool) {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = prefs.timeZone
        let c = cal.dateComponents([.hour, .minute, .second, .nanosecond], from: date)
        let h = c.hour ?? 0, m = c.minute ?? 0, s = c.second ?? 0
        let frac = Double(c.nanosecond ?? 0) / 1_000_000_000
        isPM = h >= 12
        if prefs.hourMode == .h12 {
            let h12 = h % 12 == 0 ? 12 : h % 12
            hourText = prefs.face == .digital ? String(format: "%2d", h12) : "\(h12)"
            ampmLabels = ClockTime.ampmLabels(prefs.ampmStyle, lang: prefs.uiLang)
            ampm = ampmLabels[isPM ? 1 : 0]
        } else {
            hourText = String(format: "%02d", h)
            ampm = nil
            ampmLabels = []
        }
        minuteText = String(format: "%02d", m)
        secondText = prefs.millis
            ? String(format: "%02d.%03d", s, min(999, Int(frac * 1000)))
            : String(format: "%02d", s)
        let day = prefs.showDate
            ? ClockTime.formatDate(date, style: prefs.dateStyle, lang: prefs.dateAppLang, weekday: prefs.showWeekday,
                                   digital: prefs.face == .digital, timeZone: prefs.timeZone)
            : nil
        dateText = [prefs.zone?.code, day].compactMap { $0 }.joined(separator: "  ")
        dayFraction = (Double(h * 3600 + m * 60 + s) + frac) / 86400
        colonOn = !prefs.blinkColon || reduceMotion || frac < 0.5
        mainText = hourText + ":" + minuteText
        smallText = prefs.seconds ? secondText : nil
        mode = prefs.mode
        let eng = TimerEngine.shared
        switch prefs.mode {
        case .clock:
            agenda = Agenda.shared.lines(at: date, prefs: prefs)
            // 시계로 돌아와도 재던 시간은 아래 줄 뒤에 작게
            if eng.timerActive {
                extraIcon = "timer"
                extraText = TimeFormat.text(eng.remaining(at: date), up: true)
            } else if eng.stopwatchActive {
                extraIcon = "stopwatch"
                extraText = TimeFormat.text(eng.elapsed(at: date))
            }
        case .timer: applyTimer(eng, date: date, prefs: prefs, reduceMotion: reduceMotion)
        case .stopwatch: applyStopwatch(eng, date: date, prefs: prefs, reduceMotion: reduceMotion)
        }
    }

    /// 아래 줄 문구: 영문은 14-세그먼트로 보이도록 대문자, 라틴 문자는 악센트를 뺌
    static func label(_ key: String, _ prefs: Prefs) -> String {
        let s = L(key)
        let lang = prefs.uiLang
        return prefs.face == .digital ? segmentText(s, lang: lang) : s
    }

    private mutating func clearClockParts() {
        ampm = nil; ampmLabels = []; colonOn = true
    }

    private mutating func applyTimer(_ eng: TimerEngine, date: Date, prefs: Prefs, reduceMotion: Bool) {
        clearClockParts()
        let left = eng.remaining(at: date)
        let p = TimeFormat.parts(abs(left), frac: prefs.timerMillis ? 3 : 0, up: left >= 0)
        mainText = (left < 0 ? "-" : "") + p.main
        dayText = p.day
        smallText = p.small
        labelIcon = "timer"
        let blink = !reduceMotion && date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1) < 0.5
        switch eng.phase {
        case .idle:
            dateText = ClockTime.label("타이머", prefs)
        case .running:
            let end = date.addingTimeInterval(left)
            dateText = ClockTime.label("종료", prefs) + " " + ClockTime.endText(end, prefs)
            if let pa = eng.preAlert {
                pulse = true
                labelIcon = "alarm"
                let m = pa.seconds / 60
                let raw = pa.seconds % 60 == 0 ? String(format: L("%d분 남음"), m) : String(format: L("%d초 남음"), pa.seconds)
                dateText = prefs.face == .digital ? ClockTime.segmentText(raw, lang: prefs.uiLang) : raw
            }
        case .paused:
            labelIcon = "pause_fill"
            dateText = ClockTime.label("일시정지", prefs)
            dim = blink || reduceMotion ? 1 : 0.35
        case .finished:
            labelIcon = "bell_fill"
            let over = -left
            if over < 60 || !prefs.timerOvertime {
                mainText = "00:00"; dayText = nil; smallText = prefs.timerMillis ? "000" : nil
                dateText = ClockTime.label("시간 끝", prefs)
                flash = prefs.timerFlash && blink
            } else {
                dateText = ClockTime.label("초과", prefs)
                dim = 0.6
            }
        }
        let total = max(eng.duration, 1)
        bar = min(1, max(0, left / total))
        barMarks = prefs.preAlerts.filter { Double($0) < total }.map { Double($0) / total }
    }

    private mutating func applyStopwatch(_ eng: TimerEngine, date: Date, prefs: Prefs, reduceMotion: Bool) {
        clearClockParts()
        let t = eng.elapsed(at: date)
        let p = TimeFormat.parts(t, frac: prefs.stopwatchCentis ? 2 : 0, up: false)
        mainText = p.main
        dayText = p.day
        smallText = p.small
        labelIcon = "stopwatch"
        let blink = !reduceMotion && date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1) < 0.5
        if !eng.stopwatchActive {
            dateText = ClockTime.label("스톱워치", prefs)
        } else if !eng.swRunning {
            labelIcon = "pause_fill"
            dateText = ClockTime.label("일시정지", prefs)
            dim = blink || reduceMotion ? 1 : 0.35
        } else {
            let lapStart = eng.laps.last ?? 0
            dateText = "LAP \(eng.laps.count + 1)"
            extraText = TimeFormat.text(t - lapStart, frac: prefs.stopwatchCentis ? 2 : 0)
        }
    }

    /// 끝나는 시각: 12시간제면 2:32PM
    static func endText(_ d: Date, _ prefs: Prefs) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = prefs.timeZone
        let c = cal.dateComponents([.hour, .minute], from: d)
        let h = c.hour ?? 0, m = c.minute ?? 0
        if prefs.hourMode == .h12 {
            let lab = ampmLabels(prefs.ampmStyle, lang: prefs.uiLang)[h >= 12 ? 1 : 0]
            return String(format: "%d:%02d", h % 12 == 0 ? 12 : h % 12, m) + lab
        }
        return String(format: "%02d:%02d", h, m)
    }

    static func ampmLabels(_ style: AmPmStyle, lang: AppLang) -> [String] {
        guard style == .local else { return ["AM", "PM"] }
        let f = DateFormatter()
        f.locale = lang.locale
        return [f.amSymbol, f.pmSymbol]
    }

    private static var formatters: [String: DateFormatter] = [:]
    static func formatDate(_ date: Date, style: DateStyle, lang: AppLang, weekday: Bool, digital: Bool,
                           timeZone: TimeZone = Prefs.shared.timeZone) -> String {
        let key = "\(style.rawValue)|\(lang.rawValue)|\(weekday)|\(digital)|\(timeZone.identifier)"
        let f = formatters[key] ?? {
            let f = DateFormatter()
            f.locale = lang.locale
            f.calendar = Calendar(identifier: .gregorian)   // 태국어의 불기 연도 등을 피함
            f.timeZone = timeZone
            if let p = style.pattern {
                // 숫자 형식: 요일은 한중일이면 뒤(2026/12/14 (월)), 그 밖에는 앞(MON 2026/12/14)
                f.dateFormat = !weekday ? p : (lang.weekdayAfter ? p + " (EEE)" : "EEE " + p)
            } else if lang == .en && digital {
                f.dateFormat = weekday ? "EEE MMM d" : "MMM d"
            } else {
                f.setLocalizedDateFormatFromTemplate(weekday ? "EEEMMMd" : "MMMd")
            }
            formatters[key] = f
            return f
        }()
        let s = f.string(from: date)
        guard digital else { return s }
        // 세그먼트로는 쉼표와 마침표가 구별되지 않아 쉼표는 뺌
        return segmentText(s.replacingOccurrences(of: ",", with: ""), lang: lang)
    }

    static func segmentText(_ s: String, lang: AppLang) -> String {
        // 세그먼트에는 악센트가 없으므로 라틴 문자는 기본 글자로 (DÉC. → DEC.)
        return (lang.isLatin ? s.folding(options: .diacriticInsensitive, locale: lang.locale) : s).uppercased(with: lang.locale)
    }
}
