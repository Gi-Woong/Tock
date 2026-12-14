import AppKit
import SwiftUI

// MARK: - 설정 창 (macOS 설정 스타일: 툴바 탭)

final class SettingsWindowController: NSWindowController {
    private let tabs = NSTabViewController()

    init(prefs: Prefs, app: AppController) {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 520),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        super.init(window: window)
        tabs.tabStyle = .toolbar
        tabs.canPropagateSelectedChildViewControllerTitle = true
        add(GeneralSettings(prefs: prefs), "일반", "gear_alt")
        add(AppearanceSettings(prefs: prefs), "외관", "paintbrush")
        add(ShortcutSettings(), "단축키", "keyboard")
        add(AboutView(), "정보", "info_circle")
        window.contentViewController = tabs
        window.center()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func add<V: View>(_ view: V, _ label: String, _ icon: String) {
        let vc = NSHostingController(rootView: view.frame(width: 560))
        vc.sizingOptions = .preferredContentSize
        vc.title = label
        let item = NSTabViewItem(viewController: vc)
        item.label = label
        item.image = F7.image(icon, size: 20)
        tabs.addTabViewItem(item)
    }

    func show(tab: Int) {
        tabs.selectedTabViewItemIndex = tab
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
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
                Toggle("로그인 시 열기", isOn: $login)
                    .onChange(of: login) { _, v in AppController.launchAtLogin = v; login = AppController.launchAtLogin }
                Toggle("메뉴 막대에 표시", isOn: $prefs.showMenuBarIcon)
            } footer: {
                SettingsFooter("메뉴 막대 아이콘을 끄면 ⌥⌘T로 시계를 켜고, 앱을 다시 열어 설정에 들어갈 수 있습니다.")
            }

            Section("시간") {
                Toggle("24시간제", isOn: use24h)
                if prefs.hourMode == .h12 {
                    Picker("오전/오후 표기", selection: $prefs.ampmStyle) {
                        Text("AM / PM").tag(AmPmStyle.en)
                        Text("오전 / 오후").tag(AmPmStyle.ko)
                    }
                }
                Toggle("초 표시", isOn: $prefs.seconds)
                if prefs.seconds {
                    Toggle("밀리초 표시", isOn: $prefs.millis)
                }
                Toggle("콜론 깜빡임", isOn: $prefs.blinkColon)
                Toggle("하루 진행률", isOn: $prefs.progress)
            }

            Section {
                Toggle("날짜 표시", isOn: $prefs.showDate)
                if prefs.showDate {
                    Picker("형식", selection: $prefs.dateStyle) {
                        ForEach(DateStyle.allCases) { st in
                            Text(st.label).tag(st)
                        }
                    }
                    Picker("언어", selection: $prefs.dateLang) {
                        Text("English").tag(DateLang.en)
                        Text("한국어").tag(DateLang.ko)
                    }
                    Toggle("요일 표시", isOn: $prefs.showWeekday)
                    LabeledContent("미리보기") {
                        DatePreview(prefs: prefs, style: prefs.dateStyle)
                    }
                }
            } header: {
                Text("날짜")
            } footer: {
                if prefs.showDate {
                    SettingsFooter("디지털 숫자 스타일에서는 영문과 숫자를 세그먼트로, 한글은 Pretendard로 표시합니다.")
                }
            }

            Section {
                Toggle("모든 데스크탑에 표시", isOn: $prefs.allSpaces)
                Toggle("화면 공유 및 녹화에서 가리기", isOn: $prefs.hideInScreenShare)
            } header: {
                Text("표시")
            } footer: {
                SettingsFooter("화면 공유·녹화·스크린샷에 시계가 나오지 않습니다.")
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

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 8) {
                // step 을 주면 눈금이 생기므로, 값 반올림으로 단계를 맞춤
                Slider(value: Binding(get: { value }, set: { v in
                    value = step.map { (v / $0).rounded() * $0 } ?? v
                }), in: range) { EmptyView() }
                    minimumValueLabel: { Text(minLabel) } maximumValueLabel: { Text(maxLabel) }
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
        let text = ClockTime.formatDate(Date(), style: style, lang: prefs.dateLang, weekday: prefs.showWeekday, digital: digital)
        let h: CGFloat = 13
        let w: CGFloat = digital ? Seg14.width(text, h: h) : TextPath.make(text, font: Fonts.pretendard(15, weight: .medium)).1
        Canvas { ctx, size in
            ctx.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 6), with: .color(th.bg))
            let c = th.glow ? th.fg : th.date
            if digital {
                let (lit, ghost, txt) = Seg14.paths(text, x: 10, y: (size.height - h) / 2, h: h)
                ctx.fill(ghost, with: .color(c.opacity(th.ghost * 0.8)))
                ctx.fill(lit, with: .color(c))
                ctx.fill(txt, with: .color(c))
            } else {
                let (p, _) = TextPath.make(text, font: Fonts.pretendard(15, weight: .medium))
                ctx.fill(Path(p).offsetBy(dx: 10, dy: size.height / 2 + 5.5), with: .color(c))
            }
        }
        .frame(width: ceil(w) + 20, height: 28)
    }
}

// MARK: - 외관

struct AppearanceSettings: View {
    @ObservedObject var prefs: Prefs

