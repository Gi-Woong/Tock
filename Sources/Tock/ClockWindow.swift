import AppKit
import Combine
import SwiftUI

// MARK: - 상태

final class PanelState: ObservableObject {
    @Published var active = false     // 클릭됨: 신호등 표시
    @Published var hovering = false
}

enum TimeSource {
    static var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
}

// MARK: - SwiftUI 루트

struct ClockRootView: View {
    @ObservedObject var prefs: Prefs
    @ObservedObject var state: PanelState
    @ObservedObject var engine = TimerEngine.shared
    @ObservedObject var agenda = Agenda.shared
    var onRed: () -> Void
    var onYellow: () -> Void
    var onGreen: () -> Void
    var onSize: () -> Void = {}

    var body: some View {
        TimelineView(schedule) { tl in
            let time = ClockTime(date: tl.date, prefs: prefs, reduceMotion: TimeSource.reduceMotion)
            let config = ClockConfig(prefs)
            let layout = ClockLayout(config, time: time, active: state.active)
            ClockCanvas(config: config, time: time, layout: layout,
                        backgroundOpacity: state.hovering || state.active ? 1 : prefs.opacity,
                        active: state.active)
                .frame(width: layout.width, height: layout.height, alignment: .topLeading)
                // 59:59 → 1:00:00 처럼 자릿수가 바뀌는 순간 창도 바로 맞춤
                .onChange(of: CGSize(width: layout.width, height: layout.height)) { onSize() }
        }
    }

    private var schedule: AnyTimelineSchedule { clockSchedule(prefs) }
}

/// 밀리초면 1/30초, 초·콜론·진행률이 필요하면 0.5초(초 경계에 맞춤), 아니면 1분마다
func clockSchedule(_ prefs: Prefs) -> AnyTimelineSchedule {
    // 타이머 · 스톱워치: 끝나는 시각이 초 경계와 어긋나므로 촘촘히
    switch prefs.mode {
    case .timer: return AnyTimelineSchedule(.periodic(from: .now, by: prefs.timerMillis ? 1.0 / 30 : 0.1))
    case .stopwatch: return AnyTimelineSchedule(.periodic(from: .now, by: prefs.stopwatchCentis ? 1.0 / 30 : 0.1))
    case .clock:
        let eng = TimerEngine.shared
        if eng.timerActive || eng.stopwatchActive { return AnyTimelineSchedule(.periodic(from: .now, by: prefs.seconds && prefs.millis ? 1.0 / 30 : 0.25)) }
    }
    if prefs.seconds && prefs.millis {
        return AnyTimelineSchedule(.periodic(from: .now, by: 1.0 / 30))
    }
    if prefs.seconds || prefs.blinkColon || prefs.progress || (prefs.showAgenda && prefs.agendaSeconds) {
        let start = Date(timeIntervalSinceReferenceDate: floor(Date().timeIntervalSinceReferenceDate))
        return AnyTimelineSchedule(.periodic(from: start, by: 0.5))
    }
    return AnyTimelineSchedule(.everyMinute)
}

struct AnyTimelineSchedule: TimelineSchedule {
    private let _entries: (Date, TimelineScheduleMode) -> AnySequence<Date>
    init<S: TimelineSchedule>(_ s: S) {
        _entries = { AnySequence(s.entries(from: $0, mode: $1)) }
    }
    func entries(from startDate: Date, mode: TimelineScheduleMode) -> AnySequence<Date> {
        _entries(startDate, mode)
    }
}

struct TrafficLights: View {
    var onRed: () -> Void
    var onYellow: () -> Void
    var onGreen: () -> Void
    var externalHover: Bool? = nil
    @ObservedObject private var prefs = Prefs.shared   // 언어가 바뀌면 도움말도 갱신
    @State private var localHover = false
    private var hover: Bool { externalHover ?? localHover }

    var body: some View {
        HStack(spacing: 8) {
            light(Color(hex: 0xFF5F57), "xmark", onRed, help: L("시계 숨기기"))
            light(Color(hex: 0xFEBC2E), "minus", onYellow, help: L("메뉴 막대로 최소화"))
            light(Color(hex: 0x28C840), "plus", onGreen, help: L("전체화면 시계"))
        }
        .onHover { localHover = $0 }
    }

