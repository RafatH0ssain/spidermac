import AppKit
import SpiderCore

final class OverlayWindow: NSWindow {
    init(frame: NSRect) {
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
    /// Zero-copy render callback so AppDelegate remains sole owner of WorldSimulation (no Swift CoW buffer copying!).
    var renderSimulation: ((CGContext, CGRect, Bool) -> Void)?
    var hitTestSpider: ((Vec2) -> Bool)?

    var onDragBegan: ((Vec2) -> Void)?
    var onDragMoved: ((Vec2) -> Void)?
    var onDragEnded: (() -> Void)?

    private var isDraggingSpider = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        self.wantsLayer = true
        self.layerContentsRedrawPolicy = .onSetNeedsDisplay
        self.layer?.drawsAsynchronously = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    var isDarkAppearance: Bool {
        effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    override var isOpaque: Bool { false }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    func cancelActiveDrag() {
        isDraggingSpider = false
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(dirtyRect)
        renderSimulation?(ctx, bounds, isDarkAppearance)
    }

    override func mouseDown(with event: NSEvent) {
        let local = convert(event.locationInWindow, from: nil)
        let pt = Vec2(x: Double(local.x), y: Double(local.y))
        if hitTestSpider?(pt) == true {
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
