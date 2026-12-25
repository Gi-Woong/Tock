import AppKit
import Combine
import UserNotifications

// MARK: - 모드

enum Mode: String, CaseIterable, Identifiable {
    case clock, timer, stopwatch
    var id: String { rawValue }
    var icon: String {
        switch self { case .clock: return "clock"; case .timer: return "timer"; case .stopwatch: return "stopwatch" }
    }
    var label: String {
        switch self { case .clock: return L("시계"); case .timer: return L("타이머"); case .stopwatch: return L("스톱워치") }
    }
    var next: Mode { Mode.allCases[(Mode.allCases.firstIndex(of: self)! + 1) % Mode.allCases.count] }
}

/// 끝날 때 소리. 시스템 소리를 씀
enum TimerSound: String, CaseIterable, Identifiable {
    case chime, bell, digital, soft, system, none
    var id: String { rawValue }
    var label: String {
        switch self {
        case .chime: return L("차임"); case .bell: return L("벨"); case .digital: return L("디지털 알람")
        case .soft: return L("부드럽게"); case .system: return L("시스템 기본"); case .none: return L("없음")
        }
    }
    /// 시스템 기본 소리의 크기는 macOS 의 알림 음량을 따르므로 앱에서 바꿀 수 없음
    var hasVolume: Bool { self != .none && self != .system }
    func play(volume: Double) {
        switch self {
        case .none: return
        case .system: NSSound.beep()
        default:
            let name = [TimerSound.chime: "Glass", .bell: "Hero", .digital: "Morse", .soft: "Submarine"][self]!
            Self.play(name, volume: volume)
        }
    }
    /// 미리 알림의 짧은 소리
    func playTick(volume: Double) {
        if self != .none { Self.play("Tink", volume: hasVolume ? volume : 1) }
    }
    private static func play(_ name: String, volume: Double) {
        guard let s = NSSound(named: NSSound.Name(name)) else { return }
        s.stop()   // 같은 소리가 아직 울리는 중이면 play() 가 무시됨
        s.volume = Float(min(max(volume, 0), 1))
        s.play()
    }
}

enum TimerPhase: String { case idle, running, paused, finished }

// MARK: - 시간 표시 (일 · 시 · 분 · 초 · 밀리초)

enum TimeFormat {
    /// 큰 단위부터: 1일 이상 → 일 + 시:분:초, 1시간 이상 → 시:분:초, 그 밖 → 분:초.
    /// frac: 작은 숫자 자릿수 (0 = 없음, 2 = 1/100초, 3 = 1/1000초). up: 초 올림(타이머)
    static func parts(_ seconds: Double, frac: Int, up: Bool) -> (day: String?, main: String, small: String?) {
        let t = max(0, seconds)
        var whole: Int
        var fracVal = 0
        if frac > 0 {
            let scale = frac == 3 ? 1000.0 : 100.0
            let units = Int((t * scale).rounded(.down))
            whole = units / Int(scale)
            fracVal = units % Int(scale)
        } else {
            whole = Int(up ? (t - 0.0005).rounded(.up) : t.rounded(.down))
        }
        whole = max(0, whole)
        let d = whole / 86400, h = whole / 3600 % 24, m = whole / 60 % 60, s = whole % 60
        let small = frac > 0 ? String(format: frac == 3 ? "%03d" : "%02d", fracVal) : nil
        if d > 0 { return ("\(d)", String(format: "%02d:%02d:%02d", h, m, s), small) }
        if h > 0 { return (nil, String(format: "%d:%02d:%02d", h, m, s), small) }
        return (nil, String(format: "%02d:%02d", m, s), small)
    }

    /// 한 줄 문자열 (메뉴 막대 · 랩 목록 · 알림)
    static func text(_ seconds: Double, frac: Int = 0, up: Bool = false) -> String {
        let p = parts(seconds, frac: frac, up: up)
        var s = p.main
        if let d = p.day { s = d + "d " + s }
        if let f = p.small { s += "." + f }
        return s
    }

