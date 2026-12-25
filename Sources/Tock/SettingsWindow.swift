import AppKit
import SwiftUI
import Combine

// MARK: - 설정 창 (macOS 설정 스타일: 툴바 탭)

final class SettingsWindowController: NSWindowController {
    private let tabs = NSTabViewController()
    private var titles: [() -> String] = []
    private var langWatch: AnyCancellable?

    init(prefs: Prefs, app: AppController) {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 520),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        super.init(window: window)
        tabs.tabStyle = .toolbar
        tabs.canPropagateSelectedChildViewControllerTitle = true
        add(GeneralSettings(prefs: prefs), { L("일반") }, F7.tabImage("gear_alt"))
        add(RegionSettings(prefs: prefs), { L("언어 및 지역") }, F7.tabImage("globe"))
        add(AppearanceSettings(prefs: prefs), { L("외관") }, F7.tabImage("paintbrush"))
        add(TimerSettings(prefs: prefs), { L("타이머") }, F7.tabImage("timer"))
        add(AgendaSettings(prefs: prefs), { L("일정") }, F7.tabImage("calendar"))
        add(ShortcutSettings(prefs: prefs), { L("단축키") }, F7.tabImage("keyboard"))
        add(AboutView(prefs: prefs), { L("정보") }, F7.tabImage("info_circle"))
        langWatch = prefs.$appLang.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in self?.relabel() }
        window.contentViewController = tabs
        window.center()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func add<V: View>(_ view: V, _ label: @escaping () -> String, _ icon: NSImage?) {
        let vc = NSHostingController(rootView: FitHeight(maxHeight: (NSScreen.main?.visibleFrame.height ?? 900) - 90) { view.frame(width: 560) })
        vc.sizingOptions = .preferredContentSize
        vc.title = label()
        let item = NSTabViewItem(viewController: vc)
        item.label = label()
        item.image = icon
        titles.append(label)
        tabs.addTabViewItem(item)
    }

    /// 앱 언어가 바뀌면 탭 이름과 창 제목도 바꿈
    private func relabel() {
        for (item, title) in zip(tabs.tabViewItems, titles) {
            item.label = title()
            item.viewController?.title = title()
        }
        window?.title = titles[tabs.selectedTabViewItemIndex]()
    }

    func show(tab: Int) {
        tabs.selectedTabViewItemIndex = tab
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

/// 내용만큼의 높이. 화면보다 길면 maxHeight 에서 멈추고 스크롤 (90 = 제목과 탭 막대)
struct FitHeight<V: View>: View {
    let maxHeight: CGFloat
    @ViewBuilder let content: V
    var body: some View {
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }
        }
        .frame(maxHeight: maxHeight)
    }
}

// MARK: - 일반

struct GeneralSettings: View {
    @ObservedObject var prefs: Prefs
    @State private var login = AppController.launchAtLogin

    private var use24h: Binding<Bool> {
        Binding(get: { prefs.hourMode == .h24 }, set: { prefs.hourMode = $0 ? .h24 : .h12 })
    }

