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
        "0": "abcdefkl", "1": "bck", "2": "abghed", "3": "abhcd", "4": "fghbc", "5": "afghcd",
        "6": "afedcgh", "7": "abc", "8": "abcdefgh", "9": "abcdfgh",
        "A": "abcefgh", "B": "abcdhjm", "C": "adef", "D": "abcdjm", "E": "adefg", "F": "aefg",
        "G": "acdefh", "H": "bcefgh", "I": "adjm", "J": "bcde", "K": "efgkn", "L": "def",
        "M": "bcefik", "N": "bcefin", "O": "abcdef", "P": "abefgh", "Q": "abcdefn", "R": "abefghn",
        "S": "acdfgh", "T": "ajm", "U": "bcdef", "V": "efkl", "W": "bcefln", "X": "ikln",
        "Y": "ikm", "Z": "adkl", "-": "gh", "/": "kl", ".": "", ",": "",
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

    /// 한글 글자 몸통(월·일 등)의 실제 윤곽 높이가 세그먼트 높이와 같아지도록 맞춘 Pretendard.
    /// 반환: 글꼴과, 글자 몸통이 세그먼트와 같은 위아래에 오도록 하는 베이스라인 위치(윗변 기준).
    private static var hangulBox: CGRect = {
        let (p, _) = TextPath.make("월일가", font: Fonts.pretendard(100, weight: .medium))
        return p.boundingBoxOfPath   // 베이스라인 y=0, 아래쪽 +
    }()
    static func fallback(h: CGFloat) -> (font: NSFont, baseline: CGFloat) {
        let box = hangulBox
        let size = max(1, 100 * h / max(box.height, 1))
        let scale = size / 100
        // 글자 몸통 윗변(box.minY)이 세그먼트 윗변(0)에 오도록
        return (Fonts.pretendard(size, weight: .medium), -box.minY * scale)
    }
    static func fallbackFont(h: CGFloat) -> NSFont { fallback(h: h).font }

    static func width(_ s: String, h: CGFloat) -> CGFloat {
        var x: CGFloat = 0
        var last: CGFloat = 0
        for r in runs(s) {
            switch r {
            case .seg(let c):
                if c == "." || c == "," { x += h * 0.16; last = h * 0.04 }
                else { x += h * (w + sp); last = h * sp }
            case .space: x += h * space; last = 0
            case .text(let s):
                x += TextPath.make(s, font: fallbackFont(h: h)).1 + h * 0.12; last = h * 0.12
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
                let fb = fallback(h: h)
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
