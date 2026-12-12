import AppKit
import SwiftUI
import SpiderCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var studioController: SpiderStudioWindowController?
    private var overlayWindow: OverlayWindow?
    private var canvasView: SpiderCanvasView?
    private var webSnapshot = SpiderRenderer.WebSnapshot()
    private var pendingSaveWorkItem: DispatchWorkItem?

    private var simulation: WorldSimulation!
    private var viewModel: SpiderAppViewModel!
    private var tickTimer: Timer?
    private var screenShareTimer: Timer?
    private var isTimerHighRate: Bool = false
    private var lastTickTime: CFTimeInterval = CACurrentMediaTime()
    private var statsSyncCounter: Int = 0
    private var isAutoHiddenForFullscreen: Bool = false
    private var isDraggingSpider: Bool = false
    private var isGlobalTwoFingerDragging: Bool = false
    private var isExpandedForDrag: Bool = false
    private var preDragWindowFrame: NSRect? = nil
    private var observerTokens: [NSObjectProtocol] = []
    private var trackpadMonitor: Any? = nil
    private var lastSavedStats: SpiderStats = SpiderStats()
    private let systemBridge = MacOSSystemBridge()
    private var windowEdgeCheckCounter: Int = 0

    private let settingsKey = "spidermac.settings.v2"
    private let statsKey = "spidermac.stats.v2"

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let savedSettings = loadSettings()
        let savedStats = loadStats()
        self.lastSavedStats = savedStats
        let overlayRect = computeOverlayFrame(for: savedSettings) ?? NSRect(x: 0, y: 0, width: 400, height: 400)
        let localBounds = Rect2(x: 0, y: 0, width: Double(overlayRect.width), height: Double(overlayRect.height))
        let notchRect = computeNotchRect(in: overlayRect, territorySpan: savedSettings.territorySpan)

        simulation = WorldSimulation(
            bounds: localBounds,
            settings: savedSettings,
            stats: savedStats,
            prebuildWebFraction: 0.25,
            notchRect: notchRect
        )
        simulation.reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        viewModel = SpiderAppViewModel(settings: savedSettings, stats: savedStats)
        studioController = SpiderStudioWindowController(viewModel: viewModel)
        setupViewModelCallbacks()
        setupOverlayWindow(frame: overlayRect)
        setupMenuBarItem()
        setupGlobalHotkeys()
        setupTrackpadMonitor()
        observeSystemEvents()
        updateTimerCadence()
        updateScreenShareTimer()
    }

    func applicationWillTerminate(_ notification: Notification) {
        tickTimer?.invalidate()
        tickTimer = nil
        screenShareTimer?.invalidate()
        screenShareTimer = nil
        systemBridge.unregisterGlobalHotkeys()
        if let monitor = trackpadMonitor {
            NSEvent.removeMonitor(monitor)
            trackpadMonitor = nil
        }
        for token in observerTokens {
            NotificationCenter.default.removeObserver(token)
            NSWorkspace.shared.notificationCenter.removeObserver(token)
        }
        observerTokens.removeAll()
        pendingSaveWorkItem?.cancel()
        pendingSaveWorkItem = nil
        if let sim = simulation {
            saveSettings(sim.settings)
            saveStats(sim.stats)
        }
    }

    // MARK: - Territory Window Sizing (Minimal VRAM Footprint, Safe Multi-Monitor)

    private func computeOverlayFrame(for settings: SpiderSettings) -> NSRect? {
        guard let mainScreen = overlayWindow?.screen ?? NSScreen.screens.first ?? NSScreen.main else { return nil }
        let vf = mainScreen.visibleFrame

        switch settings.territorySpan {
        case .corner:
            let size = min(400.0, min(vf.width, vf.height) * 0.65)
            let x = settings.homeCorner.isLeft ? vf.minX : (vf.maxX - size)
            let y = settings.homeCorner.isTop ? (vf.maxY - size) : vf.minY
            return NSRect(x: x, y: y, width: size, height: size)

        case .halfTop:
            let w = vf.width * 0.54
            let h = min(380.0, vf.height * 0.52)
            let x = settings.homeCorner.isLeft ? vf.minX : (vf.maxX - w)
            let y = settings.homeCorner.isTop ? (vf.maxY - h) : vf.minY
            return NSRect(x: x, y: y, width: w, height: h)

        case .fullTop:
            let h = min(380.0, vf.height * 0.52)
            let y = settings.homeCorner.isTop ? (vf.maxY - h) : vf.minY
            return NSRect(x: vf.minX, y: y, width: vf.width, height: h)

        case .allMonitors:
            let screens = NSScreen.screens
            guard !screens.isEmpty else { return nil }
            var minX = vf.minX
            var maxX = vf.maxX
            var minTopY = vf.maxY
            var maxTopY = vf.maxY
            var minBottomY = vf.minY
            var maxBottomY = vf.minY
            for sc in screens {
                minX = min(minX, sc.visibleFrame.minX)
                maxX = max(maxX, sc.visibleFrame.maxX)
                minTopY = min(minTopY, sc.visibleFrame.maxY)
                maxTopY = max(maxTopY, sc.visibleFrame.maxY)
                minBottomY = min(minBottomY, sc.visibleFrame.minY)
                maxBottomY = max(maxBottomY, sc.visibleFrame.minY)
            }
            let bandH = min(380.0, vf.height * 0.52)
            if settings.homeCorner.isTop {
                let bottomY = minTopY - bandH
                return NSRect(x: minX, y: bottomY, width: maxX - minX, height: maxTopY - bottomY)
            } else {
                let topY = maxBottomY + bandH
                return NSRect(x: minX, y: minBottomY, width: maxX - minX, height: topY - minBottomY)
            }
        }
    }

    private func screenContainingCursor() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(mouse) } ?? overlayWindow?.screen ?? NSScreen.main ?? NSScreen.screens.first
    }

    /// Detects the MacBook display camera notch in overlay-local coordinates using native AppKit safeAreaInsets & auxiliaryTop areas.
    private func computeNotchRect(in overlayFrame: NSRect, territorySpan: TerritorySpan) -> Rect2? {
        let screens: [NSScreen]
        if territorySpan == .allMonitors {
            screens = NSScreen.screens
        } else if let target = overlayWindow?.screen ?? NSScreen.screens.first ?? NSScreen.main {
            screens = [target]
        } else {
            screens = []
        }

        for screen in screens {
            let topInset = screen.safeAreaInsets.top
            guard topInset > 4.0,
                  let auxLeft = screen.auxiliaryTopLeftArea,
                  let auxRight = screen.auxiliaryTopRightArea else {
                continue
            }
            let notchMinX = auxLeft.maxX
            let notchMaxX = auxRight.minX
            guard notchMaxX - notchMinX > 20.0 else { continue }
            let notchBottomY = screen.frame.maxY - topInset
            let globalNotch = NSRect(x: notchMinX, y: notchBottomY, width: notchMaxX - notchMinX, height: topInset)
            let expandedOverlay = overlayFrame.insetBy(dx: 0, dy: -topInset - 6)
            guard expandedOverlay.intersects(globalNotch) else { continue }
            return Rect2(
                x: Double(globalNotch.minX - overlayFrame.minX),
                y: Double(globalNotch.minY - overlayFrame.minY),
                width: Double(globalNotch.width),
                height: Double(globalNotch.height)
            )
        }
        return nil
    }

    private func cancelActiveDrag() {
        canvasView?.cancelActiveDrag()
        isGlobalTwoFingerDragging = false
        if isDraggingSpider {
            isDraggingSpider = false
            _ = simulation.endInteractiveDrag()
        }
        overlayWindow?.ignoresMouseEvents = true
        if isExpandedForDrag, let restore = preDragWindowFrame, let window = overlayWindow {
            let delta = Vec2(
                x: Double(window.frame.origin.x - restore.origin.x),
                y: Double(window.frame.origin.y - restore.origin.y)
            )
            isExpandedForDrag = false
            preDragWindowFrame = nil
            window.setFrame(restore, display: false)
            simulation.shiftOrigin(
                by: delta,
                newBounds: Rect2(x: 0, y: 0, width: Double(restore.width), height: Double(restore.height))
            )
        }
    }

    // MARK: - Setup

    private func setupViewModelCallbacks() {
        viewModel.onSettingsChanged = { [weak self] newSettings in
            guard let self else { return }
            let oldSettings = self.simulation.settings
            if (!newSettings.interactiveDragEnabled && self.isDraggingSpider && !self.isGlobalTwoFingerDragging) ||
               (!newSettings.trackpadGesturesEnabled && self.isGlobalTwoFingerDragging) {
                self.cancelActiveDrag()
            }

            let needsResize =
                oldSettings.homeCorner != newSettings.homeCorner ||
                oldSettings.territorySpan != newSettings.territorySpan

            if needsResize, let newFrame = self.computeOverlayFrame(for: newSettings) {
                self.isExpandedForDrag = false
                self.preDragWindowFrame = nil
                self.overlayWindow?.setFrame(newFrame, display: false)
                self.simulation.bounds = Rect2(x: 0, y: 0, width: Double(newFrame.width), height: Double(newFrame.height))
                self.simulation.notchRect = self.computeNotchRect(in: newFrame, territorySpan: newSettings.territorySpan)
            }

            self.simulation.applySettings(newSettings)
            self.scheduleSaveSettings(newSettings)
            if oldSettings.windowEdgeWebbing != newSettings.windowEdgeWebbing {
                self.syncWindowEdgeTethers()
            }
            if oldSettings.autoHideFullscreen != newSettings.autoHideFullscreen ||
               oldSettings.autoHideScreenShare != newSettings.autoHideScreenShare {
                self.updateFullscreenAutoHide()
                self.updateScreenShareTimer()
            }
            self.updateOverlayVisibility()
            self.updateTimerCadence()
            self.canvasView?.refreshAll()
        }

        viewModel.onOpenStudio = { [weak self] in
            guard let self else { return }
            self.popover?.performClose(nil)
            self.studioController?.show()
        }

        viewModel.onSpawnBug = { [weak self] kind in
            guard let self else { return }
            _ = self.simulation.spawnBug(kind: kind)
            self.updateTimerCadence()
            self.canvasView?.refreshAll()
        }

        viewModel.onSetWebFill = { [weak self] fraction in
            guard let self else { return }
            self.simulation.setWebFill(fraction)
            self.updateTimerCadence()
            self.canvasView?.refreshAll()
        }

        viewModel.onQuit = {
            NSApp.terminate(nil)
        }
    }

    private func setupOverlayWindow(frame: NSRect) {
        let window = OverlayWindow(frame: frame)
        let canvas = SpiderCanvasView(frame: NSRect(origin: .zero, size: frame.size))
        canvas.autoresizingMask = [.width, .height]

        // Closures use the simulation directly without copying, so AppDelegate stays the sole owner of WorldSimulation.
        canvas.renderWeb = { [weak self] ctx, _, isDark in
            guard let self, !self.simulation.settings.isHidden else { return }
            SpiderRenderer.renderWeb(
                simulation: self.simulation,
                in: ctx,
                isDarkMode: isDark
            )
        }
        canvas.renderLive = { [weak self] ctx, _, isDark in
            guard let self, !self.simulation.settings.isHidden else { return }
            SpiderRenderer.renderLive(
                simulation: self.simulation,
                in: ctx,
                isDarkMode: isDark
            )
        }
        canvas.hitTestSpider = { [weak self] pt in
            self?.simulation.isCursorOverDraggable(pt) ?? false
        }

        canvas.onDragBegan = { [weak self] pt in
            guard let self, let window = self.overlayWindow, let screen = self.screenContainingCursor() else { return }
            self.isDraggingSpider = true
            if self.simulation.settings.hapticsEnabled {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            }

            // Expand to full screen when dragging a spider (or bug) so the user can drag freely.
            let oldFrame = window.frame
            if !self.isExpandedForDrag {
                self.preDragWindowFrame = oldFrame
            }
            var fullFrame = screen.visibleFrame.union(oldFrame)
            if self.simulation.settings.territorySpan == .allMonitors {
                for sc in NSScreen.screens {
                    fullFrame = fullFrame.union(sc.visibleFrame)
                }
            }

            if oldFrame != fullFrame {
                let delta = Vec2(
                    x: Double(oldFrame.origin.x - fullFrame.origin.x),
                    y: Double(oldFrame.origin.y - fullFrame.origin.y)
                )
                self.isExpandedForDrag = true
                window.setFrame(fullFrame, display: false)
                self.simulation.shiftOrigin(
                    by: delta,
                    newBounds: Rect2(x: 0, y: 0, width: Double(fullFrame.width), height: Double(fullFrame.height))
                )
                self.simulation.beginInteractiveDrag(at: pt + delta)
            } else {
                self.simulation.beginInteractiveDrag(at: pt)
            }
            self.updateTimerCadence()
            self.canvasView?.refreshAll()
        }

        canvas.onDragMoved = { [weak self] _ in
            guard let self, let window = self.overlayWindow else { return }
            let globalPt = NSEvent.mouseLocation
            let localPt = Vec2(
                x: Double(globalPt.x - window.frame.origin.x),
                y: Double(globalPt.y - window.frame.origin.y)
            )
            self.simulation.updateInteractiveDrag(to: localPt)
            self.canvasView?.refreshAll()
        }

        canvas.onDragDelta = { [weak self] delta in
            guard let self else { return }
            let currentPos = self.simulation.activeDraggedPosition
            let next = self.simulation.bounds.clamped(currentPos + delta, inset: 12)
            self.simulation.updateInteractiveDrag(to: next)
            self.canvasView?.refreshAll()
        }

        canvas.onPinchMagnify = { [weak self] mag in
            guard let self, self.simulation.settings.trackpadGesturesEnabled else { return }
            let nextScale = Math2D.clamp(self.simulation.settings.sizeScale + mag * 0.65, min: 0.7, max: 1.5)
            self.viewModel.update(animated: false) { $0.sizeScale = nextScale }
        }

        canvas.onTwistRotate = { [weak self] degrees, pt in
            guard let self, self.simulation.settings.trackpadGesturesEnabled else { return }
            let radians = degrees * .pi / 180.0
            self.simulation.rotateSpider(by: radians * 1.4, near: pt)
            self.updateTimerCadence()
            self.canvasView?.refreshAll()
        }

        canvas.onTrackpadDoubleTap = { [weak self] pt in
            guard let self, self.simulation.settings.trackpadGesturesEnabled else { return }
            if self.simulation.settings.hapticsEnabled {
                NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
            }
            self.simulation.triggerPlayfulReaction(near: pt)
            self.updateTimerCadence()
            self.canvasView?.refreshAll()
        }

        canvas.onDragEnded = { [weak self] in
            guard let self, let window = self.overlayWindow else { return }
            self.isDraggingSpider = false
            self.isGlobalTwoFingerDragging = false
            window.ignoresMouseEvents = true

            let wasSpiderDrag = (self.simulation.draggedBugId == nil)
            let dropLocal = self.simulation.activeDraggedPosition
            let dropGlobal = NSPoint(
                x: window.frame.origin.x + CGFloat(dropLocal.x),
                y: window.frame.origin.y + CGFloat(dropLocal.y)
            )
            let dropScreen = NSScreen.screens.first { $0.frame.contains(dropGlobal) } ?? self.screenContainingCursor()

            if wasSpiderDrag && self.simulation.settings.stayWhereDropped, let screen = dropScreen {
                let vf = screen.visibleFrame
                let boxSize = min(400.0, min(vf.width, vf.height) * 0.65)
                let newX = max(vf.minX, min(vf.maxX - boxSize, dropGlobal.x - boxSize * 0.5))
                let newY = max(vf.minY, min(vf.maxY - boxSize, dropGlobal.y - boxSize * 0.5))
                let newFrame = NSRect(x: newX, y: newY, width: boxSize, height: boxSize)
                let localDrop = Vec2(x: Double(dropGlobal.x - newX), y: Double(dropGlobal.y - newY))

                self.isExpandedForDrag = false
                self.preDragWindowFrame = nil
                window.setFrame(newFrame, display: false)
                self.simulation.settleWebAtDropPoint(
                    localDrop,
                    newBounds: Rect2(x: 0, y: 0, width: Double(boxSize), height: Double(boxSize))
                )
            } else {
                _ = self.simulation.endInteractiveDrag()
                // If we dragged a bug (not the spider), immediately shrink window back to lean territory frame
                if !wasSpiderDrag, self.isExpandedForDrag, let restore = self.preDragWindowFrame {
                    let delta = Vec2(
                        x: Double(window.frame.origin.x - restore.origin.x),
                        y: Double(window.frame.origin.y - restore.origin.y)
                    )
                    self.isExpandedForDrag = false
                    self.preDragWindowFrame = nil
                    window.setFrame(restore, display: false)
                    self.simulation.shiftOrigin(
                        by: delta,
                        newBounds: Rect2(x: 0, y: 0, width: Double(restore.width), height: Double(restore.height))
                    )
                }
            }
            self.updateTimerCadence()
            self.canvasView?.refreshAll()
        }

        window.contentView = canvas
        window.orderFrontRegardless()

        self.overlayWindow = window
        self.canvasView = canvas
        canvas.setCalmOpacity(CGFloat(simulation.spider.calmOpacity))
        _ = webSnapshot.needsRedraw(
            sim: simulation,
            isDarkMode: canvas.isDarkAppearance,
            size: canvas.bounds.size,
            scale: window.backingScaleFactor,
            now: CACurrentMediaTime()
        )
        canvas.refreshAll()
        updateOverlayVisibility()
    }

    private func setupGlobalHotkeys() {
        systemBridge.onToggleHide = { [weak self] in
            guard let self else { return }
            self.viewModel.update { $0.isHidden.toggle() }
        }
        systemBridge.onSpawnBug = { [weak self] in
            guard let self else { return }
            _ = self.simulation.spawnBug()
            self.updateTimerCadence()
            self.canvasView?.refreshAll()
        }
        systemBridge.registerGlobalHotkeys()
        viewModel.unavailableHotkeys = systemBridge.unavailableHotkeys
    }

    /// Passive global trackpad gesture monitor so 2-finger drag, pinch, twist & double-tap work over spiders/bugs
    /// without ever setting `ignoresMouseEvents = false` on hover, so normal desktop clicks and scrolling are not swallowed.
    private func setupTrackpadMonitor() {
        trackpadMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.scrollWheel, .magnify, .rotate, .smartMagnify]
        ) { [weak self] event in
            MainActor.assumeIsolated {
                self?.handleGlobalTrackpadEvent(event)
            }
        }
    }

    private func handleGlobalTrackpadEvent(_ event: NSEvent) {
        guard simulation.settings.trackpadGesturesEnabled,
              !simulation.settings.isHidden,
              !isAutoHiddenForFullscreen,
              let window = overlayWindow else { return }

        let mouseGlobal = NSEvent.mouseLocation
        let pt = Vec2(
            x: Double(mouseGlobal.x - window.frame.origin.x),
            y: Double(mouseGlobal.y - window.frame.origin.y)
        )

        switch event.type {
        case .scrollWheel:
            guard event.hasPreciseScrollingDeltas, event.momentumPhase.isEmpty else { return }
            switch event.phase {
            case .began:
                if !isDraggingSpider && simulation.isCursorOverDraggable(pt) {
                    isGlobalTwoFingerDragging = true
                    canvasView?.onDragBegan?(pt)
                }
            case .changed:
                if isGlobalTwoFingerDragging {
                    let delta = Vec2(x: Double(event.scrollingDeltaX) * 1.15, y: Double(-event.scrollingDeltaY) * 1.15)
                    canvasView?.onDragDelta?(delta)
                }
            case .ended, .cancelled:
                if isGlobalTwoFingerDragging {
                    isGlobalTwoFingerDragging = false
                    canvasView?.onDragEnded?()
                }
            default:
                break
            }
        case .magnify:
            if simulation.isCursorOverSpider(pt) {
                canvasView?.onPinchMagnify?(Double(event.magnification))
            }
        case .rotate:
            if simulation.isCursorOverSpider(pt) {
                canvasView?.onTwistRotate?(Double(event.rotation), pt)
            }
        case .smartMagnify:
            if simulation.isCursorOverSpider(pt) {
                canvasView?.onTrackpadDoubleTap?(pt)
            }
        default:
            break
        }
    }

    private func setupMenuBarItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = makeMenuBarSpiderIcon()
            button.image?.isTemplate = true
            button.action = #selector(togglePopover(_:))
            button.target = self
            button.toolTip = "spidermac"
        }
        // Lazy-create the SwiftUI popover only when clicked to keep startup memory low.
        self.statusItem = item
    }

    private func observeSystemEvents() {
        let screenObs = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleScreenChange()
            }
        }
        observerTokens.append(screenObs)

        // Event-driven fullscreen checks on app and Space switches (no polling while idle).
        let wsCenter = NSWorkspace.shared.notificationCenter
        let appObs = wsCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.isDraggingSpider && !self.isGlobalTwoFingerDragging {
                    self.cancelActiveDrag()
                }
                self.updateFullscreenAutoHide()
            }
        }
        let spaceObs = wsCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.updateFullscreenAutoHide()
            }
        }
        observerTokens.append(appObs)
        observerTokens.append(spaceObs)

        let motionObs = wsCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.simulation.reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
                self.updateTimerCadence()
                self.canvasView?.refreshAll()
            }
        }
        observerTokens.append(motionObs)
    }

    private func handleScreenChange() {
        cancelActiveDrag()
        guard let window = overlayWindow, let frame = computeOverlayFrame(for: simulation.settings) else {
            overlayWindow?.orderOut(nil)
            return
        }
        isExpandedForDrag = false
        preDragWindowFrame = nil
        window.setFrame(frame, display: false)
        let notch = computeNotchRect(in: frame, territorySpan: simulation.settings.territorySpan)
        simulation.resize(bounds: Rect2(x: 0, y: 0, width: Double(frame.width), height: Double(frame.height)), notchRect: notch)
        updateOverlayVisibility()
        canvasView?.refreshAll()
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem?.button else { return }
        if popover == nil {
            let hosting = NSHostingController(rootView: MenuPopoverView(viewModel: viewModel))
            hosting.sizingOptions = [.preferredContentSize]
            let pop = NSPopover()
            pop.behavior = .transient
            pop.animates = true
            pop.delegate = self
            pop.contentViewController = hosting
            self.popover = pop
        }
        guard let popover else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            if viewModel.stats != simulation.stats {
                viewModel.stats = simulation.stats
            }
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate()
        }
    }

    func popoverDidClose(_ notification: Notification) {
        // Release active app focus when the popover closes so the macOS auto-hiding menu bar slides back up.
        if studioController?.isVisible != true {
            NSApp.deactivate()
        }
    }

    private func scheduleSaveSettings(_ settings: SpiderSettings) {
        pendingSaveWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.saveSettings(settings)
        }
        pendingSaveWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: item)
    }

    // MARK: - Dynamic Low-Power Timer (36Hz Active / 5Hz Idle / 0Hz Hidden, No Per-Tick Allocations)

    private func updateTimerCadence() {
        if simulation.settings.isHidden || isAutoHiddenForFullscreen {
            tickTimer?.invalidate()
            tickTimer = nil
            isTimerHighRate = false
            return
        }

        let wantHighRate = simulation.needsActiveRendering || isDraggingSpider
        if tickTimer != nil && wantHighRate == isTimerHighRate {
            return
        }

        tickTimer?.invalidate()
        isTimerHighRate = wantHighRate
        lastTickTime = CACurrentMediaTime()

        let interval = wantHighRate ? (1.0 / 36.0) : 0.20 // 36Hz active vs 5Hz idle sleep.
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.tick()
            }
        }
        timer.tolerance = wantHighRate ? 0.006 : 0.06
        RunLoop.main.add(timer, forMode: .common)
        tickTimer = timer
    }

    private func tick() {
        let now = CACurrentMediaTime()
        let rawDt = max(1.0 / 240.0, now - lastTickTime)
        lastTickTime = now

        guard !simulation.settings.isHidden && !isAutoHiddenForFullscreen else {
            updateTimerCadence()
            return
        }

        if let window = overlayWindow {
            let mouseGlobal = NSEvent.mouseLocation
            let localPt = Vec2(
                x: Double(mouseGlobal.x - window.frame.origin.x),
                y: Double(mouseGlobal.y - window.frame.origin.y)
            )
            simulation.updateCursor(to: localPt, dt: min(0.25, rawDt))

            let flags = NSEvent.modifierFlags
            simulation.isLureActive = flags.contains(.control)

            // Safety net: if a mouseUp was lost mid Option-drag, release input capture.
            let isTwoFingerActive = isGlobalTwoFingerDragging || (canvasView?.isTwoFingerDragging ?? false)
            if isDraggingSpider && !isTwoFingerActive && NSEvent.pressedMouseButtons == 0 {
                cancelActiveDrag()
            }

            // Intercept mouse events only when Option is held over a spider or bug or during an active Option-drag.
            // Normal desktop clicks, right-clicks, and scrolling pass through to underlying apps.
            let canOptionDrag = simulation.settings.interactiveDragEnabled && flags.contains(.option)
            let isOptionDragging = isDraggingSpider && !isGlobalTwoFingerDragging
            if canOptionDrag || isOptionDragging {
                let shouldCapture = isOptionDragging || simulation.isCursorOverDraggable(localPt)
                if window.ignoresMouseEvents == shouldCapture {
                    window.ignoresMouseEvents = !shouldCapture
                }
            } else if !window.ignoresMouseEvents {
                window.ignoresMouseEvents = true
            }
        }

        if simulation.needsActiveRendering || isDraggingSpider {
            simulation.step(dt: min(0.05, rawDt))
            triggerOptionalFeedback(for: simulation.lastFrameEvents)

            // Periodically sync silk tethers to the frontmost app window's top edge (~2Hz while active)
            windowEdgeCheckCounter += 1
            if windowEdgeCheckCounter >= 18 {
                windowEdgeCheckCounter = 0
                syncWindowEdgeTethers()
            }

            // Shrink full-screen drag overlay back to lean territory once all spiders return to perch
            let allSpidersCalm = {
                if case .perched = simulation.spider.activity {
                    return simulation.companions.allSatisfy {
                        if case .perched = $0.agent.activity { return true }
                        return false
                    }
                }
                return false
            }()
            if isExpandedForDrag && !isDraggingSpider,
               let targetFrame = preDragWindowFrame,
               let window = overlayWindow,
               allSpidersCalm {
                let delta = Vec2(
                    x: Double(window.frame.origin.x - targetFrame.origin.x),
                    y: Double(window.frame.origin.y - targetFrame.origin.y)
                )
                isExpandedForDrag = false
                preDragWindowFrame = nil
                window.setFrame(targetFrame, display: false)
                simulation.shiftOrigin(
                    by: delta,
                    newBounds: Rect2(x: 0, y: 0, width: Double(targetFrame.width), height: Double(targetFrame.height))
                )
            }
            canvasView?.setCalmOpacity(CGFloat(simulation.spider.calmOpacity))
            canvasView?.refreshLive()
            if let canvasView,
               webSnapshot.needsRedraw(
                   sim: simulation,
                   isDarkMode: canvasView.isDarkAppearance,
                   size: canvasView.bounds.size,
                   scale: canvasView.window?.backingScaleFactor ?? 1,
                   now: now
               ) {
                canvasView.refreshWeb()
            }
        } else {
            // Idle sleep: no redraws; screen-share polling still calls CGWindowList every 2 seconds when enabled.
            simulation.advanceIdleTime(dt: rawDt)
        }

        // Smoothly switch between 36Hz active and 5Hz idle timer
        updateTimerCadence()

        statsSyncCounter += 1
        if statsSyncCounter >= 100 {
            statsSyncCounter = 0
            if lastSavedStats != simulation.stats {
                lastSavedStats = simulation.stats
                saveStats(simulation.stats)
            }
            if popover?.isShown == true && viewModel.stats != simulation.stats {
                viewModel.stats = simulation.stats
            }
        }
    }

    private var lastFeedbackTime: CFTimeInterval = 0
    private lazy var popSound: NSSound? = {
        let s = NSSound(named: "Pop")
        s?.volume = 0.08
        return s
    }()
    private lazy var tinkSound: NSSound? = {
        let s = NSSound(named: "Tink")
        s?.volume = 0.06
        return s
    }()

    private func triggerOptionalFeedback(for events: WorldSimulation.FrameFeedbackEvents) {
        let now = CACurrentMediaTime()
        guard now - lastFeedbackTime > 0.14 else { return }

        if events.webTorn || events.bugCaught || events.venomFired {
            lastFeedbackTime = now
            if simulation.settings.hapticsEnabled {
                NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
            }
            if simulation.settings.soundEnabled {
                let sound = events.bugCaught ? popSound : tinkSound
                sound?.stop()
                sound?.play()
            }
        } else if events.webPlucked && simulation.settings.soundEnabled {
            lastFeedbackTime = now
            tinkSound?.stop()
            tinkSound?.play()
        }
    }

    private func syncWindowEdgeTethers() {
        guard let window = overlayWindow, !isDraggingSpider else { return }
        if simulation.settings.windowEdgeWebbing && simulation.settings.homeCorner.isTop {
            let edge = MacOSSystemBridge.frontmostWindowTopEdge(inWindowFrame: window.frame)
            simulation.web.updateWindowEdgeTethers(windowTopEdge: edge)
        } else if !simulation.web.windowTethers.isEmpty {
            simulation.web.updateWindowEdgeTethers(windowTopEdge: nil)
        }
    }

    private func updateScreenShareTimer() {
        if simulation.settings.autoHideScreenShare {
            guard screenShareTimer == nil else { return }
            let timer = Timer(timeInterval: 2.0, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.updateFullscreenAutoHide()
                }
            }
            timer.tolerance = 1.0
            RunLoop.main.add(timer, forMode: .common)
            screenShareTimer = timer
        } else {
            screenShareTimer?.invalidate()
            screenShareTimer = nil
        }
    }

    private func updateFullscreenAutoHide() {
        guard !simulation.settings.isHidden, !isDraggingSpider else { return }

        var shouldHide = false
        if simulation.settings.autoHideFullscreen && isActiveAppFullscreen() {
            shouldHide = true
        }
        if !shouldHide && simulation.settings.autoHideScreenShare && MacOSSystemBridge.isScreenSharingActive() {
            shouldHide = true
        }

        if shouldHide != isAutoHiddenForFullscreen {
            isAutoHiddenForFullscreen = shouldHide
            updateOverlayVisibility()
            updateTimerCadence()
        }
        if !shouldHide {
            syncWindowEdgeTethers()
        }
    }

    private func isActiveAppFullscreen() -> Bool {
        guard let window = overlayWindow,
              let targetScreen = window.screen ?? NSScreen.main ?? NSScreen.screens.first,
              let frontApp = NSWorkspace.shared.frontmostApplication,
              frontApp.bundleIdentifier != Bundle.main.bundleIdentifier else {
            return false
        }

        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let infoList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return false
        }

        let primaryH = NSScreen.screens.first?.frame.height ?? targetScreen.frame.height
        let targetFrame = targetScreen.frame

        for info in infoList {
            guard let ownerPID = info[kCGWindowOwnerPID as String] as? pid_t,
                  ownerPID == frontApp.processIdentifier,
                  let layer = info[kCGWindowLayer as String] as? Int,
                  layer == 0,
                  let boundsDict = info[kCGWindowBounds as String] as? [String: CGFloat],
                  let x = boundsDict["X"],
                  let yTop = boundsDict["Y"],
                  let w = boundsDict["Width"],
                  let h = boundsDict["Height"] else {
                continue
            }
            // Convert CG top-left Y to AppKit bottom-left Y and check if this window covers our overlay's screen
            let appKitY = primaryH - yTop - h
            let winRect = NSRect(x: x, y: appKitY, width: w, height: h)
            if winRect.intersects(targetFrame) && w >= targetFrame.width - 2 && h >= targetFrame.height - 2 {
                return true
            }
        }
        return false
    }

    private func updateOverlayVisibility() {
        guard let window = overlayWindow else { return }
        if simulation.settings.isHidden || isAutoHiddenForFullscreen {
            cancelActiveDrag()
            window.orderOut(nil)
        } else {
            window.orderFrontRegardless()
        }
    }

    // MARK: - Persistence

    private func loadSettings() -> SpiderSettings {
        guard let data = UserDefaults.standard.data(forKey: settingsKey) else {
            return SpiderSettings()
        }
        guard let decoded = try? JSONDecoder().decode(SpiderSettings.self, from: data) else {
            UserDefaults.standard.set(data, forKey: "\(settingsKey).backup")
            return SpiderSettings()
        }
        return decoded
    }

    private func saveSettings(_ settings: SpiderSettings) {
        if let data = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(data, forKey: settingsKey)
        }
    }

    private func loadStats() -> SpiderStats {
        guard let data = UserDefaults.standard.data(forKey: statsKey),
              let decoded = try? JSONDecoder().decode(SpiderStats.self, from: data) else {
            return SpiderStats()
        }
        return decoded
    }

    private func saveStats(_ stats: SpiderStats) {
        if let data = try? JSONEncoder().encode(stats) {
            UserDefaults.standard.set(data, forKey: statsKey)
        }
    }

    // MARK: - Menu Bar Icon

    private func makeMenuBarSpiderIcon() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { _ in
            NSColor.black.setStroke()
            NSColor.black.setFill()

            let abd = NSBezierPath(ovalIn: NSRect(x: 6.2, y: 3.0, width: 5.6, height: 6.4))
            abd.fill()
            let head = NSBezierPath(ovalIn: NSRect(x: 7.0, y: 9.0, width: 4.0, height: 3.8))
            head.fill()

            let legs = NSBezierPath()
            legs.lineWidth = 1.25
            legs.lineCapStyle = .round
            legs.lineJoinStyle = .round

            let legCoords: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
                (9, 10.8, 13.5, 14.5), (9, 10.0, 15.2, 11.2), (9, 8.8, 15.0, 6.8), (9, 7.6, 13.4, 3.2),
                (9, 10.8, 4.5, 14.5),  (9, 10.0, 2.8, 11.2),  (9, 8.8, 3.0, 6.8),  (9, 7.6, 4.6, 3.2)
            ]
            for (sx, sy, ex, ey) in legCoords {
                let midX = (sx + ex) * 0.5 + (ex > sx ? 1.2 : -1.2)
                let midY = (sy + ey) * 0.5 + 1.0
                legs.move(to: NSPoint(x: sx, y: sy))
                legs.line(to: NSPoint(x: midX, y: midY))
                legs.line(to: NSPoint(x: ex, y: ey))
            }
            legs.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }
}
