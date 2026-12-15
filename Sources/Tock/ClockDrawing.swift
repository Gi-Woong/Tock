import AppKit
import CoreText
import SwiftUI

// MARK: - 7-세그먼트 (디자인 A · Classic LED 비율)

enum Seg {
    static let t: CGFloat = 0.10      // 획 두께 / 높이
    static let w: CGFloat = 0.58      // 숫자 폭 / 높이
    static let gap: CGFloat = 0.10    // 세그먼트 사이 틈 / 획 두께
    static let lean: CGFloat = 0.12   // 기울기
    static let sp: CGFloat = 0.30     // 숫자 간격 / 높이
    static let colon: CGFloat = 0.42  // 콜론 칸 폭 / 높이

    static let map: [Character: String] = [
        "0": "abcdef", "1": "bc", "2": "abged", "3": "abgcd", "4": "fgbc", "5": "afgcd",
        "6": "afgedc", "7": "abc", "8": "abcdefg", "9": "abcdfg", " ": "",
        "-": "g", "d": "bcdeg",   // 초과 시간(−), 일 단위(d)
    ]

    /// track: 자간 조절값(높이 비율). 숫자 사이 간격에 더해지고, 콜론 칸에는 절반만.
    static func width(_ text: String, h: CGFloat, track: CGFloat = 0) -> CGFloat {
        guard !text.isEmpty else { return 0 }
        let sp = max(Seg.sp + track, 0.02), colon = max(Seg.colon + track / 2, 0.2)
        var w: CGFloat = 0
        for ch in text where ch != "." { w += ch == ":" ? h * colon : h * Seg.w + h * sp }
        if text.last != ":" { w -= h * sp }
        return w + h * lean
    }

    private static func polys(h: CGFloat) -> [Character: [CGPoint]] {
        let t = h * self.t, w = h * self.w, g = t * gap
        func hz(_ yc: CGFloat) -> [CGPoint] {
            let x1 = t / 2 + g, x2 = w - t / 2 - g
            return [CGPoint(x: x1, y: yc), CGPoint(x: x1 + t / 2, y: yc - t / 2), CGPoint(x: x2 - t / 2, y: yc - t / 2),
                    CGPoint(x: x2, y: yc), CGPoint(x: x2 - t / 2, y: yc + t / 2), CGPoint(x: x1 + t / 2, y: yc + t / 2)]
        }
        func vt(_ xc: CGFloat, _ y1: CGFloat, _ y2: CGFloat) -> [CGPoint] {
            let a = y1 + g, b = y2 - g
            return [CGPoint(x: xc, y: a), CGPoint(x: xc + t / 2, y: a + t / 2), CGPoint(x: xc + t / 2, y: b - t / 2),
                    CGPoint(x: xc, y: b), CGPoint(x: xc - t / 2, y: b - t / 2), CGPoint(x: xc - t / 2, y: a + t / 2)]
        }
        return ["a": hz(t / 2), "g": hz(h / 2), "d": hz(h - t / 2),
                "f": vt(t / 2, t / 2, h / 2), "b": vt(w - t / 2, t / 2, h / 2),
                "e": vt(t / 2, h / 2, h - t / 2), "c": vt(w - t / 2, h / 2, h - t / 2)]
    }

    /// 켜진 세그먼트 / 꺼진 세그먼트 경로. colonOn=false 면 콜론은 꺼진 쪽.
    static func paths(_ text: String, x: CGFloat, y: CGFloat, h: CGFloat, colonOn: Bool = true, track: CGFloat = 0) -> (lit: Path, ghost: Path) {
        let sp = max(Seg.sp + track, 0.02), colon = max(Seg.colon + track / 2, 0.2)
        var lit = Path(), ghost = Path()
        let P = polys(h: h)
        var cx = x
        func skew(_ p: CGPoint, _ ox: CGFloat) -> CGPoint { CGPoint(x: ox + p.x + (h - p.y) * lean, y: y + p.y) }
        for ch in text {
            if ch == ":" {
                let d = h * t * 0.95
                for fy in [0.32, 0.68] as [CGFloat] {
                    let ccx = cx + h * colon / 2 + (h - h * fy) * lean
                    let r = CGRect(x: ccx - d / 2, y: y + h * fy - d / 2, width: d, height: d)
                    if colonOn { lit.addRect(r) } else { ghost.addRect(r) }
                }
                cx += h * colon
                continue
            }
            if ch == "." {
                // 소수점: 앞 숫자와의 틈 가운데, 아래쪽
                let d = h * t * 1.05
                let px = cx - h * sp / 2
                lit.addRect(CGRect(x: px - d / 2 + d / 2 * lean, y: y + h - d, width: d, height: d))
                continue
            }
            let on = map[ch] ?? ""
            for (k, poly) in P {
                var p = Path()
                p.addLines(poly.map { skew($0, cx) })
                p.closeSubpath()
                if on.contains(k) { lit.addPath(p) } else { ghost.addPath(p) }
            }
            cx += h * Seg.w + h * sp
        }
        return (lit, ghost)
    }

