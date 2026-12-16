import AppKit
import Combine
import EventKit
import SwiftUI

// MARK: - 일정

struct AgendaItem: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    var start: Date
    var end: Date?
    /// 캘린더 앱에서 이 일정을 여는 주소 (Mac 캘린더에서 온 일정만)
    var link: URL?
}

/// 시계 아래 줄에 쓸 다음 일정
struct AgendaLine: Equatable {
    var label: String      // "다음" / "지금"
    var time: String       // "16:00", 진행 중이면 "~17:00"
    var title: String
    var left: String?      // "52분 후". 시작했으면 nil
}

/// 직접 적은 일정 + 맥 캘린더(구글 계정 포함)의 일정
final class Agenda: ObservableObject {
    static let shared = Agenda()
    /// 이 시간 안에 시작하는 일정만 표시
    static let horizon: TimeInterval = 24 * 3600
    /// 시작한 뒤 이만큼은 "지금"으로 남김
    static let grace: TimeInterval = 5 * 60
    /// 앱 번들로 실행할 때만 캘린더를 쓸 수 있음 (권한 설명이 Info.plist 에 있어야 함)
    static var available: Bool { Bundle.main.object(forInfoDictionaryKey: "NSCalendarsFullAccessUsageDescription") != nil }

    struct Source: Identifiable, Equatable { var id, title, account: String; var color: NSColor }

    @Published private(set) var manual: [AgendaItem] = []
    @Published private(set) var synced: [AgendaItem] = []
    @Published private(set) var calendars: [Source] = []
    @Published private(set) var denied = false
    /// 방금 지운 일정: 잠깐 동안 되돌릴 수 있음
    @Published private(set) var removed: AgendaItem?
    static let undoTime: TimeInterval = 5

    private let d = UserDefaults.standard
    private lazy var store = EKEventStore()
    private let queue = DispatchQueue(label: "tock.agenda")
    private var timer: Timer?
    private var changed: AnyCancellable?
    private var generation = 0

    init() {
        if let raw = d.data(forKey: "agenda.manual"), let v = try? JSONDecoder().decode([AgendaItem].self, from: raw) { manual = v }
    }

