import AppKit
import Carbon.HIToolbox
import Combine
import ServiceManagement
import SwiftUI

// MARK: - 전역 단축키 (Carbon, 권한 필요 없음)

final class HotKeys {
    static var handlers: [UInt32: () -> Void] = [:]
    private static var installed = false
    private static var refs: [EventHotKeyRef] = []

    static func register(id: UInt32, keyCode: Int, modifiers: Int = cmdKey | optionKey, _ handler: @escaping () -> Void) {
        install()
        handlers[id] = handler
        var ref: EventHotKeyRef?
        let hkID = EventHotKeyID(signature: OSType(0x544F434B), id: id) // 'TOCK'
        if RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers), hkID, GetApplicationEventTarget(), 0, &ref) == noErr, let r = ref {
            refs.append(r)
        }
    }

    private static func install() {
        guard !installed else { return }
        installed = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &hk)
            let id = hk.id
            DispatchQueue.main.async { HotKeys.handlers[id]?() }
            return noErr
        }, 1, &spec, nil, nil)
    }
}

// MARK: - 앱 컨트롤러

/// 글자 편집 단축키 (⌘A · ⌘C · ⌘V · ⌘X · ⌘Z). 메뉴에 있어야 입력란에서 동작함
enum EditMenu {
    static func item() -> NSMenuItem {
        let menu = NSMenu(title: L("편집"))
        menu.addItem(withTitle: L("실행 취소"), action: Selector(("undo:")), keyEquivalent: "z")
        menu.addItem(withTitle: L("실행 복귀"), action: Selector(("redo:")), keyEquivalent: "Z")
        menu.addItem(.separator())
        menu.addItem(withTitle: L("오려두기"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        menu.addItem(withTitle: L("복사하기"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        menu.addItem(withTitle: L("붙여넣기"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        menu.addItem(withTitle: L("전체 선택"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let item = NSMenuItem()
        item.submenu = menu
        return item
    }
}

final class AppController: NSObject, NSMenuDelegate {
    let prefs = Prefs.shared
    private(set) var clock: ClockWindowController!
    private var statusItem: NSStatusItem?
    private var statusTimer: Timer?
    private var bag = Set<AnyCancellable>()
    private var settings: SettingsWindowController?
    private var onboarding: NSWindow?
    private(set) var minimized = false

    func start() {
        Fonts.registerAll()
        clock = ClockWindowController(prefs: prefs, app: self)
        setupStatusItem()
        prefs.objectWillChange.sink { [weak self] in DispatchQueue.main.async { self?.updateStatusItem() } }.store(in: &bag)

        HotKeys.register(id: 1, keyCode: kVK_ANSI_T) { [weak self] in self?.toggleClockVisible() }
        HotKeys.register(id: 2, keyCode: kVK_ANSI_S) { [weak self] in self?.prefs.seconds.toggle() }
        HotKeys.register(id: 3, keyCode: kVK_ANSI_L) { [weak self] in self?.prefs.locked.toggle() }
        HotKeys.register(id: 4, keyCode: kVK_ANSI_P) { [weak self] in self?.prefs.progress.toggle() }
        HotKeys.register(id: 5, keyCode: kVK_ANSI_F) { [weak self] in self?.toggleZoom() }
        HotKeys.register(id: 6, keyCode: kVK_ANSI_M) { [weak self] in self?.cycleMode() }
        HotKeys.register(id: 7, keyCode: kVK_ANSI_G) { [weak self] in self?.startPause() }
        HotKeys.register(id: 8, keyCode: kVK_ANSI_E) { [weak self] in self?.lapResetDismiss() }
        setupTimerAlerts()
        Agenda.shared.start()

        if !prefs.onboarded { showOnboarding() }
        // `open Tock.app --args --fullscreen` 로 전체화면 시계로 바로 시작
        if CommandLine.arguments.contains("--fullscreen") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.toggleZoom() }
        }
    }

    // MARK: 메뉴 막대

    private func setupStatusItem() {
        updateStatusItem()
    }

    func updateStatusItem() {
        if prefs.showMenuBarIcon || minimized || !prefs.clockVisible {
            if statusItem == nil {
                let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
                item.button?.image = F7.image("clock", size: 16)
                item.button?.imagePosition = .imageLeading
                let menu = NSMenu()
                menu.delegate = self
                item.menu = menu
                statusItem = item
            }
        } else if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
        // 최소화(노랑) 상태: 메뉴 막대에 시각 표시
        let eng = TimerEngine.shared
        let showRemaining = prefs.menuBarRemaining && (eng.timerActive || eng.swRunning)
        if minimized || showRemaining {
            if statusTimer == nil {
                statusTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.refreshStatusTitle() }
                RunLoop.main.add(statusTimer!, forMode: .common)
            }
            refreshStatusTitle()
        } else {
            statusTimer?.invalidate(); statusTimer = nil
            statusItem?.button?.title = ""
        }
        statusItem?.button?.image = F7.image(prefs.clockVisible ? "clock" : "eye_slash", size: 16)
    }

    private func refreshStatusTitle() {
        let eng = TimerEngine.shared
        var s: String
        if prefs.menuBarRemaining && eng.timerActive {
            let left = eng.remaining()
            s = (left < 0 ? "-" : "") + TimeFormat.text(abs(left), up: left >= 0)
            statusItem?.button?.image = F7.image(eng.phase == .finished ? "bell_fill" : "timer", size: 16)
        } else if prefs.menuBarRemaining && eng.swRunning {
            s = TimeFormat.text(eng.elapsed())
            statusItem?.button?.image = F7.image("stopwatch", size: 16)
        } else if minimized {
            let t = ClockTime(date: Date(), prefs: prefs, reduceMotion: true)
            s = t.hourText.trimmingCharacters(in: .whitespaces) + ":" + t.minuteText
            if prefs.seconds { s += ":" + t.secondText }
            if let a = t.ampm { s = a + " " + s }
        } else {
            statusTimer?.invalidate(); statusTimer = nil
            statusItem?.button?.title = ""
            statusItem?.button?.image = F7.image(prefs.clockVisible ? "clock" : "eye_slash", size: 16)
            return
        }
        statusItem?.button?.attributedTitle = NSAttributedString(string: " " + s, attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium),
        ])
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        for item in buildMenu(forContext: false).items {
            item.menu?.removeItem(item)
            menu.addItem(item)
        }
    }

    // MARK: 메뉴 구성 (메뉴 막대 · 우클릭 공용)

    func buildMenu(forContext: Bool) -> NSMenu {
        let m = NSMenu()
        m.autoenablesItems = false

        if !forContext {
            let header = NSMenuItem()
            let hv = NSHostingView(rootView: MenuHeaderView(prefs: prefs))
            hv.frame = NSRect(x: 0, y: 0, width: 280, height: 74)
            header.view = hv
            m.addItem(header)
            m.addItem(.separator())
            m.addItem(toggle(L("시계 표시"), prefs.clockVisible && !minimized && clock.stash == nil, "t", #selector(toggleClockVisible)))
        }
        for md in Mode.allCases {
            let i = toggle(md.label, prefs.mode == md, nil, #selector(setMode(_:)))
            i.representedObject = md.rawValue
            i.image = F7.image(md.icon, size: 15)
            m.addItem(i)
        }
        m.addItem(.separator())
        addModeControls(m)
        m.addItem(toggle(L("초 표시"), prefs.seconds, "s", #selector(tSeconds)))
        m.addItem(toggle(L("밀리초 표시"), prefs.millis, nil, #selector(tMillis)))
        m.addItem(toggle(L("날짜 표시"), prefs.showDate, nil, #selector(tDate)))
        m.addItem(submenu(L("날짜 형식"), DateStyle.allCases.map { st in
            (st.label + "  —  " + ClockTime.formatDate(Date(), style: st, lang: prefs.dateAppLang, weekday: prefs.showWeekday, digital: false), st.rawValue, prefs.dateStyle == st)
        }, #selector(setDateStyle(_:))))
        m.addItem(submenu(L("날짜 언어"), [(L("앱 언어와 같게"), "app", prefs.dateLang == "app")] + AppLang.allCases.map { ($0.nativeName, $0.rawValue, prefs.dateLang == $0.rawValue) }, #selector(setDateLang(_:))))
        m.addItem(submenu(L("시간대"), [(L("시스템 설정 따름"), "", prefs.zone == nil)] + WorldZone.sorted.map { ($0.label(prefs.uiLang), $0.id, prefs.timeZoneID == $0.id) }, #selector(setTimeZone(_:))))
        m.addItem(submenu(L("앱 언어"), [(L("시스템 설정 따름"), "system", prefs.appLang == "system")] + AppLang.allCases.map { ($0.nativeName, $0.rawValue, prefs.appLang == $0.rawValue) }, #selector(setAppLang(_:))))
        m.addItem(toggle(L("다음 일정"), prefs.showAgenda, nil, #selector(tAgenda)))
        m.addItem(toggle(L("시계 아래 일정 입력란"), prefs.agendaInput, nil, #selector(tAgendaInput)))
        m.addItem(item(L("일정 적기…"), nil, #selector(writeAgenda)))
        m.addItem(toggle(L("하루 진행률"), prefs.progress, "p", #selector(tProgress)))
        m.addItem(toggle(L("콜론 깜빡임"), prefs.blinkColon, nil, #selector(tBlink)))
        m.addItem(toggle(L("12시간제 (AM/PM)"), prefs.hourMode == .h12, nil, #selector(tHourMode)))
        m.addItem(.separator())
        m.addItem(submenu(L("크기"), ClockSize.allCases.map { ($0.rawValue + " · \(Int($0.fontSize))pt", $0.rawValue, prefs.fontSize == $0.fontSize) }, #selector(setSize(_:))))
        m.addItem(item(isFullscreen ? L("전체화면 끝내기") : L("전체화면 시계"), "f", #selector(toggleZoomMenu)))
        m.addItem(submenu(L("테마"), ThemeID.allCases.map { ($0.rawValue, $0.rawValue, prefs.theme == $0) }, #selector(setTheme(_:))))
        m.addItem(submenu(L("네온"), [(L("끔"), "0.0"), (L("약하게"), "0.5"), (L("기본"), "1.0"), (L("강하게"), "1.5"), (L("최대"), "2.0")].map { ($0.0, $0.1, abs(prefs.glowStrength - Double($0.1)!) < 0.05) }, #selector(setNeon(_:))))
        m.addItem(submenu(L("꺼진 세그먼트"), [(L("숨김"), "0.0"), (L("약하게"), "0.25"), (L("기본"), "0.5"), (L("진하게"), "1.0"), (L("아주 진하게"), "2.0")].map { ($0.0, $0.1, abs(prefs.ghostScale - Double($0.1)!) < 0.05) }, #selector(setGhost(_:))))
        m.addItem(submenu(L("자간"), [(L("좁게"), "-0.2", false), (L("조금 좁게"), "-0.15", false), (L("기본"), "-0.1", false), (L("조금 넓게"), "0.0", false), (L("넓게"), "0.14", false)].map { ($0.0, $0.1, abs(prefs.letterSpacing - Double($0.1)!) < 0.005) }, #selector(setSpacing(_:))))
        m.addItem(submenu(L("숫자 스타일"), Face.allCases.map { ($0.label, $0.rawValue, prefs.face == $0) }, #selector(setFace(_:))))
        m.addItem(submenu(L("불투명도"), [0.2, 0.4, 0.6, 0.84, 0.94, 1.0].map { ("\(Int($0 * 100))%", String($0), abs(prefs.opacity - $0) < 0.02) }, #selector(setOpacity(_:))))
        m.addItem(.separator())
        m.addItem(toggle(L("위치 고정 (클릭 통과)"), prefs.locked, "l", #selector(tLocked)))
        m.addItem(item(L("우상단으로 이동"), nil, #selector(resetPosition)))
        m.addItem(.separator())
        m.addItem(item(L("설정…"), ",", #selector(openSettingsMenu), plainCmd: true))
        if forContext {
            m.addItem(item(L("시계 숨기기"), "t", #selector(hideClock)))
        } else {
            m.addItem(item(L("Tock 정보"), nil, #selector(openAbout)))
        }
        // 메뉴 막대가 꽉 차 아이콘이 가려져도 종료할 수 있게 우클릭 메뉴에도 넣음
        m.addItem(item(L("Tock 종료"), "q", #selector(quit), plainCmd: true))
        return m
    }

    private func item(_ title: String, _ key: String?, _ sel: Selector, plainCmd: Bool = false) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: sel, keyEquivalent: key ?? "")
        i.keyEquivalentModifierMask = plainCmd ? [.command] : [.command, .option]
        i.target = self
        return i
    }

    private func toggle(_ title: String, _ on: Bool, _ key: String?, _ sel: Selector) -> NSMenuItem {
        let i = item(title, key, sel)
        i.state = on ? .on : .off
        return i
    }

    private func submenu(_ title: String, _ options: [(String, String, Bool)], _ sel: Selector) -> NSMenuItem {
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for (label, value, on) in options {
            let i = NSMenuItem(title: label, action: sel, keyEquivalent: "")
            i.representedObject = value
            i.state = on ? .on : .off
            i.target = self
            sub.addItem(i)
        }
        parent.submenu = sub
        return parent
    }

    // MARK: 동작

    @objc func toggleClockVisible() {
        if clock.stash != nil && prefs.clockVisible && !minimized && !isFullscreen { clock.unstash(); return }   // 옆에 숨어 있으면 꺼냄
        if minimized { minimized = false; prefs.clockVisible = true }
        else { prefs.clockVisible.toggle() }
        clock.apply(); updateStatusItem()
    }
    @objc func hideClock() {
        if isFullscreen { toggleZoom() }
        clock.state.active = false
        minimized = false
        prefs.clockVisible = false
        clock.apply(); updateStatusItem()
    }
    /// 노랑: 시계를 숨기고 메뉴 막대에 시각을 띄움
    func minimizeToMenuBar() {
        if isFullscreen { toggleZoom() }
        clock.state.active = false
        minimized = true
        clock.apply(); updateStatusItem()
    }
    /// 초록: 전체화면 시계 ↔ 플로팅
    private var fullscreen: FullscreenController?
    var isFullscreen: Bool { fullscreen != nil }
    func toggleZoom() {
        if let f = fullscreen {
            fullscreen = nil
            f.close()
            clock.apply()
        } else {
            clock.state.active = false
            let screen = clock.panel.screen ?? NSScreen.main ?? NSScreen.screens[0]
            fullscreen = FullscreenController(prefs: prefs, app: self, screen: screen)
            clock.apply()
        }
    }
    @objc func toggleZoomMenu() { toggleZoom() }
    @objc func tSeconds() { prefs.seconds.toggle() }
    @objc func tMillis() { prefs.millis.toggle(); if prefs.millis { prefs.seconds = true } }
    @objc func setDateStyle(_ s: NSMenuItem) { if let v = s.representedObject as? String, let x = DateStyle(rawValue: v) { prefs.dateStyle = x } }
    @objc func setDateLang(_ s: NSMenuItem) { if let v = s.representedObject as? String { prefs.dateLang = v } }
    @objc func setAppLang(_ s: NSMenuItem) { if let v = s.representedObject as? String { prefs.appLang = v } }
    @objc func setTimeZone(_ s: NSMenuItem) { if let v = s.representedObject as? String { prefs.timeZoneID = v } }
    @objc func setNeon(_ s: NSMenuItem) { if let v = s.representedObject as? String, let x = Double(v) { prefs.glowStrength = x } }
    @objc func setGhost(_ s: NSMenuItem) { if let v = s.representedObject as? String, let x = Double(v) { prefs.ghostScale = x } }
    @objc func setSpacing(_ s: NSMenuItem) { if let v = s.representedObject as? String, let x = Double(v) { prefs.letterSpacing = x } }
    @objc func tDate() { prefs.showDate.toggle() }
    @objc func tAgenda() { prefs.showAgenda.toggle() }
    @objc func tAgendaInput() { prefs.agendaInput.toggle() }
    @objc func writeAgenda() { clock.showAgendaEditor() }
    @objc func tProgress() { prefs.progress.toggle() }
    @objc func tBlink() { prefs.blinkColon.toggle() }
    @objc func tHourMode() { prefs.hourMode = prefs.hourMode == .h12 ? .h24 : .h12 }
    @objc func tLocked() { prefs.locked.toggle() }
    @objc func setSize(_ s: NSMenuItem) { if let v = s.representedObject as? String, let x = ClockSize(rawValue: v) { prefs.size = x } }
    @objc func setTheme(_ s: NSMenuItem) { if let v = s.representedObject as? String, let x = ThemeID(rawValue: v) { prefs.theme = x } }
    @objc func setFace(_ s: NSMenuItem) { if let v = s.representedObject as? String, let x = Face(rawValue: v) { prefs.face = x } }
    @objc func setOpacity(_ s: NSMenuItem) { if let v = s.representedObject as? String, let x = Double(v) { prefs.opacity = x } }
    @objc func resetPosition() { clock.resetPosition() }

    @objc func openSettingsMenu() { openSettings(tab: 0) }
    @objc func openAbout() { openSettings(tab: 6) }
    func openSettings(tab: Int) {
        if settings == nil { settings = SettingsWindowController(prefs: prefs, app: self) }
        settings?.show(tab: tab)
    }
    @objc func quit() { NSApp.terminate(nil) }

    // MARK: 타이머 · 스톱워치

    /// 모드 메뉴 (툴바의 모드 버튼)
    func modeMenu() -> NSMenu {
        let m = NSMenu()
        m.autoenablesItems = false
        for (n, md) in Mode.allCases.enumerated() {
            let i = toggle(md.label, prefs.mode == md, n == 0 ? "m" : nil, #selector(setMode(_:)))
            i.representedObject = md.rawValue
            i.image = F7.image(md.icon, size: 15)
            m.addItem(i)
        }
        if prefs.mode == .timer {
            m.addItem(.separator())
            m.addItem(item(L("타이머 설정…"), nil, #selector(timerSetup)))
        }
        return m
    }

    /// 지금 모드의 조작 (메뉴 막대 · 우클릭)
    private func addModeControls(_ m: NSMenu) {
        let eng = TimerEngine.shared
        switch prefs.mode {
        case .clock:
            break
        case .timer:
            if eng.phase == .finished {
                m.addItem(item(L("알림 끄기"), "e", #selector(lapResetDismiss)))
                m.addItem(item(L("1분 더"), nil, #selector(addMinute)))
            } else {
                m.addItem(item(eng.phase == .running ? L("일시 정지") : (eng.phase == .paused ? L("계속") : L("시작")), "g", #selector(startPause)))
                let reset = item(L("초기화"), "e", #selector(lapResetDismiss))
                reset.isEnabled = eng.phase != .idle
                m.addItem(reset)
                if eng.phase != .idle { m.addItem(item(L("1분 더"), nil, #selector(addMinute))) }
            }
            m.addItem(item(L("타이머 설정…"), nil, #selector(timerSetup)))
            m.addItem(submenu(L("프리셋"), prefs.presets.map { (TimeFormat.spoken($0), String($0), false) }, #selector(startPreset(_:))))
            m.addItem(.separator())
        case .stopwatch:
            m.addItem(item(eng.swRunning ? L("일시 정지") : (eng.stopwatchActive ? L("계속") : L("시작")), "g", #selector(startPause)))
            let lr = item(eng.swRunning ? "LAP" : L("초기화"), "e", #selector(lapResetDismiss))
            lr.isEnabled = eng.stopwatchActive
            m.addItem(lr)
            let copy = item(L("모든 LAP 복사"), nil, #selector(copyLaps))
            copy.isEnabled = !eng.laps.isEmpty
            m.addItem(copy)
            m.addItem(toggle(L("LAP 목록 표시"), prefs.lapsVisible, nil, #selector(tLaps)))
            m.addItem(.separator())
        }
        if prefs.mode != .clock { return }
        // 시계 모드에서도 돌아가는 타이머는 바로 멈추거나 끌 수 있게
        if eng.timerActive {
            m.addItem(item(L("타이머") + " — " + (eng.phase == .finished ? L("알림 끄기") : L("초기화")), nil, #selector(resetTimer)))
            m.addItem(.separator())
        }
    }

    @objc func setMode(_ s: NSMenuItem) { if let v = s.representedObject as? String, let x = Mode(rawValue: v) { prefs.mode = x } }
    @objc func cycleMode() { prefs.mode = prefs.mode.next; showClockIfHidden() }
    @objc func startPause() {
        let eng = TimerEngine.shared
        switch prefs.mode {
        case .clock:
            if eng.timerActive { eng.startPause() } else if eng.stopwatchActive { eng.swStartPause() }
        case .timer: eng.startPause()
        case .stopwatch: eng.swStartPause()
        }
    }
    @objc func lapResetDismiss() {
        let eng = TimerEngine.shared
        if eng.phase == .finished { eng.dismiss(); return }   // 끝난 알림은 어느 모드에서든 먼저 끔
        switch prefs.mode {
        case .clock: break
        case .timer: eng.reset()
        case .stopwatch: eng.swLapReset()
        }
    }
    @objc func resetTimer() { TimerEngine.shared.reset() }
    @objc func addMinute() { TimerEngine.shared.addMinute() }
    @objc func timerSetup() { clock.showTimerSetup() }
    @objc func startPreset(_ s: NSMenuItem) {
        if let v = s.representedObject as? String, let x = Double(v) { prefs.mode = .timer; TimerEngine.shared.setDuration(x, start: true) }
    }
    @objc func copyLaps() {
        let frac = prefs.stopwatchCentis ? 2 : 0
        let lines = TimerEngine.shared.lapSplits.reversed().map { "LAP \($0.n)\t\(TimeFormat.text($0.split, frac: frac))\t\(TimeFormat.text($0.total, frac: frac))" }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(lines.joined(separator: "\n"), forType: .string)
    }
    @objc func tLaps() { prefs.lapsVisible.toggle() }

    func showClock() {
        minimized = false
        prefs.clockVisible = true
        clock.unstash()
        clock.apply(); updateStatusItem()
    }
    private func showClockIfHidden() {
        if !prefs.clockVisible || minimized || clock.stash != nil { showClock() }
    }

    private var soundTimer: Timer?

    private func setupTimerAlerts() {
        let eng = TimerEngine.shared
        Notifier.shared.onAction = { [weak self] id in
            switch id {
            case "more": TimerEngine.shared.addMinute()
            case "stop": TimerEngine.shared.dismiss()
            default: self?.showClockIfHidden()
            }
        }
        eng.finished.sink { [weak self] in self?.timerFinished() }.store(in: &bag)
        eng.preAlerted.sink { [weak self] s in self?.preAlert(s) }.store(in: &bag)
        eng.dismissed.sink { [weak self] in self?.stopAlarm() }.store(in: &bag)
        eng.objectWillChange.sink { [weak self] in DispatchQueue.main.async { self?.updateStatusItem() } }.store(in: &bag)
        if eng.timerActive || eng.swRunning { updateStatusItem() }
    }

    private func timerFinished() {
        let sound = prefs.timerSound
        sound.play(volume: prefs.timerVolume)
        soundTimer?.invalidate()
        if prefs.soundRepeat && sound != .none {
            let start = Date()
            soundTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] t in
                if Date().timeIntervalSince(start) > 60 || TimerEngine.shared.phase != .finished { t.invalidate(); self?.soundTimer = nil; return }
                sound.play(volume: Prefs.shared.timerVolume)
            }
        }
        Notifier.shared.post(id: "done", title: L("타이머 끝"),
                             body: TimeFormat.spoken(Int(TimerEngine.shared.duration.rounded())) + " " + L("타이머가 끝났습니다."),
                             category: "done")
        // 끝났다는 걸 볼 수 있게, 시계를 숨겨 두었으면 보이고 타이머 모드로
        if prefs.mode == .stopwatch { } else { prefs.mode = .timer }
        if !isFullscreen { showClockIfHidden() }
    }

    private func preAlert(_ seconds: Int) {
        prefs.timerSound.playTick(volume: prefs.timerVolume)
        let text = seconds % 60 == 0 ? String(format: L("%d분 남았습니다."), seconds / 60) : String(format: L("%d초 남았습니다."), seconds)
        Notifier.shared.post(id: "pre", title: L("타이머"), body: text, category: "pre")
    }

    private func stopAlarm() {
        soundTimer?.invalidate(); soundTimer = nil
        Notifier.shared.clear()
    }

    // MARK: 온보딩

    func showOnboarding() {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 540), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.isReleasedWhenClosed = false
        w.contentView = NSHostingView(rootView: OnboardingView(prefs: prefs, done: { [weak self, weak w] in
            self?.prefs.onboarded = true
            w?.close()
        }))
        w.center()
        onboarding = w
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }

    // MARK: 로그인 시 실행

    static var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                NSLog("Tock: 로그인 항목 변경 실패: \(error.localizedDescription)")
            }
        }
    }
}

// MARK: - 메뉴 머리말 (현재 시각)

struct MenuHeaderView: View {
    @ObservedObject var prefs: Prefs
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { tl in
            let t = ClockTime(date: tl.date, prefs: prefs, reduceMotion: true)
            let f: DateFormatter = {
                let f = DateFormatter(); f.locale = prefs.uiLang.locale; f.calendar = Calendar(identifier: .gregorian); f.timeZone = prefs.timeZone
                f.setLocalizedDateFormatFromTemplate("yMMMMdEEEE"); return f
            }()
            VStack(alignment: .leading, spacing: 6) {
                Canvas { ctx, _ in
                    var x: CGFloat = 0
                    if let a = t.ampm {
                        let (p, w) = TextPath.make(a, font: Fonts.pretendard(11, weight: .semibold))
                        ctx.fill(Path(p).offsetBy(dx: 0, dy: 26), with: .color(.secondary))
                        x += w + 6
                    }
                    let hm = t.hourText + ":" + t.minuteText
                    let (lit, ghost) = Seg.paths(hm, x: x, y: 2, h: 26)
                    ctx.fill(ghost, with: .color(.primary.opacity(0.06)))
                    ctx.fill(lit, with: .color(.primary))
                    if prefs.seconds {
                        let (sl, sg) = Seg.paths(t.secondText, x: x + Seg.width(hm, h: 26) + 6, y: 15, h: 13)
                        ctx.fill(sg, with: .color(.secondary.opacity(0.1)))
                        ctx.fill(sl, with: .color(.secondary))
                    }
                }
                .frame(height: 30)
                Text(f.string(from: tl.date)).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14).padding(.top, 8)
            .frame(width: 280, height: 74, alignment: .topLeading)
        }
    }
}
