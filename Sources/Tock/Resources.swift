import AppKit
import CoreText
import SwiftUI

// MARK: - Fonts

enum Fonts {
    /// 앱 번들(Contents/Resources/Fonts) 또는 개발 중 소스 폴더의 Resources/Fonts 를 등록한다.
    static func registerAll() {
        var dirs: [URL] = []
        if let r = Bundle.main.resourceURL { dirs.append(r.appendingPathComponent("Fonts")) }
        let src = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Resources/Fonts")
        dirs.append(src)
        for dir in dirs {
            guard let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { continue }
            for f in files where ["ttf", "otf"].contains(f.pathExtension.lowercased()) {
                CTFontManagerRegisterFontsForURL(f as CFURL, .process, nil)
            }
            if !files.isEmpty { break }
        }
    }

    /// Pretendard(고정폭 숫자). 없으면 시스템 폰트.
    static func pretendard(_ size: CGFloat, weight: NSFont.Weight = .semibold) -> NSFont {
        let name = weight == .medium ? "Pretendard-Medium" : "Pretendard-SemiBold"
        let base = NSFont(name: name, size: size) ?? .systemFont(ofSize: size, weight: weight)
        let desc = base.fontDescriptor.addingAttributes([
            .featureSettings: [[
                NSFontDescriptor.FeatureKey.typeIdentifier: kNumberSpacingType,
                NSFontDescriptor.FeatureKey.selectorIdentifier: kMonospacedNumbersSelector,
            ]]
        ])
        return NSFont(descriptor: desc, size: size) ?? base
    }

    static func textWidth(_ s: String, _ font: NSFont) -> CGFloat {
        (s as NSString).size(withAttributes: [.font: font]).width
    }
}

// MARK: - Framework7 Icons (글리프 이름으로 벡터 경로 추출)

enum F7 {
    private static var cache: [String: CGPath] = [:]
    private static var font: CTFont? = {
        Fonts.registerAll()
        let f = CTFontCreateWithName("Framework7-Icons" as CFString, 56, nil)
        return CTFontCopyPostScriptName(f) as String == "Framework7-Icons" ? f : nil
    }()

    /// 56×56 상자 안에 y-아래 방향으로 뒤집어 둔 아이콘 경로
    static func path(_ name: String) -> CGPath? {
        if let p = cache[name] { return p }
        guard let font else { return nil }
        let g = CTFontGetGlyphWithName(font, name as CFString)
        guard g != 0, let raw = CTFontCreatePathForGlyph(font, g, nil) else { return nil }
        // 글리프 좌표(y 위로) → 56 상자(y 아래로). 베이스라인은 글꼴 단위 기준으로 56 상자 하단 근처.
        let ascent = CTFontGetAscent(font)
        var t = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: ascent)
        let flipped = raw.copy(using: &t) ?? raw
        // 실제 경계 상자 중심을 28,28 로
        let bb = flipped.boundingBoxOfPath
        var c = CGAffineTransform(translationX: 28 - bb.midX, y: 28 - bb.midY)
        let centered = flipped.copy(using: &c) ?? flipped
        cache[name] = centered
        return centered
    }

    /// 메뉴·툴바용 템플릿 NSImage
    static func image(_ name: String, size: CGFloat = 16, color: NSColor = .black, template: Bool = true) -> NSImage? {
        guard let p = path(name) else { return nil }
        let img = NSImage(size: NSSize(width: size, height: size), flipped: true) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let k = rect.width / 56
            ctx.scaleBy(x: k, y: k)
            ctx.addPath(p)
            ctx.setFillColor(color.cgColor)
            ctx.fillPath()
            return true
        }
        img.isTemplate = template
        return img
    }

    /// 설정 탭용 아이콘. 글리프마다 다른 여백을 빼고 실제 윤곽을 같은 크기로 맞춤
    /// (높이 20pt, 키보드처럼 가로로 긴 것은 폭 25pt 까지). 그림 상자는 모두 28×24 로 같다.
    static func tabImage(_ name: String) -> NSImage? {
        guard let p = path(name) else { return nil }
        let bb = p.boundingBoxOfPath
        let k = min(20 / bb.height, 25 / bb.width)
        let img = NSImage(size: NSSize(width: 28, height: 24), flipped: true) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.translateBy(x: rect.midX, y: rect.midY)
            ctx.scaleBy(x: k, y: k)
            ctx.translateBy(x: -bb.midX, y: -bb.midY)
            ctx.addPath(p)
            ctx.setFillColor(NSColor.black.cgColor)
            ctx.fillPath()
            return true
        }
        img.isTemplate = true
        return img
    }
}

/// SwiftUI 아이콘 뷰
struct F7Icon: View {
    let name: String
    var size: CGFloat = 16
    var body: some View {
        F7Shape(name: name).frame(width: size, height: size)
    }
}

struct F7Shape: Shape {
    let name: String
    func path(in rect: CGRect) -> Path {
        guard let p = F7.path(name) else { return Path() }
        let k = min(rect.width, rect.height) / 56
        return Path(p).applying(CGAffineTransform(scaleX: k, y: k).translatedBy(x: rect.minX / k, y: rect.minY / k))
    }
}
