import AppKit
import SwiftUI

// MARK: - 랩 목록 (시계 아래 별도 판, 시계와 같은 폭 · 여백)

/// 랩 시간 한 칸. 일 단위는 시계처럼 숫자 + 작은 d + 좁은 틈 (99d 23:59:59.99)
struct LapTime {
    let digital: Bool
    var weight: NSFont.Weight = .semibold

    /// 왼쪽부터 그릴 조각: 글자, 높이, 시작 위치
    private func pieces(_ s: String, h: CGFloat) -> (items: [(text: String, h: CGFloat, x: CGFloat)], width: CGFloat) {
        func w(_ t: String, _ h: CGFloat) -> CGFloat {
            digital ? Seg.width(t, h: h) : TextPath.make(t, font: TextPath.pretendard(capHeight: h, weight: weight)).1
        }
        guard let r = s.range(of: "d ") else { return ([(s, h, 0)], w(s, h)) }
        let day = String(s[..<r.lowerBound]), rest = String(s[r.upperBound...])
        let ux = w(day, h) + h * 0.12, rx = ux + w("d", h * 0.6) + h * 0.36
        return ([(day, h, 0), ("d", h * 0.6, ux), (rest, h, rx)], rx + w(rest, h))
    }

    func width(_ s: String, h: CGFloat) -> CGFloat { pieces(s, h: h).width }

    /// 오른쪽 끝 right, 아래선 base 에 맞춘 경로
    func paths(_ s: String, right: CGFloat, base: CGFloat, h: CGFloat) -> (lit: Path, ghost: Path) {
        let p = pieces(s, h: h)
        var lit = Path(), ghost = Path()
        for i in p.items {
            let x = right - p.width + i.x
            if digital {
                let (l, g) = Seg.paths(i.text, x: x, y: base - i.h, h: i.h)
                lit.addPath(l)
                if i.text != "d" { ghost.addPath(g) }
            } else {
                lit.addPath(Path(TextPath.make(i.text, font: TextPath.pretendard(capHeight: i.h, weight: weight)).0).offsetBy(dx: x, dy: base))
            }
        }
        return (lit, ghost)
    }
}

/// 랩 목록 배치. 폭은 항상 시계와 같고, 열 폭은 목록 전체에서 가장 긴 값으로 재서 스크롤해도 흔들리지 않는다.
/// 자리가 모자라면 차례로 줄임: LAP 12 → L12 → 총 시간(1시간 이상)의 1/100초 → 총 시간의 1/100초 → 숫자 크기.
struct LapsMetrics {
    typealias Lap = (n: Int, split: Double, total: Double)
    struct Row { let label, split, total: String; let best, worst: Bool }

    let h, px, py, d1, d2, pitch, gq, splitRight, footH, width, height: CGFloat
    let rows: Int          // 한 번에 보이는 줄 수. 나머지는 스크롤
    let count: Int
    let maxOffset: CGFloat // 끝까지 스크롤한 거리
    private let word: Bool, frac: Int, totalFrac: Int, lo: Double, hi: Double, mark: Bool

    static let maxRows = 6

