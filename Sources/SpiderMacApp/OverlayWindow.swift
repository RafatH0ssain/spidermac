import AppKit
import SpiderCore

final class OverlayWindow: NSPanel {
    init(frame: NSRect) {
        super.init(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        self.isFloatingPanel = true
        self.becomesKeyOnlyIfNeeded = true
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

    // Picking her up must not take the keyboard from the app underneath.
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    // Allow top-anchored overlays to extend up to screen.frame.maxY alongside the MacBook notch.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}

final class SpiderCanvasView: NSView {
    /// The callbacks read the simulation in place; AppDelegate is its only owner.
    var renderWeb: ((CGContext, CGRect, Bool) -> Void)?
    var renderLive: ((CGContext, CGRect, Bool) -> Void)? {
        didSet { liveView.render = renderLive }
    }
    var hitTestSpider: ((Vec2) -> Bool)?
    private var liveView: SpiderLiveView!

    var onDragBegan: ((Vec2) -> Void)?
    var onDragMoved: ((Vec2) -> Void)?
    var onDragDelta: ((Vec2) -> Void)?
    var onDragEnded: (() -> Void)?

    var onResize: ((Double) -> Void)?
    var onTurn: ((Double, Vec2) -> Void)?
    var onTrackpadDoubleTap: ((Vec2) -> Void)?

    private var isDraggingSpider = false
    private(set) var isTwoFingerDragging = false
    private var slideGesture: SlideGesture?
    var isSliding: Bool { slideGesture != nil }
    func endSlide() { slideGesture = nil }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        self.wantsLayer = true
        self.layerContentsRedrawPolicy = .onSetNeedsDisplay
        self.layer?.drawsAsynchronously = true
        self.liveView = SpiderLiveView(frame: bounds)
        self.liveView.autoresizingMask = [.width, .height]
        addSubview(liveView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    var isDarkAppearance: Bool {
        effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    override var isOpaque: Bool { false }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshAll()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        refreshAll()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        refreshAll()
    }

    func cancelActiveDrag() {
        isDraggingSpider = false
        isTwoFingerDragging = false
        slideGesture = nil
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(dirtyRect)
        renderWeb?(ctx, bounds, isDarkAppearance)
    }

    func refreshAll() {
        needsDisplay = true
        liveView.needsDisplay = true
    }

    func refreshWeb() {
        needsDisplay = true
    }

    func refreshLive() {
        liveView.needsDisplay = true
    }

    // MARK: - Option / Command drag

    override func mouseDown(with event: NSEvent) {
        guard event.modifierFlags.contains(.option) || event.modifierFlags.contains(.command) else { return }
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

    // MARK: - Trackpad

    /// Two-finger drag, same as an Option-drag.
    /// Follows the fingers whichever way the user has scrolling set.
    static func dragDelta(for event: NSEvent) -> Vec2 {
        let speed = event.isDirectionInvertedFromDevice ? 1.15 : -1.15
        return Vec2(x: Double(event.scrollingDeltaX) * speed, y: Double(event.scrollingDeltaY) * -speed)
    }

    override func scrollWheel(with event: NSEvent) {
        // Trackpads only, and ignore the coasting after the fingers lift.
        guard event.hasPreciseScrollingDeltas, event.momentumPhase.isEmpty else {
            return
        }

        let local = convert(event.locationInWindow, from: nil)
        let pt = Vec2(x: Double(local.x), y: Double(local.y))

        if !isTwoFingerDragging, !isDraggingSpider, !event.modifierFlags.isDisjoint(with: [.option, .command]) {
            slide(event, at: pt)
            return
        }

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
                onDragDelta?(Self.dragDelta(for: event))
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

    private func slide(_ event: NSEvent, at pt: Vec2) {
        if event.phase == .began { slideGesture = hitTestSpider?(pt) == true ? SlideGesture() : nil }
        guard event.phase == .began || event.phase == .changed else {
            slideGesture = nil
            return
        }
        switch slideGesture?.add(Self.dragDelta(for: event)) {
        case .resize(let amount): onResize?(amount)
        case .turn(let degrees): onTurn?(degrees, pt)
        case nil: break
        }
    }

    /// Two-finger double-tap to poke.
    override func smartMagnify(with event: NSEvent) {
        let local = convert(event.locationInWindow, from: nil)
        onTrackpadDoubleTap?(Vec2(x: Double(local.x), y: Double(local.y)))
    }
}

private final class SpiderLiveView: NSView {
    var render: ((CGContext, CGRect, Bool) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        layer?.drawsAsynchronously = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isOpaque: Bool { false }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(dirtyRect)
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        render?(ctx, bounds, isDark)
    }
}

/// Two fingers sliding while ⌥ or ⌘ is held. macOS keeps pinch and twist for the app in front,
/// which SpiderMac never is, but scrolling reaches any app under the pointer.
struct SlideGesture {
    enum Change {
        case resize(Double)
        case turn(degrees: Double)
    }

    private var travel = Vec2.zero
    private var resizes: Bool?

    /// Takes how far the fingers moved, in points with y up. The first few points decide what the whole slide does.
    mutating func add(_ step: Vec2) -> Change? {
        if resizes == nil {
            travel += step
            guard travel.length >= 6 else { return nil }
            resizes = abs(travel.y) >= abs(travel.x)
        }
        return resizes == true ? .resize(step.y / 280) : .turn(degrees: -step.x * 0.8)
    }
}