    /// 같은 획 두께의 % 기호
    static func percent(x: CGFloat, y: CGFloat, h: CGFloat) -> (Path, CGFloat) {
        let t = h * self.t, w = h * 0.5, d = t * 1.35
        func P(_ px: CGFloat, _ py: CGFloat) -> CGPoint { CGPoint(x: x + px + (h - py) * lean, y: y + py) }
        var p = Path()
        p.addLines([P(0, 0), P(d, 0), P(d, d), P(0, d)]); p.closeSubpath()
        p.addLines([P(w - d, h - d), P(w, h - d), P(w, h), P(w - d, h)]); p.closeSubpath()
        p.addLines([P(w - t * 0.9, 0), P(w, 0), P(t * 0.9, h), P(0, h)]); p.closeSubpath()
        return (p, w + h * lean)
    }
}

// MARK: - 텍스트 → 경로 (Pretendard 숫자·라벨을 정확한 위치에)

enum TextPath {
    private static var cache: [String: (CGPath, CGFloat)] = [:]

    /// 베이스라인이 y=0, y 아래 방향인 경로와 폭
    /// kern: 글자마다 뒤에 더하는 간격(pt). 반환 폭에는 마지막 글자 뒤 간격도 포함.
    static func make(_ s: String, font: NSFont, kern: CGFloat = 0) -> (CGPath, CGFloat) {
        let lang = Prefs.shared.dateAppLang.rawValue
        let key = "\(lang)|\(font.fontName)|\(font.pointSize)|\(kern)|\(s)"
        if let c = cache[key] { return c }
        var attrs: [NSAttributedString.Key: Any] = [.font: font, NSAttributedString.Key(kCTLanguageAttributeName as String): lang]   // 한자 자형을 언어에 맞춤
        if kern != 0 { attrs[.kern] = kern }
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: attrs))
        let out = CGMutablePath()
        for run in CTLineGetGlyphRuns(line) as! [CTRun] {
            let attrs = CTRunGetAttributes(run) as NSDictionary
            let runFont = attrs[kCTFontAttributeName as String] as! CTFont
            let n = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: n)
            var pos = [CGPoint](repeating: .zero, count: n)
            CTRunGetGlyphs(run, CFRange(location: 0, length: 0), &glyphs)
            CTRunGetPositions(run, CFRange(location: 0, length: 0), &pos)
            for i in 0..<n {
                guard let gp = CTFontCreatePathForGlyph(runFont, glyphs[i], nil) else { continue }
                let t = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: pos[i].x, ty: -pos[i].y)
                out.addPath(gp, transform: t)
            }
        }
        let w = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        if cache.count > 400 { cache.removeAll() }
        cache[key] = (out, w)
        return (out, w)
    }

    /// 숫자 높이(cap height)가 h 가 되도록 맞춘 Pretendard
    static func pretendard(capHeight h: CGFloat, weight: NSFont.Weight = .semibold) -> NSFont {
        let probe = Fonts.pretendard(100, weight: weight)
        let ratio = max(probe.capHeight / 100, 0.5)
        return Fonts.pretendard(h / ratio, weight: weight)
    }
}

// MARK: - 레이아웃