    /// 앱 시작 때 한 번
    func start() {
        prune()
        timer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in self?.prune(); self?.refresh() }
        if Prefs.shared.agendaCalendar { connect() }
    }

    // MARK: 직접 적은 일정

    /// 전에 적은 이름 (최근 것부터, 제안용)
    var recentTitles: [String] { d.stringArray(forKey: "agenda.titles") ?? [] }
    private func remember(_ title: String) { d.set(Array(([title] + recentTitles.filter { $0 != title }).prefix(20)), forKey: "agenda.titles") }

    @discardableResult func add(_ title: String, at start: Date, until end: Date? = nil) -> String {
        let e = AgendaItem(id: UUID().uuidString, title: title, start: start, end: end)
        manual = (manual + [e]).sorted { $0.start < $1.start }
        save()
        remember(title)
        return e.id
    }
    func update(_ id: String, title: String, at start: Date, until end: Date? = nil) {
        guard manual.contains(where: { $0.id == id }) else { return }
        manual = manual.map { $0.id == id ? AgendaItem(id: id, title: title, start: start, end: end) : $0 }.sorted { $0.start < $1.start }
        save()
    }
    func remove(_ id: String) {
        guard let e = manual.first(where: { $0.id == id }) else { return }
        manual.removeAll { $0.id == id }
        save()
        removed = e
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.undoTime) { [weak self] in
            if self?.removed == e { self?.removed = nil }
        }
    }
    func undoRemove() {
        guard let e = removed else { return }
        removed = nil
        manual = (manual + [e]).sorted { $0.start < $1.start }
        save()
    }

    private func save() { d.set(try? JSONEncoder().encode(manual), forKey: "agenda.manual") }
    private func prune() {
        // 지난 일정도 오늘 것은 목록에서 볼 수 있게 남김
        let limit = min(Self.calendar.startOfDay(for: Date()), Date().addingTimeInterval(-3600))
        let keep = manual.filter { $0.start >= limit }
        if keep != manual { manual = keep; save() }
    }

    /// 시계에 맞춘 시간대의 달력
    static var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = Prefs.shared.timeZone
        return cal
    }

    // MARK: 오늘 일정 목록

    struct Row: Identifiable, Equatable {
        enum Kind { case mine, calendar, removed }
        var item: AgendaItem
        var kind: Kind
        var id: String { item.id }
    }

    /// 오늘 일정(지난 것과 캘린더 일정 포함)과, 직접 적은 그 뒤의 일정
    func rows(at now: Date = Date()) -> (today: [Row], later: [Row]) {
        let mine = manual.map { Row(item: $0, kind: .mine) } + (removed.map { [Row(item: $0, kind: .removed)] } ?? [])
        let cal = Self.calendar
        func isToday(_ r: Row) -> Bool { cal.isDate(r.item.start, inSameDayAs: now) }
        let today = (mine + synced.map { Row(item: $0, kind: .calendar) }).filter(isToday)
        let later = mine.filter { !isToday($0) && $0.item.start > now }
        return (today.sorted { $0.item.start < $1.item.start }, later.sorted { $0.item.start < $1.item.start })
    }

    // MARK: 맥 캘린더

    func connect() {
        guard Self.available else { return }
        if changed == nil {
            changed = NotificationCenter.default.publisher(for: .EKEventStoreChanged).debounce(for: 1, scheduler: DispatchQueue.main)
                .sink { [weak self] _ in self?.refresh() }
        }
        store.requestFullAccessToEvents { [weak self] ok, _ in
            DispatchQueue.main.async {
                self?.denied = !ok
                if ok { self?.refresh() }
            }
        }
    }

    func disconnect() { generation += 1; synced = []; calendars = []; denied = false }

    func refresh() {
        guard Self.available, Prefs.shared.agendaCalendar, EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return }
        generation += 1
        let dayStart = Self.calendar.startOfDay(for: Date())
        let gen = generation, hidden = Set(Prefs.shared.agendaHidden), store = self.store
        queue.async { [weak self] in
            let cals = store.calendars(for: .event)
            let list = cals.map { Source(id: $0.calendarIdentifier, title: $0.title, account: $0.source?.title ?? "", color: $0.color) }
                .sorted { ($0.account, $0.title) < ($1.account, $1.title) }
            let use = cals.filter { !hidden.contains($0.calendarIdentifier) }
            var items: [AgendaItem] = []
            if !use.isEmpty {
                let now = Date()
                let q = store.predicateForEvents(withStart: min(dayStart, now.addingTimeInterval(-Self.grace)), end: now.addingTimeInterval(Self.horizon + 600), calendars: use)
                items = store.events(matching: q).filter(Self.counts).map {
                    AgendaItem(id: "\($0.calendarItemIdentifier)|\($0.startDate.timeIntervalSince1970)", title: $0.title ?? "", start: $0.startDate, end: $0.endDate,
                               link: Self.link(id: $0.calendarItemIdentifier, start: $0.hasRecurrenceRules || $0.isDetached ? $0.startDate : nil))
                }
            }
            DispatchQueue.main.async {
                guard let self, self.generation == gen else { return }
                if self.calendars != list { self.calendars = list }
                if self.synced != items { self.synced = items }
            }
        }
    }

    /// 캘린더 앱이 그 일정을 골라 보여 주는 주소. 반복 일정은 몇 번째인지 시각으로 알려 줌
    static func link(id: String, start: Date?) -> URL? {
        guard let id = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: "/"))) else { return nil }
        var when = ""
        if let start {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = TimeZone(identifier: "UTC")
            f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
            when = f.string(from: start) + "/"
        }
        return URL(string: "ical://ekevent/\(when)\(id)?method=show&options=more")
    }

    /// 종일 일정, 취소된 일정, 내가 거절한 일정은 뺌
    private static func counts(_ e: EKEvent) -> Bool {
        if e.isAllDay || e.status == .canceled { return false }
        return e.attendees?.first(where: \.isCurrentUser)?.participantStatus != .declined
    }

    // MARK: 다음 일정

    func next(at now: Date) -> AgendaItem? {
        let all = (manual + synced).sorted { $0.start < $1.start }
        let coming = all.first { $0.start > now && $0.start <= now.addingTimeInterval(Self.horizon) }
        let current = all.last { $0.start <= now && now.timeIntervalSince($0.start) < Self.grace }
        // 막 시작한 일정을 잠깐 보여 주되, 곧 다른 일정이 있으면 그쪽이 먼저
        if let c = current, coming.map({ $0.start.timeIntervalSince(now) > Self.grace }) ?? true { return c }
        return coming
    }

    /// 끝나는 시각을 아는 진행 중 일정 (겹치면 나중에 시작한 것)
    func current(at now: Date) -> AgendaItem? {
        (manual + synced).filter { $0.start <= now && ($0.end ?? .distantPast) > now }.max { $0.start < $1.start }
    }

    /// 시계 아래에 쓸 줄: 진행 중인 일정(끝나기까지)과 다음 일정(시작하기까지)
    func lines(at now: Date, prefs: Prefs) -> [AgendaLine] {
        guard prefs.showAgenda else { return [] }
        func name(_ e: AgendaItem) -> String { let t = Self.clean(e.title); return t.isEmpty ? L("제목 없는 일정") : t }
        func line(_ e: AgendaItem) -> AgendaLine {
            let left = e.start.timeIntervalSince(now)
            return AgendaLine(label: L(left > 0 ? "다음" : "지금"), time: ClockTime.endText(e.start, prefs), title: name(e), left: left > 0 ? Self.leftText(left) : nil)
        }
        guard prefs.agendaCurrent, let c = current(at: now), let end = c.end else { return next(at: now).map { [line($0)] } ?? [] }
        let coming = (manual + synced).filter { $0.start > now && $0.start <= now.addingTimeInterval(Self.horizon) }.min { $0.start < $1.start }
        return [AgendaLine(label: L("지금"), time: "~" + ClockTime.endText(end, prefs), title: name(c), left: Self.leftText(end.timeIntervalSince(now), format: "%@ 남음"))]
            + (coming.map { [line($0)] } ?? [])
    }

    /// "1시간 32분 후", "1:32 후", 초까지면 "1:32:05 후". 초가 없으면 분 단위로 올림
    static func leftText(_ t: TimeInterval, format: String = "%@ 후", prefs: Prefs = .shared) -> String {
        let sec = prefs.agendaSeconds
        let n = sec ? max(1, Int(t.rounded(.up))) : max(1, Int((t / 60).rounded(.up))) * 60
        guard prefs.agendaDigits else { return String(format: L(format), TimeFormat.spoken(n)) }
        let h = n / 3600, m = n / 60 % 60, s = n % 60
        let text = !sec ? String(format: "%d:%02d", h, m) : h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
        return String(format: L(format), text)
    }

    /// 줄바꿈과 그림 문자를 뺌 (시계는 글자 윤곽으로 그려서 컬러 그림 문자를 그릴 수 없음)
    static func clean(_ s: String) -> String {
        let kept = s.unicodeScalars.filter { !($0.properties.isEmojiPresentation || $0.value == 0xFE0F || $0.value == 0x200D || (0x1F000...0x1FAFF).contains($0.value)) }
        return String(String.UnicodeScalarView(kept)).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    // MARK: 한 줄 입력 ("16:00 세미나", "내일 오후 3시에 민수랑 회의", "Lunch with Sam next Friday at noon")

    /// 날짜가 없으면 오늘, 이미 지난 시각이면 내일
    static func parse(_ raw: String, now: Date = Date(), timeZone: TimeZone = Prefs.shared.timeZone, monthFirst: Bool = Prefs.shared.uiLang.monthFirst,
                      guessPM: Bool = [.ko, .en].contains(Prefs.shared.uiLang)) -> (title: String, start: Date, end: Date?)? {
        var p = AgendaParser(now: now, timeZone: timeZone, monthFirst: monthFirst, guessPM: guessPM)
        return p.parse(raw).map { ($0.title, $0.start, p.end) }
    }

    /// 수정할 때 입력란에 넣는 시각. 다시 읽을 수 있는 꼴: "17:30", "12/20 15:00"
    static func editable(_ date: Date, prefs: Prefs, now: Date = Date()) -> String {
        let c = calendar.dateComponents([.month, .day, .hour, .minute], from: date)
        let time = String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
        if calendar.isDate(date, inSameDayAs: now) { return time }
        let (m, d) = (c.month ?? 1, c.day ?? 1)
        return (prefs.uiLang.monthFirst ? "\(m)/\(d) " : "\(d)/\(m) ") + time
    }

    /// 좁은 자리(목록, 제안 캡슐)에 쓰는 날짜: "12.17(목)", "12/17 (Thu)", "17/12 (Do)"
    static func shortDay(_ d: Date, lang: AppLang, timeZone: TimeZone) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: lang.rawValue)
        f.timeZone = timeZone
        f.dateFormat = lang == .ko ? "M.d(EEE)" : lang.monthFirst ? "M/d (EEE)" : "d/M (EEE)"
        return f.string(from: d)
    }

    /// 미리보기: "오늘 16:00", "내일 09:30", 그 밖에는 날짜
    static func when(_ date: Date, prefs: Prefs, now: Date = Date()) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = prefs.timeZone
        let n = cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: date)).day ?? 0
        let day = n == 0 ? L("오늘") : n == 1 ? L("내일")
            : ClockTime.formatDate(date, style: .monthDay, lang: prefs.uiLang, weekday: true, digital: false, timeZone: prefs.timeZone)
        return day + " " + ClockTime.endText(date, prefs)
    }
}

