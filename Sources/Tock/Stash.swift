import AppKit

/// 시계를 화면 옆으로 던져 숨기기 (PIP 처럼). 숨어 있는 동안 화면 끝에 손잡이만 남음
enum StashSide { case left, right }

enum Stash {
    static let minSpeed: CGFloat = 800     // pt/s. 천천히 옮겨 놓는 것과 구분
    static let reach: CGFloat = 0.3        // 놓은 뒤 이만큼(초) 더 미끄러진다고 봄

    /// 놓았을 때 숨길 쪽. 미끄러져 가운데가 화면 끝을 넘을 만큼 던졌거나, 이미 절반 넘게 밀어 넣었을 때
    static func side(frame f: NSRect, screen vf: NSRect, velocity v: CGVector) -> StashSide? {
        if f.midX > vf.maxX { return .right }
        if f.midX < vf.minX { return .left }
        guard abs(v.dx) >= minSpeed, abs(v.dx) > abs(v.dy) * 1.2 else { return nil }
        let landed = f.midX + v.dx * reach
        return landed > vf.maxX ? .right : landed < vf.minX ? .left : nil
    }
}

/// 끄는 동안의 마지막 움직임으로 놓는 순간의 속도를 잼
struct FlickMeter {
    private var samples: [(t: TimeInterval, p: NSPoint)] = []
    mutating func reset() { samples = [] }
    mutating func add(_ p: NSPoint, at t: TimeInterval) {
        samples.append((t, p))
        samples.removeAll { t - $0.t > 0.12 }
    }
    /// 멈췄다가 놓으면 0 (트랙패드는 손을 뗀 뒤 조금 늦게 놓기가 옴)
    func velocity(at t: TimeInterval) -> CGVector {
        guard let a = samples.first, let b = samples.last, t - b.t < 0.1, b.t - a.t > 0.005 else { return .zero }
        return CGVector(dx: (b.p.x - a.p.x) / (b.t - a.t), dy: (b.p.y - a.p.y) / (b.t - a.t))
    }
}

/// 화면 끝에 남는 손잡이. 누르거나 안쪽으로 당기면 시계가 나오고, 위아래로 끌면 자리를 옮김
final class StashTab: NSView {
    static let width: CGFloat = 22
    var side: StashSide = .right { didSet { needsDisplay = true } }
    var theme: Theme? { didSet { needsDisplay = true } }
    var opacity: CGFloat = 1 { didSet { needsDisplay = true } }
    var release: () -> Void = {}
    /// 위아래로 끈 거리 (처음 자리부터), 놓았는지
    var moved: (CGFloat, Bool) -> Void = { _, _ in }
    private var hover = false { didSet { needsDisplay = true } }
    private var start: NSPoint?
    private var sliding = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { start = NSEvent.mouseLocation; sliding = false }
    override func mouseDragged(with event: NSEvent) {
        guard let s = start else { return }
        let m = NSEvent.mouseLocation, dx = m.x - s.x, dy = m.y - s.y
        if !sliding && (side == .right ? -dx : dx) > 16 { start = nil; release(); return }
        if sliding || abs(dy) > 4 { sliding = true; moved(dy, false) }
    }
    override func mouseUp(with event: NSEvent) {
        guard let s = start else { return }
        start = nil
        if sliding { moved(NSEvent.mouseLocation.y - s.y, true) }
        else if bounds.contains(convert(event.locationInWindow, from: nil)) { release() }
    }
    override func accessibilityPerformPress() -> Bool { release(); return true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hover = true }
    override func mouseExited(with event: NSEvent) { hover = false }
    func reset() { hover = false; start = nil }

    override func draw(_ dirtyRect: NSRect) {
        guard let th = theme else { return }
        // 화면 끝 쪽 모서리는 창 밖으로 내보내 안쪽만 둥글게
        let r: CGFloat = 9
        var b = bounds.insetBy(dx: 0.5, dy: 0.5)
        b.size.width += r + 1
        if side == .left { b.origin.x -= r + 1 }
        let plate = NSBezierPath(roundedRect: b, xRadius: r, yRadius: r)
        NSColor(th.bg).withAlphaComponent(hover ? 1 : max(opacity, 0.7)).setFill()
        plate.fill()
        NSColor(th.fg).withAlphaComponent(hover ? 0.7 : 0.35).setStroke()
        plate.lineWidth = 1
        plate.stroke()
        // 시계가 나올 쪽을 가리키는 꺾쇠
        let d: CGFloat = side == .right ? 1 : -1, c = NSPoint(x: bounds.midX, y: bounds.midY)
        let arrow = NSBezierPath()
        arrow.move(to: NSPoint(x: c.x + 2.5 * d, y: c.y + 6))
        arrow.line(to: NSPoint(x: c.x - 2.5 * d, y: c.y))
        arrow.line(to: NSPoint(x: c.x + 2.5 * d, y: c.y - 6))
        arrow.lineWidth = 2
        arrow.lineCapStyle = .round
        arrow.lineJoinStyle = .round
        NSColor(th.fg).withAlphaComponent(hover ? 1 : 0.8).setStroke()
        arrow.stroke()
    }
}
