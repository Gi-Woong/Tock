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

    init(_ p: Prefs) {
        theme = p.theme; face = p.face; fontSize = CGFloat(p.fontSize); seconds = p.seconds; date = p.showsDateRow; millis = p.seconds && p.millis; track = CGFloat(p.letterSpacing)
        let base = p.theme.theme
        neon = CGFloat(p.glowStrength) * (base.glow ? 1 : (base.isLight ? 0.3 : 0.5))
        progress = p.progress; hourMode = p.hourMode; ampmStyle = p.ampmStyle
    }
}

struct ClockLayout {
    static let titleBar: CGFloat = 28

    let fs, h, hs, px, py, ampmW, hmW, secW, dateH, dateW, dateSegH, progH, top, width, height, radius: CGFloat

    init(_ c: ClockConfig, time: ClockTime, active: Bool) {
        fs = c.fontSize
        let digital = c.face == .digital
        h = digital ? fs * 0.85 : fs * 0.78
        hs = digital ? h * 0.5 : h * 0.55
        px = max(h * 0.42, 12)
        py = max(h * 0.36, 8)
        let hm = time.hourText + ":" + time.minuteText
        if digital {
            hmW = Seg.width(hm, h: h, track: c.track)
            secW = c.seconds ? Seg.width(time.secondText, h: hs, track: c.track) : 0
        } else {
            let k = c.track * h * 0.6, ks = c.track * hs * 0.6
            hmW = TextPath.make(hm, font: TextPath.pretendard(capHeight: h), kern: k).1 - k
            secW = c.seconds ? TextPath.make(time.secondText, font: TextPath.pretendard(capHeight: hs, weight: .medium), kern: ks).1 - ks : 0
        }
        ampmW = time.ampmLabels.isEmpty ? 0
            : AmPmLabels.make(time.ampmLabels, size: max(h * 0.30, 10) * (digital ? 1 : 1.1)).width + h * 0.22
        if c.date {
            if digital {
                dateSegH = max(fs * 0.24, 8)
                let gap = max(fs * 0.16, 6)
                dateH = dateSegH + max(gap, Seg14.overhang(time.dateText, h: dateSegH) + gap * 0.6)
                dateW = Seg14.width(time.dateText, h: dateSegH)
            } else {
                dateSegH = 0
                dateH = fs * 0.34 + 8
                dateW = TextPath.make(time.dateText, font: Fonts.pretendard(round(fs * 0.3), weight: .medium)).1
            }
        } else { dateH = 0; dateW = 0; dateSegH = 0 }
        progH = c.progress ? h * 0.32 + max(h * 0.30, 11) : 0
        top = 0   // 신호등은 시계 위 별도 캡슐(아일랜드)에 표시
        var w = px * 2 + ampmW + hmW + (c.seconds ? h * 0.22 + secW : 0)
        w = max(w, px * 2 + dateW)
        width = ceil(w)
        height = ceil(top + py * 2 + h + dateH + progH)
        radius = max(0.28 * h, 8)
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

            // 주변광 (시·분·초 영역)
            let litW = L.hmW + (config.seconds ? L.h * 0.22 + L.secW : 0)
            ambient(&ctx, clip: chrome ? bg : nil, rect: CGRect(x: x, y: y, width: litW, height: L.h), color: th.fg, h: L.h)

            // 시:분 (+ 초)
            if digital {
                let hm = time.hourText + ":" + time.minuteText
                let (lit, ghost) = Seg.paths(hm, x: x, y: y, h: L.h, colonOn: time.colonOn, track: config.track)
                ctx.fill(ghost, with: .color(th.fg.opacity(th.ghost)))
                glow(&ctx, lit, th.fg, radius: L.h * Seg.t * 0.9)
                ctx.fill(lit, with: .color(th.fg))
                if config.seconds {
                    let sx = x + L.hmW + L.h * 0.22
                    let (sl, sg) = Seg.paths(time.secondText, x: sx, y: y + L.h - L.hs, h: L.hs, track: config.track)
                    ctx.fill(sg, with: .color(th.sec.opacity(th.ghost)))
                    glow(&ctx, sl, th.sec, radius: L.hs * Seg.t * 0.9)
                    ctx.fill(sl, with: .color(th.sec))
                }
            } else {
                let font = TextPath.pretendard(capHeight: L.h)
                let base = y + L.h
                let k = config.track * L.h * 0.6
                let (hp, hw) = TextPath.make(time.hourText, font: font, kern: k)
                let (cp, cw) = TextPath.make(":", font: font, kern: k)
                let (mp, _) = TextPath.make(time.minuteText, font: font, kern: k)
                var hmLit = Path(hp).offsetBy(dx: x, dy: base)
                hmLit.addPath(Path(mp).offsetBy(dx: x + hw + cw, dy: base))
                if time.colonOn { hmLit.addPath(Path(cp).offsetBy(dx: x + hw, dy: base)) }
                glow(&ctx, hmLit, th.fg, radius: L.h * 0.08)
                ctx.fill(Path(hp).offsetBy(dx: x, dy: base), with: .color(th.fg))
                ctx.fill(Path(cp).offsetBy(dx: x + hw, dy: base), with: .color(th.fg.opacity(time.colonOn ? 1 : 0.2)))
                ctx.fill(Path(mp).offsetBy(dx: x + hw + cw, dy: base), with: .color(th.fg))
                if config.seconds {
                    let sf = TextPath.pretendard(capHeight: L.hs, weight: .medium)
                    let (sp, _) = TextPath.make(time.secondText, font: sf, kern: config.track * L.hs * 0.6)
                    glow(&ctx, Path(sp).offsetBy(dx: x + L.hmW + L.h * 0.22, dy: base), th.sec, radius: L.hs * 0.08)
                    ctx.fill(Path(sp).offsetBy(dx: x + L.hmW + L.h * 0.22, dy: base), with: .color(th.sec))
                }
            }

            // 날짜
            var by = y + L.h
            if config.date {
                if digital {
                    let dh = L.dateSegH
                    let (dl, dg, dt) = Seg14.paths(time.dateText, x: L.px, y: by + L.dateH - dh, h: dh)
                    let c = th.glow ? th.fg : th.date
                    ctx.fill(dg, with: .color(c.opacity(th.ghost * 0.8)))
                    glow(&ctx, dl, c, radius: dh * Seg14.t * 0.8)
                    ctx.fill(dl, with: .color(c.opacity(th.glow ? 0.85 : 1)))
                    ctx.fill(dt, with: .color(c.opacity(th.glow ? 0.85 : 1)))
                } else {
                    let df = Fonts.pretendard(round(L.fs * 0.3), weight: .medium)
                    let (p, _) = TextPath.make(time.dateText, font: df)
                    ctx.fill(Path(p).offsetBy(dx: L.px, dy: by + L.fs * 0.34 + 4), with: .color(th.date))
                }
                by += L.dateH
            }

            // 하루 진행률
            if config.progress {
                drawProgress(&ctx, x: L.px, y: by, w: L.width - L.px * 2, h: L.h, pct: time.dayFraction * 100, th: th, digital: digital)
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