extension AppLang {
    /// 12/20 을 월/일로 읽는 언어 (그 밖에는 일/월)
    var monthFirst: Bool { [.ko, .en, .ja, .zhHans, .zhHant].contains(self) }
}

// MARK: - 시계에 그릴 글자 (시계 폭에 맞춤)

enum AgendaText {
    /// 여러 줄이면 가장 작은 글자에 맞춰 크기를 같게
    static func fit(_ list: [AgendaLine], size: CGFloat, width: CGFloat) -> (lines: [String], font: NSFont, width: CGFloat) {
        var all = list.map { fit($0, size: size, width: width) }
        let small = all.map(\.font.pointSize).min() ?? size
        if all.contains(where: { $0.font.pointSize > small }) { all = list.map { fit($0, size: small, width: width, shrink: false) } }
        return (all.flatMap(\.lines), all.first?.font ?? Fonts.pretendard(size, weight: .medium), all.map(\.width).max() ?? 0)
    }
    /// 한 줄에 안 들어가면 글자를 조금 줄임 → 앞말 빼기 → 70%까지 더 줄임 → 남은 시간을 둘째 줄로 → 제목 줄임
    static func fit(_ a: AgendaLine, size: CGFloat, width: CGFloat, shrink: Bool = true) -> (lines: [String], font: NSFont, width: CGFloat) {
        func font(_ s: CGFloat) -> NSFont { Fonts.pretendard(s, weight: .medium) }
        func w(_ t: String, _ f: NSFont) -> CGFloat { TextPath.make(t, font: f).1 }
        func scaled(_ k: CGFloat) -> CGFloat { shrink ? max(size * k, min(size, 9)) : size }
        let small = scaled(0.85)
        for (s, label) in [(size, true), (small, true), (small, false), (scaled(0.78), false), (scaled(0.7), false)] {
            let t = (label ? a.label + ": " : "") + a.time + " " + a.title + (a.left.map { " (" + $0 + ")" } ?? "")
            if w(t, font(s)) <= width { return ([t], font(s), w(t, font(s))) }
        }
        let f = font(small), chars = Array(a.title)
        var lo = min(2, chars.count), hi = chars.count
        while lo < hi {   // 들어가는 가장 긴 제목
            let mid = (lo + hi + 1) / 2
            if w(a.time + " " + short(chars, mid), f) <= width { lo = mid } else { hi = mid - 1 }
        }
        let lines = [a.time + " " + short(chars, lo)] + (a.left.map { [$0] } ?? [])
        return (lines, f, lines.map { w($0, f) }.max() ?? 0)
    }
    private static func short(_ c: [Character], _ n: Int) -> String {
        n >= c.count ? String(c) : String(c.prefix(n)).trimmingCharacters(in: .whitespaces) + "…"
    }
}

// MARK: - 입력 창과 설정에서 함께 쓰는 입력 · 목록

struct AgendaEditor: View {
    @ObservedObject var prefs: Prefs
    @ObservedObject var agenda = Agenda.shared
    var autofocus = false
    var added: () -> Void = {}
    @State private var text = ""
    @FocusState private var focused: Bool

    static func example(_ prefs: Prefs) -> String { [.ko, .en].contains(prefs.uiLang) ? L("예: 오후 3시에 선우와 회의") : prefs.uiLang.monthFirst ? L("예: 16:00 세미나, 12/20 9:30 회의") : L("예: 16:00 세미나, 20/12 9:30 회의") }

    var body: some View {
        let parsed = Agenda.parse(text)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                TextField("", text: $text, prompt: Text(Self.example(prefs)))
                    .labelsHidden().textFieldStyle(.roundedBorder).focused($focused).onSubmit(add)
                Button(L("추가"), action: add).disabled(parsed == nil)
            }
            Text(parsed.map { "= " + Agenda.when($0.start, prefs: prefs) + "  " + $0.title }
                 ?? (text.isEmpty ? L("시각과 이름을 적으세요. 날짜가 없으면 오늘, 지난 시각이면 내일입니다.") : AgendaParser.repeats(text) ? L("반복 일정은 아직 지원하지 않습니다.") : L("시각과 이름이 모두 필요합니다.")))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ForEach(agenda.manual) { e in
                HStack(spacing: 8) {
                    Text(Agenda.when(e.start, prefs: prefs)).monospacedDigit().foregroundStyle(.secondary)
                    Text(e.title).lineLimit(1)
                    Spacer(minLength: 0)
                    Button { agenda.remove(e.id) } label: { F7Icon(name: "xmark", size: 9) }.buttonStyle(.plain).foregroundStyle(.secondary).help(L("삭제"))
                }
                .font(.system(size: 12))
            }
        }
        .onAppear { if autofocus { DispatchQueue.main.async { focused = true } } }
    }

    private func add() {
        guard let p = Agenda.parse(text) else { return }
        agenda.add(p.title, at: p.start, until: p.end)
        prefs.showAgenda = true
        text = ""
        added()
    }
}