    /// 사람이 읽는 길이: "5분", "1시간 30분", "45초"
    static func spoken(_ seconds: Int) -> String {
        let d = seconds / 86400, h = seconds / 3600 % 24, m = seconds / 60 % 60, s = seconds % 60
        var out: [String] = []
        if d > 0 { out.append(String(format: L("%d일"), d)) }
        if h > 0 { out.append(String(format: L("%d시간"), h)) }
        if m > 0 { out.append(String(format: L("%d분"), m)) }
        if s > 0 || out.isEmpty { out.append(String(format: L("%d초"), s)) }
        return out.joined(separator: " ")
    }

    /// 직접 입력: 90 → 90분, 1:30 → 1분 30초, 1:24:37, 2:03:24:37 (일:시:분:초),
    /// 1h30, 2d3h, 90m, 45s, 1시간 30분, 5:00.5 (소수 초)
    static func parse(_ raw: String) -> Double? {
        let s = raw.lowercased().replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "일", with: "d").replacingOccurrences(of: "시간", with: "h")
            .replacingOccurrences(of: "분", with: "m").replacingOccurrences(of: "초", with: "s")
        guard !s.isEmpty else { return nil }
        var total: Double = 0
        if s.contains(where: { "dhms".contains($0) }) {
            var num = ""
            for ch in s {
                if ch.isNumber || ch == "." || ch == "," { num.append(ch == "," ? "." : ch); continue }
                guard let v = Double(num) else { return nil }
                switch ch {
                case "d": total += v * 86400
                case "h": total += v * 3600
                case "m": total += v * 60
                case "s": total += v
                default: return nil
                }
                num = ""
            }
            if !num.isEmpty { guard let v = Double(num) else { return nil }; total += v * 60 }   // 1h30 → 30분
        } else {
            let comps = s.split(separator: ":", omittingEmptySubsequences: false).map { Double($0.replacingOccurrences(of: ",", with: ".")) }
            guard !comps.isEmpty, comps.allSatisfy({ $0 != nil }) else { return nil }
            let v = comps.map { $0! }
            switch v.count {
            case 1: total = v[0] * 60
            case 2: total = v[0] * 60 + v[1]
            case 3: total = v[0] * 3600 + v[1] * 60 + v[2]
            case 4: total = v[0] * 86400 + v[1] * 3600 + v[2] * 60 + v[3]
            default: return nil
            }
        }
        guard total > 0 else { return nil }
        return min(total, TimerEngine.maxDuration)
    }
}

// MARK: - 엔진: 타이머 1개 + 스톱워치 1개. 시작 시각을 저장해 잠자기·재시작 뒤에도 실제 시각 기준으로 이어 감

final class TimerEngine: ObservableObject {
    static let shared = TimerEngine()
    static let maxDuration: Double = 99 * 86400 + 86399.999
    private let d = UserDefaults.standard
    private var prefs: Prefs { Prefs.shared }

    // 타이머
    @Published private(set) var phase: TimerPhase = .idle
    @Published private(set) var duration: Double = 300
    private(set) var endDate: Date?
    private(set) var pausedRemaining: Double = 0
    private(set) var finishedAt: Date?
    private var fired: Set<Int> = []
    /// 미리 알림이 울린 뒤 5초 동안 테두리 · 문구
    @Published private(set) var preAlert: (until: Date, seconds: Int)?

    // 스톱워치
    @Published private(set) var swRunning = false
    private(set) var swStart: Date?
    private(set) var swAccum: Double = 0
    @Published private(set) var laps: [Double] = []   // 랩을 누른 순간의 누적 시간

    // 알림 신호 (AppController 가 받아서 소리 · 알림 · 시계 표시)
    let finished = PassthroughSubject<Void, Never>()
    let preAlerted = PassthroughSubject<Int, Never>()
    let dismissed = PassthroughSubject<Void, Never>()