    private func light(_ c: Color, _ icon: String, _ action: @escaping () -> Void, help: String) -> some View {
        Button(action: action) {
            ZStack {
                Circle().fill(c)
                Circle().strokeBorder(Color.black.opacity(0.15), lineWidth: 0.5)
                if hover { F7Icon(name: icon, size: 8).foregroundStyle(Color.black.opacity(0.55)) }
            }
            .frame(width: 12, height: 12)
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

// MARK: - 호버 툴바

struct HoverToolbar: View {
    @ObservedObject var prefs: Prefs
    @ObservedObject var engine = TimerEngine.shared
    var openSettings: () -> Void
    var hide: () -> Void
    var modeMenu: () -> Void = {}
    var setupTimer: () -> Void = {}

    var body: some View {
        let th = prefs.theme.theme
        HStack(spacing: 4) {
            // 모드: 아이콘 + 펼침 표시 → 모드 메뉴
            Button(action: modeMenu) {
                HStack(spacing: 2) {
                    F7Icon(name: prefs.mode.icon, size: 15)
                    F7Icon(name: "chevron_down", size: 7).opacity(0.6)
                }
                .frame(width: 34, height: 24)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(L("모드") + " (⌥⌘M)")
            Rectangle().fill(Color.primary.opacity(0.18)).frame(width: 1, height: 16).padding(.horizontal, 1)
            switch prefs.mode {
            case .clock:
                btn(prefs.seconds ? "stopwatch_fill" : "stopwatch", on: prefs.seconds, help: L("초 표시") + " (⌥⌘S)") { prefs.seconds.toggle() }
            case .timer:
                if engine.phase == .idle {
                    btn("slider_horizontal_3", on: false, help: L("타이머 설정…")) { setupTimer() }
                }
                btn(engine.phase == .running ? "pause_fill" : "play_fill", on: false,
                    help: (engine.phase == .running ? L("일시 정지") : L("시작")) + " (⌥⌘G)", size: 14) { engine.startPause() }
                btn("arrow_counterclockwise", on: false, help: L("초기화") + " (⌥⌘E)", size: 14) { engine.reset() }
            case .stopwatch:
                btn(engine.swRunning ? "pause_fill" : "play_fill", on: false,
                    help: (engine.swRunning ? L("일시 정지") : L("시작")) + " (⌥⌘G)", size: 14) { engine.swStartPause() }
                btn(engine.swRunning ? "flag_fill" : "arrow_counterclockwise", on: false,
                    help: (engine.swRunning ? "LAP" : L("초기화")) + " (⌥⌘E)", size: 14) { engine.swLapReset() }
            }
            btn(prefs.locked ? "lock_fill" : "lock", on: prefs.locked, help: L("위치 고정 (클릭 통과)") + " (⌥⌘L)") { prefs.locked.toggle() }
            btn("gear_alt", on: false, help: L("설정")) { openSettings() }
            btn("xmark", on: false, help: L("시계 숨기기") + " (⌥⌘T)", size: 13) { hide() }
        }
        .padding(.horizontal, 5)
        .frame(height: AccessoryRow.height)
        .background(
            ClockConfig.plate(prefs, height: AccessoryRow.height).fill(th.bg.opacity(0.96))
                .overlay(ClockConfig.plate(prefs, height: AccessoryRow.height).strokeBorder(th.stroke.opacity(th.strokeOpacity)))
        )
        .foregroundStyle(th.isLight ? Color(hex: 0x1D1D1F) : Color(hex: 0xF5F5F7))
    }

    private func btn(_ icon: String, on: Bool, help: String, size: CGFloat = 16, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            F7Icon(name: icon, size: size)
                .frame(width: 26, height: 24)
                .background(RoundedRectangle(cornerRadius: 6).fill(on ? Color.primary.opacity(0.14) : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

// MARK: - 창

class ClockPanel: NSPanel {
    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 200, height: 60),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .statusBar
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// 시계 위 마우스 처리: 드래그 이동 · 클릭(활성) · 더블클릭(초) · 스크롤(크기/불투명도) · 우클릭 메뉴
final class ClockHostingView: NSHostingView<ClockRootView> {
    weak var controller: ClockWindowController?
    private var dragStartMouse: NSPoint?
    private var dragStartOrigin: NSPoint?
    private var dragged = false
    private var flick = FlickMeter()
    private var scrollAccum: CGFloat = 0
    private var tracking: NSTrackingArea?
    // 크기 조절 드래그
    private var dismissed = false   // 방금 클릭으로 끝난 알림을 껐음
    private var resizeEdge: (l: Bool, r: Bool, t: Bool, b: Bool)?
    private var resizeStartFrame: NSRect = .zero
    private var resizeStartFont: Double = 40
    private static let edgeBand: CGFloat = 9

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let t = tracking { removeTrackingArea(t) }
        let t = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(t)
        tracking = t
    }
    override func mouseEntered(with event: NSEvent) { controller?.setHover(clock: true) }
    override func mouseExited(with event: NSEvent) {
        controller?.setHover(clock: false)
        if resizeEdge == nil { NSCursor.arrow.set() }
    }
    override func mouseMoved(with event: NSEvent) {
        guard resizeEdge == nil else { return }
        cursor(for: edge(at: event))?.set() ?? NSCursor.arrow.set()
    }

    /// 가장자리 띠(9pt) 안이면 어느 변/모서리인지
    private func edge(at e: NSEvent) -> (l: Bool, r: Bool, t: Bool, b: Bool)? {
        if inTrafficLights(e) { return nil }
        let p = convert(e.locationInWindow, from: nil)
        let band = Self.edgeBand
        // 네 모서리는 넓게(최소 22pt, 작은 시계는 변 길이의 1/3) 잡아 대각선으로 크기 조절
        let corner = min(max(band * 2.4, 22), min(bounds.width, bounds.height) / 3)
        // 변: 가장자리 띠 안. 모서리: 두 변 모두 corner 거리 안(그리고 한쪽은 띠 안)
        let l = p.x < band, r = p.x > bounds.width - band
        let b = p.y < band, t = p.y > bounds.height - band
        let nl = p.x < corner, nr = p.x > bounds.width - corner
        let nb = p.y < corner, nt = p.y > bounds.height - corner
        if (l || t) && nl && nt { return (true, false, true, false) }
        if (r || t) && nr && nt { return (false, true, true, false) }
        if (l || b) && nl && nb { return (true, false, false, true) }
        if (r || b) && nr && nb { return (false, true, false, true) }
        return (l || r || t || b) ? (l, r, t, b) : nil
    }

    private func cursor(for e: (l: Bool, r: Bool, t: Bool, b: Bool)?) -> NSCursor? {
        guard let e else { return nil }
        if #available(macOS 15.0, *) {
            let pos: NSCursor.FrameResizePosition
            switch (e.l, e.r, e.t, e.b) {
            case (true, _, true, _): pos = .topLeft
            case (_, true, true, _): pos = .topRight
            case (true, _, _, true): pos = .bottomLeft
            case (_, true, _, true): pos = .bottomRight
            case (true, _, _, _): pos = .left
            case (_, true, _, _): pos = .right
            case (_, _, true, _): pos = .top
            default: pos = .bottom
            }
            return NSCursor.frameResize(position: pos, directions: .all)
        }
        return (e.l || e.r) ? .resizeLeftRight : .resizeUpDown
    }

    private func inTrafficLights(_ e: NSEvent) -> Bool { false }   // 신호등은 별도 아일랜드 패널

    override func mouseDown(with event: NSEvent) {
        if inTrafficLights(event) { super.mouseDown(with: event); return }
        if event.clickCount >= 2 && dismissed { return }   // 끈 클릭에 이어진 클릭으로 다시 시작하지 않게
        dismissed = false
        if event.clickCount == 2 { controller?.doubleClick(); return }
        if TimerEngine.shared.phase == .finished, controller?.prefs.mode != .stopwatch {
            dismissed = true
            TimerEngine.shared.dismiss(); return   // 끝난 타이머: 클릭으로 끄기
        }
        if let e = edge(at: event), let c = controller, let w = window {
            resizeEdge = e
            resizeStartFrame = w.frame
            resizeStartFont = Double(ClockConfig.fittedFontSize(c.prefs))
            dragStartMouse = NSEvent.mouseLocation
            c.beginResize(anchorRight: e.l, anchorTop: !e.t)
            return
        }
        dragStartMouse = NSEvent.mouseLocation
        dragStartOrigin = window?.frame.origin
        dragged = false
        flick.reset()
    }

    override func mouseDragged(with event: NSEvent) {
        if let e = resizeEdge, let m0 = dragStartMouse, let c = controller {
            let m = NSEvent.mouseLocation
            let f = resizeStartFrame
            // 가로·세로 중 더 많이 끈 쪽 비율로 글자 크기를 정함(비율 유지)
            var sx: CGFloat = 1, sy: CGFloat = 1
            if e.r { sx = (f.width + (m.x - m0.x)) / f.width }
            if e.l { sx = (f.width - (m.x - m0.x)) / f.width }
            if e.t { sy = (f.height + (m.y - m0.y)) / f.height }
            if e.b { sy = (f.height - (m.y - m0.y)) / f.height }
            let scale = (e.l || e.r) && (e.t || e.b) ? max(sx, sy) : ((e.l || e.r) ? sx : sy)
            var fs = (resizeStartFont * Double(scale)).rounded()
            fs = min(c.maxFontSize(), max(Prefs.fontSizeRange.lowerBound, fs))
            if fs != c.prefs.fontSize { c.prefs.fontSize = fs }
            return
        }
        guard let m0 = dragStartMouse, let o0 = dragStartOrigin, let w = window else { super.mouseDragged(with: event); return }
        let m = NSEvent.mouseLocation
        let dx = m.x - m0.x, dy = m.y - m0.y
        if !dragged && hypot(dx, dy) < 3 { return }
        dragged = true
        flick.add(m, at: event.timestamp)
        w.setFrameOrigin(NSPoint(x: o0.x + dx, y: o0.y + dy))
        controller?.positionToolbar()
    }

    override func mouseUp(with event: NSEvent) {
        if dragStartMouse == nil { super.mouseUp(with: event); return }
        if resizeEdge != nil {
            resizeEdge = nil
            dragStartMouse = nil
            controller?.endResize()
            return
        }
        if dragged {
            controller?.didFinishDrag(free: event.modifierFlags.contains(.command), velocity: flick.velocity(at: event.timestamp))
        } else if event.clickCount == 1 {
            controller?.state.active = true
        }
        dragStartMouse = nil
        dragStartOrigin = nil
    }

    override func rightMouseDown(with event: NSEvent) {
        guard let menu = controller?.contextMenu() else { return }
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    override func scrollWheel(with event: NSEvent) {
        if event.phase == .began || event.phase == .ended { scrollAccum = 0 }
        scrollAccum += event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 1 : 8)
        guard abs(scrollAccum) > 24, let c = controller else { return }
        let up = scrollAccum > 0
        scrollAccum = 0
        let eng = TimerEngine.shared
        if c.prefs.mode == .timer && eng.phase == .idle && !event.modifierFlags.contains(.option) {
            // 대기 중인 타이머: 스크롤로 1분(⇧ 10초)씩
            let step: Double = event.modifierFlags.contains(.shift) ? 10 : 60
            let v = eng.duration + (up ? step : -step)
            eng.setDuration(max(step == 60 ? 60 : 10, (v / step).rounded() * step))
            return
        }
        if event.modifierFlags.contains(.option) {
            c.prefs.opacity = min(1, max(0.2, c.prefs.opacity + (up ? 0.1 : -0.1)))
        } else {
            let fs = Double(ClockConfig.fittedFontSize(c.prefs)) * (up ? 1.1 : 1 / 1.1)
            c.prefs.fontSize = min(c.maxFontSize(), max(Prefs.fontSizeRange.lowerBound, fs.rounded()))
        }
    }
}

// MARK: - 신호등 아일랜드 (시계 위에 뜨는 캡슐)

final class IslandState: ObservableObject {
    @Published var hover = false
}

/// 시계 바로 위(공간이 없으면 아래) 한 줄: 왼쪽 신호등 캡슐, 오른쪽 호버 툴바. 높이가 같아 나란히 놓인다.
enum AccessoryRow {
    static let height: CGFloat = 30
    static let gap: CGFloat = 4       // 시계와의 간격
    static let spacing: CGFloat = 6   // 시계가 좁을 때 캡슐과 툴바 사이 최소 간격

    static func fitsAbove(_ f: NSRect, _ vf: NSRect) -> Bool { f.maxY + gap + height <= vf.maxY }

    /// bottom: 시계 아래에 랩 목록이 붙어 있으면 그 아랫변 (줄이 아래로 갈 때 목록을 덮지 않게)
    static func frames(clock f: NSRect, bottom: CGFloat? = nil, screen vf: NSRect?, island: NSSize, toolbar: NSSize) -> (island: NSRect, toolbar: NSRect) {
        var y = f.maxY + gap
        var ix = f.minX
        var tx = max(f.maxX - toolbar.width, ix + island.width + spacing)
        if let vf {
            if !fitsAbove(f, vf) { y = max((bottom ?? f.minY) - gap - height, vf.minY + gap) }
            let total = island.width + spacing + toolbar.width
            ix = max(min(ix, vf.maxX - gap - total), vf.minX + gap)
            tx = max(min(f.maxX, vf.maxX - gap) - toolbar.width, ix + island.width + spacing)
        }
        return (NSRect(origin: NSPoint(x: ix, y: y), size: island), NSRect(origin: NSPoint(x: tx, y: y), size: toolbar))
    }
}

struct IslandView: View {
    @ObservedObject var prefs: Prefs
    @ObservedObject var island: IslandState
    var onRed: () -> Void
    var onYellow: () -> Void
    var onGreen: () -> Void

    var body: some View {
        let th = prefs.theme.theme
        TrafficLights(onRed: onRed, onYellow: onYellow, onGreen: onGreen, externalHover: island.hover)
            .padding(.horizontal, 12)
            .frame(height: AccessoryRow.height)
            .background(
                Capsule().fill(th.isLight ? Color.white : Color(hex: 0x0B0B0C))
                    .overlay(Capsule().strokeBorder(th.isLight ? Color.black.opacity(0.1) : Color.white.opacity(0.12)))
            )
            .fixedSize()
    }
}

final class IslandHostingView: NSHostingView<IslandView> {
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
    override func mouseEntered(with event: NSEvent) { rootView.island.hover = true; controller?.setHover(toolbar: true) }
    override func mouseExited(with event: NSEvent) { rootView.island.hover = false; controller?.setHover(toolbar: false) }
}

final class ToolbarHostingView: NSHostingView<HoverToolbar> {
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
    override func mouseEntered(with event: NSEvent) { controller?.setHover(toolbar: true) }
    override func mouseExited(with event: NSEvent) { controller?.setHover(toolbar: false) }
}

// MARK: - 컨트롤러

final class ClockWindowController {
    let prefs: Prefs
    let state = PanelState()
    let panel = ClockPanel()
    let toolbarPanel = ClockPanel()
    let islandPanel = ClockPanel()
    let lapsPanel = ClockPanel()
    let lockPanel = ClockPanel()
    private(set) var lockBadge: LockBadge!
    let stashPanel = ClockPanel()
    let stashTab = StashTab()
    /// 화면 옆에 숨어 있는 쪽. 숨은 동안 시계 창은 닫혀 있고, 창 위치는 다시 나올 자리
    private(set) var stash: StashSide?
    private var sliding = false           // 숨거나 나오는 중
    private var slideID = 0
    private var slideHome: NSRect = .zero
    private var tabStart: CGFloat?
    /// 시계가 제자리에 보이는지. 아래위에 붙는 창들은 이때만 보임
    private var shown: Bool { panel.isVisible && stash == nil && !sliding }
    private var lapsView: LapsHostingView!
    private let lapsScroll = LapsScroll()
    private var overLaps = false
    let inputPanel = AgendaInputPanel()
    private var inputView: AgendaInputHostingView!
    private var overInput = false
    private var popover: NSPopover?
    private let islandState = IslandState()
    private var islandView: IslandHostingView!
    private var hostingView: ClockHostingView!
    private var toolbarView: ToolbarHostingView!
    private var bag = Set<AnyCancellable>()
    private var monitors: [Any] = []
    private var overClock = false, overToolbar = false
    private var hideWork: DispatchWorkItem?
    private var minuteTimer: Timer?
    private var lastSize: CGSize = .zero
    /// 크기 조절 드래그 중 고정할 모서리 (nil 이면 화면 위치로 자동)
    private var resizeAnchor: (right: Bool, top: Bool)?

    weak var app: AppController?

    init(prefs: Prefs, app: AppController) {
        self.prefs = prefs
        self.app = app
        var root = ClockRootView(prefs: prefs, state: state,
                                 onRed: { [weak app] in app?.hideClock() },
                                 onYellow: { [weak app] in app?.minimizeToMenuBar() },
                                 onGreen: { [weak app] in app?.toggleZoom() })
        root.onSize = { [weak self] in DispatchQueue.main.async { self?.resize() } }
        hostingView = ClockHostingView(rootView: root)
        hostingView.controller = self
        panel.contentView = hostingView

        var tb = HoverToolbar(prefs: prefs, openSettings: { [weak app] in app?.openSettings(tab: 0) }, hide: { [weak app] in app?.hideClock() })
        tb.modeMenu = { [weak self] in self?.showModeMenu() }
        tb.setupTimer = { [weak self] in self?.showTimerSetup() }
        toolbarView = ToolbarHostingView(rootView: tb)
        toolbarView.controller = self
        toolbarPanel.contentView = toolbarView
        toolbarPanel.hasShadow = true

        let iv = IslandView(prefs: prefs, island: islandState,
                            onRed: { [weak app] in app?.hideClock() },
                            onYellow: { [weak app] in app?.minimizeToMenuBar() },
                            onGreen: { [weak app] in app?.toggleZoom() })
        islandView = IslandHostingView(rootView: iv)
        islandView.controller = self
        islandPanel.contentView = islandView

        lapsView = LapsHostingView(rootView: LapsView(prefs: prefs, clockWidth: 200, scroll: lapsScroll))
        lapsView.controller = self
        lapsPanel.contentView = lapsView
        lapsPanel.hasShadow = true

        inputView = AgendaInputHostingView(rootView: agendaInputView(width: 200))
        inputView.controller = self
        inputPanel.contentView = inputView

        lockBadge = LockBadge { [weak prefs] in prefs?.locked = false }
        lockPanel.contentView = lockBadge
        lockPanel.hasShadow = false
        lockPanel.level = NSWindow.Level(rawValue: panel.level.rawValue + 1)
        lockPanel.ignoresMouseEvents = false   // 투명한 부분도 클릭을 받게
        lockPanel.allowsToolTipsWhenApplicationIsInactive = true

        stashPanel.contentView = stashTab
        stashTab.release = { [weak self] in self?.unstash() }
        stashTab.moved = { [weak self] dy, done in self?.moveTab(dy, done: done) }
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self] _ in self?.updateTab() }.store(in: &bag)

        prefs.objectWillChange.sink { [weak self] in DispatchQueue.main.async { self?.apply() } }.store(in: &bag)
        TimerEngine.shared.objectWillChange.sink { [weak self] in
            DispatchQueue.main.async { self?.resize(); self?.positionToolbar() }
        }.store(in: &bag)
        Agenda.shared.objectWillChange.sink { [weak self] in DispatchQueue.main.async { self?.resize(); self?.positionToolbar() } }.store(in: &bag)
        state.objectWillChange.sink { [weak self] in DispatchQueue.main.async { self?.resize(); self?.updateIsland() } }.store(in: &bag)

        // 날짜가 바뀌면 글자 길이도 달라지므로 창 크기를 맞춤 (크기가 같으면 아무 일도 하지 않음)
        Timer.publish(every: 30, on: .main, in: .common).autoconnect()
            .sink { [weak self] _ in
                self?.resize()
                if self?.inputPanel.state.opened == true { self?.positionToolbar() }
            }.store(in: &bag)

        // 시계 밖을 클릭하면 활성(신호등) 해제
        if let m = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
            self?.state.active = false
        }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown], handler: { [weak self] e in
            if e.window !== self?.panel && e.window !== self?.toolbarPanel && e.window !== self?.islandPanel { self?.state.active = false }
            return e
        }) { monitors.append(m) }

        // 12시간제 Pretendard 는 시각에 따라 폭이 변하므로 1분마다 크기 확인
        // 타이머 · 스톱워치는 자릿수(1:00:00 → 59:59)나 문구가 바뀌므로 1초마다
        minuteTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            let eng = TimerEngine.shared
            if self.prefs.mode != .clock || eng.timerActive || eng.stopwatchActive || Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 15) < 1 {
                self.resize()
            }
        }