struct AgendaPopover: View {
    @ObservedObject var prefs: Prefs
    var close: () -> Void
    var body: some View {
        AgendaEditor(prefs: prefs, autofocus: true, added: close).padding(14).frame(width: 340)
    }
}

// MARK: - 시계 아래 일정 입력란 (시계와 같은 폭의 별도 판)

/// 입력란에 글을 쓸 때만 키보드를 받고, 쓰던 앱은 앞에 그대로 있음
final class AgendaInputPanel: ClockPanel {
    final class State: ObservableObject {
        @Published var keyboard = false
        @Published var opened = false      // 오늘 일정 목록
    }
    let state = State()
    /// 글 쓰는 자리 (창 좌표). 화살표나 목록을 누를 때는 키보드를 가져가지 않음
    var writingArea: NSRect = .zero
    /// 앱이 켜지거나 앞으로 나올 때 저절로 키보드를 가져가지 않게, 직접 눌렀을 때만 허용
    private var clicked = false
    override var canBecomeKey: Bool { clicked }
    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown, writingArea.contains(event.locationInWindow) { takeKeyboard() }
        super.sendEvent(event)
    }
    override func becomeKey() { super.becomeKey(); state.keyboard = true }
    override func resignKey() {
        super.resignKey()
        clicked = false
        state.keyboard = false
    }
    func takeKeyboard() { clicked = true; makeKey() }
    /// 글을 쓰는 동안 ⌘+ · ⌘− · ⌘0 으로 글자 크기
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let steps = ["=": 1, "+": 1, "-": -1, "_": -1, "0": 0]
        if isKeyWindow, event.modifierFlags.intersection([.command, .option, .control]) == .command,
           let step = event.charactersIgnoringModifiers.flatMap({ steps[$0] }) {
            AgendaListMetrics.zoom(step, Prefs.shared)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
    weak var field: NSTextField?
    func startWriting() {
        guard let field, field.currentEditor() == nil else { return }
        makeFirstResponder(field)
    }
    /// 수정하려고 불러온 글의 끝에 커서를 둠 (전체 선택이면 한 글자만 쳐도 지워짐)
    func caretToEnd() {
        guard let t = firstResponder as? NSTextView else { return }
        t.setSelectedRange(NSRange(location: (t.string as NSString).length, length: 0))
    }
    /// 키보드를 쓰던 앱에 돌려줌
    func giveBackKeyboard() {
        guard isKeyWindow else { return }
        makeFirstResponder(nil)
        orderOut(nil)
        orderFrontRegardless()
    }
}

/// 입력란과 목록의 크기. 창 높이를 미리 알 수 있게 줄 높이를 고정함
struct AgendaListMetrics {
    static let minWidth: CGFloat = 240  // 시계가 작아도 펼친 목록에서 이름이 보이게
    static let maxRows: CGFloat = 6.5   // 더 있으면 반쯤 보이는 줄로 스크롤할 수 있음을 알림
    let size, font, row, head, pad, gap: CGFloat
    let today: [Agenda.Row], later: [Agenda.Row]

    init(prefs: Prefs, now: Date = Date()) {
        size = Self.fontSize(prefs)
        font = max(size * 0.92, min(size, 10.5))
        row = (font * 1.75).rounded()      // 줄 사이는 좁게, 묶음 사이는 넓게
        head = (font * 1.55).rounded()
        gap = (font * 1.5).rounded()
        pad = (size * 0.4).rounded()
        (today, later) = Agenda.shared.rows(at: now)
    }
    static let smallestFont: CGFloat = 9
    static func fontSize(_ prefs: Prefs) -> CGFloat { max(baseSize(prefs) * prefs.agendaScale, smallestFont) }
    private static func baseSize(_ prefs: Prefs) -> CGFloat { min(max(ClockConfig.fittedFontSize(prefs) * 0.27, 11), 22) }
    /// ⌘+ · ⌘− 로 10%씩, 0이면 기본 크기. 더 줄어들지 않는 크기 아래로는 내려가지 않음
    static func zoom(_ step: Int, _ prefs: Prefs) {
        let r = Prefs.agendaScaleRange
        let v = step == 0 ? 1 : ((prefs.agendaScale * 10).rounded() + Double(step)) / 10
        if step < 0 && baseSize(prefs) * prefs.agendaScale <= smallestFont { return }
        prefs.agendaScale = min(max(v, r.lowerBound), r.upperBound)
    }

    var content: CGFloat {
        head + row * CGFloat(max(today.count, 1)) + (later.isEmpty ? 0 : gap + head + row * CGFloat(later.count))
    }
    /// 선과 위아래 여백까지
    var height: CGFloat { 1 + pad * 2 + min(content, head * 2 + gap + row * Self.maxRows) }
    var smallest: CGFloat { 1 + pad * 2 + head + row }
}

struct AgendaInputView: View {
    @ObservedObject var prefs: Prefs
    @ObservedObject var state: AgendaInputPanel.State
    @ObservedObject var agenda = Agenda.shared
    var width: CGFloat
    var listLimit: CGFloat = .infinity    // 화면에 남은 자리
    weak var panel: AgendaInputPanel?
    var resized: () -> Void = {}
    @State private var text = ""
    @State private var editing: (item: AgendaItem, stamp: String)?
    @State private var note: String?      // 저장됨 · 왜 안 되는지
    @State private var noteID = 0
    @State private var fresh: String?     // 방금 저장한 줄

    private var size: CGFloat { AgendaListMetrics.fontSize(prefs) }
    private var arrowWidth: CGFloat { max(size * 1.7, 22) }

    /// 폭에 들어가면 예문, 아니면 짧은 안내
    private func hint(_ count: Int) -> String {
        let ex = AgendaEditor.example(prefs), f = Fonts.pretendard(size, weight: .medium)
        return TextPath.make(ex, font: f).1 <= width - size * 2.2 - arrowWidth - (count > 0 ? size * 1.4 : 0) ? ex : L("일정 적기…")
    }