    private var ticker: Timer?

    init() {
        load()
        ticker = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(ticker!, forMode: .common)
    }

    // MARK: 타이머

    func remaining(at now: Date = Date()) -> Double {
        switch phase {
        case .idle: return duration
        case .running: return endDate.map { $0.timeIntervalSince(now) } ?? duration
        case .paused: return pausedRemaining
        case .finished: return -(finishedAt.map { now.timeIntervalSince($0) } ?? 0)
        }
    }

    /// 타이머가 의미 있게 움직이는 중 (시계 모드 아래 줄 · 메뉴 막대 표시용)
    var timerActive: Bool { phase != .idle }

    func setDuration(_ s: Double, start: Bool = false) {
        duration = min(max(1, s), Self.maxDuration)
        phase = .idle; endDate = nil; finishedAt = nil; fired = []; preAlert = nil
        if start { startPause() } else { save() }
    }

    func startPause() {
        switch phase {
        case .idle:
            let v = Int(duration.rounded())   // 실제로 시작한 시간만 최근 목록에
            if !prefs.presets.contains(v) {
                prefs.recentDurations = Array(([v] + prefs.recentDurations.filter { $0 != v }).prefix(3))
            }
            endDate = Date().addingTimeInterval(duration)
            fired = Set(prefs.preAlerts.filter { Double($0) >= duration })   // 설정 시간보다 긴 알림은 건너뜀
            phase = .running
            Notifier.requestIfNeeded()
        case .running:
            pausedRemaining = remaining()
            endDate = nil
            phase = .paused
        case .paused:
            endDate = Date().addingTimeInterval(pausedRemaining)
            phase = .running
        case .finished:
            dismiss()
        }
        save()
    }

    func reset() {
        let wasFinished = phase == .finished
        phase = .idle; endDate = nil; finishedAt = nil; fired = []; preAlert = nil
        save()
        if wasFinished { dismissed.send() }
    }

    /// 끝난 알림 끄기 → 설정 시간으로 대기
    func dismiss() { reset() }

    func addMinute() {
        switch phase {
        case .idle: duration = min(duration + 60, Self.maxDuration)
        case .running: endDate = endDate?.addingTimeInterval(60)
        case .paused: pausedRemaining += 60
        case .finished:
            dismissed.send()
            endDate = Date().addingTimeInterval(60); finishedAt = nil; phase = .running
        }
        save()
    }

    // MARK: 스톱워치

    func elapsed(at now: Date = Date()) -> Double {
        swAccum + (swRunning ? swStart.map { now.timeIntervalSince($0) } ?? 0 : 0)
    }
    var stopwatchActive: Bool { swRunning || swAccum > 0 }

    func swStartPause() {
        if swRunning { swAccum = elapsed(); swStart = nil; swRunning = false }
        else { swStart = Date(); swRunning = true }
        save()
    }

    /// 실행 중이면 랩, 멈췄으면 초기화
    func swLapReset() {
        if swRunning { laps.append(elapsed()) }
        else { swAccum = 0; swStart = nil; laps = [] }
        save()
    }

    /// 랩 구간 (최근이 앞)
    var lapSplits: [(n: Int, split: Double, total: Double)] {
        var out: [(Int, Double, Double)] = []
        var prev = 0.0
        for (i, t) in laps.enumerated() { out.append((i + 1, t - prev, t)); prev = t }
        return out.reversed()
    }

    // MARK: 초 단위 점검

    private func tick() {
        guard phase == .running || phase == .finished else {
            if let p = preAlert, p.until < Date() { preAlert = nil }
            return
        }
        let now = Date()
        if phase == .running {
            let left = remaining(at: now)
            for s in prefs.preAlerts.sorted(by: >) where !fired.contains(s) && left <= Double(s) && left > 0 {
                fired.insert(s)
                preAlert = (now.addingTimeInterval(5), s)
                preAlerted.send(s)
            }
            if left <= 0 {
                phase = .finished
                finishedAt = endDate ?? now
                endDate = nil
                preAlert = nil
                save()
                finished.send()
            }
        } else if phase == .finished, let f = finishedAt, now.timeIntervalSince(f) > 60, !prefs.timerOvertime {
            reset()   // 초과 표시를 끄면 1분 뒤 대기 상태로
        }
        if let p = preAlert, p.until < now { preAlert = nil }
    }

