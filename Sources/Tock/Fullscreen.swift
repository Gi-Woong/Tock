import AppKit
import SwiftUI

/// 초록 버튼: 화면 전체를 덮는 큰 시계. 초록 버튼 · Esc · ⌥⌘F 로 돌아감.
final class FullscreenController {
    private let window: FullscreenWindow
    private var monitor: Any?
    private var idleTimer: Timer?
    private let state = FullscreenState()
    private let prefs: Prefs
    private var hudTimer: Timer?

    init(prefs: Prefs, app: AppController, screen: NSScreen) {
        self.prefs = prefs
        window = FullscreenWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.setFrame(screen.frame, display: false)
        window.level = .statusBar
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.isReleasedWhenClosed = false
        window.backgroundColor = .black
        window.sharingType = prefs.hideInScreenShare ? .none : .readOnly
        window.contentView = NSHostingView(rootView: FullscreenView(prefs: prefs, state: state,
                                                                    exit: { [weak app] in app?.toggleZoom() }))
        window.alphaValue = 0

        NSApp.activate(ignoringOtherApps: true)
        NSApp.presentationOptions = [.autoHideMenuBar, .autoHideDock]
        window.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { $0.duration = 0.25; window.animator().alphaValue = 1 }

        // Esc 로 나가기, 마우스가 움직이면 버튼 표시
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .mouseMoved]) { [weak self, weak app] e in
            guard let self, e.window === self.window else { return e }
            if e.type == .keyDown && e.keyCode == 53 { app?.toggleZoom(); return nil }
            // ⌘+ / ⌘- / ⌘0 : 크기 조절 (최대 = 화면 가장자리)
            if e.type == .keyDown, e.modifierFlags.contains(.command), let ch = e.charactersIgnoringModifiers {
                switch ch {
                case "=", "+": self.zoom(by: 1.1); return nil
                case "-", "_": self.zoom(by: 1 / 1.1); return nil
                case "0": self.zoom(to: 0.8); return nil
                default: break
                }
            }
            if e.type == .mouseMoved { self.poke() }
            return e
        }
        window.acceptsMouseMovedEvents = true
        poke()
    }

    private func zoom(by f: Double) { zoom(to: prefs.fullscreenScale * f) }

    private func zoom(to v: Double) {
        let r = Prefs.fullscreenScaleRange
        var x = min(r.upperBound, max(r.lowerBound, v))
        if x > 0.97 { x = 1 }   // 거의 끝이면 가장자리에 딱 맞춤
        prefs.fullscreenScale = x
        state.hud = x >= 1 ? L("최대") : "\(Int((x * 100).rounded()))%"
        hudTimer?.invalidate()
        hudTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: false) { [weak self] _ in self?.state.hud = nil }
    }

    private func poke() {
        if !state.controlsVisible { state.controlsVisible = true }
        NSCursor.setHiddenUntilMouseMoves(false)
        idleTimer?.invalidate()
        idleTimer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: false) { [weak self] _ in
            self?.state.controlsVisible = false
            NSCursor.setHiddenUntilMouseMoves(true)
        }
    }

    func close() {
        idleTimer?.invalidate()
        hudTimer?.invalidate()
        if let m = monitor { NSEvent.removeMonitor(m) }
        NSApp.presentationOptions = []
        let w = window
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.2; w.animator().alphaValue = 0 }) {
            w.orderOut(nil)
        }
    }
}

final class FullscreenWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

final class FullscreenState: ObservableObject {
    @Published var controlsVisible = true
    @Published var hud: String?
}

struct FullscreenView: View {
    @ObservedObject var prefs: Prefs
    @ObservedObject var state: FullscreenState
    @ObservedObject var agenda = Agenda.shared
    var exit: () -> Void

    var body: some View {
        GeometryReader { geo in
            TimelineView(clockSchedule(prefs)) { tl in
                let time = ClockTime(date: tl.date, prefs: prefs, reduceMotion: TimeSource.reduceMotion)
                let (cfg, layout) = fit(time: time, in: geo.size)
                ZStack {
                    prefs.theme.theme.bg
                    // 시계 여백(px/py)은 화면 밖으로 나가도 되므로 항상 화면 가운데 기준으로 배치
                    ClockCanvas(config: cfg, time: time, layout: layout, backgroundOpacity: 1, active: false, chrome: false)
                        .frame(width: layout.width, height: layout.height)
                        .position(x: geo.size.width / 2, y: geo.size.height / 2)
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
        .ignoresSafeArea()
        .overlay(alignment: .topLeading) {
            TrafficLights(onRed: exit, onYellow: exit, onGreen: exit)
                .padding(.leading, 20).padding(.top, 18)
                .opacity(state.controlsVisible ? 1 : 0)
                .animation(.easeInOut(duration: 0.3), value: state.controlsVisible)
        }
        .overlay(alignment: .bottom) {
            Text("⌘+ / ⌘−  " + L("크기 조절") + "   ·   ⌘0  " + L("기본") + "   ·   Esc  " + L("돌아가기"))
                .font(.system(size: 12))
                .foregroundStyle(prefs.theme.theme.fg.opacity(0.5))
                .padding(.bottom, 24)
                .opacity(state.controlsVisible ? 1 : 0)
                .animation(.easeInOut(duration: 0.3), value: state.controlsVisible)
        }
        .overlay {
            if let hud = state.hud {
                Text(hud)
                    .font(.system(size: 22, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 22).padding(.vertical, 12)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
                    .environment(\.colorScheme, .dark)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: state.hud)
        .onTapGesture(count: 2) { exit() }
    }

    /// 숫자(여백 제외)가 화면 가장자리에 닿는 크기 × fullscreenScale
    private func fit(time: ClockTime, in size: CGSize) -> (ClockConfig, ClockLayout) {
        var cfg = ClockConfig(prefs)
        cfg.fontSize = 100
        let probe = ClockLayout(cfg, time: time, active: false)
        let contentW = probe.width - probe.px * 2, contentH = probe.height - probe.py * 2
        let maxScale = min(size.width * 0.995 / contentW, size.height * 0.995 / contentH)
        let scale = maxScale * prefs.fullscreenScale
        // 초 단위로 폭이 미세하게 바뀌지 않게 4pt 단위로 반올림
        cfg.fontSize = max(24, (100 * scale / 4).rounded(.down) * 4)
        return (cfg, ClockLayout(cfg, time: time, active: false))
    }
}
