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
    private var idleFrameSkipCounter: Int = 0
    private var fullscreenCheckCounter: Int = 0
    private var statsSyncCounter: Int = 0
    private var isAutoHiddenForFullscreen: Bool = false
    private var isDraggingSpider: Bool = false

    private let settingsKey = "spidermac.settings.v1"
    private let statsKey = "spidermac.stats.v1"

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let savedSettings = loadSettings()
        let savedStats = loadStats()
        let screen = NSScreen.main ?? NSScreen.screens.first!
        let frame = screen.visibleFrame
        let localBounds = Rect2(x: 0, y: 0, width: Double(frame.width), height: Double(frame.height))

        simulation = WorldSimulation(
            bounds: localBounds,
            settings: savedSettings,
            stats: savedStats,
            prebuildWebFraction: 0.35
        )

        viewModel = SpiderAppViewModel(settings: savedSettings, stats: savedStats)
        setupViewModelCallbacks()
        setupOverlayWindow(for: screen)
        setupMenuBarItem()
        observeScreenChanges()
        startSimulationLoop()
    }

    func applicationWillTerminate(_ notification: Notification) {
        tickTimer?.invalidate()
        saveStats(simulation.stats)
    }

    // MARK: - Setup

    private func setupViewModelCallbacks() {
        viewModel.onSettingsChanged = { [weak self] newSettings in
            guard let self else { return }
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

        viewModel.onRebuildWeb = { [weak self] in
            guard let self else { return }
            self.simulation.rebuildWeb(prebuildFraction: 0.0)
            self.canvasView?.simulation = self.simulation
            self.canvasView?.needsDisplay = true
        }

        viewModel.onClearWeb = { [weak self] in
            guard let self else { return }
            self.simulation.clearWeb()
            self.canvasView?.simulation = self.simulation
            self.canvasView?.needsDisplay = true
        }

        viewModel.onQuit = {
            NSApp.terminate(nil)
        }
    }

    private func setupOverlayWindow(for screen: NSScreen) {
        let window = OverlayWindow(screen: screen)
        let canvas = SpiderCanvasView(frame: NSRect(origin: .zero, size: screen.visibleFrame.size))
        canvas.autoresizingMask = [.width, .height]
        canvas.simulation = simulation

        canvas.onDragBegan = { [weak self] pt in
            guard let self else { return }
            self.isDraggingSpider = true
            self.simulation.beginSpiderDrag(at: pt)
        }
        canvas.onDragMoved = { [weak self] pt in
            guard let self else { return }
            self.simulation.updateSpiderDrag(to: pt)
        }
        canvas.onDragEnded = { [weak self] in
            guard let self else { return }
            self.isDraggingSpider = false
            self.simulation.endSpiderDrag()
            self.overlayWindow?.ignoresMouseEvents = true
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

        let pop = NSPopover()
        pop.behavior = .transient
        pop.contentViewController = NSHostingController(rootView: MenuPopoverView(viewModel: viewModel))

        self.statusItem = item
        self.popover = pop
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
        guard let screen = NSScreen.main ?? NSScreen.screens.first,
              let window = overlayWindow else { return }
        let frame = screen.visibleFrame
        window.setFrame(frame, display: true)
        simulation.resize(bounds: Rect2(x: 0, y: 0, width: Double(frame.width), height: Double(frame.height)))
        canvasView?.simulation = simulation
        canvasView?.needsDisplay = true
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let popover, let button = statusItem?.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            viewModel.stats = simulation.stats
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    // MARK: - Simulation Loop

    private func startSimulationLoop() {
        lastTickTime = CACurrentMediaTime()
        tickTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tick()
            }
        }
        if let tickTimer {
            RunLoop.main.add(tickTimer, forMode: .common)
        }
    }

    private func tick() {
        let now = CACurrentMediaTime()
        let dt = min(0.05, max(1.0 / 240.0, now - lastTickTime))
        lastTickTime = now

        // Periodic fullscreen check (~every 0.75s)
        fullscreenCheckCounter += 1
        if fullscreenCheckCounter >= 45 {
            fullscreenCheckCounter = 0
            updateFullscreenAutoHide()
        }

        guard !simulation.settings.isHidden && !isAutoHiddenForFullscreen else {
            return
        }

        // Poll global mouse location in overlay-local coordinates (no Accessibility permission needed)
        if let window = overlayWindow {
            let mouseGlobal = NSEvent.mouseLocation
            let localX = Double(mouseGlobal.x - window.frame.origin.x)
            let localY = Double(mouseGlobal.y - window.frame.origin.y)
            let localPt = Vec2(x: localX, y: localY)
            simulation.updateCursor(to: localPt, dt: dt)

            // Only accept clicks when Option is held directly over the spider (or while dragging)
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

        // Adaptive throttling: run at 60Hz when active, ~10Hz when perched and web is still
        if !simulation.needsHighFrameRate {
            idleFrameSkipCounter += 1
            if idleFrameSkipCounter < 6 {
                return
            }
            idleFrameSkipCounter = 0
            simulation.step(dt: dt * 6.0)
        } else {
            idleFrameSkipCounter = 0
            simulation.step(dt: dt)
        }

        canvasView?.simulation = simulation
        canvasView?.needsDisplay = true

        // Sync stats to popover & persist periodically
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

        let detectedFullscreen = isActiveAppFullscreen()
        if detectedFullscreen != isAutoHiddenForFullscreen {
            isAutoHiddenForFullscreen = detectedFullscreen
            updateOverlayVisibility()
        }
    }

    private func isActiveAppFullscreen() -> Bool {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return false }
        guard let frontApp = NSWorkspace.shared.frontmostApplication else { return false }
        if frontApp.bundleIdentifier == Bundle.main.bundleIdentifier { return false }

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

            // Abdomen & head
            let abd = NSBezierPath(ovalIn: NSRect(x: 6.2, y: 3.0, width: 5.6, height: 6.4))
            abd.fill()
            let head = NSBezierPath(ovalIn: NSRect(x: 7.0, y: 9.0, width: 4.0, height: 3.8))
            head.fill()

            // 8 crisp legs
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