    // MARK: 저장

    private func save() {
        d.set(phase.rawValue, forKey: "tm.phase")
        d.set(duration, forKey: "tm.duration")
        d.set(endDate?.timeIntervalSince1970, forKey: "tm.end")
        d.set(pausedRemaining, forKey: "tm.paused")
        d.set(finishedAt?.timeIntervalSince1970, forKey: "tm.finished")
        d.set(Array(fired), forKey: "tm.fired")
        d.set(swRunning, forKey: "sw.running")
        d.set(swStart?.timeIntervalSince1970, forKey: "sw.start")
        d.set(swAccum, forKey: "sw.accum")
        d.set(laps, forKey: "sw.laps")
    }

    private func load() {
        phase = TimerPhase(rawValue: d.string(forKey: "tm.phase") ?? "") ?? .idle
        duration = (d.object(forKey: "tm.duration") as? Double) ?? 300
        endDate = (d.object(forKey: "tm.end") as? Double).map { Date(timeIntervalSince1970: $0) }
        pausedRemaining = d.double(forKey: "tm.paused")
        finishedAt = (d.object(forKey: "tm.finished") as? Double).map { Date(timeIntervalSince1970: $0) }
        fired = Set((d.array(forKey: "tm.fired") as? [Int]) ?? [])
        if phase == .running && endDate == nil { phase = .idle }
        // 꺼져 있는 동안 끝난 타이머는 끝난 상태로 (다시 울리지는 않음)
        if phase == .running, let e = endDate, e < Date() { phase = .finished; finishedAt = e; endDate = nil }
        if phase == .finished, let f = finishedAt, Date().timeIntervalSince(f) > 60 { phase = .idle; finishedAt = nil }
        swRunning = d.bool(forKey: "sw.running")
        swStart = (d.object(forKey: "sw.start") as? Double).map { Date(timeIntervalSince1970: $0) }
        swAccum = d.double(forKey: "sw.accum")
        laps = (d.array(forKey: "sw.laps") as? [Double]) ?? []
        if swRunning && swStart == nil { swRunning = false }
    }
}

// MARK: - 알림 센터

final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notifier()
    /// 앱 번들로 실행할 때만 (swift run 같은 맨 실행 파일에서는 알림 센터를 쓸 수 없음)
    static var available: Bool { Bundle.main.bundleIdentifier != nil && Bundle.main.bundleURL.pathExtension == "app" }
    var onAction: ((String) -> Void)?
    private static var asked = false

    static func requestIfNeeded() {
        guard available, Prefs.shared.timerNotify, !asked else { return }
        asked = true
        let c = UNUserNotificationCenter.current()
        c.delegate = shared
        let stop = UNNotificationAction(identifier: "stop", title: L("끄기"))
        let more = UNNotificationAction(identifier: "more", title: L("1분 더"))
        c.setNotificationCategories([
            UNNotificationCategory(identifier: "done", actions: [stop, more], intentIdentifiers: []),
            UNNotificationCategory(identifier: "pre", actions: [more], intentIdentifiers: []),
        ])
        c.requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func post(id: String, title: String, body: String, category: String) {
        guard Self.available, Prefs.shared.timerNotify else { return }
        Self.requestIfNeeded()
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.categoryIdentifier = category
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }

    func clear() {
        guard Self.available else { return }
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ["done", "pre"])
    }

    // 앱이 앞에 있어도 배너 표시
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let id = response.actionIdentifier
        DispatchQueue.main.async { self.onAction?(id) }
        completionHandler()
    }
}