/// 오전/오후 라벨. 언어마다 글자 높이와 폭이 달라서 실제 윤곽을 재어 세로 가운데(y = 0)에 맞춘다.
enum AmPmLabels {
    static func make(_ labels: [String], size: CGFloat) -> (paths: [CGPath], width: CGFloat) {
        func build(_ s: CGFloat) -> [(CGPath, CGFloat)] { labels.map { TextPath.make($0, font: Fonts.pretendard(s, weight: .semibold)) } }
        var made = build(size)
        // 태국어처럼 긴 표기나 위아래 부호가 있는 글자는 두 줄이 겹치지 않게 줄임
        let w = made.map(\.1).max() ?? 0
        let tall = made.map { $0.0.boundingBoxOfPath.height }.max() ?? 0
        let k = min(1, size * 4 / max(w, 1), size * 1.15 / max(tall, 1))
        if k < 1 { made = build(size * k) }
        let paths = made.map { p, _ -> CGPath in
            var t = CGAffineTransform(translationX: 0, y: -p.boundingBoxOfPath.midY)
            return p.copy(using: &t) ?? p
        }
        return (paths, made.map(\.1).max() ?? 0)
    }
}

struct ClockConfig: Equatable {
    var theme: ThemeID
    var face: Face
    var fontSize: CGFloat
    var seconds: Bool
    var date: Bool
    var millis: Bool
    var track: CGFloat     // 자간 (높이 비율, 0 = 기본)
    var neon: CGFloat      // 네온(빛 번짐) 강도, 0 = 끔
    var progress: Bool
    var hourMode: HourMode
    var ampmStyle: AmPmStyle
    var mode: Mode

    /// 화면에 들어가는 최대 글자 크기. 자릿수가 늘어 시계가 화면보다 넓어질 때만 걸린다 (저장된 크기는 그대로)
    static var screenLimit: Double = .infinity
    static func fittedFontSize(_ p: Prefs) -> CGFloat { CGFloat(min(p.fontSize, max(screenLimit, Prefs.fontSizeRange.lowerBound))) }

    /// 시계 모서리. 툴바 · 일정 입력란 · LAP 목록도 이 값을 같이 씀
    var radius: CGFloat { max(0.28 * fontSize * (face == .digital ? 0.85 : 0.78), 8) }
    /// 높이가 낮은 판은 반원까지만
    static func radius(_ p: Prefs, height: CGFloat = .infinity) -> CGFloat { min(ClockConfig(p).radius, height / 2) }
    /// 시계 아래위에 붙는 판의 모양. 연속 곡선은 높이가 모자라면 테두리 양 끝에 선이 남아서, 그때는 원호로
    static func plate(_ p: Prefs, height: CGFloat) -> RoundedRectangle {
        let r = radius(p, height: height)
        return RoundedRectangle(cornerRadius: r, style: r * 1.53 > height / 2 ? .circular : .continuous)
    }

    init(_ p: Prefs) {
        let eng = TimerEngine.shared
        mode = p.mode
        theme = p.theme; face = p.face; fontSize = ClockConfig.fittedFontSize(p); seconds = p.seconds; millis = p.seconds && p.millis; track = CGFloat(p.letterSpacing)
        date = p.mode != .clock || p.showsDateRow || eng.timerActive || eng.stopwatchActive
        let base = p.theme.theme
        neon = CGFloat(p.glowStrength) * (base.glow ? 1 : (base.isLight ? 0.3 : 0.5))
        progress = p.mode == .clock ? p.progress : p.mode == .timer
        hourMode = p.hourMode; ampmStyle = p.ampmStyle
    }
}

struct ClockLayout {
    static let titleBar: CGFloat = 28

    let fs, h, hs, px, py, ampmW, dayW, hmW, secW, dateH, dateW, dateSegH, progH, top, width, height, radius: CGFloat
    /// 아래 줄: 앞 아이콘 칸 폭, 본문 폭, 뒤(아이콘+글자) 시작 위치
    let iconW, labelW, extraX: CGFloat
    /// 다음 일정 줄: 높이(위 간격 포함), 폭에 맞춘 글자
    let agendaH, agendaLine: CGFloat
    let agendaText: [String]
    let agendaFont: NSFont?

