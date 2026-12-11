import AppKit
import SwiftUI
import SpiderCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var overlayWindow: OverlayWindow?
    private var canvasView: SpiderCanvasView?

    private var simulation: WorldSimulation!
    private var viewModel: SpiderAppViewModel!
    private var tickTimer: Timer?
    private var lastTickTime: CFTimeInterval = CACurrentMediaTime()
    private var idleTickDivider: Int = 0
    private var fullscreenCheckCounter: Int = 0
    private var statsSyncCounter: Int = 0
    private var isAutoHiddenForFullscreen: Bool = false
    private var isDraggingSpider: Bool = false
    private var isExpandedForDrag: Bool = false
    private var preDragWindowFrame: NSRect? = nil

    private let settingsKey = "spidermac.settings.v2"
    private let statsKey = "spidermac.stats.v2"

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let savedSettings = loadSettings()
        let savedStats = loadStats()
        let overlayRect = computeOverlayFrame(for: savedSettings)
        let localBounds = Rect2(x: 0, y: 0, width: Double(overlayRect.width), height: Double(overlayRect.height))

        simulation = WorldSimulation(
            bounds: localBounds,
            settings: savedSettings,
            stats: savedStats,
            prebuildWebFraction: 0.25
        )

        viewModel = SpiderAppViewModel(settings: savedSettings, stats: savedStats)
        setupViewModelCallbacks()
        setupOverlayWindow(frame: overlayRect)
        setupMenuBarItem()
        observeScreenChanges()
        startSimulationLoop()
    }

    func applicationWillTerminate(_ notification: Notification) {
        tickTimer?.invalidate()
        saveStats(simulation.stats)
    }

    // MARK: - Territory Window Sizing (Top Priority: Minimal Graphics Memory!)

    /// Computes the leanest possible NSWindow frame for the selected TerritorySpan.
    /// In Corner mode this is only 340×340 (~1.8 MB Retina buffer vs ~48 MB fullscreen!).
    private func computeOverlayFrame(for settings: SpiderSettings) -> NSRect {
        let mainScreen = NSScreen.main ?? NSScreen.screens.first!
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
            var minX = vf.minX
            var maxX = vf.maxX
            var topY = vf.maxY
            for sc in screens {
                minX = min(minX, sc.visibleFrame.minX)
                maxX = max(maxX, sc.visibleFrame.maxX)
                topY = max(topY, sc.visibleFrame.maxY)
            }
            let h = min(380.0, vf.height * 0.52)
            return NSRect(x: minX, y: topY - h, width: maxX - minX, height: h)
        }
    }

    // MARK: - Setup

    private func setupViewModelCallbacks() {
        viewModel.onSettingsChanged = { [weak self] newSettings in
            guard let self else { return }
            let oldSettings = self.simulation.settings
            let needsResize =
                oldSettings.homeCorner != newSettings.homeCorner ||
                oldSettings.territorySpan != newSettings.territorySpan

            if needsResize {
                let newFrame = self.computeOverlayFrame(for: newSettings)
                self.overlayWindow?.setFrame(newFrame, display: true)
                self.simulation.bounds = Rect2(x: 0, y: 0, width: Double(newFrame.width), height: Double(newFrame.height))
            }

            self.simulation.applySettings(newSettings)
            self.saveSettings(newSettings)
            self.updateOverlayVisibility()
            self.canvasView?.simulation = self.simulation
            self.canvasView?.needsDisplay = true
        }

        viewModel.onSpawnBug = { [weak self] in
            guard let self else { return }
            _ = self.simulation.spawnBug()
            self.canvasView?.simulation = self.simulation
            self.canvasView?.needsDisplay = true
        }

        viewModel.onSetWebFill = { [weak self] fraction in
            guard let self else { return }
            self.simulation.setWebFill(fraction)
            self.canvasView?.simulation = self.simulation
            self.canvasView?.needsDisplay = true
        }

        viewModel.onQuit = {
            NSApp.terminate(nil)
        }
    }

    private func setupOverlayWindow(frame: NSRect) {
        let window = OverlayWindow(frame: frame)
        let canvas = SpiderCanvasView(frame: NSRect(origin: .zero, size: frame.size))
        canvas.autoresizingMask = [.width, .height]
        canvas.simulation = simulation

        canvas.onDragBegan = { [weak self] pt in
            guard let self, let window = self.overlayWindow else { return }
            self.isDraggingSpider = true

            // Temporarily expand overlay to full screen so user can drag/dangle spider ANYWHERE on screen!
            let screen = NSScreen.main ?? NSScreen.screens.first!
            let fullFrame = screen.visibleFrame
            let oldFrame = window.frame
            self.preDragWindowFrame = oldFrame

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
                self.simulation.beginSpiderDrag(at: pt + delta)
            } else {
                self.simulation.beginSpiderDrag(at: pt)
            }
            self.canvasView?.simulation = self.simulation
            self.canvasView?.needsDisplay = true
        }
        canvas.onDragMoved = { [weak self] _ in
            guard let self, let window = self.overlayWindow else { return }
            let globalPt = NSEvent.mouseLocation
            let localPt = Vec2(
                x: Double(globalPt.x - window.frame.origin.x),
                y: Double(globalPt.y - window.frame.origin.y)
            )
            self.simulation.updateSpiderDrag(to: localPt)
            self.canvasView?.simulation = self.simulation
            self.canvasView?.needsDisplay = true
        }
        canvas.onDragEnded = { [weak self] in
            guard let self, let window = self.overlayWindow else { return }
            self.isDraggingSpider = false
            window.ignoresMouseEvents = true

            if self.simulation.settings.stayWhereDropped {
                // Keep spider right where dropped & shrink window cleanly around the new spot!
                let screen = NSScreen.main ?? NSScreen.screens.first!
                let vf = screen.visibleFrame
                let dropGlobal = NSPoint(
                    x: window.frame.origin.x + CGFloat(self.simulation.spider.position.x),
                    y: window.frame.origin.y + CGFloat(self.simulation.spider.position.y)
                )
                let boxSize = min(400.0, min(vf.width, vf.height) * 0.65)
                let newX = max(vf.minX, min(vf.maxX - boxSize, dropGlobal.x - boxSize * 0.5))
                let newY = max(vf.minY, min(vf.maxY - boxSize, dropGlobal.y - boxSize * 0.5))
                let newFrame = NSRect(x: newX, y: newY, width: boxSize, height: boxSize)
                let localDrop = Vec2(x: Double(dropGlobal.x - newX), y: Double(dropGlobal.y - newY))

                self.isExpandedForDrag = false
                self.preDragWindowFrame = nil
                window.setFrame(newFrame, display: true)
                self.simulation.settleWebAtDropPoint(
                    localDrop,
                    newBounds: Rect2(x: 0, y: 0, width: Double(boxSize), height: Double(boxSize))
                )
            } else {
                // Release into silk pendulum swing & return to original territory!
                self.simulation.endSpiderDrag()
            }
            self.canvasView?.simulation = self.simulation
            self.canvasView?.needsDisplay = true
        }

        window.contentView = canvas
        window.orderFrontRegardless()

        self.overlayWindow = window
        self.canvasView = canvas
        updateOverlayVisibility()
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

        // Lazy-create SwiftUI popover only when clicked to keep startup RAM minimal!
        self.statusItem = item
    }

    private func observeScreenChanges() {
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleScreenChange()
            }
        }
    }

    private func handleScreenChange() {
        guard let window = overlayWindow else { return }
        let frame = computeOverlayFrame(for: simulation.settings)
        window.setFrame(frame, display: true)
        simulation.resize(bounds: Rect2(x: 0, y: 0, width: Double(frame.width), height: Double(frame.height)))
        canvasView?.simulation = simulation
        canvasView?.needsDisplay = true
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem?.button else { return }
        if popover == nil {
            let hosting = NSHostingController(rootView: MenuPopoverView(viewModel: viewModel))
            hosting.sizingOptions = [.preferredContentSize]
            let pop = NSPopover()
            pop.behavior = .transient
            pop.animates = true
            pop.contentViewController = hosting
            self.popover = pop
        }
        guard let popover else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            viewModel.stats = simulation.stats
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    // MARK: - Ultra-Low-Power Adaptive Simulation Loop

    private func startSimulationLoop() {
        lastTickTime = CACurrentMediaTime()
        // 36Hz active cadence (silky smooth for small corner spider, ~40% lower CPU than 60Hz)
        // Automatically drops to ~6Hz proximity polling & 0 FPS redraws when perched!
        tickTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 36.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tick()
            }
        }
        if let tickTimer {
            tickTimer.tolerance = 0.008
            RunLoop.main.add(tickTimer, forMode: .common)
        }
    }

    private func tick() {
        let now = CACurrentMediaTime()
        let dt = min(0.05, max(1.0 / 240.0, now - lastTickTime))

        // Fullscreen auto-hide check (~once per second)
        fullscreenCheckCounter += 1
        if fullscreenCheckCounter >= 60 {
            fullscreenCheckCounter = 0
            updateFullscreenAutoHide()
        }

        guard !simulation.settings.isHidden && !isAutoHiddenForFullscreen else {
            lastTickTime = now
            return
        }

        // True 0-FPS idle sleep when perched & web settled: only check mouse proximity at ~8Hz
        let active = simulation.needsActiveRendering
        if !active {
            idleTickDivider += 1
            if idleTickDivider < 8 {
                return
            }
            idleTickDivider = 0
        } else {
            idleTickDivider = 0
        }

        lastTickTime = now

        if let window = overlayWindow {
            let mouseGlobal = NSEvent.mouseLocation
            let localPt = Vec2(
                x: Double(mouseGlobal.x - window.frame.origin.x),
                y: Double(mouseGlobal.y - window.frame.origin.y)
            )
            simulation.updateCursor(to: localPt, dt: active ? dt : dt * 8.0)

            if simulation.settings.interactiveDragEnabled {
                let optionHeld = NSEvent.modifierFlags.contains(.option)
                let shouldCapture = isDraggingSpider || (optionHeld && simulation.isCursorOverSpider(localPt))
                if window.ignoresMouseEvents == shouldCapture {
                    window.ignoresMouseEvents = !shouldCapture
                }
            } else if !window.ignoresMouseEvents {
                window.ignoresMouseEvents = true
            }
        }

        // Only step physics & redraw if active or woken by cursor/bugs
        if active || simulation.needsActiveRendering {
            simulation.step(dt: active ? dt : 1.0 / 36.0)
            // If we expanded full-screen for a drag and spider finished returning home, shrink right back to lean territory!
            if isExpandedForDrag && !isDraggingSpider,
               let targetFrame = preDragWindowFrame,
               let window = overlayWindow,
               case .perched = simulation.spider.activity {
                let delta = Vec2(
                    x: Double(window.frame.origin.x - targetFrame.origin.x),
                    y: Double(window.frame.origin.y - targetFrame.origin.y)
                )
                isExpandedForDrag = false
                preDragWindowFrame = nil
                window.setFrame(targetFrame, display: true)
                simulation.shiftOrigin(
                    by: delta,
                    newBounds: Rect2(x: 0, y: 0, width: Double(targetFrame.width), height: Double(targetFrame.height))
                )
            }
            canvasView?.simulation = simulation
            canvasView?.needsDisplay = true
        } else if simulation.settings.ambientBugsEnabled {
            // Advance ambient bug spawn timer cheaply while sleeping (0 redraws!)
            simulation.step(dt: dt * 8.0)
        }

        statsSyncCounter += 1
        if statsSyncCounter >= 120 {
            statsSyncCounter = 0
            if viewModel.stats != simulation.stats {
                viewModel.stats = simulation.stats
                saveStats(simulation.stats)
            }
        }
    }

    private func updateFullscreenAutoHide() {
        guard simulation.settings.autoHideFullscreen else {
            if isAutoHiddenForFullscreen {
                isAutoHiddenForFullscreen = false
                updateOverlayVisibility()
            }
            return
        }

        let detected = isActiveAppFullscreen()
        if detected != isAutoHiddenForFullscreen {
            isAutoHiddenForFullscreen = detected
            updateOverlayVisibility()
        }
    }

    private func isActiveAppFullscreen() -> Bool {
        guard let screen = NSScreen.main ?? NSScreen.screens.first,
              let frontApp = NSWorkspace.shared.frontmostApplication,
              frontApp.bundleIdentifier != Bundle.main.bundleIdentifier else {
            return false
        }

        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let infoList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return false
        }

        let screenW = screen.frame.width
        let screenH = screen.frame.height
        for info in infoList {
            guard let ownerPID = info[kCGWindowOwnerPID as String] as? pid_t,
                  ownerPID == frontApp.processIdentifier,
                  let layer = info[kCGWindowLayer as String] as? Int,
                  layer == 0,
                  let boundsDict = info[kCGWindowBounds as String] as? [String: CGFloat],
                  let w = boundsDict["Width"],
                  let h = boundsDict["Height"] else {
                continue
            }
            if w >= screenW - 2 && h >= screenH - 2 {
                return true
            }
        }
        return false
    }

    private func updateOverlayVisibility() {
        guard let window = overlayWindow else { return }
        if simulation.settings.isHidden || isAutoHiddenForFullscreen {
            window.orderOut(nil)
        } else {
            window.orderFrontRegardless()
        }
    }

    // MARK: - Persistence

    private func loadSettings() -> SpiderSettings {
        guard let data = UserDefaults.standard.data(forKey: settingsKey),
              let decoded = try? JSONDecoder().decode(SpiderSettings.self, from: data) else {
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