    /// 지금 적은 글이 어떤 일정이 되는지. 수정 중에 시각을 건드리지 않았으면 원래 시각 그대로
    private var parsed: (title: String, start: Date, end: Date?)? {
        if let e = editing, text.hasPrefix(e.stamp + " ") {
            let t = text.dropFirst(e.stamp.count).trimmingCharacters(in: .whitespaces)
            return t.isEmpty ? nil : (t, e.item.start, e.item.end)
        }
        return Agenda.parse(text)
    }
    /// 입력 중에는 어떻게 저장될지 미리 보여 줌
    private var message: String? {
        if let note { return note }
        return parsed.map { "= " + describe($0) }
    }
    private func describe(_ p: (title: String, start: Date, end: Date?)) -> String {
        Agenda.when(p.start, prefs: prefs) + (p.end.map { "–" + ClockTime.endText($0, prefs) } ?? "") + "  " + p.title
    }

    var body: some View {
        let th = prefs.theme.theme
        TimelineView(.periodic(from: .now, by: state.opened && prefs.agendaSeconds ? 1 : 15)) { _ in content(AgendaListMetrics(prefs: prefs), th) }
        .frame(width: width, alignment: .leading)
        .background(plate(th))
        .environment(\.colorScheme, th.isLight ? .light : .dark)
        .onChange(of: state.keyboard) { if state.keyboard { panel?.startWriting() } }
        .onChange(of: text) { if !text.isEmpty { note = nil } }
        .onChange(of: message) { resized() }
        .onChange(of: state.keyboard) { resized() }
        .onChange(of: suggestions.isEmpty) { resized() }
        .onChange(of: state.opened) { resized() }
        .onChange(of: agenda.manual) {
            if let e = editing, !agenda.manual.contains(where: { $0.id == e.item.id }) { editing = nil; text = "" }
        }
    }