    init(_ c: ClockConfig, time: ClockTime, active: Bool) {
        fs = c.fontSize
        let digital = c.face == .digital
        let h = digital ? fs * 0.85 : fs * 0.78
        let hs = digital ? h * 0.5 : h * 0.55
        self.h = h; self.hs = hs
        let fs = fs
        px = max(h * 0.42, 12)
        py = max(h * 0.36, 8)
        let hm = time.mainText
        if digital {
            hmW = Seg.width(hm, h: h, track: c.track)
            secW = time.smallText.map { Seg.width($0, h: hs, track: c.track) } ?? 0
        } else {
            let k = c.track * h * 0.6, ks = c.track * hs * 0.6
            hmW = TextPath.make(hm, font: TextPath.pretendard(capHeight: h), kern: k).1 - k
            secW = time.smallText.map { TextPath.make($0, font: TextPath.pretendard(capHeight: hs, weight: .medium), kern: ks).1 - ks } ?? 0
        }
        if let d = time.dayText {
            let unit = digital ? Seg.width("d", h: hs * 0.8) : TextPath.make("d", font: TextPath.pretendard(capHeight: hs * 0.8, weight: .medium)).1
            let num = digital ? Seg.width(d, h: h, track: c.track) : TextPath.make(d, font: TextPath.pretendard(capHeight: h)).1
            dayW = num + h * 0.10 + unit + h * 0.34
        } else { dayW = 0 }
        ampmW = time.ampmLabels.isEmpty ? 0
            : AmPmLabels.make(time.ampmLabels, size: max(h * 0.30, 10) * (digital ? 1 : 1.1)).width + h * 0.22
        if c.date {
            let textW: (String) -> CGFloat
            let lh: CGFloat
            if digital {
                dateSegH = max(fs * 0.24, 8)
                lh = dateSegH
                let gap = max(fs * 0.16, 6)
                dateH = dateSegH + max(gap, Seg14.overhang(time.dateText + (time.extraText ?? ""), h: dateSegH) + gap * 0.6)
                textW = { Seg14.width($0, h: lh) }
            } else {
                dateSegH = 0
                lh = round(fs * 0.3) * 0.72
                dateH = fs * 0.34 + 8
                textW = { TextPath.make($0, font: Fonts.pretendard(round(fs * 0.3), weight: .medium)).1 }
            }
            iconW = time.labelIcon != nil ? lh * 1.9 : 0
            labelW = time.dateText.isEmpty ? 0 : textW(time.dateText)
            extraX = iconW + labelW + (labelW > 0 ? lh * 1.2 : 0)
            let extraW = time.extraText.map { (time.extraIcon != nil ? lh * 1.7 : 0) + textW($0) } ?? 0
            dateW = time.extraText != nil ? extraX + extraW : iconW + labelW
        } else { dateH = 0; dateW = 0; dateSegH = 0; iconW = 0; labelW = 0; extraX = 0 }
        if c.progress {
            progH = c.mode == .timer ? h * 0.2 + max(h * 0.12, 4) + h * 0.06 : h * 0.32 + max(h * 0.30, 11)
        } else { progH = 0 }
        top = 0   // 신호등은 시계 위 별도 캡슐(아일랜드)에 표시
        var w = px * 2 + ampmW + dayW + hmW + (time.smallText != nil ? h * 0.22 + secW : 0)
        w = max(w, px * 2 + dateW)
        if !time.agenda.isEmpty {
            // 시계 폭은 그대로 두고 글자를 맞춤. 짧은 제목도 못 들어갈 때만 넓어짐
            let size = max(fs * 0.27, 9)
            let t = AgendaText.fit(time.agenda, size: size, width: w - px * 2)
            agendaText = t.lines; agendaFont = t.font
            agendaLine = t.font.pointSize * 1.35
            agendaH = size * 0.74 + max(fs * 0.24, 7) + agendaLine * CGFloat(t.lines.count - 1)
            w = max(w, px * 2 + t.width)
        } else { agendaText = []; agendaFont = nil; agendaH = 0; agendaLine = 0 }
        width = ceil(w)
        height = ceil(top + py * 2 + h + dateH + agendaH + progH)
        radius = c.radius
    }
}

// MARK: - 시계 그리기 (Canvas)

struct ClockCanvas: View {
    let config: ClockConfig
    let time: ClockTime
    let layout: ClockLayout
    var backgroundOpacity: Double
    var active: Bool
    var chrome = true        // 패널 배경·테두리 (전체화면에서는 끔)