    private var isDefault: Bool {
        prefs.glowStrength == 1 && prefs.ghostScale == 1 && prefs.letterSpacing == 0 && abs(prefs.opacity - 0.94) < 0.005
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

            Section("테마") {
                HStack(spacing: 10) {
                    ForEach(ThemeID.allCases) { id in
                        ThemeCard(id: id, face: prefs.face, selected: prefs.theme == id)
                            .onTapGesture { prefs.theme = id }
                    }
                }
                Picker("숫자 스타일", selection: $prefs.face) {
                    ForEach(Face.allCases) { Text($0.label).tag($0) }
                }
            }

            Section {
                SliderRow(title: "크기", value: $prefs.fontSize, range: Prefs.fontSizeRange.lowerBound...200,
                          minLabel: "작게", maxLabel: "크게", valueText: "\(Int(prefs.fontSize))pt")
                SliderRow(title: "불투명도", value: $prefs.opacity, range: 0.2...1,
                          minLabel: "투명", maxLabel: "불투명", valueText: "\(Int((prefs.opacity * 100).rounded()))%")
                Toggle("화면 가장자리에 붙이기", isOn: $prefs.snap)
            } header: {
                Text("크기 및 위치")
            } footer: {
                SettingsFooter("시계의 모서리나 가장자리를 드래그해도 크기를 바꿀 수 있습니다.")
            }

            Section {
                SliderRow(title: "네온", value: $prefs.glowStrength, range: Prefs.glowStrengthRange, step: 0.1,
                          minLabel: "끔", maxLabel: "강하게", valueText: "\(Int((prefs.glowStrength * 100).rounded()))%")
                SliderRow(title: "꺼진 세그먼트", value: $prefs.ghostScale, range: Prefs.ghostScaleRange, step: 0.1,
                          minLabel: "숨김", maxLabel: "진하게", valueText: "\(Int((prefs.ghostScale * 100).rounded()))%")
                SliderRow(title: "자간", value: $prefs.letterSpacing, range: Prefs.letterSpacingRange, step: 0.02,
                          minLabel: "좁게", maxLabel: "넓게",
                          valueText: prefs.letterSpacing == 0 ? "0" : String(format: "%+d", Int((prefs.letterSpacing * 100).rounded())))
                HStack {
                    Spacer()
                    Button("기본값으로 되돌리기") {
                        prefs.glowStrength = 1; prefs.ghostScale = 1; prefs.letterSpacing = 0; prefs.opacity = 0.94
                    }
                    .disabled(isDefault)
                }
            } header: {
                Text("디스플레이 효과")
            } footer: {
                SettingsFooter("네온은 숫자 주변으로 번지는 빛, 꺼진 세그먼트는 숫자 뒤에 희미하게 비치는 8 모양의 진하기입니다.")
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

// MARK: - 단축키

struct ShortcutSettings: View {
    private let rows: [(String, [String])] = [
        ("시계 표시 / 숨기기", ["⌥", "⌘", "T"]),
        ("초 단위 표시 토글", ["⌥", "⌘", "S"]),
        ("위치 고정 (클릭 통과) 토글", ["⌥", "⌘", "L"]),
        ("하루 진행률 토글", ["⌥", "⌘", "P"]),
        ("전체화면 시계", ["⌥", "⌘", "F"]),
    ]
    var body: some View {
        Form {
            Section("전역 단축키") {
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
            Section("시계 위 마우스 조작") {
                LabeledContent("클릭", value: "신호등 버튼 표시")
                LabeledContent("더블클릭", value: "초 표시 토글")
                LabeledContent("가장자리·모서리 드래그", value: "크기 조절 (16–160pt)")
                LabeledContent("스크롤", value: "크기 ±10%")
                LabeledContent("초록 버튼", value: "전체화면 시계 (Esc로 복귀)")
                LabeledContent("⌥ + 스크롤", value: "불투명도 ±10%")
                LabeledContent("드래그 / ⌘ + 드래그", value: "이동(모서리 스냅) / 스냅 없이 이동")
                LabeledContent("우클릭", value: "빠른 설정 메뉴")
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - 정보

struct AboutView: View {
    var body: some View {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
        VStack(spacing: 10) {
            if let icon = NSApp.applicationIconImage {
                Image(nsImage: icon).resizable().frame(width: 72, height: 72)
            }
            Text("Tock").font(.system(size: 22, weight: .bold))
            Text("버전 \(v)").foregroundStyle(.secondary)
            Text("항상 위에 떠 있는 디지털 시계").font(.system(size: 13))
            Divider().padding(.vertical, 6)
            VStack(spacing: 4) {
                Text("아이콘: Framework7 Icons — MIT License")
                Text("서체: Pretendard — SIL Open Font License 1.1")
            }
            .font(.system(size: 11)).foregroundStyle(.secondary)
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
                Text("Tock이 준비됐어요").font(.system(size: 22, weight: .bold))
                Text("시계는 항상 모든 창 위에 떠 있어요.").foregroundStyle(.secondary)
            }
            .padding(.top, 24)
            VStack(alignment: .leading, spacing: 14) {
                tip(1, "드래그해서 원하는 곳에 두세요", "화면 모서리에 가까우면 자동으로 붙어요")
                tip(2, "더블클릭하면 초 단위가 켜지고 꺼져요", "단축키 ⌥⌘S")
                tip(3, "메뉴 막대의 시계 아이콘에서 모든 설정", "우클릭 메뉴로도 바로 바꿀 수 있어요")
            }
            .padding(.horizontal, 32).padding(.top, 22)
            Spacer()
            HStack {
                Toggle("로그인 시 자동 실행", isOn: $login)
                    .toggleStyle(.checkbox)
                    .onChange(of: login) { _, v in AppController.launchAtLogin = v }
                Spacer()
                Button("시작하기", action: done).keyboardShortcut(.defaultAction).controlSize(.large)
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