    private func content(_ m: AgendaListMetrics, _ th: Theme) -> some View {
        let now = Date()
        let left = m.today.filter { $0.kind != .removed && $0.item.start > now }.count
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: size * 0.35) {
                HStack(spacing: size * 0.3) { field(th, left: left) }
                if let message {
                    Text(message).font(Font(Fonts.pretendard(max(size * 0.8, 10), weight: .medium)))
                        .foregroundStyle(th.sec).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                }
                if state.keyboard && !suggestions.isEmpty { capsules(th).padding(.top, size * 0.1) }
            }
            .padding(.leading, size * 0.9).padding(.trailing, size * 0.45).padding(.vertical, size * 0.55)
            if state.opened { list(m, th) }
        }
    }

    // MARK: 제안 캡슐

    private var suggestions: [AgendaSuggestion] {
        if let e = editing, text.hasPrefix(e.stamp) { return [] }   // 시각을 그대로 두고 이름만 고치는 중
        return AgendaSuggest(now: Date(), timeZone: prefs.timeZone, lang: prefs.uiLang, h24: prefs.hourMode == .h24,
                      guessPM: [.ko, .en].contains(prefs.uiLang), recent: agenda.recentTitles).suggestions(for: text)
    }

    /// 한 줄에 들어가는 만큼만
    private func capsules(_ th: Theme) -> some View {
        let s = max(size * 0.8, 10), f = Fonts.pretendard(s, weight: .medium), gap = s * 0.4
        var room = width - size * 1.8
        var shown: [AgendaSuggestion] = []
        for g in suggestions {
            let w = TextPath.make(g.label, font: f).1 + s * 1.4 + gap
            if w > room && !shown.isEmpty { break }
            room -= w
            shown.append(g)
        }
        return HStack(spacing: gap) {
            ForEach(shown) { g in
                Button { take(g) } label: {
                    Text(g.label).font(Font(f)).foregroundStyle(th.fg).lineLimit(1)
                        .padding(.horizontal, s * 0.7).frame(height: (s * 1.75).rounded())
                        .overlay(Capsule().strokeBorder(th.fg.opacity(g == shown.first ? 0.55 : 0)))   // Tab 으로 들어갈 것
                        .contentShape(Capsule())
                }
                .buttonStyle(AgendaButtonStyle(tint: th.fg, rest: 0.14, capsule: true))
                .help(g == shown.first ? "Tab" : "")
            }
        }
        .frame(height: (s * 1.75).rounded())
    }

    private func take(_ g: AgendaSuggestion) {
        var t = g.replacesAll ? "" : text
        if g.replacesLast { while let c = t.last, !c.isWhitespace { t.removeLast() } }
        if g.replacesLast, text.last?.isWhitespace == true {   // "오후 " 다음의 "오후 3시"
            t = t.trimmingCharacters(in: .whitespaces)
            while let c = t.last, !c.isWhitespace { t.removeLast() }
        }
        if let c = t.last, !c.isWhitespace { t += " " }
        text = t + g.insert + " "
        DispatchQueue.main.async { panel?.startWriting(); panel?.caretToEnd() }
    }

    private func plate(_ th: Theme) -> some View {
        let line = state.keyboard ? th.fg.opacity(0.6) : th.stroke.opacity(th.strokeOpacity)
        return GeometryReader { g in
            let shape = ClockConfig.plate(prefs, height: g.size.height)
            shape.fill(th.bg.opacity(max(prefs.opacity, state.opened ? 0.92 : 0.6))).overlay(shape.strokeBorder(line))
        }
    }

    // MARK: 입력 줄

    @ViewBuilder private func field(_ th: Theme, left: Int) -> some View {
        AgendaTextField(text: $text, font: Fonts.pretendard(size, weight: .medium), color: NSColor(th.fg), label: L("일정 적기…"),
                        submit: save, escape: escape, tab: { if let g = suggestions.first { take(g) } }, made: { panel?.field = $0 })
            .frame(height: (size * 1.25).rounded())
            // 기본 안내 글자는 시스템 밝기를 따라가서 테마와 어긋나므로 직접 그림
            .overlay(alignment: .leading) {
                if text.isEmpty {
                    Text(hint(left)).font(Font(Fonts.pretendard(size, weight: .medium))).foregroundStyle(th.date)
                        .lineLimit(1).minimumScaleFactor(0.7).allowsHitTesting(false)
                }
            }
        if left > 0 && !state.opened {
            Text("\(left)").font(Font(Fonts.pretendard(size * 0.9))).foregroundStyle(th.fg).allowsHitTesting(false)
        }
        Button { state.opened.toggle() } label: {
            F7Icon(name: "chevron_down", size: size * 0.8)
                .rotationEffect(.degrees(state.opened ? 180 : 0))
                .foregroundStyle(th.fg)
                .frame(width: arrowWidth, height: size * 1.25)
                .contentShape(Rectangle())
        }
        .buttonStyle(AgendaButtonStyle(tint: th.fg))
        .help(L(state.opened ? "오늘 일정 닫기" : "오늘 일정 보기"))
        .accessibilityLabel(L(state.opened ? "오늘 일정 닫기" : "오늘 일정 보기"))
    }

    // MARK: 목록

    private func list(_ m: AgendaListMetrics, _ th: Theme) -> some View {
        let f = Fonts.pretendard(m.font, weight: .medium)
        let now = Date()
        func w(_ r: Agenda.Row) -> CGFloat { TextPath.make(ClockTime.endText(r.item.start, prefs), font: f).1 }
        let timeWidth = ((m.today + m.later).map(w).max() ?? 0).rounded(.up) + 1
        // 날짜 · 시각 · 이름이 줄마다 같은 자리에서 시작하게 (지운 줄은 글이 달라 뺌)
        let dayWidth = (m.later.filter { $0.kind != .removed }.map { TextPath.make(day($0.item.start, now), font: f).1 }.max() ?? 0).rounded(.up) + 1
        return VStack(spacing: 0) {
            Rectangle().fill(th.fg.opacity(0.22)).frame(height: 1).padding(.horizontal, size * 0.9)
            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: 0) {
                        head(L("오늘"), m.today, m, th)
                        if m.today.isEmpty {
                            Text(L("오늘 일정이 없습니다")).font(Font(f)).foregroundStyle(th.date).lineLimit(1).minimumScaleFactor(0.7)
                                .padding(.horizontal, size * 0.9).frame(height: m.row)
                        }
                        ForEach(m.today) { row($0, day: nil, m, th, f, 0, timeWidth, now).id($0.id) }
                        if !m.later.isEmpty {
                            Rectangle().fill(th.fg.opacity(0.22)).frame(height: 1).padding(.horizontal, size * 0.9).frame(height: m.gap)
                            head(L("이후"), m.later, m, th)
                            ForEach(m.later) { row($0, day: day($0.item.start, now), m, th, f, dayWidth, timeWidth, now).id($0.id) }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, m.pad)
                }
                .scrollBounceBehavior(.basedOnSize)
                .onChange(of: fresh) { if let fresh { withAnimation { proxy.scrollTo(fresh) } } }
                .onAppear {   // 지난 일정이 많으면 다음 일정부터 보이게
                    if m.content > min(m.height, listLimit), let next = m.today.first(where: { $0.item.start > now }) { proxy.scrollTo(next.id, anchor: .center) }
                }
            }
        }
        .frame(height: min(m.height, listLimit))
        .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: ClockConfig.radius(prefs), bottomTrailingRadius: ClockConfig.radius(prefs)))
    }

    private func head(_ title: String, _ rows: [Agenda.Row], _ m: AgendaListMetrics, _ th: Theme) -> some View {
        // 묶음 이름은 작고 흐리게, 바로 아래 줄에 붙여서
        HStack(spacing: m.font * 0.4) {
            Text(title)
            Text("\(rows.filter { $0.kind != .removed }.count)").opacity(0.7)
        }
        .font(Font(Fonts.pretendard(max(m.font * 0.78, 9.5)))).foregroundStyle(th.date).lineLimit(1)
        .padding(.horizontal, size * 0.9).frame(height: m.head)
    }

    private func day(_ d: Date, _ now: Date) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = prefs.timeZone
        let n = cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: d)).day ?? 0
        return n == 0 ? L("오늘") : n == 1 ? L("내일") : Agenda.shortDay(d, lang: prefs.uiLang, timeZone: prefs.timeZone)
    }

    private func row(_ r: Agenda.Row, day: String?, _ m: AgendaListMetrics, _ th: Theme, _ f: NSFont, _ dayWidth: CGFloat, _ timeWidth: CGFloat, _ now: Date) -> some View {
        let left = r.item.start.timeIntervalSince(now)
        let running = left <= 0 ? r.item.end.map { $0.timeIntervalSince(now) }.flatMap { $0 > 0 ? $0 : nil } : nil
        return AgendaRowView(row: r, day: day, time: ClockTime.endText(r.item.start, prefs), dayWidth: dayWidth, timeWidth: timeWidth,
                             left: day != nil ? nil : left > 0 ? Agenda.leftText(left) : running.map { Agenda.leftText($0, format: "%@ 남음") } ?? L(-left < Agenda.grace ? "지금" : "지남"),
                             past: running == nil && -left >= Agenda.grace, editing: editing?.item.id == r.id, fresh: fresh == r.id, theme: th, font: f, inset: size * 0.9,
                             edit: { edit(r.item) }, open: { if let u = r.item.link { NSWorkspace.shared.open(u) } }, remove: { agenda.remove(r.id) }, undo: { agenda.undoRemove() })
            .frame(height: m.row)
    }

    // MARK: 동작

    private func edit(_ e: AgendaItem) {
        let stamp = Agenda.editable(e.start, prefs: prefs)
        editing = (e, stamp)
        note = nil
        text = stamp + " " + e.title
        panel?.takeKeyboard()
        panel?.startWriting()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { panel?.caretToEnd() }
    }

    /// 쓰던 것을 먼저 지우고, 쓰던 것이 없으면 목록을 닫음
    private func escape() {
        if text.isEmpty && editing == nil { state.opened = false }
        text = ""; note = nil; editing = nil
        panel?.giveBackKeyboard()
    }

    private func save() {
        if text.trimmingCharacters(in: .whitespaces).isEmpty { editing = nil; text = ""; panel?.giveBackKeyboard(); return }
        guard let p = parsed else {
            show(AgendaParser.repeats(text) ? L("반복 일정은 아직 지원하지 않습니다.") : L("시각과 이름이 모두 필요합니다."), for: 4)
            return
        }
        let id: String
        if let e = editing {
            id = e.item.id
            agenda.update(id, title: p.title, at: p.start, until: p.end ?? editing.flatMap { e in e.item.end.map { p.start.addingTimeInterval($0.timeIntervalSince(e.item.start)) } })
        } else {
            id = agenda.add(p.title, at: p.start, until: p.end)
            prefs.showAgenda = true
        }
        editing = nil
        text = ""
        show("✓ " + describe(p), for: 3)
        fresh = id
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { if fresh == id { fresh = nil } }
        // 목록을 펼쳐 놓았으면 이어서 적을 수 있게 키보드를 그대로 둠
        if !state.opened { panel?.giveBackKeyboard() }
    }

    private func show(_ s: String, for t: TimeInterval) {
        noteID += 1
        let id = noteID
        note = s
        DispatchQueue.main.asyncAfter(deadline: .now() + t) { if noteID == id { note = nil } }
    }
}