    var body: some View {
        let th = config.theme.theme
        let L = layout
        Canvas { ctx, _ in
            let bgRect = CGRect(x: 0.5, y: 0.5, width: L.width - 1, height: L.height - 1)
            let bg = Path(roundedRect: bgRect, cornerRadius: L.radius)
            if chrome {
                ctx.fill(bg, with: .color(th.bg.opacity(backgroundOpacity)))
                ctx.stroke(bg, with: .color(th.stroke.opacity(th.strokeOpacity)), lineWidth: 1)
            }
            if active {
                let ring = Path(roundedRect: bgRect.insetBy(dx: 1, dy: 1), cornerRadius: L.radius - 1)
                ctx.stroke(ring, with: .color(Color(hex: 0x0A84FF).opacity(0.75)), lineWidth: 2)
            }

            var x = L.px
            let y = L.top + L.py
            let digital = config.face == .digital

            // AM/PM
            if !time.ampmLabels.isEmpty {
                let s = max(L.h * 0.30, 10)
                if digital {
                    let labels = AmPmLabels.make(time.ampmLabels, size: s)
                    for (i, p) in labels.paths.enumerated() {
                        let cy = y + L.h / 2 + (CGFloat(i) - 0.5) * s * 1.3
                        let path = Path(p).offsetBy(dx: x, dy: cy)
                        let on = (i == 1) == time.isPM
                        if on { glow(&ctx, path, th.fg, radius: s * 0.35) }
                        ctx.fill(path, with: .color(th.fg.opacity(on ? 1 : min(0.6, 0.16 * Prefs.shared.ghostScale))))   // 꺼진 쪽은 세그먼트 대비 설정을 따름
                    }
                } else {
                    let labels = AmPmLabels.make(time.ampmLabels, size: s * 1.1)
                    ctx.fill(Path(labels.paths[time.isPM ? 1 : 0]).offsetBy(dx: x, dy: y + s * 0.6), with: .color(th.sec))
                }
                x += L.ampmW
            }

            // 숫자 색: 일시정지 깜빡임 · 초과는 흐리게
            let fg = th.fg.opacity(time.dim), sec = th.sec.opacity(time.dim)

            // 주변광 (시·분·초 영역)
            let litW = L.dayW + L.hmW + (time.smallText != nil ? L.h * 0.22 + L.secW : 0)
            ambient(&ctx, clip: chrome ? bg : nil, rect: CGRect(x: x, y: y, width: litW, height: L.h), color: th.fg.opacity(time.dim), h: L.h)

            // 일 (큰 숫자 + 작은 d)
            if let d = time.dayText {
                if digital {
                    let (dl, dg) = Seg.paths(d, x: x, y: y, h: L.h, track: config.track)
                    let nw = Seg.width(d, h: L.h, track: config.track)
                    let uh = L.hs * 0.8
                    let (ul, _) = Seg.paths("d", x: x + nw + L.h * 0.10, y: y + L.h - uh, h: uh)
                    ctx.fill(dg, with: .color(th.fg.opacity(th.ghost)))
                    glow(&ctx, dl, fg, radius: L.h * Seg.t * 0.9)
                    ctx.fill(dl, with: .color(fg))
                    glow(&ctx, ul, sec, radius: uh * Seg.t * 0.9)
                    ctx.fill(ul, with: .color(sec))
                } else {
                    let (dp, dw) = TextPath.make(d, font: TextPath.pretendard(capHeight: L.h))
                    let (up, _) = TextPath.make("d", font: TextPath.pretendard(capHeight: L.hs * 0.8, weight: .medium))
                    ctx.fill(Path(dp).offsetBy(dx: x, dy: y + L.h), with: .color(fg))
                    ctx.fill(Path(up).offsetBy(dx: x + dw + L.h * 0.10, dy: y + L.h), with: .color(sec))
                }
                x += L.dayW
            }

            // 큰 숫자 (+ 작은 숫자)
            if digital {
                let (lit, ghost) = Seg.paths(time.mainText, x: x, y: y, h: L.h, colonOn: time.colonOn, track: config.track)
                ctx.fill(ghost, with: .color(th.fg.opacity(th.ghost)))
                glow(&ctx, lit, fg, radius: L.h * Seg.t * 0.9)
                ctx.fill(lit, with: .color(fg))
                if let small = time.smallText {
                    let sx = x + L.hmW + L.h * 0.22
                    let (sl, sg) = Seg.paths(small, x: sx, y: y + L.h - L.hs, h: L.hs, track: config.track)
                    ctx.fill(sg, with: .color(th.sec.opacity(th.ghost)))
                    glow(&ctx, sl, sec, radius: L.hs * Seg.t * 0.9)
                    ctx.fill(sl, with: .color(sec))
                }
            } else {
                let font = TextPath.pretendard(capHeight: L.h)
                let base = y + L.h
                let k = config.track * L.h * 0.6
                // 마지막 콜론만 깜빡임 (시계 시:분)
                let parts = time.mainText.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
                var cx = x
                var all = Path()
                for (i, part) in parts.enumerated() {
                    if i > 0 {
                        let (cp, cw) = TextPath.make(":", font: font, kern: k)
                        let on = time.colonOn || i < parts.count - 1
                        ctx.fill(Path(cp).offsetBy(dx: cx, dy: base), with: .color(fg.opacity(on ? 1 : 0.2)))
                        if on { all.addPath(Path(cp).offsetBy(dx: cx, dy: base)) }
                        cx += cw
                    }
                    let (pp, pw) = TextPath.make(part, font: font, kern: k)
                    ctx.fill(Path(pp).offsetBy(dx: cx, dy: base), with: .color(fg))
                    all.addPath(Path(pp).offsetBy(dx: cx, dy: base))
                    cx += pw
                }
                glow(&ctx, all, fg, radius: L.h * 0.08)
                if let small = time.smallText {
                    let sf = TextPath.pretendard(capHeight: L.hs, weight: .medium)
                    let (sp, _) = TextPath.make(small, font: sf, kern: config.track * L.hs * 0.6)
                    glow(&ctx, Path(sp).offsetBy(dx: x + L.hmW + L.h * 0.22, dy: base), sec, radius: L.hs * 0.08)
                    ctx.fill(Path(sp).offsetBy(dx: x + L.hmW + L.h * 0.22, dy: base), with: .color(sec))
                }
            }

            // 아래 줄: [아이콘] 날짜·문구 [아이콘 + 남은 시간·랩 구간]
            var by = y + L.h
            if config.date {
                let c = digital ? (th.glow ? th.fg : th.date) : th.date
                let op: Double = digital && th.glow ? 0.85 : 1
                let lh: CGFloat = digital ? L.dateSegH : round(L.fs * 0.3) * 0.72
                let top: CGFloat = digital ? by + L.dateH - lh : by + L.fs * 0.34 + 4 - lh
                func icon(_ name: String, at x0: CGFloat, color: Color) {
                    guard let p = F7.path(name) else { return }
                    let size = lh * 1.35, k = size / 56
                    let t = CGAffineTransform(translationX: x0 + lh * 0.65 - size / 2, y: top + lh / 2 - size / 2).scaledBy(x: k, y: k)
                    ctx.fill(Path(p).applying(t), with: .color(color))
                }
                func text(_ s: String, at x0: CGFloat, color: Color) {
                    if digital {
                        let (dl, dg, dt) = Seg14.paths(s, x: x0, y: top, h: lh)
                        ctx.fill(dg, with: .color(color.opacity(th.ghost * 0.8)))
                        glow(&ctx, dl, color, radius: lh * Seg14.t * 0.8)
                        ctx.fill(dl, with: .color(color))
                        ctx.fill(dt, with: .color(color))
                    } else {
                        let (p, _) = TextPath.make(s, font: Fonts.pretendard(round(L.fs * 0.3), weight: .medium))
                        ctx.fill(Path(p).offsetBy(dx: x0, dy: top + lh), with: .color(color))
                    }
                }
                if let ic = time.labelIcon { icon(ic, at: L.px, color: c.opacity(op)) }
                if !time.dateText.isEmpty { text(time.dateText, at: L.px + L.iconW, color: c.opacity(op)) }
                if let ex = time.extraText {
                    var ex0 = L.px + (time.dateText.isEmpty && time.labelIcon == nil ? 0 : L.extraX)
                    let ec = time.mode == .clock ? th.fg : th.sec
                    if let ei = time.extraIcon { icon(ei, at: ex0, color: ec); ex0 += lh * 1.7 }
                    text(ex, at: ex0, color: ec)
                }
                by += L.dateH
            }

            // 다음 일정
            if let font = L.agendaFont {
                var path = Path()
                for (i, t) in L.agendaText.enumerated() {
                    path.addPath(Path(TextPath.make(t, font: font).0).offsetBy(dx: L.px, dy: by + L.agendaH - L.agendaLine * CGFloat(L.agendaText.count - 1 - i)))
                }
                let c = (digital && th.glow ? th.fg : th.date).opacity(digital && th.glow ? 0.9 : 1)
                if digital { glow(&ctx, path, c, radius: font.pointSize * 0.05) }
                ctx.fill(path, with: .color(c))
                by += L.agendaH
            }

            // 막대: 시계 = 하루 진행률, 타이머 = 남은 시간
            if config.progress {
                if config.mode == .timer {
                    drawTimerBar(&ctx, x: L.px, y: by + L.h * 0.2, w: L.width - L.px * 2, h: L.h, frac: time.bar ?? 1, marks: time.barMarks, th: th, digital: digital)
                } else {
                    drawProgress(&ctx, x: L.px, y: by, w: L.width - L.px * 2, h: L.h, pct: time.dayFraction * 100, th: th, digital: digital)
                }
            }

            // 끝남: 판 전체 깜빡임 · 미리 알림: 테두리 한 번
            if time.flash {
                ctx.fill(bg, with: .color(th.fg.opacity(0.22)))
                ctx.stroke(Path(roundedRect: bgRect.insetBy(dx: 1.5, dy: 1.5), cornerRadius: L.radius - 1.5), with: .color(th.fg.opacity(0.8)), lineWidth: 3)
            } else if time.pulse {
                ctx.stroke(Path(roundedRect: bgRect.insetBy(dx: 1, dy: 1), cornerRadius: L.radius - 1), with: .color(th.fg.opacity(0.6)), lineWidth: 2)
            }
        }
        .frame(width: L.width, height: L.height)
    }

