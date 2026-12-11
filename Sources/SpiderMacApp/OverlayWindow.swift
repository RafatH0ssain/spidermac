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
        self.hidesOnDeactivate = false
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
    var onDragDelta: ((Vec2) -> Void)?
    var onDragEnded: (() -> Void)?

    // Native MacBook Trackpad Gesture Callbacks
    var onPinchMagnify: ((Double) -> Void)?
    var onTwistRotate: ((Double, Vec2) -> Void)?
    var onTrackpadDoubleTap: ((Vec2) -> Void)?

    private var isDraggingSpider = false
    private(set) var isTwoFingerDragging = false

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
        isTwoFingerDragging = false
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(dirtyRect)
        renderSimulation?(ctx, bounds, isDarkAppearance)
    }

    // MARK: - Option-Drag (Mouse)

    override func mouseDown(with event: NSEvent) {
        guard event.modifierFlags.contains(.option) else { return }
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

    // MARK: - Native MacBook Trackpad Gestures

    /// 2-Finger Trackpad Drag: behaves identically to Option-drag (grabs spider or bug, drags smoothly, releases on lift!).
    override func scrollWheel(with event: NSEvent) {
        // Only respond to real trackpad precise gestures; ignore momentum coasting after finger lift
        guard event.hasPreciseScrollingDeltas, event.momentumPhase.isEmpty else {
            return
        }

        let local = convert(event.locationInWindow, from: nil)
        let pt = Vec2(x: Double(local.x), y: Double(local.y))

        switch event.phase {
        case .began:
            if !isDraggingSpider && hitTestSpider?(pt) == true {
                isTwoFingerDragging = true
                onDragBegan?(pt)
            }
        case .changed:
            if !isTwoFingerDragging && !isDraggingSpider && hitTestSpider?(pt) == true {
                isTwoFingerDragging = true
                onDragBegan?(pt)
            }
            if isTwoFingerDragging {
                let invert: Double = event.isDirectionInvertedFromDevice ? 1.0 : -1.0
                let dx = Double(event.scrollingDeltaX) * 1.4 * invert
                let dy = -Double(event.scrollingDeltaY) * 1.4 * invert
                onDragDelta?(Vec2(x: dx, y: dy))
            }
        case .ended, .cancelled:
            if isTwoFingerDragging {
                isTwoFingerDragging = false
                onDragEnded?()
            }
        default:
            break
        }
    }

    /// 2-Finger Pinch: smoothly resizes the spider live!
    override func magnify(with event: NSEvent) {
        onPinchMagnify?(Double(event.magnification))
    }

    /// 2-Finger Twist: spins the spider playfully!
    override func rotate(with event: NSEvent) {
        let local = convert(event.locationInWindow, from: nil)
        onTwistRotate?(Double(event.rotation), Vec2(x: Double(local.x), y: Double(local.y)))
    }

    /// 2-Finger Double-Tap: triggers a playful leap or species quirk!
    override func smartMagnify(with event: NSEvent) {
        let local = convert(event.locationInWindow, from: nil)
        onTrackpadDoubleTap?(Vec2(x: Double(local.x), y: Double(local.y)))
    }
}