    /// laps: 최근이 앞. maxHeight: 시계 위아래로 남은 자리 (넘치면 줄 수를 줄임)
    init(prefs: Prefs, laps: [Lap], clockWidth: CGFloat, maxHeight: CGFloat = .infinity) {
        let digital = prefs.face == .digital
        let fs = ClockConfig.fittedFontSize(prefs)
        let h = digital ? fs * 0.85 : fs * 0.78
        let px = max(h * 0.42, 12), py = max(h * 0.30, 8), lineGap = max(h * 0.30, 7)
        let base1 = max(h * 0.36, 9), base2 = max(h * 0.26, 7)
        let fit = maxHeight.isFinite ? Int((maxHeight - py * 2 - base2 - lineGap) / (base1 + lineGap)) : Self.maxRows
        let rows = min(Self.maxRows, max(1, fit), laps.count)

        let frac = prefs.stopwatchCentis ? 2 : 0
        let splits = laps.map(\.split)
        let lo = splits.min() ?? 0, hi = splits.max() ?? 0
        let mark = laps.count >= 3 && lo < hi      // 모두 같으면 표시하지 않음
        let t1 = LapTime(digital: digital), t2 = LapTime(digital: digital, weight: .medium)
        func labelWidth(_ s: String, _ h: CGFloat) -> CGFloat {
            digital ? Seg14.width(s, h: h) : TextPath.make(s, font: TextPath.pretendard(capHeight: h, weight: .medium)).1
        }

        // 고정폭 숫자라서 번호 · 구간 · 총 시간이 가장 큰 값만 재면 된다
        let maxTotal = laps.first?.total ?? 0, maxN = laps.first?.n ?? 0
        let hour = maxTotal >= 3600
        let stages: [(word: Bool, centis: Bool)] = [(true, true), (false, true), (false, !hour), (false, false)]
        let avail = clockWidth - px * 2
        let widestSplit = TimeFormat.text(hi, frac: frac)
        var a = base1, b = base2, lw: CGFloat = 0, sw: CGFloat = 0, tw: CGFloat = 0
        var chosen = stages[0]
        for (i, st) in stages.enumerated() {
            let label = Self.lapLabel(maxN, short: !st.word)
            let total = TimeFormat.text(maxTotal, frac: st.centis ? frac : 0)
            func measure(_ a: CGFloat, _ b: CGFloat) {
                lw = labelWidth(label, b); sw = t1.width(widestSplit, h: a); tw = t2.width(total, h: b)
            }
            measure(base1, base2)
            // 두 틈은 ▲▼(작은 숫자 높이의 0.84배)와 양옆 여유가 들어갈 만큼
            let k = min(1, avail / (lw + sw + tw + base2 * 1.8 * 2))
            if k >= 0.85 || i == stages.count - 1 {
                a = base1 * k; b = base2 * k
                measure(a, b)
                chosen = st
                break
            }
        }
        self.h = h; self.px = px; self.py = py
        d1 = a; d2 = b
        self.rows = rows
        count = laps.count
        word = chosen.word; self.frac = frac; totalFrac = chosen.centis ? frac : 0
        self.lo = lo; self.hi = hi; self.mark = mark
        width = clockWidth
        gq = (avail - lw - sw - tw) / 2
        splitRight = clockWidth - px - tw - gq
        pitch = a + lineGap
        footH = b + lineGap
        height = py * 2 + CGFloat(rows) * pitch + footH
        maxOffset = CGFloat(laps.count - rows) * pitch
    }

    func row(_ lap: Lap) -> Row {
        Row(label: Self.lapLabel(lap.n, short: !word),
            split: TimeFormat.text(lap.split, frac: frac), total: TimeFormat.text(lap.total, frac: totalFrac),
            best: mark && lap.split == lo, worst: mark && lap.split == hi)
    }

    static func lapLabel(_ n: Int, short: Bool) -> String { short ? "L\(n)" : "LAP \(n)" }
}

/// 랩 목록 스크롤 위치. 멈추면 가까운 줄에 맞춘다
final class LapsScroll: ObservableObject {
    @Published var offset: CGFloat = 0
    private(set) var maxOffset: CGFloat = 0
    private var pitch: CGFloat = 20
    private var count = 0
    private var snapTimer: Timer?

    /// 배치가 바뀔 때. 새 랩이 생기거나 초기화하면 맨 위(최근 랩)로
    func update(_ m: LapsMetrics) {
        let x = count == m.count && pitch > 0 ? offset / pitch * m.pitch : 0   // 크기가 바뀌어도 같은 줄
        count = m.count; pitch = m.pitch; maxOffset = m.maxOffset
        set(x)
    }

    private func set(_ x: CGFloat) {
        let v = min(max(x, 0), maxOffset)
        if v != offset { offset = v }
    }

    func scroll(_ event: NSEvent) {
        guard maxOffset > 0 else { return }
        if event.hasPreciseScrollingDeltas {
            set(offset - event.scrollingDeltaY)
            snap(after: 0.12)
        } else if event.scrollingDeltaY != 0 {
            // 휠 마우스: 한 칸에 한 줄 이상
            set((offset / pitch).rounded() * pitch - (event.scrollingDeltaY > 0 ? 1 : -1) * pitch * max(1, abs(event.scrollingDeltaY).rounded()))
        }
    }

    private func snap(after delay: TimeInterval) {
        snapTimer?.invalidate()
        snapTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            guard let self else { return }
            let step = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] t in
                guard let self else { t.invalidate(); return }
                let goal = (self.offset / self.pitch).rounded() * self.pitch
                if abs(goal - self.offset) < 0.4 { self.set(goal); t.invalidate() }
                else { self.set(self.offset + (goal - self.offset) * 0.3) }
            }
            self.snapTimer = step
        }
    }
}

struct LapsView: View {
    @ObservedObject var prefs: Prefs
    @ObservedObject var engine = TimerEngine.shared
    var clockWidth: CGFloat
    var maxHeight: CGFloat = .infinity
    @ObservedObject var scroll: LapsScroll
    @State private var copied = false

    var body: some View {
        let laps = engine.lapSplits
        let m = LapsMetrics(prefs: prefs, laps: laps, clockWidth: clockWidth, maxHeight: maxHeight)
        canvas(laps, m)
            .frame(width: m.width, height: m.height)
            .contentShape(Rectangle())
            .onTapGesture { copyAll() }
            .help(L("모든 LAP 복사"))
    }

