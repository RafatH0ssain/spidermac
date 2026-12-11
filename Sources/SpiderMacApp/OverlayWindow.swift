import AppKit
import SpiderCore

final class OverlayWindow: NSWindow {
    init(screen: NSScreen) {
        let frame = screen.visibleFrame
        super.init(
            contentRect: frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )

        self.isOpaque = false
        self.backgroundColor = .clear
        self.hasShadow = false
        self.level = .floating
        self.ignoresMouseEvents = true
        self.isMovable = false
        self.isReleasedWhenClosed = false
        self.collectionBehavior = [
            .canJoinAllSpaces,
            .stationary,
            .ignoresCycle,
            .fullScreenAuxiliary
        ]
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class SpiderCanvasView: NSView {
    var simulation: WorldSimulation?
    var isDarkAppearance: Bool {
        effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    var onDragBegan: ((Vec2) -> Void)?
    var onDragMoved: ((Vec2) -> Void)?
    var onDragEnded: (() -> Void)?

    private var isDraggingSpider = false

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext,
              let sim = simulation,
              !sim.settings.isHidden else {
            return
        }

        ctx.clear(bounds)
        SpiderRenderer.render(
            simulation: sim,
            in: ctx,
            viewBounds: bounds,
            isDarkMode: isDarkAppearance
        )
    }

    override func mouseDown(with event: NSEvent) {
        let local = convert(event.locationInWindow, from: nil)
        let pt = Vec2(x: Double(local.x), y: Double(local.y))
        if let sim = simulation, sim.isCursorOverSpider(pt) {
            isDraggingSpider = true
            onDragBegan?(pt)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard isDraggingSpider else { return }
        let local = convert(event.locationInWindow, from: nil)
        onDragMoved?(Vec2(x: Double(local.x), y: Double(local.y)))
    }

    override func mouseUp(with event: NSEvent) {
        guard isDraggingSpider else { return }
        isDraggingSpider = false
        onDragEnded?()
    }
}