    var body: some View {
        Form {
            Section {
                Toggle(L("로그인 시 열기"), isOn: $login)
                    .onChange(of: login) { _, v in AppController.launchAtLogin = v; login = AppController.launchAtLogin }
                Toggle(L("메뉴 막대에 표시"), isOn: $prefs.showMenuBarIcon)
            } footer: {
                SettingsFooter(L("메뉴 막대 아이콘을 끄면 ⌥⌘T로 시계를 켜고, 앱을 다시 열어 설정에 들어갈 수 있습니다."))
            }

            Section(L("시간")) {
                Toggle(L("24시간제"), isOn: use24h)
                let local = ClockTime.ampmLabels(.local, lang: prefs.uiLang)
                if prefs.hourMode == .h12, local.map({ $0.uppercased() }) != ["AM", "PM"] {
                    Picker(L("오전/오후 표기"), selection: $prefs.ampmStyle) {
                        Text(verbatim: "AM / PM").tag(AmPmStyle.en)
                        Text(verbatim: local.joined(separator: " / ")).tag(AmPmStyle.local)
                    }
                }
                Toggle(L("초 표시"), isOn: $prefs.seconds)
                if prefs.seconds {
                    Toggle(L("밀리초 표시"), isOn: $prefs.millis)
                }
                Toggle(L("콜론 깜빡임"), isOn: $prefs.blinkColon)
                Toggle(L("하루 진행률"), isOn: $prefs.progress)
            }

            Section {
                Toggle(L("모든 데스크탑에 표시"), isOn: $prefs.allSpaces)
                Toggle(L("화면 공유 및 녹화에서 가리기"), isOn: $prefs.hideInScreenShare)
            } header: {
                Text(L("표시"))
            } footer: {
                SettingsFooter(L("화면 공유·녹화·스크린샷에 시계가 나오지 않습니다."))
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - 언어 및 지역

struct RegionSettings: View {
    @ObservedObject var prefs: Prefs

    var body: some View {
        Form {
            Section {
                Picker(L("앱 언어"), selection: $prefs.appLang) {
                    Text(L("시스템 설정 따름")).tag("system")
                    Divider()
                    ForEach(AppLang.allCases) { Text(verbatim: $0.nativeName).tag($0.rawValue) }
                }
            }
            Section {
                Picker(L("시간대"), selection: $prefs.timeZoneID) {
                    Text(L("시스템 설정 따름")).tag("")
                    Divider()
                    ForEach(WorldZone.sorted) { Text(verbatim: $0.label(prefs.uiLang)).tag($0.id) }
                }
                LabeledContent(L("미리보기")) {
                    PreviewClock(prefs: prefs).frame(width: 260, height: 90)
                }
            } footer: {
                SettingsFooter(L("다른 시간대를 고르면 시계 아래에 도시 코드가 함께 표시됩니다."))
            }
            Section {
                Toggle(L("날짜 표시"), isOn: $prefs.showDate)
                if prefs.showDate {
                    Picker(L("형식"), selection: $prefs.dateStyle) {
                        ForEach(DateStyle.allCases) { st in
                            Text(st.label).tag(st)
                        }
                    }
                    Picker(L("언어"), selection: $prefs.dateLang) {
                        Text(L("앱 언어와 같게")).tag("app")
                        Divider()
                        ForEach(AppLang.allCases) { Text(verbatim: $0.nativeName).tag($0.rawValue) }
                    }
                    Toggle(L("요일 표시"), isOn: $prefs.showWeekday)
                    LabeledContent(L("미리보기")) {
                        DatePreview(prefs: prefs, style: prefs.dateStyle)
                    }
                }
            } header: {
                Text(L("날짜"))
            } footer: {
                if prefs.showDate {
                    SettingsFooter(L("디지털 숫자 스타일에서는 영문과 숫자를 세그먼트로, 그 밖의 글자는 일반 서체로 같은 높이에 맞춰 표시합니다."))
                }
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// 섹션 아래 설명 (시스템 설정처럼 작은 회색 글씨)
struct SettingsFooter: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 값 라벨이 붙은 슬라이더 행
struct SliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double? = nil
    let minLabel: String
    let maxLabel: String
    var valueText: String? = nil
    /// 손을 뗐을 때
    var onCommit: () -> Void = {}

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 8) {
                // step 을 주면 눈금이 생기므로, 값 반올림으로 단계를 맞춤
                Slider(value: Binding(get: { value }, set: { v in
                    value = step.map { (v / $0).rounded() * $0 } ?? v
                }), in: range) { EmptyView() }
                    minimumValueLabel: { Text(minLabel) } maximumValueLabel: { Text(maxLabel) }
                    onEditingChanged: { if !$0 { onCommit() } }
                .font(.caption).foregroundStyle(.secondary)
                .frame(width: 230)
                Text(valueText ?? "").monospacedDigit().foregroundStyle(.secondary).frame(width: 46, alignment: .trailing)
            }
        }
    }
}

/// 날짜 형식 미리보기: 실제 시계와 같은 글꼴·테마 색으로
struct DatePreview: View {
    @ObservedObject var prefs: Prefs
    let style: DateStyle
    var body: some View {
        let th = prefs.theme.theme
        let digital = prefs.face == .digital
        let text = ClockTime.formatDate(Date(), style: style, lang: prefs.dateAppLang, weekday: prefs.showWeekday, digital: digital)
        let h: CGFloat = 13
        let over: CGFloat = digital ? max(0, Seg14.overhang(text, h: h) - 3) : 0   // 위로 솟는 부호가 잘리지 않게
        let w: CGFloat = digital ? Seg14.width(text, h: h) : TextPath.make(text, font: Fonts.pretendard(15, weight: .medium)).1
        Canvas { ctx, size in
            ctx.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 6), with: .color(th.bg))
            let c = th.glow ? th.fg : th.date
            if digital {
                let (lit, ghost, txt) = Seg14.paths(text, x: 10, y: (size.height - h + over) / 2, h: h)
                ctx.fill(ghost, with: .color(c.opacity(th.ghost * 0.8)))
                ctx.fill(lit, with: .color(c))
                ctx.fill(txt, with: .color(c))
            } else {
                let (p, _) = TextPath.make(text, font: Fonts.pretendard(15, weight: .medium))
                ctx.fill(Path(p).offsetBy(dx: 10, dy: size.height / 2 + 5.5), with: .color(c))
            }
        }
        .frame(width: ceil(w) + 20, height: ceil(28 + over))
    }
}

// MARK: - 외관

struct AppearanceSettings: View {
    @ObservedObject var prefs: Prefs

    private var isDefault: Bool {
        prefs.glowStrength == 1 && prefs.ghostScale == Prefs.defaultGhostScale && abs(prefs.letterSpacing - Prefs.defaultLetterSpacing) < 0.005 && abs(prefs.opacity - 0.94) < 0.005
    }

    var body: some View {
        Form {
            Section {
                PreviewClock(prefs: prefs)
                    .frame(maxWidth: .infinity)
                    .frame(height: 150)
                    .background(
                        LinearGradient(colors: [Color(hex: 0x2B3A55), Color(hex: 0x4A5D7E)], startPoint: .top, endPoint: .bottom)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    )
                    .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
            }

            Section(L("테마")) {
                HStack(spacing: 10) {
                    ForEach(ThemeID.allCases) { id in
                        ThemeCard(id: id, face: prefs.face, selected: prefs.theme == id)
                            .onTapGesture { prefs.theme = id }
                    }
                }
                Picker(L("숫자 스타일"), selection: $prefs.face) {
                    ForEach(Face.allCases) { Text($0.label).tag($0) }
                }
            }

            Section {
                SliderRow(title: L("크기"), value: $prefs.fontSize, range: Prefs.fontSizeRange.lowerBound...200,
                          minLabel: L("작게"), maxLabel: L("크게"), valueText: "\(Int(prefs.fontSize))pt")
                SliderRow(title: L("불투명도"), value: $prefs.opacity, range: 0.2...1,
                          minLabel: L("투명"), maxLabel: L("불투명"), valueText: "\(Int((prefs.opacity * 100).rounded()))%")
                Toggle(L("화면 가장자리에 붙이기"), isOn: $prefs.snap)
                Toggle(L("화면 옆으로 던지면 숨기기"), isOn: $prefs.flickHide)
            } header: {
                Text(L("크기 및 위치"))
            } footer: {
                SettingsFooter(L("시계의 모서리나 가장자리를 드래그해도 크기를 바꿀 수 있습니다."))
            }

            Section {
                SliderRow(title: L("네온"), value: $prefs.glowStrength, range: Prefs.glowStrengthRange, step: 0.1,
                          minLabel: L("끔"), maxLabel: L("강하게"), valueText: "\(Int((prefs.glowStrength * 100).rounded()))%")
                SliderRow(title: L("꺼진 세그먼트"), value: $prefs.ghostScale, range: Prefs.ghostScaleRange, step: 0.1,
                          minLabel: L("숨김"), maxLabel: L("진하게"), valueText: "\(Int((prefs.ghostScale * 100).rounded()))%")
                SliderRow(title: L("자간"), value: $prefs.letterSpacing, range: Prefs.letterSpacingRange, step: 0.02,
                          minLabel: L("좁게"), maxLabel: L("넓게"),
                          valueText: abs(prefs.letterSpacing) < 0.005 ? "0" : String(format: "%+d", Int((prefs.letterSpacing * 100).rounded())))
                HStack {
                    Spacer()
                    Button(L("기본값으로 되돌리기")) {
                        prefs.glowStrength = 1; prefs.ghostScale = Prefs.defaultGhostScale; prefs.letterSpacing = Prefs.defaultLetterSpacing; prefs.opacity = 0.94
                    }
                    .disabled(isDefault)
                }
            } header: {
                Text(L("디스플레이 효과"))
            } footer: {
                SettingsFooter(L("네온은 숫자 주변으로 번지는 빛, 꺼진 세그먼트는 숫자 뒤에 희미하게 비치는 8 모양의 진하기입니다."))
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// 실제 시계와 같은 그리기 코드로 만든 미리보기
struct PreviewClock: View {
    @ObservedObject var prefs: Prefs
    var body: some View {
        TimelineView(clockSchedule(prefs)) { tl in
            let time = ClockTime(date: tl.date, prefs: prefs, reduceMotion: TimeSource.reduceMotion)
            var cfg = ClockConfig(prefs)
            let _ = { cfg.fontSize = min(CGFloat(prefs.fontSize), 44) }()
            let layout = ClockLayout(cfg, time: time, active: false)
            ClockCanvas(config: cfg, time: time, layout: layout, backgroundOpacity: prefs.opacity, active: false)
                .shadow(color: .black.opacity(0.3), radius: 8, y: 4)
        }
    }
}

struct ThemeCard: View {
    let id: ThemeID
    let face: Face
    let selected: Bool
    var body: some View {
        let th = id.theme
        VStack(spacing: 6) {
            Canvas { ctx, size in
                let r = CGRect(origin: .zero, size: size)
                ctx.fill(Path(roundedRect: r, cornerRadius: 7), with: .color(th.bg))
                ctx.stroke(Path(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 7), with: .color(.black.opacity(0.1)))
                let h: CGFloat = 18
                if face == .digital {
                    let w = Seg.width("14:27", h: h)
                    let (lit, ghost) = Seg.paths("14:27", x: (size.width - w) / 2, y: (size.height - h) / 2, h: h)
                    ctx.fill(ghost, with: .color(th.fg.opacity(th.ghost)))
                    ctx.fill(lit, with: .color(th.fg))
                } else {
                    let (p, w) = TextPath.make("14:27", font: TextPath.pretendard(capHeight: h))
                    ctx.fill(Path(p).offsetBy(dx: (size.width - w) / 2, dy: (size.height + h) / 2), with: .color(th.fg))
                }
            }
            .frame(height: 38)
            Text(id.rawValue).font(.system(size: 11, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? Color.accentColor : .primary)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.04)))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(selected ? Color.accentColor : Color.primary.opacity(0.08), lineWidth: selected ? 2 : 1))
        .contentShape(Rectangle())
    }
}

// MARK: - 타이머

struct TimerSettings: View {
    @ObservedObject var prefs: Prefs
    @State private var presetText = ""

    private let preChoices = [30, 60, 120, 300, 600, 900]

    private func preLabel(_ s: Int) -> String {
        s % 60 == 0 ? String(format: L("%d분 전"), s / 60) : String(format: L("%d초 전"), s)
    }

    var body: some View {
        Form {
            Section {
                Toggle(L("밀리초 표시"), isOn: $prefs.timerMillis)
                LabeledContent(L("끝나기 전 알림")) {
                    Menu {
                        ForEach(preChoices, id: \.self) { s in
                            Toggle(preLabel(s), isOn: Binding(
                                get: { prefs.preAlerts.contains(s) },
                                set: { on in
                                    var v = prefs.preAlerts.filter { $0 != s }
                                    if on { v.append(s) }
                                    prefs.preAlerts = v.sorted(by: >)
                                }))
                        }
                    } label: {
                        Text(prefs.preAlerts.isEmpty ? L("끔") : prefs.preAlerts.sorted().map(preLabel).joined(separator: " · "))
                    }
                    .fixedSize()
                }
                Picker(L("끝날 때 소리"), selection: $prefs.timerSound) {
                    ForEach(TimerSound.allCases) { Text($0.label).tag($0) }
                }
                .onChange(of: prefs.timerSound) { _, v in v.play(volume: prefs.timerVolume) }
                SliderRow(title: L("소리 크기"), value: $prefs.timerVolume, range: 0...1, step: 0.05,
                          minLabel: "0", maxLabel: "100", valueText: "\(Int((prefs.timerVolume * 100).rounded()))%",
                          onCommit: { prefs.timerSound.play(volume: prefs.timerVolume) })
                    .disabled(!prefs.timerSound.hasVolume)
                Toggle(L("소리 반복 (최대 1분)"), isOn: $prefs.soundRepeat)
                Toggle(L("알림 센터에 알림"), isOn: $prefs.timerNotify)
                Toggle(L("끝나면 시계 깜빡임"), isOn: $prefs.timerFlash)
                Toggle(L("끝난 뒤 초과 시간 표시"), isOn: $prefs.timerOvertime)
            } header: {
                Text(L("타이머"))
            } footer: {
                SettingsFooter(L("타이머 시간보다 긴 미리 알림은 건너뜁니다. 끝난 알림은 시계 클릭이나 ⌥⌘E로 끕니다."))
            }

            Section {
                FlowChips(values: prefs.presets) { v in prefs.presets.removeAll { $0 == v } }
                HStack {
                    TextField("", text: $presetText, prompt: Text(L("예: 5, 1:30, 1h30, 2d3h")))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(addPreset)
                    Button(L("추가"), action: addPreset).disabled(TimeFormat.parse(presetText) == nil)
                }
            } header: {
                Text(L("프리셋"))
            } footer: {
                SettingsFooter(L("최대 99일 23:59:59까지. 숫자만 쓰면 분, 1:30은 1분 30초입니다."))
            }

            Section(L("스톱워치")) {
                Toggle(L("1/100초 표시"), isOn: $prefs.stopwatchCentis)
                Toggle(L("LAP 목록 표시"), isOn: $prefs.lapsVisible)
            }

            Section(L("메뉴 막대")) {
                Toggle(L("메뉴 막대에 남은 시간 표시"), isOn: $prefs.menuBarRemaining)
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func addPreset() {
        guard let v = TimeFormat.parse(presetText) else { return }
        let s = Int(v.rounded())
        if !prefs.presets.contains(s) { prefs.presets = (prefs.presets + [s]).sorted() }
        presetText = ""
    }
}

/// 프리셋 칩 (×로 지움)
struct FlowChips: View {
    let values: [Int]
    var remove: (Int) -> Void
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), alignment: .leading, spacing: 6) {
            ForEach(values, id: \.self) { v in
                HStack(spacing: 4) {
                    Text(TimeFormat.spoken(v)).font(.system(size: 12, weight: .medium)).lineLimit(1)
                    Spacer(minLength: 0)
                    Button { remove(v) } label: { F7Icon(name: "xmark", size: 8) }
                        .buttonStyle(.plain).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.07)))
            }
        }
    }
}

// MARK: - 단축키

struct ShortcutSettings: View {
    @ObservedObject var prefs: Prefs
    private var rows: [(String, [String])] { [
        (L("시계 표시 / 숨기기"), ["⌥", "⌘", "T"]),
        (L("초 표시 켜기/끄기"), ["⌥", "⌘", "S"]),
        (L("위치 고정 (클릭 통과)"), ["⌥", "⌘", "L"]),
        (L("하루 진행률 켜기/끄기"), ["⌥", "⌘", "P"]),
        (L("전체화면 시계"), ["⌥", "⌘", "F"]),
        (L("모드 바꾸기 (시계 · 타이머 · 스톱워치)"), ["⌥", "⌘", "M"]),
        (L("시작 / 일시정지"), ["⌥", "⌘", "G"]),
        (L("LAP · 초기화 · 알림 끄기"), ["⌥", "⌘", "E"]),
    ] }
    var body: some View {
        Form {
            Section(L("전역 단축키")) {
                ForEach(rows, id: \.0) { row in
                    LabeledContent(row.0) {
                        HStack(spacing: 4) {
                            ForEach(row.1, id: \.self) { k in
                                Text(k).font(.system(size: 12, weight: .semibold))
                                    .frame(minWidth: 22, minHeight: 20)
                                    .background(RoundedRectangle(cornerRadius: 5).fill(Color(nsColor: .controlBackgroundColor)))
                                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.primary.opacity(0.2)))
                            }
                        }
                    }
                }
            }
            Section(L("시계 위 마우스 조작")) {
                LabeledContent(L("클릭"), value: L("창 버튼 표시"))
                LabeledContent(L("더블클릭"), value: L("초 표시 켜기/끄기") + " · " + L("타이머·스톱워치: 시작/일시정지"))
                LabeledContent(L("가장자리·모서리 드래그"), value: L("크기 조절"))
                LabeledContent(L("스크롤"), value: L("크기") + " ±10%")
                LabeledContent(L("초록 버튼"), value: L("전체화면 시계"))
                LabeledContent("⌥ + " + L("스크롤"), value: L("불투명도") + " ±10%")
                LabeledContent(L("드래그"), value: L("이동 (가장자리에 붙음)"))
                LabeledContent("⌘ + " + L("드래그"), value: L("스냅 없이 이동"))
                if prefs.flickHide { LabeledContent(L("화면 옆으로 던지기"), value: L("시계 숨기기")) }
                LabeledContent("⌘+ · ⌘− · ⌘0", value: L("일정 글자 크기"))
                LabeledContent(L("우클릭"), value: L("빠른 설정 메뉴"))
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - 정보

struct AboutView: View {
    @ObservedObject var prefs: Prefs
    var body: some View {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
        VStack(spacing: 10) {
            if let icon = NSApp.applicationIconImage {
                Image(nsImage: icon).resizable().frame(width: 72, height: 72)
            }
            Text("Tock").font(.system(size: 22, weight: .bold))
            Text(L("버전") + " \(v)").foregroundStyle(.secondary)
            Text(L("항상 위에 떠 있는 디지털 시계")).font(.system(size: 13))
            Divider().padding(.vertical, 6)
            VStack(spacing: 4) {
                Text(L("아이콘") + ": Framework7 Icons — MIT License")
                Text(L("서체") + ": Pretendard — SIL Open Font License 1.1")
            }
            .font(.system(size: 11)).foregroundStyle(.secondary)
            Button(L("Tock 종료")) { NSApp.terminate(nil) }.padding(.top, 8)
        }
        .padding(28)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - 온보딩

struct OnboardingView: View {
    @ObservedObject var prefs: Prefs
    var done: () -> Void
    @State private var login = AppController.launchAtLogin

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                LinearGradient(colors: [Color(hex: 0x2B3A55), Color(hex: 0x4A5D7E)], startPoint: .top, endPoint: .bottom)
                PreviewClock(prefs: prefs)
            }
            .frame(height: 200)
            VStack(spacing: 6) {
                Text(L("Tock이 준비됐어요")).font(.system(size: 22, weight: .bold))
                Text(L("시계는 항상 모든 창 위에 떠 있어요.")).foregroundStyle(.secondary)
            }
            .padding(.top, 24)
            VStack(alignment: .leading, spacing: 14) {
                tip(1, L("드래그해서 원하는 곳에 두세요"), L("화면 가장자리에 가까우면 자동으로 붙어요"))
                tip(2, L("더블클릭하면 초가 켜지고 꺼져요"), L("단축키") + " ⌥⌘S")
                tip(3, L("메뉴 막대의 시계 아이콘에서 모든 설정"), L("우클릭 메뉴로도 바로 바꿀 수 있어요"))
            }
            .padding(.horizontal, 32).padding(.top, 22)
            Spacer()
            HStack {
                Toggle(L("로그인 시 열기"), isOn: $login)
                    .toggleStyle(.checkbox)
                    .onChange(of: login) { _, v in AppController.launchAtLogin = v }
                Spacer()
                Button(L("시작하기"), action: done).keyboardShortcut(.defaultAction).controlSize(.large)
            }
            .padding(.horizontal, 32).padding(.bottom, 24)
        }
        .frame(width: 460, height: 540)
    }

    private func tip(_ n: Int, _ a: String, _ b: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Text("\(n)").font(.system(size: 14, weight: .bold)).foregroundStyle(Color.accentColor)
                .frame(width: 32, height: 32)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.accentColor.opacity(0.12)))
            VStack(alignment: .leading, spacing: 2) {
                Text(a).font(.system(size: 14, weight: .semibold))
                Text(b).font(.system(size: 12)).foregroundStyle(.secondary)
            }
        }
    }
}
