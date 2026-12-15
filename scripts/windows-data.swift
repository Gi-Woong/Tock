// 맥 소스에서 윈도우 버전이 쓸 데이터를 뽑는다: 번역표, 국가 이름, 아이콘 경로.
// 사용법: swift scripts/windows-data.swift   (저장소 루트에서)
import CoreText
import Foundation

func matches(_ pattern: String, _ s: String) -> [[String]] {
    let re = try! NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines, .dotMatchesLineSeparators])
    let ns = s as NSString
    return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).map { m in
        (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0)) }
    }
}
let langs = ["ko", "en", "ja", "zh-Hans", "zh-Hant", "es", "fr", "de", "it", "pt-BR", "ru", "hi", "th"]
let locales = ["ko_KR", "en_US", "ja_JP", "zh_Hans_CN", "zh_Hant_TW", "es_ES", "fr_FR", "de_DE", "it_IT", "pt_BR", "ru_RU", "hi_IN", "th_TH"]

// 번역표: 한국어 키 + 12개 언어
let loc = try! String(contentsOfFile: "Sources/Tock/Localization.swift", encoding: .utf8)
let table = String(loc[loc.range(of: "static let table")!.lowerBound...])
var rows = [langs.joined(separator: "\t")]
for m in matches(#"^\s*"([^"]+)"\s*:\s*\[(.*?)\],\s*$"#, table) {
    let vals = matches(#""([^"]*)""#, m[2]).map { $0[1] }
    precondition(vals.count == 12, m[1])
    rows.append(([m[1]] + vals).joined(separator: "\t"))
}
try! (rows.joined(separator: "\n") + "\n").write(toFile: "windows/Data/strings.tsv", atomically: true, encoding: .utf8)

// 국가 이름
let wz = try! String(contentsOfFile: "Sources/Tock/WorldZone.swift", encoding: .utf8)
var regions: [String] = []
for m in matches(#"region: "([A-Z]+)""#, wz) where !regions.contains(m[1]) { regions.append(m[1]) }
let names = regions.map { r in ([r] + locales.map { Locale(identifier: $0).localizedString(forRegionCode: r)! }).joined(separator: "\t") }
try! (names.joined(separator: "\n") + "\n").write(toFile: "windows/Data/countries.tsv", atomically: true, encoding: .utf8)

// 아이콘: Framework7 Icons 글리프 → 중심이 (0,0)인 SVG 경로 (56 단위)
let url = URL(fileURLWithPath: "Resources/Fonts/Framework7Icons-Regular.ttf") as CFURL
let font = CTFontCreateWithFontDescriptor((CTFontManagerCreateFontDescriptorsFromURL(url) as! [CTFontDescriptor])[0], 56, nil)
var icons: [String] = []
for name in ["stopwatch", "stopwatch_fill", "lock", "lock_fill", "calendar", "gear_alt", "xmark", "minus", "plus", "globe", "paintbrush", "keyboard", "info_circle",
             "clock", "timer", "alarm", "bell", "bell_fill", "play_fill", "pause_fill", "flag_fill", "arrow_counterclockwise", "slider_horizontal_3", "chevron_down"] {
    let p = CTFontCreatePathForGlyph(font, CTFontGetGlyphWithName(font, name as CFString), nil)!
    let bb = p.boundingBoxOfPath
    func f(_ q: CGPoint) -> String { String(format: "%.2f,%.2f", q.x - bb.midX, bb.midY - q.y) }
    var d = "F1"
    p.applyWithBlock { e in
        let q = e.pointee.points
        switch e.pointee.type {
        case .moveToPoint: d += " M" + f(q[0])
        case .addLineToPoint: d += " L" + f(q[0])
        case .addQuadCurveToPoint: d += " Q" + f(q[0]) + " " + f(q[1])
        case .addCurveToPoint: d += " C" + f(q[0]) + " " + f(q[1]) + " " + f(q[2])
        default: d += " Z"
        }
    }
    icons.append(name + "\t" + d)
}
try! (icons.joined(separator: "\n") + "\n").write(toFile: "windows/Data/icons.tsv", atomically: true, encoding: .utf8)
print("strings \(rows.count - 1), countries \(names.count), icons \(icons.count)")