    /// 네온: 넓게 번지는 빛(블룸) + 획 주변의 강한 빛. 강도는 config.neon
    private func glow(_ ctx: inout GraphicsContext, _ p: Path, _ c: Color, radius: CGFloat) {
        let n = config.neon
        guard n > 0 else { return }
        let r = max(radius, 1.5)
        ctx.drawLayer { l in
            l.addFilter(.blur(radius: r * (2.5 + 1.5 * n)))
            l.fill(p, with: .color(c.opacity(min(0.95, 0.45 * n))))
        }
        ctx.drawLayer { l in
            l.addFilter(.shadow(color: c.opacity(min(1, 0.9 * n)), radius: r * (0.7 + 0.3 * n)))
            l.fill(p, with: .color(c.opacity(min(0.9, 0.6 * n))))
        }
    }

    /// 숫자 빛이 패널 바탕을 비추는 은은한 주변광
    private func ambient(_ ctx: inout GraphicsContext, clip: Path?, rect: CGRect, color: Color, h: CGFloat) {
        let n = config.neon
        guard n > 0 else { return }
        ctx.drawLayer { l in
            if let clip { l.clip(to: clip) }
            l.addFilter(.blur(radius: h * 0.75))
            l.fill(Path(roundedRect: rect, cornerRadius: h * 0.3), with: .color(color.opacity(min(0.35, 0.11 * n))))
        }
    }