/// 한 줄 입력란. SwiftUI 의 TextField 와 달리 조합 중인 한글도 바로 text 에 들어옴
struct AgendaTextField: NSViewRepresentable {
    @Binding var text: String
    var font: NSFont
    var color: NSColor
    var label: String
    var submit: () -> Void
    var escape: () -> Void
    var tab: () -> Void
    var made: (NSTextField) -> Void

    final class Field: NSTextField {
        var tint: NSColor = .labelColor
        var typed: (String) -> Void = { _ in }
        override func becomeFirstResponder() -> Bool {
            let ok = super.becomeFirstResponder()
            styleEditor()
            watch()
            return ok
        }
        /// 한글을 조합하는 동안에는 textDidChange 가 오지 않아서 글자 저장소를 지켜봄
        private var watcher: Any?
        private func watch() {
            unwatch()
            guard let e = currentEditor() as? NSTextView, let storage = e.textStorage else { return }
            watcher = NotificationCenter.default.addObserver(forName: NSTextStorage.didProcessEditingNotification, object: storage, queue: nil) { [weak self] _ in
                if storage.editedMask.contains(.editedCharacters) { self?.typed(storage.string) }
            }
        }
        private func unwatch() { watcher.map(NotificationCenter.default.removeObserver); watcher = nil }
        override func textDidEndEditing(_ notification: Notification) { unwatch(); super.textDidEndEditing(notification) }
        deinit { unwatch() }
        func styleEditor() {
            guard let e = currentEditor() as? NSTextView else { return }
            e.insertionPointColor = tint
            e.selectedTextAttributes = [.backgroundColor: tint.withAlphaComponent(0.3)]
            e.markedTextAttributes = [.foregroundColor: tint, .underlineStyle: NSUnderlineStyle.single.rawValue, .underlineColor: tint]
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: AgendaTextField
        init(_ p: AgendaTextField) { parent = p }
        func control(_ control: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
            switch sel {
            case #selector(NSResponder.insertNewline(_:)): parent.submit()
            case #selector(NSResponder.cancelOperation(_:)): parent.escape()
            case #selector(NSResponder.insertTab(_:)): parent.tab()
            default: return false
            }
            return true
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> Field {
        let f = Field()
        f.isBordered = false
        f.drawsBackground = false
        f.focusRingType = .none
        f.usesSingleLineMode = true
        f.lineBreakMode = .byClipping
        f.cell?.isScrollable = true
        f.delegate = context.coordinator
        f.setContentHuggingPriority(.defaultLow, for: .horizontal)
        f.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return f
    }

    func updateNSView(_ f: Field, context: Context) {
        context.coordinator.parent = self
        f.typed = { context.coordinator.parent.text = $0 }
        if f.font != font { f.font = font; (f.currentEditor() as? NSTextView)?.font = font }
        if f.textColor != color { f.textColor = color }
        f.tint = color
        f.setAccessibilityLabel(label)
        if let e = f.currentEditor() as? NSTextView {
            f.styleEditor()
            if e.string != text {
                if e.hasMarkedText() { e.inputContext?.discardMarkedText(); e.unmarkText() }
                e.string = text
            }
        } else if f.stringValue != text { f.stringValue = text }
        made(f)
    }
}

private struct AgendaButtonStyle: ButtonStyle {
    var tint: Color
    var rest = 0.0
    var capsule = false
    @State private var hover = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(RoundedRectangle(cornerRadius: capsule ? 100 : 5).fill(tint.opacity(configuration.isPressed ? 0.34 : hover ? rest + 0.14 : rest)))
            .background(HoverSensor { hover = $0 })
    }
}

/// 일정 한 줄. 누르면 수정, 마우스를 올리면 ✕
private struct AgendaRowView: View {
    var row: Agenda.Row
    var day: String?
    var time: String
    var dayWidth: CGFloat
    var timeWidth: CGFloat
    var left: String?
    var past: Bool
    var editing: Bool
    var fresh: Bool
    var theme: Theme
    var font: NSFont
    var inset: CGFloat
    var edit: () -> Void
    var open: () -> Void
    var remove: () -> Void
    var undo: () -> Void
    @State private var hover = false

