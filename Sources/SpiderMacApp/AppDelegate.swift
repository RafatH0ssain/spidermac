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
    private var secondaryOverlays: [(window: OverlayWindow, canvas: SpiderCanvasView)] = []
    private var simulationFrame: NSRect = .zero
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
            prebuildWebFraction: 0.75,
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

    // MARK: - Overlay frame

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
            var minX = screens[0].visibleFrame.minX
            var maxX = screens[0].visibleFrame.maxX
            var minHeight = screens[0].visibleFrame.height
            for sc in screens {
                minX = min(minX, sc.visibleFrame.minX)
                maxX = max(maxX, sc.visibleFrame.maxX)
                minHeight = min(minHeight, sc.visibleFrame.height)
            }
            let bandH = min(380.0, minHeight * 0.52)
            let primaryVF = screens[0].visibleFrame
            let y = settings.homeCorner.isTop ? (primaryVF.maxY - bandH) : primaryVF.minY
            return NSRect(x: minX, y: y, width: maxX - minX, height: bandH)
        }
    }

    private func screenContainingCursor() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(mouse) } ?? overlayWindow?.screen ?? NSScreen.main ?? NSScreen.screens.first
    }

    /// The notch in overlay coordinates, from the screen's safe area.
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
        for sec in secondaryOverlays {
            sec.window.ignoresMouseEvents = true
        }
        // The overlay shrinks back in tick() once every spider is home.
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
                self.applyOverlayFrames(simFrame: newFrame, settings: newSettings)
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
            self.refreshAllOverlays()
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
            self.refreshAllOverlays()
        }

        viewModel.onSetWebFill = { [weak self] fraction in
            guard let self else { return }
            self.simulation.setWebFill(fraction)
            self.updateTimerCadence()
            self.refreshAllOverlays()
        }

        viewModel.onQuit = {
            NSApp.terminate(nil)
        }
    }

    private func setupOverlayWindow(frame: NSRect) {
        let window = OverlayWindow(frame: frame)
        let canvas = SpiderCanvasView(frame: NSRect(origin: .zero, size: frame.size))
        canvas.autoresizingMask = [.width, .height]
        wireCanvasCallbacks(canvas, window: window)

        window.contentView = canvas
        window.orderFrontRegardless()

        self.overlayWindow = window
        self.canvasView = canvas
        applyOverlayFrames(simFrame: frame, settings: simulation.settings)
        _ = webSnapshot.needsRedraw(
            sim: simulation,
            isDarkMode: canvas.isDarkAppearance,
            size: simulationFrame.size,
            scale: window.backingScaleFactor,
            now: CACurrentMediaTime()
        )
        refreshAllOverlays()
        updateOverlayVisibility()
    }

    private func wireCanvasCallbacks(_ canvas: SpiderCanvasView, window: OverlayWindow) {
        // The closures read the simulation in place; AppDelegate is its only owner.
        canvas.renderWeb = { [weak self, weak window] ctx, _, isDark in
            guard let self, let window, !self.simulation.settings.isHidden else { return }
            let offset = self.renderOffset(for: window.frame)
            ctx.saveGState()
            ctx.translateBy(x: offset.x, y: offset.y)
            SpiderRenderer.renderWeb(
                simulation: self.simulation,
                in: ctx,
                isDarkMode: isDark
            )
            ctx.restoreGState()
        }
        canvas.renderLive = { [weak self, weak window] ctx, _, isDark in
            guard let self, let window, !self.simulation.settings.isHidden else { return }
            let offset = self.renderOffset(for: window.frame)
            ctx.saveGState()
            ctx.translateBy(x: offset.x, y: offset.y)
            SpiderRenderer.renderLive(
                simulation: self.simulation,
                in: ctx,
                isDarkMode: isDark
            )
            ctx.restoreGState()
        }
        canvas.hitTestSpider = { [weak self, weak window] pt in
            guard let self, let window else { return false }
            let offset = self.renderOffset(for: window.frame)
            let simPt = Vec2(x: pt.x - Double(offset.x), y: pt.y - Double(offset.y))
            return self.simulation.isCursorOverDraggable(simPt)
        }

        canvas.onDragBegan = { [weak self, weak window] pt in
            guard let self, let screen = self.screenContainingCursor() else { return }
            let simPt: Vec2
            if let window {
                let offset = self.renderOffset(for: window.frame)
                simPt = Vec2(x: pt.x - Double(offset.x), y: pt.y - Double(offset.y))
            } else {
                simPt = self.globalToSimulation(NSEvent.mouseLocation)
            }
            self.isDraggingSpider = true
            if self.simulation.settings.hapticsEnabled {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            }

            // Cover the whole screen during a drag.
            let oldSimFrame = self.simulationFrame
            if !self.isExpandedForDrag {
                self.preDragWindowFrame = oldSimFrame
            }
            var fullFrame = screen.visibleFrame.union(oldSimFrame)
            if self.simulation.settings.territorySpan == .allMonitors {
                for sc in NSScreen.screens {
                    fullFrame = fullFrame.union(sc.visibleFrame)
                }
            }

            if oldSimFrame != fullFrame {
                let delta = Vec2(
                    x: Double(oldSimFrame.origin.x - fullFrame.origin.x),
                    y: Double(oldSimFrame.origin.y - fullFrame.origin.y)
                )
                self.isExpandedForDrag = true
                self.simulationFrame = fullFrame
                if self.simulation.settings.territorySpan == .allMonitors && NSScreen.screens.count > 1 {
                    let screens = NSScreen.screens
                    self.overlayWindow?.setFrame(screens[0].visibleFrame, display: false)
                    for (idx, sc) in screens.dropFirst().enumerated() where idx < self.secondaryOverlays.count {
                        self.secondaryOverlays[idx].window.setFrame(sc.visibleFrame, display: false)
                    }
                } else {
                    self.overlayWindow?.setFrame(fullFrame, display: false)
                }
                self.simulation.shiftOrigin(
                    by: delta,
                    newBounds: Rect2(x: 0, y: 0, width: Double(fullFrame.width), height: Double(fullFrame.height))
                )
                self.simulation.beginInteractiveDrag(at: simPt + delta)
            } else {
                self.simulation.beginInteractiveDrag(at: simPt)
            }
            self.updateTimerCadence()
            self.refreshAllOverlays()
        }

        canvas.onDragMoved = { [weak self] _ in
            guard let self else { return }
            let localPt = self.globalToSimulation(NSEvent.mouseLocation)
            self.simulation.updateInteractiveDrag(to: localPt)
            self.refreshAllOverlays()
        }

        canvas.onDragDelta = { [weak self] delta in
            guard let self else { return }
            let currentPos = self.simulation.activeDraggedPosition
            let next = self.simulation.bounds.clamped(currentPos + delta, inset: 12)
            self.simulation.updateInteractiveDrag(to: next)
            self.refreshAllOverlays()
        }

        canvas.onPinchMagnify = { [weak self] mag in
            guard let self, self.simulation.settings.trackpadGesturesEnabled else { return }
            let nextScale = Math2D.clamp(self.simulation.settings.sizeScale + mag * 0.65, min: 0.5, max: 1.5)
            self.viewModel.update(animated: false) { $0.sizeScale = nextScale }
        }

        canvas.onTwistRotate = { [weak self, weak window] degrees, pt in
            guard let self, self.simulation.settings.trackpadGesturesEnabled else { return }
            let simPt: Vec2
            if let window {
                let offset = self.renderOffset(for: window.frame)
                simPt = Vec2(x: pt.x - Double(offset.x), y: pt.y - Double(offset.y))
            } else {
                simPt = pt
            }
            let radians = degrees * .pi / 180.0
            self.simulation.rotateSpider(by: radians * 1.4, near: simPt)
            self.updateTimerCadence()
            self.refreshAllOverlays()
        }

        canvas.onTrackpadDoubleTap = { [weak self, weak window] pt in
            guard let self, self.simulation.settings.trackpadGesturesEnabled else { return }
            let simPt: Vec2
            if let window {
                let offset = self.renderOffset(for: window.frame)
                simPt = Vec2(x: pt.x - Double(offset.x), y: pt.y - Double(offset.y))
            } else {
                simPt = pt
            }
            if self.simulation.settings.hapticsEnabled {
                NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
            }
            self.simulation.triggerPlayfulReaction(near: simPt)
            self.updateTimerCadence()
            self.refreshAllOverlays()
        }

        canvas.onDragEnded = { [weak self] in
            guard let self else { return }
            self.isDraggingSpider = false
            self.isGlobalTwoFingerDragging = false
            self.overlayWindow?.ignoresMouseEvents = true
            for sec in self.secondaryOverlays {
                sec.window.ignoresMouseEvents = true
            }

            let wasSpiderDrag = (self.simulation.draggedBugId == nil)
            let dropLocal = self.simulation.activeDraggedPosition
            let dropGlobal = NSPoint(
                x: self.simulationFrame.origin.x + CGFloat(dropLocal.x),
                y: self.simulationFrame.origin.y + CGFloat(dropLocal.y)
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
                for sec in self.secondaryOverlays {
                    sec.window.orderOut(nil)
                }
                self.secondaryOverlays.removeAll()
                self.simulationFrame = newFrame
                self.overlayWindow?.setFrame(newFrame, display: false)
                self.simulation.settleWebAtDropPoint(
                    localDrop,
                    newBounds: Rect2(x: 0, y: 0, width: Double(boxSize), height: Double(boxSize))
                )
            } else {
                _ = self.simulation.endInteractiveDrag()
                // Shrink back right away after dropping a bug.
                if !wasSpiderDrag, !self.simulation.isAnySpiderHeadingHome, self.isExpandedForDrag, let restore = self.preDragWindowFrame {
                    let delta = Vec2(
                        x: Double(self.simulationFrame.origin.x - restore.origin.x),
                        y: Double(self.simulationFrame.origin.y - restore.origin.y)
                    )
                    self.isExpandedForDrag = false
                    self.preDragWindowFrame = nil
                    self.applyOverlayFrames(simFrame: restore, settings: self.simulation.settings)
                    self.simulation.shiftOrigin(
                        by: delta,
                        newBounds: Rect2(x: 0, y: 0, width: Double(restore.width), height: Double(restore.height))
                    )
                }
            }
            self.updateTimerCadence()
            self.refreshAllOverlays()
        }
    }

    private func screenBandFrame(for screen: NSScreen, settings: SpiderSettings, bandHeight: CGFloat) -> NSRect {
        let vf = screen.visibleFrame
        let h = min(bandHeight, vf.height)
        let y = settings.homeCorner.isTop ? (vf.maxY - h) : vf.minY
        return NSRect(x: vf.minX, y: y, width: vf.width, height: h)
    }

    private func renderOffset(for windowFrame: NSRect) -> CGPoint {
        let dx = simulationFrame.minX - windowFrame.minX
        let dy: CGFloat
        if !isExpandedForDrag && simulation.settings.territorySpan == .allMonitors && NSScreen.screens.count > 1 {
            dy = simulation.settings.homeCorner.isTop ? (windowFrame.height - simulationFrame.height) : 0
        } else {
            dy = simulationFrame.minY - windowFrame.minY
        }
        return CGPoint(x: dx, y: dy)
    }

    private func globalToSimulation(_ globalPt: NSPoint) -> Vec2 {
        if !isExpandedForDrag && simulation.settings.territorySpan == .allMonitors && NSScreen.screens.count > 1 {
            let sc = NSScreen.screens.first { $0.frame.contains(globalPt) }
                ?? NSScreen.screens.first
            let localX = Double(globalPt.x - simulationFrame.minX)
            if let sc {
                let localY = simulation.settings.homeCorner.isTop
                    ? Double(simulationFrame.height - (sc.visibleFrame.maxY - globalPt.y))
                    : Double(globalPt.y - sc.visibleFrame.minY)
                return Vec2(x: localX, y: localY)
            }
            return Vec2(x: localX, y: Double(globalPt.y - simulationFrame.minY))
        }
        return Vec2(
            x: Double(globalPt.x - simulationFrame.minX),
            y: Double(globalPt.y - simulationFrame.minY)
        )
    }

    private func applyOverlayFrames(simFrame: NSRect, settings: SpiderSettings) {
        simulationFrame = simFrame
        let screens = NSScreen.screens
        if settings.territorySpan == .allMonitors && screens.count > 1 {
            let primaryFrame = screenBandFrame(for: screens[0], settings: settings, bandHeight: simFrame.height)
            overlayWindow?.setFrame(primaryFrame, display: false)

            let extraScreens = Array(screens.dropFirst())
            while secondaryOverlays.count > extraScreens.count {
                let removed = secondaryOverlays.removeLast()
                removed.window.orderOut(nil)
            }
            for (idx, sc) in extraScreens.enumerated() {
                let secFrame = screenBandFrame(for: sc, settings: settings, bandHeight: simFrame.height)
                if idx < secondaryOverlays.count {
                    secondaryOverlays[idx].window.setFrame(secFrame, display: false)
                } else {
                    let secWindow = OverlayWindow(frame: secFrame)
                    let secCanvas = SpiderCanvasView(frame: NSRect(origin: .zero, size: secFrame.size))
                    secCanvas.autoresizingMask = [.width, .height]
                    wireCanvasCallbacks(secCanvas, window: secWindow)
                    secWindow.contentView = secCanvas
                    secWindow.orderFrontRegardless()
                    secondaryOverlays.append((window: secWindow, canvas: secCanvas))
                }
            }
        } else {
            for sec in secondaryOverlays {
                sec.window.orderOut(nil)
            }
            secondaryOverlays.removeAll()
            overlayWindow?.setFrame(simFrame, display: false)
        }
    }

    private func refreshAllOverlays() {
        canvasView?.refreshAll()
        for sec in secondaryOverlays {
            sec.canvas.refreshAll()
        }
    }

    private func refreshLiveOverlays() {
        canvasView?.refreshLive()
        for sec in secondaryOverlays {
            sec.canvas.refreshLive()
        }
    }

    private func refreshWebOverlays() {
        canvasView?.refreshWeb()
        for sec in secondaryOverlays {
            sec.canvas.refreshWeb()
        }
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

    /// Watches trackpad gestures over spiders and bugs without ever taking the mouse,
    /// so clicks and scrolling still reach the app underneath.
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
        let pt = globalToSimulation(mouseGlobal)
        let offset = renderOffset(for: window.frame)
        let canvasPt = Vec2(x: pt.x + Double(offset.x), y: pt.y + Double(offset.y))

        switch event.type {
        case .scrollWheel:
            guard event.hasPreciseScrollingDeltas, event.momentumPhase.isEmpty else { return }
            switch event.phase {
            case .began:
                if !isDraggingSpider && simulation.isCursorOverDraggable(pt) {
                    isGlobalTwoFingerDragging = true
                    canvasView?.onDragBegan?(canvasPt)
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
                canvasView?.onTwistRotate?(Double(event.rotation), canvasPt)
            }
        case .smartMagnify:
            if simulation.isCursorOverSpider(pt) {
                canvasView?.onTrackpadDoubleTap?(canvasPt)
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
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.toolTip = "spidermac"
        }
        // Created on first click to keep launch light.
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

        // Check for fullscreen when the app or Space changes, not on a timer.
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
        guard let _ = overlayWindow, let frame = computeOverlayFrame(for: simulation.settings) else {
            overlayWindow?.orderOut(nil)
            for sec in secondaryOverlays { sec.window.orderOut(nil) }
            return
        }
        isExpandedForDrag = false
        preDragWindowFrame = nil
        applyOverlayFrames(simFrame: frame, settings: simulation.settings)
        let notch = computeNotchRect(in: frame, territorySpan: simulation.settings.territorySpan)
        simulation.resize(bounds: Rect2(x: 0, y: 0, width: Double(frame.width), height: Double(frame.height)), notchRect: notch)
        updateOverlayVisibility()
        refreshAllOverlays()
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem?.button else { return }
        if let event = NSApp.currentEvent,
           event.type == .rightMouseUp || (event.type == .leftMouseUp && event.modifierFlags.contains(.control)) {
            popover?.performClose(nil)
            showStatusBarContextMenu(from: button)
            return
        }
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

    private func showStatusBarContextMenu(from button: NSStatusBarButton) {
        let menu = NSMenu()
        let toggleTitle = simulation.settings.isHidden ? "Show Spiders" : "Hide Spiders"
        let toggleItem = NSMenuItem(title: toggleTitle, action: #selector(toggleHiddenFromMenu(_:)), keyEquivalent: "")
        toggleItem.target = self
        menu.addItem(toggleItem)
        menu.addItem(.separator())
        let quitItem = NSMenuItem(title: "Quit SpiderMac", action: #selector(quitFromMenu(_:)), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
    }

    @objc private func toggleHiddenFromMenu(_ sender: AnyObject?) {
        viewModel.update { $0.isHidden.toggle() }
    }

    @objc private func quitFromMenu(_ sender: AnyObject?) {
        NSApp.terminate(nil)
    }

    func popoverDidClose(_ notification: Notification) {
        // Give up focus, or an auto-hiding menu bar stays down.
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

    // MARK: - Timer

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

        let interval = wantHighRate ? (1.0 / 36.0) : 0.20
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
            let localPt = globalToSimulation(mouseGlobal)
            simulation.updateCursor(to: localPt, dt: min(0.25, rawDt))

            let flags = NSEvent.modifierFlags
            simulation.isLureActive = flags.contains(.control)

            // If a mouseUp went missing during a drag, let go of the mouse.
            let isTwoFingerActive = isGlobalTwoFingerDragging || (canvasView?.isTwoFingerDragging ?? false)
            if isDraggingSpider && !isTwoFingerActive && NSEvent.pressedMouseButtons == 0 {
                cancelActiveDrag()
            }

            // Take the mouse only while Option or Command is held over a spider or bug, or mid-drag.
            // Everything else passes through.
            let canModifierDrag = simulation.settings.interactiveDragEnabled && (flags.contains(.option) || flags.contains(.command))
            let isModifierDragging = isDraggingSpider && !isGlobalTwoFingerDragging
            let shouldCapture = isModifierDragging || (canModifierDrag && simulation.isCursorOverDraggable(localPt))
            let allWindows: [OverlayWindow] = [window] + secondaryOverlays.map { $0.window }
            for w in allWindows {
                let captureThis = shouldCapture && (isModifierDragging || w.frame.contains(mouseGlobal))
                if w.ignoresMouseEvents == captureThis {
                    w.ignoresMouseEvents = !captureThis
                }
            }
        }

        if simulation.needsActiveRendering || isDraggingSpider {
            simulation.step(dt: min(0.05, rawDt))
            triggerOptionalFeedback(for: simulation.lastFrameEvents)

            // Follow the front window about twice a second.
            windowEdgeCheckCounter += 1
            if windowEdgeCheckCounter >= 18 {
                windowEdgeCheckCounter = 0
                syncWindowEdgeTethers()
            }

            // Shrink the overlay once every spider is back home.
            if isExpandedForDrag && !isDraggingSpider,
               let targetFrame = preDragWindowFrame,
               simulation.allSpidersHome(in: Rect2(
                   x: Double(targetFrame.origin.x - simulationFrame.origin.x),
                   y: Double(targetFrame.origin.y - simulationFrame.origin.y),
                   width: Double(targetFrame.width),
                   height: Double(targetFrame.height)
               )) {
                let delta = Vec2(
                    x: Double(simulationFrame.origin.x - targetFrame.origin.x),
                    y: Double(simulationFrame.origin.y - targetFrame.origin.y)
                )
                isExpandedForDrag = false
                preDragWindowFrame = nil
                applyOverlayFrames(simFrame: targetFrame, settings: simulation.settings)
                simulation.shiftOrigin(
                    by: delta,
                    newBounds: Rect2(x: 0, y: 0, width: Double(targetFrame.width), height: Double(targetFrame.height))
                )
                refreshAllOverlays()
            }
            refreshLiveOverlays()
            if let canvasView,
               webSnapshot.needsRedraw(
                   sim: simulation,
                   isDarkMode: canvasView.isDarkAppearance,
                   size: simulationFrame.size,
                   scale: canvasView.window?.backingScaleFactor ?? 1,
                   now: now
               ) {
                refreshWebOverlays()
            }
        } else {
            // Idle: nothing is drawn. Screen-share checks still run if enabled.
            simulation.advanceIdleTime(dt: rawDt)
        }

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
            // CoreGraphics measures y from the top, AppKit from the bottom.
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
            for sec in secondaryOverlays {
                sec.window.orderOut(nil)
            }
        } else {
            window.orderFrontRegardless()
            for sec in secondaryOverlays {
                sec.window.orderFrontRegardless()
            }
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

    // MARK: - Menu bar icon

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