    private func canvas(_ laps: [LapsMetrics.Lap], _ m: LapsMetrics) -> some View {
        let th = prefs.theme.theme
        let digital = prefs.face == .digital
        let offset = min(scroll.offset, m.maxOffset)
        return Canvas { ctx, size in
            let rect = CGRect(origin: .zero, size: size), radius = ClockConfig.radius(prefs, height: size.height)
            ctx.fill(Path(roundedRect: rect, cornerRadius: radius), with: .color(th.bg.opacity(max(prefs.opacity, 0.6))))
            ctx.stroke(Path(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), cornerRadius: radius - 0.5), with: .color(th.stroke.opacity(th.strokeOpacity)), lineWidth: 1)
            let sepColor: Color = th.isLight ? .black.opacity(0.08) : .white.opacity(0.10)
            let right = size.width - m.px

            func separator(_ ctx: inout GraphicsContext, y: CGFloat) {
                ctx.fill(Path(CGRect(x: m.px, y: y - 0.375, width: size.width - m.px * 2, height: 0.75)), with: .color(sepColor))
            }

            // 보이는 줄만 그림. 스크롤 중에는 목록 자리 밖으로 나가지 않게 자름
            let listBottom = m.py + CGFloat(m.rows) * m.pitch - (m.pitch - m.d1) / 2
            let first = max(0, Int(offset / m.pitch))
            ctx.drawLayer { ctx in
            let listTop = m.py - (m.pitch - m.d1) / 2
            ctx.clip(to: Path(CGRect(x: 0, y: listTop, width: size.width, height: listBottom - listTop)))
            for i in first..<min(laps.count, first + m.rows + 1) {
                let row = m.row(laps[i])
                let base = m.py + CGFloat(i) * m.pitch - offset + m.d1
                // 이름
                if digital {
                    let (l, g, t) = Seg14.paths(row.label, x: m.px, y: base - m.d2, h: m.d2)
                    ctx.fill(g, with: .color(th.date.opacity(th.ghost * 0.8)))
                    ctx.fill(l, with: .color(th.date)); ctx.fill(t, with: .color(th.date))
                } else {
                    let p = TextPath.make(row.label, font: TextPath.pretendard(capHeight: m.d2, weight: .medium)).0
                    ctx.fill(Path(p).offsetBy(dx: m.px, dy: base), with: .color(th.date))
                }
                // 구간 · 총 시간
                let c = row.best ? Color(hex: 0x34C759) : row.worst ? Color(hex: 0xFF6961) : th.fg
                let s = LapTime(digital: digital).paths(row.split, right: m.splitRight, base: base, h: m.d1)
                ctx.fill(s.ghost, with: .color(c.opacity(th.ghost)))
                ctx.fill(s.lit, with: .color(c))
                let t = LapTime(digital: digital, weight: .medium).paths(row.total, right: right, base: base, h: m.d2)
                ctx.fill(t.ghost, with: .color(th.sec.opacity(th.ghost)))
                ctx.fill(t.lit, with: .color(th.sec))
                // ▲ 가장 빠름 / ▼ 가장 느림: 두 번째 틈 가운데의 전용 자리
                if row.best || row.worst {
                    let cx = m.splitRight + m.gq / 2, cy = base - m.d2 / 2, k = m.d2 * 0.42
                    let dir: CGFloat = row.best ? -1 : 1
                    var tri = Path()
                    tri.addLines([CGPoint(x: cx, y: cy + dir * k), CGPoint(x: cx + k, y: cy - dir * k * 0.8), CGPoint(x: cx - k, y: cy - dir * k * 0.8)])
                    tri.closeSubpath()
                    ctx.fill(tri, with: .color(c))
                }
                // 랩 사이 얇은 구분선
                separator(&ctx, y: base + (m.pitch - m.d1) / 2)
            }
            }
            separator(&ctx, y: listBottom)
            // 스크롤 막대: 숨은 랩이 있을 때만, 오른쪽 여백 안에
            if m.maxOffset > 0 {
                let track = listBottom - m.py
                let len = max(track * CGFloat(m.rows) / CGFloat(m.count), min(14, track * 0.5))
                let y = m.py + (track - len) * offset / m.maxOffset
                let w = min(3, m.px * 0.25)
                ctx.fill(Path(roundedRect: CGRect(x: size.width - m.px / 2 - w / 2, y: y, width: w, height: len), cornerRadius: w / 2), with: .color(th.date.opacity(0.55)))
            }
            // 바닥줄: 모든 랩 복사 (+ 아래에 더 있는 랩 수). 긴 언어에서 서로 닿으면 글자를 줄임
            let fb = m.py + CGFloat(m.rows) * m.pitch + m.d2 + (m.footH - m.d2) * 0.3
            let left = copied ? L("복사됨") : L("모든 LAP 복사")
            let below = m.count - m.rows - Int((offset / m.pitch).rounded())
            let more = below > 0 ? "+\(below)  ⧉" : "⧉"
            func foot(_ size: CGFloat) -> (CGPath, CGFloat, CGPath, CGFloat) {
                let f = Fonts.pretendard(size, weight: .medium)
                let l = TextPath.make(left, font: f), r = TextPath.make(more, font: f)
                return (l.0, l.1, r.0, r.1)
            }
            var fsz = m.d2 * 1.35
            var f = foot(fsz)
            let room = size.width - m.px * 2 - fsz
            if f.1 + f.3 > room { fsz *= room / (f.1 + f.3); f = foot(fsz) }
            ctx.fill(Path(f.0).offsetBy(dx: m.px, dy: fb), with: .color(th.date))
            ctx.fill(Path(f.2).offsetBy(dx: right - f.3, dy: fb), with: .color(th.date))
        }
    }

    private func copyAll() {
        let frac = prefs.stopwatchCentis ? 2 : 0
        let lines = engine.lapSplits.reversed().map { "LAP \($0.n)\t\(TimeFormat.text($0.split, frac: frac))\t\(TimeFormat.text($0.total, frac: frac))" }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(lines.joined(separator: "\n"), forType: .string)
        copied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
    }
}