    var body: some View {
        let th = theme, s = font.pointSize
        let small = Font(Fonts.pretendard(max(s * 0.88, 10), weight: .medium))
        HStack(spacing: s * 0.6) {
            if row.kind == .removed {
                Text(String(format: L("‘%@’ 지움"), name)).foregroundStyle(th.date).lineLimit(1)
                Spacer(minLength: 0)
                Button(action: undo) {
                    Text(L("되돌리기")).font(small).foregroundStyle(th.fg).fixedSize().frame(maxHeight: .infinity).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                if let day { Text(day).foregroundStyle(th.date).fixedSize().frame(width: dayWidth, alignment: .leading) }
                Text(time).fixedSize().frame(width: timeWidth, alignment: .trailing)   // 3:00PM 과 10:00AM 의 쌍점을 맞춤
                Text(name).lineLimit(1).truncationMode(.tail).layoutPriority(-1)
                Spacer(minLength: 0)
                if editing {
                    Text(L("수정 중")).font(small).fixedSize()
                } else if row.kind == .mine && hover {
                    Button(action: remove) {
                        F7Icon(name: "xmark", size: s * 0.8).frame(width: s * 1.6).frame(maxHeight: .infinity).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).help(L("삭제")).padding(.trailing, -s * 0.4)
                } else {
                    if let left { Text(left).font(small).foregroundStyle(past ? th.fg : th.date).fixedSize() }
                    if row.kind == .calendar { F7Icon(name: "calendar", size: s * 0.95).foregroundStyle(hover ? th.fg : th.date) }
                }
            }
        }
        .font(Font(font)).foregroundStyle(th.fg)
        .opacity(past && row.kind != .removed && !editing && !hover ? 0.5 : 1)
        .padding(.horizontal, inset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 6).fill(th.fg.opacity(editing || fresh ? 0.22 : hover && row.kind != .removed ? 0.12 : 0)).padding(.horizontal, inset * 0.45).padding(.vertical, 1))
        .background(HoverSensor { hover = $0 })
        .contentShape(Rectangle())
        .onTapGesture {
            switch row.kind {
            case .mine: edit()
            case .calendar: open()
            case .removed: break
            }
        }
        .help(row.kind == .calendar ? L("캘린더에서 열기") : "")
        .contextMenu {
            if row.kind == .mine {
                Button(L("수정"), action: edit)
                Button(L("삭제"), action: remove)
            }
            if row.kind == .calendar { Button(L("캘린더에서 열기"), action: open) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityActions {
            if row.kind == .mine { Button(L("수정"), action: edit); Button(L("삭제"), action: remove) }
            if row.kind == .calendar { Button(L("캘린더에서 열기"), action: open) }
            if row.kind == .removed { Button(L("되돌리기"), action: undo) }
        }
    }

    private var name: String {
        let t = Agenda.clean(row.item.title)
        return t.isEmpty ? L("제목 없는 일정") : t
    }
}

/// 이 앱이 앞에 있지 않아도 마우스가 올라온 것을 앎 (SwiftUI 의 onHover 는 활성 창에 기댐)
struct HoverSensor: NSViewRepresentable {
    var changed: (Bool) -> Void
    final class Sensor: NSView {
        var changed: (Bool) -> Void = { _ in }
        private var area: NSTrackingArea?
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let area { removeTrackingArea(area) }
            let a = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
            addTrackingArea(a)
            area = a
        }
        override func mouseEntered(with event: NSEvent) { changed(true) }
        override func mouseExited(with event: NSEvent) { changed(false) }
    }
    func makeNSView(context: Context) -> Sensor { let v = Sensor(); v.changed = changed; return v }
    func updateNSView(_ v: Sensor, context: Context) { v.changed = changed }
}

final class AgendaInputHostingView: NSHostingView<AgendaInputView> {
    weak var controller: ClockWindowController?
    private var tracking: NSTrackingArea?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let t = tracking { removeTrackingArea(t) }
        let t = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(t)
        tracking = t
    }
    override func mouseEntered(with event: NSEvent) { controller?.setHover(input: true) }
    override func mouseExited(with event: NSEvent) { controller?.setHover(input: false) }
}

// MARK: - 설정 › 일정

struct AgendaSettings: View {
    @ObservedObject var prefs: Prefs
    @ObservedObject var agenda = Agenda.shared

    var body: some View {
        Form {
            Section {
                Toggle(L("시계에 다음 일정 표시"), isOn: $prefs.showAgenda)
                Toggle(L("진행 중인 일정의 남은 시간 표시"), isOn: $prefs.agendaCurrent).disabled(!prefs.showAgenda)
                Picker(L("남은 시간 형식"), selection: $prefs.agendaDigits) {
                    Text(TimeFormat.spoken(5520)).tag(false)
                    Text("1:32").tag(true)
                }
                Toggle(L("남은 시간에 초 표시"), isOn: $prefs.agendaSeconds)
                Toggle(L("시계 아래 일정 입력란"), isOn: $prefs.agendaInput)
                if prefs.agendaInput {
                    SliderRow(title: L("일정 글자 크기"), value: $prefs.agendaScale, range: Prefs.agendaScaleRange, step: 0.1,
                              minLabel: L("작게"), maxLabel: L("크게"), valueText: "\(Int((prefs.agendaScale * 100).rounded()))%")
                }
            } footer: {
                SettingsFooter(L("24시간 안에 시작하는 가장 가까운 일정 하나를 시계 아래에 표시합니다."))
            }
            Section(L("직접 적은 일정")) { AgendaEditor(prefs: prefs) }
            Section {
                Toggle(L("Mac 캘린더 일정 가져오기"), isOn: Binding(get: { prefs.agendaCalendar }, set: { on in
                    prefs.agendaCalendar = on
                    if on { prefs.showAgenda = true; agenda.connect() } else { agenda.disconnect() }
                }))
                if prefs.agendaCalendar && agenda.denied {
                    HStack {
                        Text(L("캘린더 접근이 꺼져 있습니다.")).foregroundStyle(.secondary)
                        Spacer()
                        Button(L("권한 설정 열기")) { open("com.apple.settings.PrivacySecurity.extension?Privacy_Calendars") }
                    }
                }
                ForEach(agenda.calendars) { c in
                    Toggle(isOn: Binding(get: { !prefs.agendaHidden.contains(c.id) }, set: { on in
                        prefs.agendaHidden = prefs.agendaHidden.filter { $0 != c.id } + (on ? [] : [c.id])
                        agenda.refresh()
                    })) {
                        HStack(spacing: 6) {
                            Circle().fill(Color(nsColor: c.color)).frame(width: 8, height: 8)
                            Text(c.title).lineLimit(1)
                            Text(c.account).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                }
                LabeledContent(L("Google 캘린더")) { Button(L("계정 추가…")) { open("com.apple.Internet-Accounts-Settings.extension") } }
            } header: {
                Text(L("캘린더"))
            } footer: {
                SettingsFooter(L("Google 계정을 Mac에 추가하고 캘린더를 켜면 여기에도 나옵니다. 일정은 이 Mac에서 읽기만 하고 다른 곳으로 보내지 않습니다."))
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(agenda.calendars.count + agenda.manual.count <= 8)
        .frame(maxHeight: 640)
        .fixedSize(horizontal: false, vertical: agenda.calendars.count + agenda.manual.count <= 8)
    }

    private func open(_ pane: String) {
        if let u = URL(string: "x-apple.systempreferences:" + pane) { NSWorkspace.shared.open(u) }
    }
}
