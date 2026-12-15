import AppKit
import SwiftUI

// MARK: - 14-세그먼트 영문·숫자 (날짜/요일용). 지원하지 않는 글자(한글 등)는 Pretendard 로 대체.

enum Seg14 {
    static let t: CGFloat = 0.10      // 획 두께 / 높이 (7-세그먼트와 같은 굵기)
    static let w: CGFloat = 0.60      // 글자 폭 / 높이
    static let sp: CGFloat = 0.24     // 글자 간격 / 높이
    static let space: CGFloat = 0.40  // 공백 폭 / 높이

    //  세그먼트 이름
    //   ─a─
    //  f\j/b      i = 왼위 대각, j = 위 가운데, k = 오른위 대각
    //   g h       g/h = 가운데 왼/오
    //  e/m\c      l = 왼아래 대각, m = 아래 가운데, n = 오른아래 대각
    //   ─d─
    static let map: [Character: String] = [
        "0": "abcdefkl", "1": "bck", "2": "abghed", "3": "abghcd", "4": "fghbc", "5": "afghcd",
        "6": "afedcgh", "7": "abc", "8": "abcdefgh", "9": "abcdfgh",
        "A": "abcefgh", "B": "abcdhjm", "C": "adef", "D": "abcdjm", "E": "adefg", "F": "aefg",
        "G": "acdefh", "H": "bcefgh", "I": "adjm", "J": "bcde", "K": "efgkn", "L": "def",
        "M": "bcefik", "N": "bcefin", "O": "abcdef", "P": "abefgh", "Q": "abcdefn", "R": "abefghn",
        "S": "acdfgh", "T": "ajm", "U": "bcdef", "V": "efkl", "W": "bcefln", "X": "ikln",
        "Y": "ikm", "Z": "adkl", "-": "gh", "/": "kl", ".": "", ",": "", ":": "",
    ]
    static let all = Array("abcdefghijklmn")

    static func isSeg(_ ch: Character) -> Bool { map[ch] != nil }

    private enum Run { case seg(Character), space, text(String) }

    private static func runs(_ s: String) -> [Run] {
        var out: [Run] = []
        var buf = ""
        func flush() { if !buf.isEmpty { out.append(.text(buf)); buf = "" } }
        for ch in s.uppercased() {
            if ch == " " { flush(); out.append(.space) }
            else if isSeg(ch) { flush(); out.append(.seg(ch)) }
            else { buf.append(ch) }
        }
        flush()
        return out
    }

    /// 문자 체계별 기준 글자. 부호를 뺀 글자 몸통의 윤곽 높이를 세그먼트 높이에 맞춘다.
    private static func reference(_ s: String) -> String {
        for u in s.unicodeScalars {
            switch u.value {
            case 0xAC00...0xD7A3, 0x1100...0x11FF: return "월일가"
            case 0x3040...0x30FF, 0x3400...0x9FFF: return "月日年"
            case 0x0400...0x04FF: return "ПНЕ"       // Д·Щ 처럼 아래로 나온 획은 제외
            case 0x0E00...0x0E7F: return "กนม"       // 위아래 모음·성조 제외
            case 0x0900...0x097F: return "कमन"       // 윗줄(시로레카)부터 베이스라인까지
            default: continue
            }
        }
        return "HXE"
    }
    private static var boxes: [String: CGRect] = [:]

    /// 글자 몸통이 세그먼트와 같은 위아래에 오는 글꼴과 베이스라인 위치(윗변 기준).
    static func fallback(_ s: String, h: CGFloat) -> (font: NSFont, baseline: CGFloat) {
        let ref = reference(s)
        let key = Prefs.shared.dateAppLang.rawValue + ref
        let box = boxes[key] ?? TextPath.make(ref, font: Fonts.pretendard(100, weight: .medium)).0.boundingBoxOfPath
        boxes[key] = box
        let size = max(1, 100 * h / max(box.height, 1))
        return (Fonts.pretendard(size, weight: .medium), -box.minY * size / 100)
    }

    /// 글자 몸통 위로 솟는 부호(태국어 성조 등)의 높이. 윗줄과 겹치지 않게 간격을 벌리는 데 쓴다.
    static func overhang(_ s: String, h: CGFloat) -> CGFloat {
        let box = paths(s, x: 0, y: 0, h: h).text.boundingRect
        return box.isNull || box.isEmpty ? 0 : max(0, -box.minY)
    }