        apply()
        restorePosition()
    }

    // MARK: 적용

    func apply() {
        var behavior: NSWindow.CollectionBehavior = [.fullScreenAuxiliary, .ignoresCycle]
        behavior.insert(prefs.allSpaces ? .canJoinAllSpaces : .moveToActiveSpace)
        if prefs.allSpaces { behavior.insert(.stationary) }
        for p in [panel, toolbarPanel, islandPanel, lapsPanel, inputPanel, lockPanel, stashPanel] {
            p.collectionBehavior = behavior
            p.sharingType = prefs.hideInScreenShare ? .none : .readOnly
        }
        panel.ignoresMouseEvents = prefs.locked
        lapsPanel.ignoresMouseEvents = prefs.locked
        if prefs.locked { state.active = false; setToolbarVisible(false) }
        resize()
        if prefs.clockVisible && !(app?.minimized ?? false) && !(app?.isFullscreen ?? false) {
            if !panel.isVisible && stash == nil { panel.orderFrontRegardless() }
        } else {
            finishSlide()
            if !(app?.isFullscreen ?? false) { stash = nil }   // 숨기거나 최소화했다가 다시 켜면 시계가 바로 나오게
            panel.orderOut(nil)
            setToolbarVisible(false)
        }
        updateTab()
        updateIsland()
        updateLaps()
    }

    /// 잠근 동안 시계 오른쪽 위에 자물쇠
    private func updateLock() {
        guard prefs.locked, shown else {
            if lockPanel.isVisible { lockPanel.orderOut(nil); lockBadge.reset() }
            return
        }
        let f = panel.frame, fs = CGFloat(prefs.fontSize)
        lockBadge.iconSize = min(max(fs * 0.22, 8), 16)
        lockBadge.inset = min(max(fs * 0.12, 3), 9)
        lockBadge.color = NSColor(prefs.theme.theme.fg)
        lockBadge.toolTip = L("두 번 클릭하면 잠금 해제")
        lockBadge.setAccessibilityLabel(L("두 번 클릭하면 잠금 해제"))
        let side = min(max(lockBadge.iconSize + lockBadge.inset * 2, 20), f.height)
        lockPanel.setFrame(NSRect(x: f.maxX - side, y: f.maxY - side, width: side, height: side), display: true)
        if !lockPanel.isVisible { lockPanel.orderFrontRegardless() }
    }

    // MARK: 모드 · 타이머

    func doubleClick() {
        switch prefs.mode {
        case .clock: prefs.seconds.toggle()
        case .timer: TimerEngine.shared.startPause()
        case .stopwatch: TimerEngine.shared.swStartPause()
        }
    }

    func showModeMenu() {
        guard let menu = app?.modeMenu() else { return }
        let p = NSPoint(x: 4, y: toolbarView.bounds.height + 2)
        menu.popUp(positioning: nil, at: p, in: toolbarView)
    }

    func showTimerSetup() {
        if prefs.mode != .timer { prefs.mode = .timer }
        present(TimerSetupView(prefs: prefs, close: { [weak self] in self?.popover?.close() }))
    }

    func showAgendaEditor() {
        present(AgendaPopover(prefs: prefs, close: { [weak self] in self?.popover?.close() }))
    }

    private func present<V: View>(_ view: V) {
        popover?.close()
        let pop = NSPopover()
        pop.behavior = .transient
        pop.contentViewController = NSHostingController(rootView: view)
        popover = pop
        NSApp.activate(ignoringOtherApps: true)
        app?.showClock()
        finishSlide()
        pop.show(relativeTo: hostingView.bounds, of: hostingView, preferredEdge: .minY)
        pop.contentViewController?.view.window?.makeKey()
    }

    /// 스톱워치 랩 목록: 시계 바로 아래(공간이 없으면 위)
    func updateLaps() {
        let eng = TimerEngine.shared
        let show = prefs.mode == .stopwatch && prefs.lapsVisible && !eng.laps.isEmpty && shown
        func hide() {
            if lapsPanel.isVisible { lapsPanel.orderOut(nil) }
            overLaps = false
        }
        guard show else { hide(); return }
        // 시계 바로 아래, 자리가 없으면 위(툴바 위). 둘 다 모자라면 넓은 쪽에 들어가는 줄만 보이고 나머지는 스크롤
        let f = panel.frame
        let laps = eng.lapSplits
        let gap = AccessoryRow.gap
        let aboveY = f.maxY + gap * 2 + AccessoryRow.height
        var m = LapsMetrics(prefs: prefs, laps: laps, clockWidth: f.width)
        var below = true, limit = CGFloat.infinity
        if let vf = panel.screen?.visibleFrame {
            var roomBelow = f.minY - gap - vf.minY
            var roomAbove = vf.maxY - aboveY
            if !AccessoryRow.fitsAbove(f, vf) {   // 툴바도 아래에 놓이므로 그 자리를 남김
                roomBelow -= AccessoryRow.height + gap * 2
                roomAbove = 0
            }
            below = m.height <= roomBelow || (m.height > roomAbove && roomBelow >= roomAbove)
            let room = below ? roomBelow : roomAbove
            if m.height > room {
                limit = max(room, 0)
                m = LapsMetrics(prefs: prefs, laps: laps, clockWidth: f.width, maxHeight: limit)
                if m.height > room { hide(); return }   // 한 줄도 안 들어가면 숨김
            }
        }
        lapsScroll.update(m)
        if lapsView.rootView.clockWidth != f.width || lapsView.rootView.maxHeight != limit {
            lapsView.rootView = LapsView(prefs: prefs, clockWidth: f.width, maxHeight: limit, scroll: lapsScroll)
        }
        lapsPanel.setFrame(NSRect(x: f.minX, y: below ? f.minY - gap - m.height : aboveY, width: m.width, height: m.height), display: true)
        if !lapsPanel.isVisible { lapsPanel.orderFrontRegardless() }
    }

    private func agendaInputView(width: CGFloat, listLimit: CGFloat = .infinity) -> AgendaInputView {
        AgendaInputView(prefs: prefs, state: inputPanel.state, width: width, listLimit: listLimit, panel: inputPanel,
                        resized: { [weak self] in DispatchQueue.main.async { self?.positionToolbar() } })
    }

    /// 일정 입력란: 시계 바로 아래, 자리가 없으면 위(툴바 위)
    func updateInput() {
        guard prefs.mode == .clock, prefs.agendaInput, !prefs.locked, shown else {
            if inputPanel.isVisible { inputPanel.orderOut(nil) }
            overInput = false
            return
        }
        let f = panel.frame, gap = AccessoryRow.gap
        let oldLimit = inputView.rootView.listLimit
        let wide = AgendaListMetrics.minWidth * max(1, prefs.agendaScale)
        let width = inputPanel.state.opened ? min(max(f.width, wide), max(panel.screen?.visibleFrame.width ?? .infinity, f.width)) : f.width
        if inputView.rootView.width != width { inputView.rootView = agendaInputView(width: width, listLimit: oldLimit) }
        // 펼친 목록은 남은 자리에 맞춰 줄이고(안에서 스크롤), 입력 줄은 항상 다 보이게
        let m = AgendaListMetrics(prefs: prefs), opened = inputPanel.state.opened
        var h = inputView.fittingSize.height
        let base = h - (opened ? min(m.height, oldLimit) : 0)
        var x = f.minX, y = f.minY - gap - h
        if let vf = panel.screen?.visibleFrame {
            if f.minX + width > vf.maxX { x = max(f.maxX - width, vf.minX) }   // 오른쪽에 붙은 시계는 오른쪽 끝을 맞춤
            let above = AccessoryRow.fitsAbove(f, vf)
            let roomBelow = f.minY - gap - vf.minY - (above ? 0 : AccessoryRow.height + gap * 2)
            let aboveY = f.maxY + gap * 2 + AccessoryRow.height
            let roomAbove = above ? vf.maxY - aboveY : 0
            let want = base + (opened ? m.height : 0)
            let below = want <= roomBelow || (roomAbove < base) || (opened && want > roomAbove && roomBelow >= roomAbove)
            if opened {
                let limit = max((below ? roomBelow : roomAbove) - base, m.smallest).rounded(.down)
                let use = limit >= m.height ? .infinity : limit
                if use != oldLimit {
                    inputView.rootView = agendaInputView(width: width, listLimit: use)
                }
                h = base + min(m.height, use)
            }
            y = below ? f.minY - gap - h : aboveY
            y = min(max(y, vf.minY), vf.maxY - h)
        }
        let arrow = max(m.size * 1.7, 22) + m.size * 0.6
        inputPanel.writingArea = NSRect(x: 0, y: h - base, width: width - arrow, height: base)
        inputPanel.setFrame(NSRect(x: x, y: y, width: width, height: h), display: true)
        if !inputPanel.isVisible { inputPanel.orderFrontRegardless() }
    }

    /// 드래그로 키울 수 있는 최대 글자 크기: 시계가 화면(작업 영역)을 꽉 채울 때까지
    func maxFontSize() -> Double {
        guard let vf = (panel.screen ?? NSScreen.main)?.visibleFrame else { return 160 }
        let time = ClockTime(date: Date(), prefs: prefs, reduceMotion: true)
        var cfg = ClockConfig(prefs)
        cfg.fontSize = 100
        let L = ClockLayout(cfg, time: time, active: false)
        let scale = min(vf.width / L.width, vf.height / L.height)
        return min(Prefs.fontSizeRange.upperBound, (100 * scale).rounded(.down))
    }

    // MARK: 신호등 아일랜드

    func updateIsland() {
        if state.active && shown && !prefs.locked {
            positionToolbar()
            if !islandPanel.isVisible {
                islandPanel.alphaValue = 0
                islandPanel.orderFrontRegardless()
                NSAnimationContext.runAnimationGroup { $0.duration = 0.15; islandPanel.animator().alphaValue = 1 }
            }
        } else if islandPanel.isVisible {
            islandPanel.orderOut(nil)
            islandState.hover = false
        }
        positionToolbar()
    }

    func resize() {
        ClockConfig.screenLimit = maxFontSize()
        let time = ClockTime(date: Date(), prefs: prefs, reduceMotion: TimeSource.reduceMotion)
        let L = ClockLayout(ClockConfig(prefs), time: time, active: state.active)
        let size = CGSize(width: L.width, height: L.height)
        guard size != lastSize else { return }
        if sliding { finishSlide() }
        let f = panel.frame
        var origin: NSPoint
        if lastSize == .zero {
            origin = f.origin
        } else {
            // 화면 오른쪽에 붙어 있으면 오른쪽 끝을, 아니면 왼쪽 끝을 고정. 위쪽 끝은 항상 고정.
            let screen = panel.screen ?? NSScreen.main
            let keepRight = resizeAnchor?.right ?? (screen.map { f.midX > $0.visibleFrame.midX } ?? false)
            let keepTop = resizeAnchor?.top ?? true
            origin = NSPoint(x: keepRight ? f.maxX - size.width : f.minX,
                             y: keepTop ? f.maxY - size.height : f.minY)
        }
        lastSize = size
        panel.setFrame(clampToScreen(NSRect(origin: origin, size: size)), display: true)
        panel.invalidateShadow()
        positionToolbar()
    }

    func beginResize(anchorRight: Bool, anchorTop: Bool) {
        resizeAnchor = (anchorRight, anchorTop)
        setToolbarVisible(false)
    }
    func endResize() {
        resizeAnchor = nil
        savePosition()
        if overClock && !prefs.locked { setToolbarVisible(true) }
    }

    // MARK: 위치

    func restorePosition() {
        resize()
        let size = panel.frame.size
        if let tl = prefs.savedTopLeft, NSScreen.screens.contains(where: { $0.frame.contains(NSPoint(x: tl.x + 10, y: tl.y - 10)) }) {
            panel.setFrame(clampToScreen(NSRect(x: tl.x, y: tl.y - size.height, width: size.width, height: size.height)), display: true)
        } else {
            resetPosition()
        }
        positionToolbar()
    }

    /// 화면 밖으로 나가지 않게 (화면보다 크면 왼쪽·위 기준)
    private func clampToScreen(_ r: NSRect) -> NSRect {
        let scr = NSScreen.screens.first(where: { $0.frame.intersects(r) }) ?? NSScreen.main
        guard let vf = scr?.visibleFrame else { return r }
        var f = r
        if f.maxX > vf.maxX { f.origin.x = vf.maxX - f.width }
        if f.minX < vf.minX { f.origin.x = vf.minX }
        if f.minY < vf.minY { f.origin.y = vf.minY }
        if f.maxY > vf.maxY { f.origin.y = vf.maxY - f.height }
        return f
    }

    func resetPosition() {
        unstash(animated: false)
        guard let vf = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame else { return }
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(x: max(vf.minX, vf.maxX - 16 - size.width), y: max(vf.minY, vf.maxY - 16 - size.height)))
        savePosition()
        positionToolbar()
    }

    private func savePosition() {
        prefs.savedTopLeft = CGPoint(x: panel.frame.minX, y: panel.frame.maxY)
    }

    // MARK: 옆으로 던져 숨기기

    private func edgeX(_ side: StashSide, _ vf: NSRect, width: CGFloat) -> CGFloat {
        side == .right ? max(vf.maxX - 16 - width, vf.minX) : vf.minX + 16
    }

    func stash(to side: StashSide, velocity: CGVector = .zero) {
        guard shown, let vf = (panel.screen ?? NSScreen.main)?.visibleFrame else { return }
        var home = panel.frame
        home.origin.x = edgeX(side, vf, width: home.width)
        home.origin.y = min(max(home.minY + velocity.dy * 0.1, vf.minY + 16), max(vf.maxY - 16 - home.height, vf.minY))
        stash = side
        state.active = false
        overClock = false; overToolbar = false; overLaps = false; overInput = false
        setHover()
        setToolbarVisible(false)
        prefs.savedTopLeft = CGPoint(x: home.minX, y: home.maxY)   // 다시 켜면 보이는 자리에서 시작
        var out = home
        out.origin.x = side == .right ? vf.maxX : vf.minX - home.width
        slide(to: out, alpha: 0, home: home)
        positionToolbar()
    }

    func unstash(animated: Bool = true) {
        guard let side = stash else { if !animated { finishSlide() }; return }
        finishSlide()
        stash = nil
        let home = clampToScreen(panel.frame)
        panel.setFrame(home, display: true)
        if prefs.clockVisible && !(app?.minimized ?? false) && !(app?.isFullscreen ?? false) {
            if animated {
                var out = home
                out.origin.x += (side == .right ? 1 : -1) * (home.width * 0.6 + 16)
                panel.setFrame(out, display: true)
                panel.alphaValue = 0
                panel.orderFrontRegardless()
                slide(to: home, alpha: 1, home: home)
            } else {
                panel.orderFrontRegardless()
            }
        }
        updateTab()
        positionToolbar()
    }

    private func slide(to f: NSRect, alpha: CGFloat, home: NSRect) {
        sliding = true
        slideHome = home
        slideID += 1
        let id = slideID
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = TimeSource.reduceMotion ? 0.01 : 0.24
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(f, display: true)
            panel.animator().alphaValue = alpha
        }, completionHandler: { [weak self] in if self?.slideID == id { self?.finishSlide() } })
    }

    /// 움직이는 중이면 바로 끝 상태로
    private func finishSlide() {
        guard sliding else { return }
        sliding = false
        slideID += 1
        if stash != nil { panel.orderOut(nil) }
        NSAnimationContext.runAnimationGroup { ctx in   // 남은 애니메이션을 멈춤
            ctx.duration = 0
            panel.animator().setFrame(slideHome, display: true)
            panel.animator().alphaValue = 1
        }
        panel.setFrame(slideHome, display: true)
        panel.alphaValue = 1
        if stash == nil { savePosition() }
        updateTab()
        positionToolbar()
    }

    private func updateTab() {
        guard let side = stash, !sliding, prefs.clockVisible, !(app?.minimized ?? false), !(app?.isFullscreen ?? false),
              let vf = (NSScreen.screens.first { $0.frame.intersects(panel.frame) } ?? NSScreen.main)?.visibleFrame else {
            if stashPanel.isVisible { stashPanel.orderOut(nil); stashTab.reset() }
            return
        }
        let w = StashTab.width, h = min(max(panel.frame.height * 0.8, 44), 84)
        stashTab.side = side
        stashTab.theme = prefs.theme.theme
        stashTab.opacity = prefs.opacity
        stashTab.toolTip = L("시계 꺼내기")
        stashTab.setAccessibilityLabel(L("시계 꺼내기"))
        let y = min(max(panel.frame.midY - h / 2, vf.minY), vf.maxY - h)
        stashPanel.setFrame(NSRect(x: side == .right ? vf.maxX - w : vf.minX, y: y, width: w, height: h), display: true)
        if !stashPanel.isVisible { stashPanel.orderFrontRegardless() }
    }

    private func moveTab(_ dy: CGFloat, done: Bool) {
        guard stash != nil, let vf = stashPanel.screen?.visibleFrame else { return }
        let y0 = tabStart ?? panel.frame.minY
        tabStart = done ? nil : y0
        var f = panel.frame
        f.origin.y = min(max(y0 + dy, vf.minY + 16), max(vf.maxY - 16 - f.height, vf.minY))
        panel.setFrame(f, display: false)
        if done { savePosition() }
        updateTab()
    }

    func didFinishDrag(free: Bool, velocity: CGVector = .zero) {
        if prefs.flickHide && !free, let vf = (panel.screen ?? NSScreen.main)?.visibleFrame,
           let side = Stash.side(frame: panel.frame, screen: vf, velocity: velocity) {
            stash(to: side, velocity: velocity)
            return
        }
        if prefs.snap && !free, let vf = (panel.screen ?? NSScreen.main)?.visibleFrame {
            var f = panel.frame
            let inset: CGFloat = 16, range: CGFloat = 28
            if abs(f.minX - (vf.minX + inset)) < range || f.minX < vf.minX + inset { f.origin.x = vf.minX + inset }
            if abs(f.maxX - (vf.maxX - inset)) < range || f.maxX > vf.maxX - inset { f.origin.x = vf.maxX - inset - f.width }
            if abs(f.maxY - (vf.maxY - inset)) < range || f.maxY > vf.maxY - inset { f.origin.y = vf.maxY - inset - f.height }
            if abs(f.minY - (vf.minY + inset)) < range || f.minY < vf.minY + inset { f.origin.y = vf.minY + inset }
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.12
                panel.animator().setFrame(f, display: true)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            self.savePosition()
            self.positionToolbar()
        }
    }

    // MARK: 호버 툴바

    func setHover(clock: Bool? = nil, toolbar: Bool? = nil, laps: Bool? = nil, input: Bool? = nil) {
        if let c = clock { overClock = c }
        if let t = toolbar { overToolbar = t }
        if let l = laps { overLaps = l }
        if let i = input { overInput = i }
        let on = overClock || overToolbar || overLaps || overInput
        hideWork?.cancel()
        if on {
            state.hovering = true
            if !prefs.locked { setToolbarVisible(true) }
        } else {
            let w = DispatchWorkItem { [weak self] in
                self?.state.hovering = false
                self?.setToolbarVisible(false)
            }
            hideWork = w
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: w)
        }
    }

    private func setToolbarVisible(_ v: Bool) {
        if v && shown {
            positionToolbar()
            toolbarPanel.orderFrontRegardless()
        } else {
            toolbarPanel.orderOut(nil)
        }
    }

    /// 캡슐과 툴바를 같은 줄에 놓음. 한쪽만 보일 때도 자리가 바뀌지 않도록 항상 함께 계산한다.
    func positionToolbar() {
        updateLock()
        updateLaps()
        updateInput()
        let bottom = [lapsPanel, inputPanel].first { $0.isVisible && $0.frame.maxY <= panel.frame.minY }?.frame.minY
        let r = AccessoryRow.frames(clock: panel.frame, bottom: bottom, screen: panel.screen?.visibleFrame,
                                    island: islandView.fittingSize, toolbar: toolbarView.fittingSize)
        islandPanel.setFrame(r.island, display: true)
        toolbarPanel.setFrame(r.toolbar, display: true)
    }

    func contextMenu() -> NSMenu? { app?.buildMenu(forContext: true) }
}