    /// 타이머 막대: 20칸(디지털) 또는 얇은 바. 남은 만큼 켜지고, 미리 알림 시점에 눈금
    private func drawTimerBar(_ ctx: inout GraphicsContext, x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat, frac: Double, marks: [Double], th: Theme, digital: Bool) {
        let ch = max(h * 0.12, 4)
        if digital {
            let n = 20
            let g = max(1.5, w * 0.008)
            let cw = (w - g * CGFloat(n - 1)) / CGFloat(n)
            let lit = frac * Double(n)
            var off = Path(), on = Path()
            for i in 0..<n {
                let r = CGRect(x: x + CGFloat(i) * (cw + g), y: y, width: cw, height: ch)
                off.addRoundedRect(in: r, cornerSize: CGSize(width: 1, height: 1))
                let f = min(max(lit - Double(i), 0), 1)
                if f > 0 { on.addRoundedRect(in: CGRect(x: r.minX, y: r.minY, width: r.width * f, height: r.height), cornerSize: CGSize(width: 1, height: 1)) }
            }
            ctx.fill(off, with: .color(th.fg.opacity(th.ghost * 1.4)))
            glow(&ctx, on, th.fg, radius: ch * 0.6)
            ctx.fill(on, with: .color(th.fg))
        } else {
            let bh = max(h * 0.09, 3)
            let cy = y + ch / 2
            ctx.fill(Path(roundedRect: CGRect(x: x, y: cy - bh / 2, width: w, height: bh), cornerRadius: bh / 2), with: .color(th.fg.opacity(0.14)))
            ctx.fill(Path(roundedRect: CGRect(x: x, y: cy - bh / 2, width: w * frac, height: bh), cornerRadius: bh / 2), with: .color(th.fg.opacity(0.9)))
        }
        for m in marks {
            let mx = x + w * m
            ctx.fill(Path(roundedRect: CGRect(x: mx - 0.75, y: y - ch * 0.6, width: 1.5, height: ch * 2.2), cornerRadius: 0.75), with: .color(th.date))
        }
    }