    static func width(_ s: String, h: CGFloat) -> CGFloat {
        var x: CGFloat = 0
        var last: CGFloat = 0
        for r in runs(s) {
            switch r {
            case .seg(let c):
                if c == "." || c == "," { x += h * 0.16; last = h * 0.04 }
                else if c == ":" { x += h * 0.24; last = h * 0.04 }
                else { x += h * (w + sp); last = h * sp }
            case .space: x += h * space; last = 0
            case .text(let s):
                x += TextPath.make(s, font: fallback(s, h: h).font).1 + h * 0.12; last = h * 0.12
            }
        }
        return max(0, x - last) + h * Seg.lean
    }

    /// 켜진 세그먼트 · 꺼진 세그먼트 · 대체 글꼴 글자. y 는 글자 윗변.
    static func paths(_ s: String, x: CGFloat, y: CGFloat, h: CGFloat) -> (lit: Path, ghost: Path, text: Path) {
        let lean = Seg.lean
        let tt = h * t
        let W = h * w
        let x0 = tt / 2, x1 = W - tt / 2, y0 = tt / 2, y1 = h - tt / 2, ym = h / 2, xc = W / 2
        let lines: [Character: (CGPoint, CGPoint)] = [
            "a": (CGPoint(x: x0, y: y0), CGPoint(x: x1, y: y0)),
            "d": (CGPoint(x: x0, y: y1), CGPoint(x: x1, y: y1)),
            "f": (CGPoint(x: x0, y: y0), CGPoint(x: x0, y: ym)),
            "e": (CGPoint(x: x0, y: ym), CGPoint(x: x0, y: y1)),
            "b": (CGPoint(x: x1, y: y0), CGPoint(x: x1, y: ym)),
            "c": (CGPoint(x: x1, y: ym), CGPoint(x: x1, y: y1)),
            "g": (CGPoint(x: x0, y: ym), CGPoint(x: xc, y: ym)),
            "h": (CGPoint(x: xc, y: ym), CGPoint(x: x1, y: ym)),
            "j": (CGPoint(x: xc, y: y0), CGPoint(x: xc, y: ym)),
            "m": (CGPoint(x: xc, y: ym), CGPoint(x: xc, y: y1)),
            "i": (CGPoint(x: x0, y: y0), CGPoint(x: xc, y: ym)),
            "k": (CGPoint(x: x1, y: y0), CGPoint(x: xc, y: ym)),
            "l": (CGPoint(x: xc, y: ym), CGPoint(x: x0, y: y1)),
            "n": (CGPoint(x: xc, y: ym), CGPoint(x: x1, y: y1)),
        ]
        var litL = Path(), ghostL = Path(), text = Path()
        var cx = x
        func P(_ p: CGPoint) -> CGPoint { CGPoint(x: cx + p.x + (h - p.y) * lean, y: y + p.y) }
        func addLine(_ path: inout Path, _ k: Character) {
            guard let (p, q) = lines[k] else { return }
            let dx = q.x - p.x, dy = q.y - p.y
            let len = hypot(dx, dy)
            let diag = dx != 0 && dy != 0
            let g = tt * (diag ? 1.25 : 0.85)   // 획 끝 틈
            let ux = dx / len, uy = dy / len
            path.move(to: P(CGPoint(x: p.x + ux * g, y: p.y + uy * g)))
            path.addLine(to: P(CGPoint(x: q.x - ux * g, y: q.y - uy * g)))
        }
        for r in runs(s) {
            switch r {
            case .seg(let c):
                if c == ":" {
                    let d = tt * 1.1
                    for fy in [0.3, 0.75] as [CGFloat] {
                        let p = P(CGPoint(x: h * 0.04, y: h * fy))
                        litL.addPath(Path(CGRect(x: p.x - d / 2, y: p.y - d / 2, width: d, height: d)))
                    }
                    cx += h * 0.24
                    continue
                }
                if c == "." || c == "," {
                    let d = tt * 1.1
                    let p = P(CGPoint(x: h * 0.02, y: h - d / 2))
                    litL.addPath(Path(CGRect(x: p.x - d / 2, y: p.y - d / 2, width: d, height: d)))
                    cx += h * 0.16
                    continue
                }
                let on = map[c] ?? ""
                for k in all { if on.contains(k) { addLine(&litL, k) } else { addLine(&ghostL, k) } }
                cx += h * (w + sp)
            case .space:
                cx += h * space
            case .text(let s):
                let fb = fallback(s, h: h)
                let (p, tw) = TextPath.make(s, font: fb.font)
                text.addPath(Path(p).offsetBy(dx: cx + h * 0.02, dy: y + fb.baseline))
                cx += tw + h * 0.12
            }
        }
        let st = StrokeStyle(lineWidth: tt, lineCap: .round)
        // 사각형(점)은 strokedPath 로 바뀌지 않도록 따로 합침
        return (litL.strokedPath(st), ghostL.strokedPath(st), text)
    }
}