final class LapsHostingView: NSHostingView<LapsView> {
    weak var controller: ClockWindowController?
    private var tracking: NSTrackingArea?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func scrollWheel(with event: NSEvent) { rootView.scroll.scroll(event) }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let t = tracking { removeTrackingArea(t) }
        let t = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(t)
        tracking = t
    }
    override func mouseEntered(with event: NSEvent) { controller?.setHover(laps: true) }
    override func mouseExited(with event: NSEvent) { controller?.setHover(laps: false) }
}

// MARK: - 타이머 설정 (시계 아래 팝오버)

struct TimerSetupView: View {
    @ObservedObject var prefs: Prefs
    @ObservedObject var engine = TimerEngine.shared
    var close: () -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    private var parsed: Double? { TimeFormat.parse(text) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                F7Icon(name: "timer", size: 16).foregroundStyle(.secondary)
                TextField("", text: $text, prompt: Text(L("예: 5, 1:30, 1h30, 2d3h")))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 15, weight: .medium).monospacedDigit())
                    .focused($focused)
                    .onSubmit { start() }
            }
            Text(parsed.map { "= " + TimeFormat.spoken(Int($0.rounded())) }
                 ?? (text.isEmpty ? L("숫자만 쓰면 분, 1:30은 1분 30초") : L("알 수 없는 형식")))
                .font(.caption).foregroundStyle(parsed == nil && !text.isEmpty ? Color.red : .secondary)

            chips(L("프리셋"), prefs.presets)
            if !prefs.recentDurations.isEmpty { chips(L("최근"), prefs.recentDurations) }

            HStack {
                Menu {
                    ForEach([30, 60, 120, 300, 600, 900], id: \.self) { s in
                        Toggle(preLabel(s), isOn: Binding(
                            get: { prefs.preAlerts.contains(s) },
                            set: { on in
                                var v = prefs.preAlerts.filter { $0 != s }
                                if on { v.append(s) }
                                prefs.preAlerts = v.sorted(by: >)
                            }))
                    }
                } label: {
                    Label(preSummary, systemImage: "bell")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                Spacer()
                Button(L("취소")) { close() }.keyboardShortcut(.cancelAction)
                Button(L("시작")) { start() }.keyboardShortcut(.defaultAction)
                    .disabled(parsed == nil && !text.isEmpty)
            }
        }
        .padding(14)
        .frame(width: 320)
        .onAppear {
            text = TimeFormat.text(engine.duration)
            DispatchQueue.main.async { focused = true }
        }
    }

    private var preSummary: String {
        prefs.preAlerts.isEmpty ? L("미리 알림 없음")
            : L("미리 알림") + " " + prefs.preAlerts.sorted().map(preLabel).joined(separator: " · ")
    }

    private func preLabel(_ s: Int) -> String {
        s % 60 == 0 ? String(format: L("%d분 전"), s / 60) : String(format: L("%d초 전"), s)
    }

    private func chips(_ title: String, _ values: [Int]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                ForEach(values, id: \.self) { v in
                    Button { engine.setDuration(Double(v), start: true); close() } label: {
                        Text(TimeFormat.spoken(v)).font(.system(size: 12, weight: .medium)).lineLimit(1)
                            .frame(maxWidth: .infinity).padding(.vertical, 4)
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    private func start() {
        let v = parsed ?? (text.isEmpty ? engine.duration : nil)
        guard let v else { return }
        engine.setDuration(v, start: true)
        close()
    }
}