    private func drawProgress(_ ctx: inout GraphicsContext, x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat, pct: Double, th: Theme, digital: Bool) {
        let fs = max(h * 0.30, 11)
        let lh = fs * 0.78
        let num = String(Int(pct.rounded(.down)))
        let label = num + "%"
        let labelFont = Fonts.pretendard(fs, weight: .semibold)
        let lw: CGFloat = digital
            ? Seg.width(num, h: lh) + lh * 0.18 + Seg.percent(x: 0, y: 0, h: lh).1
            : TextPath.make(label, font: labelFont).1
        let bw = w - lw - max(h * 0.25, 8)
        let cy = y + h * 0.32 + fs * 0.5
        if digital {
            let n = 24
            let g = max(1.5, bw * 0.008)
            let cw = (bw - g * CGFloat(n - 1)) / CGFloat(n)
            let ch = max(h * 0.12, 4)
            let lit = pct / 100 * Double(n)
            var off = Path(), on = Path()
            for i in 0..<n {
                let r = CGRect(x: x + CGFloat(i) * (cw + g), y: cy - ch / 2, width: cw, height: ch)
                off.addRoundedRect(in: r, cornerSize: CGSize(width: 1, height: 1))
                let f = min(max(lit - Double(i), 0), 1)
                if f > 0 { on.addRoundedRect(in: CGRect(x: r.minX, y: r.minY, width: r.width * f, height: r.height), cornerSize: CGSize(width: 1, height: 1)) }
            }
            ctx.fill(off, with: .color(th.fg.opacity(th.ghost * 1.4)))
            glow(&ctx, on, th.fg, radius: ch * 0.6)
            ctx.fill(on, with: .color(th.fg))
            let lx = x + w - lw, ly = cy - lh / 2
            let (dl, dg) = Seg.paths(num, x: lx, y: ly, h: lh)
            let (pp, _) = Seg.percent(x: lx + Seg.width(num, h: lh) + lh * 0.18, y: ly, h: lh)
            var litAll = dl; litAll.addPath(pp)
            ctx.fill(dg, with: .color(th.fg.opacity(th.ghost)))
            glow(&ctx, litAll, th.fg, radius: lh * Seg.t * 0.9)
            ctx.fill(litAll, with: .color(th.fg))
        } else {
            let bh = max(h * 0.09, 3)
            let track = Path(roundedRect: CGRect(x: x, y: cy - bh / 2, width: bw, height: bh), cornerRadius: bh / 2)
            let fill = Path(roundedRect: CGRect(x: x, y: cy - bh / 2, width: bw * pct / 100, height: bh), cornerRadius: bh / 2)
            ctx.fill(track, with: .color(th.fg.opacity(0.14)))
            ctx.fill(fill, with: .color(th.fg.opacity(0.9)))
            let (p, pw) = TextPath.make(label, font: labelFont)
            ctx.fill(Path(p).offsetBy(dx: x + w - pw, dy: cy + fs * 0.36), with: .color(th.sec))
        }
    }
}
