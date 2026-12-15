import AppKit
import Combine
import EventKit
import SwiftUI

// MARK: - 일정

struct AgendaItem: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    var start: Date
}

/// 시계 아래 줄에 쓸 다음 일정
struct AgendaLine: Equatable {
    var label: String      // "다음" / "지금"
    var time: String       // "16:00"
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

    func add(_ title: String, at start: Date) {
        manual = (manual + [AgendaItem(id: UUID().uuidString, title: title, start: start)]).sorted { $0.start < $1.start }
        save()
    }
    func remove(_ id: String) { manual.removeAll { $0.id == id }; save() }

    private func save() { d.set(try? JSONEncoder().encode(manual), forKey: "agenda.manual") }
    private func prune() {
        let keep = manual.filter { $0.start > Date().addingTimeInterval(-3600) }
        if keep != manual { manual = keep; save() }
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
        let gen = generation, hidden = Set(Prefs.shared.agendaHidden), store = self.store
        queue.async { [weak self] in
            let cals = store.calendars(for: .event)
            let list = cals.map { Source(id: $0.calendarIdentifier, title: $0.title, account: $0.source?.title ?? "", color: $0.color) }
                .sorted { ($0.account, $0.title) < ($1.account, $1.title) }
            let use = cals.filter { !hidden.contains($0.calendarIdentifier) }
            var items: [AgendaItem] = []
            if !use.isEmpty {
                let now = Date()
                let q = store.predicateForEvents(withStart: now.addingTimeInterval(-Self.grace), end: now.addingTimeInterval(Self.horizon + 600), calendars: use)
                items = store.events(matching: q).filter(Self.counts).map {
                    AgendaItem(id: "\($0.calendarItemIdentifier)|\($0.startDate.timeIntervalSince1970)", title: $0.title ?? "", start: $0.startDate)
                }
            }
            DispatchQueue.main.async {
                guard let self, self.generation == gen else { return }
                if self.calendars != list { self.calendars = list }
                if self.synced != items { self.synced = items }
            }
        }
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

    func line(at now: Date, prefs: Prefs) -> AgendaLine? {
        guard prefs.showAgenda, let e = next(at: now) else { return nil }
        let name = Self.clean(e.title)
        let left = e.start.timeIntervalSince(now)
        return AgendaLine(label: L(left > 0 ? "다음" : "지금"), time: ClockTime.endText(e.start, prefs),
                          title: name.isEmpty ? L("제목 없는 일정") : name, left: left > 0 ? Self.leftText(left) : nil)
    }

    /// "52분 후", "5시간 43분 후". 분 단위로 올림
    static func leftText(_ t: TimeInterval) -> String {
        let m = max(1, Int((t / 60).rounded(.up)))
        return String(format: L("%@ 후"), TimeFormat.spoken(m * 60))
    }

    /// 줄바꿈과 그림 문자를 뺌 (시계는 글자 윤곽으로 그려서 컬러 그림 문자를 그릴 수 없음)
    static func clean(_ s: String) -> String {
        let kept = s.unicodeScalars.filter { !($0.properties.isEmojiPresentation || $0.value == 0xFE0F || $0.value == 0x200D || (0x1F000...0x1FAFF).contains($0.value)) }
        return String(String.UnicodeScalarView(kept)).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    // MARK: 한 줄 입력 ("16:00 세미나", "내일 오후 3시에 민수랑 회의", "Lunch with Sam next Friday at noon")

    /// 날짜가 없으면 오늘, 이미 지난 시각이면 내일
    static func parse(_ raw: String, now: Date = Date(), timeZone: TimeZone = Prefs.shared.timeZone, monthFirst: Bool = Prefs.shared.uiLang.monthFirst,
                      guessPM: Bool = [.ko, .en].contains(Prefs.shared.uiLang)) -> (title: String, start: Date)? {
        var p = AgendaParser(now: now, timeZone: timeZone, monthFirst: monthFirst, guessPM: guessPM)
        return p.parse(raw)
    }

    /// 목록과 미리보기: "오늘 16:00", "내일 09:30", 그 밖에는 날짜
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
    /// 한 줄에 안 들어가면 글자를 조금 줄임 → 앞말 빼기 → 남은 시간을 둘째 줄로 → 제목 줄임
    static func fit(_ a: AgendaLine, size: CGFloat, width: CGFloat) -> (lines: [String], font: NSFont, width: CGFloat) {
        func font(_ s: CGFloat) -> NSFont { Fonts.pretendard(s, weight: .medium) }
        func w(_ t: String, _ f: NSFont) -> CGFloat { TextPath.make(t, font: f).1 }
        let small = max(size * 0.85, min(size, 9))
        for (s, label) in [(size, true), (small, true), (small, false)] {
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

    static func example(_ prefs: Prefs) -> String { [.ko, .en].contains(prefs.uiLang) ? L("예: 내일 오후 3시에 민수랑 회의") : prefs.uiLang.monthFirst ? L("예: 16:00 세미나, 12/20 9:30 회의") : L("예: 16:00 세미나, 20/12 9:30 회의") }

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
        agenda.add(p.title, at: p.start)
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

/// 누르면 키보드 입력만 받고, 쓰던 앱은 앞에 그대로 있음
final class AgendaInputPanel: ClockPanel {
    final class Keyboard: ObservableObject { @Published var on = false }
    let keyboard = Keyboard()
    /// 앱이 켜지거나 앞으로 나올 때 저절로 키보드를 가져가지 않게, 직접 눌렀을 때만 허용
    private var clicked = false
    override var canBecomeKey: Bool { clicked }
    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown { clicked = true; makeKey() }
        super.sendEvent(event)
    }
    override func becomeKey() { super.becomeKey(); keyboard.on = true }
    override func resignKey() {
        super.resignKey()
        clicked = false
        keyboard.on = false
    }
    /// 키보드를 쓰던 앱에 돌려줌
    func giveBackKeyboard() {
        guard isKeyWindow else { return }
        makeFirstResponder(nil)
        orderOut(nil)
        orderFrontRegardless()
    }
}

struct AgendaInputView: View {
    @ObservedObject var prefs: Prefs
    @ObservedObject var keyboard: AgendaInputPanel.Keyboard
    var width: CGFloat
    var done: () -> Void = {}
    var resized: () -> Void = {}
    @State private var text = ""
    @State private var note: String?      // 저장됨 · 왜 안 되는지
    @State private var noteID = 0
    @FocusState private var focused: Bool

    private var size: CGFloat { min(max(ClockConfig.fittedFontSize(prefs) * 0.27, 11), 22) }

    /// 폭에 들어가면 예문, 아니면 짧은 안내
    private var hint: String {
        let ex = AgendaEditor.example(prefs), f = Fonts.pretendard(size, weight: .medium)
        return TextPath.make(ex, font: f).1 <= width - size * 2.2 ? ex : L("일정 적기…")
    }
    /// 입력 중에는 어떻게 저장될지 미리 보여 줌
    private var message: String? {
        if let note { return note }
        return Agenda.parse(text).map { "= " + Agenda.when($0.start, prefs: prefs) + "  " + $0.title }
    }

    var body: some View {
        let th = prefs.theme.theme
        VStack(alignment: .leading, spacing: size * 0.35) {
            TextField("", text: $text)
                .labelsHidden().textFieldStyle(.plain)
                .font(Font(Fonts.pretendard(size, weight: .medium)))
                .foregroundStyle(th.fg).tint(th.fg)
                .focused($focused)
                .onSubmit(add)
                .onExitCommand { text = ""; note = nil; done() }
                .accessibilityLabel(L("일정 적기…"))
                // 기본 안내 글자는 시스템 밝기를 따라가서 테마와 어긋나므로 직접 그림
                .overlay(alignment: .leading) {
                    if text.isEmpty {
                        Text(hint).font(Font(Fonts.pretendard(size, weight: .medium))).foregroundStyle(th.date)
                            .lineLimit(1).minimumScaleFactor(0.7).allowsHitTesting(false)
                    }
                }
            if let message {
                Text(message).font(Font(Fonts.pretendard(max(size * 0.8, 10), weight: .medium)))
                    .foregroundStyle(th.sec).lineLimit(3).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, size * 0.9).padding(.vertical, size * 0.55)
        .frame(width: width, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10).fill(th.bg.opacity(max(prefs.opacity, 0.6)))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(keyboard.on ? th.fg.opacity(0.6) : th.stroke.opacity(th.strokeOpacity)))
        )
        .environment(\.colorScheme, th.isLight ? .light : .dark)
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
        .onChange(of: keyboard.on) { focused = keyboard.on }
        .onChange(of: text) { if !text.isEmpty { note = nil } }
        .onChange(of: message) { resized() }
    }

    private func add() {
        if text.trimmingCharacters(in: .whitespaces).isEmpty { done(); return }
        guard let p = Agenda.parse(text) else {
            show(AgendaParser.repeats(text) ? L("반복 일정은 아직 지원하지 않습니다.") : L("시각과 이름이 모두 필요합니다."), for: 4)
            DispatchQueue.main.async { focused = true }
            return
        }
        Agenda.shared.add(p.title, at: p.start)
        prefs.showAgenda = true
        text = ""
        show("✓ " + Agenda.when(p.start, prefs: prefs) + "  " + p.title, for: 3)
        done()
    }

    private func show(_ s: String, for t: TimeInterval) {
        noteID += 1
        let id = noteID
        note = s
        DispatchQueue.main.asyncAfter(deadline: .now() + t) { if noteID == id { note = nil } }
    }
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
                Toggle(L("시계 아래 일정 입력란"), isOn: $prefs.agendaInput)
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
