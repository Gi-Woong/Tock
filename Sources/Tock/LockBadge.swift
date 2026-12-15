import AppKit
import SwiftUI

/// 잠근 시계의 오른쪽 위에 뜨는 작은 자물쇠. 시계는 클릭을 통과시키므로 따로 작은 창에 두고, 두 번 연속 클릭하면 풀림
final class LockBadge: NSView {
    let unlock: () -> Void
    var color: NSColor = .white { didSet { needsDisplay = true } }
    var iconSize: CGFloat = 10 { didSet { needsDisplay = true } }
    var inset: CGFloat = 5 { didSet { needsDisplay = true } }
    private var hover = false { didSet { needsDisplay = true } }

    init(unlock: @escaping () -> Void) {
        self.unlock = unlock
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        if event.clickCount == 2, bounds.contains(convert(event.locationInWindow, from: nil)) { unlock() }
    }
    override func accessibilityPerformPress() -> Bool { unlock(); return true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hover = true }
    override func mouseExited(with event: NSEvent) { hover = false }
    func reset() { hover = false }

    override func draw(_ dirtyRect: NSRect) {
        guard let p = F7.path("lock_fill"), let ctx = NSGraphicsContext.current?.cgContext else { return }
        let k = iconSize / 56
        ctx.translateBy(x: bounds.maxX - inset - iconSize, y: inset)
        ctx.scaleBy(x: k, y: k)
        ctx.addPath(p)
        ctx.setFillColor(color.withAlphaComponent(hover ? 1 : 0.65).cgColor)
        ctx.fillPath()
    }
}
