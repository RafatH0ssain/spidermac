import AppKit
import StoreKit
import SwiftUI
import SpiderCore

@MainActor
private final class ColonyInstance {
    let index: Int
    var displayIndex: Int
    var simulation: WorldSimulation
    var overlayWindow: OverlayWindow?
    var canvasView: SpiderCanvasView?
    /// Extra per-monitor windows used only by Colony 0 when `territorySpan == .allMonitors`.
    var secondaryOverlays: [(window: OverlayWindow, canvas: SpiderCanvasView)] = []
    var simulationFrame: NSRect = .zero
    var webSnapshot = SpiderRenderer.WebSnapshot()
    var isDraggingSpider: Bool = false
    var isGlobalTwoFingerDragging: Bool = false
    var isExpandedForDrag: Bool = false
    var isSettledAtDropPoint: Bool = false
    var preDragWindowFrame: NSRect? = nil
    /// Where the web should go once the spider is home, if the layout changed meanwhile.
    var frameAfterDrag: NSRect? = nil
    var lastReportedStats: SpiderStats

    init(index: Int, displayIndex: Int, simulation: WorldSimulation) {
        self.index = index
        self.displayIndex = displayIndex
        self.simulation = simulation
        self.lastReportedStats = simulation.stats
    }

    var allWindows: [OverlayWindow] {
        var result: [OverlayWindow] = []
        if let w = overlayWindow { result.append(w) }
        for sec in secondaryOverlays { result.append(sec.window) }
        return result
    }

    func refreshAll() {
        canvasView?.refreshAll()
        for sec in secondaryOverlays { sec.canvas.refreshAll() }
    }

    func refreshLive() {
        canvasView?.refreshLive()
        for sec in secondaryOverlays { sec.canvas.refreshLive() }
    }

    func refreshWeb() {
        canvasView?.refreshWeb()
        for sec in secondaryOverlays { sec.canvas.refreshWeb() }
    }

    func teardownWindows() {
        canvasView?.cancelActiveDrag()
        overlayWindow?.ignoresMouseEvents = true
        overlayWindow?.orderOut(nil)
        overlayWindow?.contentView = nil
        overlayWindow = nil
        canvasView = nil
        for sec in secondaryOverlays {
            sec.canvas.cancelActiveDrag()
            sec.window.ignoresMouseEvents = true
            sec.window.orderOut(nil)
            sec.window.contentView = nil
        }
        secondaryOverlays.removeAll()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var isShowingMenu = false
    /// The popover was opened over another app, which gets the keyboard back even if Spider Studio is open behind it.
    private var isVisitingFromAnotherApp = false
    /// When the popover last closed with the pointer on the icon, other than by Esc or a finished click.
    private var closedUnderPointerAt: TimeInterval = 0
    /// When Spider Studio, the Pro window or the controls window last lost the keyboard.
    private var ownWindowLostKeyboardAt: TimeInterval = 0
    private var isClosingOnPurpose = false
    private let popoverEscape = EscapeStack()
    private var popoverMonitors: [Any] = []
    private var terminateSignal: DispatchSourceSignal?
    private var studioController: SpiderStudioWindowController?
    private var storeManager: ProStoreManager!
    private var upgradeController: ProUpgradeWindowController?
    private var controlsWindow: NSWindow?
    private var pendingSaveWorkItem: DispatchWorkItem?

    private var primaryColony: ColonyInstance!
    private var secondaryColony: ColonyInstance?
    private var viewModel: SpiderAppViewModel!
    private var tickTimer: Timer?
    private var screenShareTimer: Timer?
    private var isTimerHighRate: Bool = false
    private var lastTickTime: CFTimeInterval = CACurrentMediaTime()
    private var statsSyncCounter: Int = 0
    private var isHiddenForSharing = false
    private var coveredDisplays: [NSRect] = []
    /// Windows seen filling a display while their app had the Dock hidden, as video players and games do.
    private var ownFullscreenWindows: Set<CGWindowID> = []
    private var isScreenAsleep: Bool = false
    private var observerTokens: [NSObjectProtocol] = []
    private var trackpadMonitor: Any? = nil
    private var lastSavedStats: SpiderStats = SpiderStats()
    private let systemBridge = MacOSSystemBridge()
    private var windowEdgeCheckCounter: Int = 0

    private let settingsKey = "spidermac.settings.v2"
    private let statsKey = "spidermac.stats.v2"
    private let dropsKey = "spidermac.drops.v1"
    private let hasLaunchedKey = "spidermac.hasLaunched"
    private let firstLaunchKey = "spidermac.firstLaunch"
    private let keepHerAskedKey = MacOSSystemBridge.keepHerAskedKey
    private let ratingAskedKey = "spidermac.ratingAsked"
    private let note = SpiderNote()
    private let showOffController = ShowOffWindowController()
    private var isIntroductionDue = false

    /// Dropped webs by colony index.
    private var dropRecords: [Int: DropRecord] = [:] {
        didSet {
            guard dropRecords != oldValue, let data = try? JSONEncoder().encode(dropRecords) else { return }
            UserDefaults.standard.set(data, forKey: dropsKey)
        }
    }

    private var allColonies: [ColonyInstance] {
        if let sec = secondaryColony {
            return [primaryColony, sec]
        }
        return primaryColony.map { [$0] } ?? []
    }

    private var anyColonyDragging: Bool {
        allColonies.contains { $0.isDraggingSpider }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        storeManager = ProStoreManager()
        upgradeController = ProUpgradeWindowController(storeManager: storeManager)

        let savedStats = loadStats()
        viewModel = SpiderAppViewModel(settings: loadSettings(), stats: savedStats, displayIDs: Self.connectedDisplayIDs, isPro: storeManager.isPro)
        let savedSettings = viewModel.settings
        if let data = UserDefaults.standard.data(forKey: dropsKey) {
            dropRecords = (try? JSONDecoder().decode([Int: DropRecord].self, from: data)) ?? [:]
        }
        self.lastSavedStats = savedStats

        let clamping = layoutClamping(savedSettings)
        let primaryRect = computeOverlayFrame(
            for: savedSettings,
            displayIndex: savedSettings.displayIndex,
            clamping: clamping
        ) ?? NSRect(x: 0, y: 0, width: 400, height: 400)
        let localBounds = Rect2(x: 0, y: 0, width: Double(primaryRect.width), height: Double(primaryRect.height))
        let notchRect = computeNotchRect(in: primaryRect, territorySpan: savedSettings.territorySpan, displayIndex: savedSettings.displayIndex)

        var primarySim = WorldSimulation(
            bounds: localBounds,
            settings: savedSettings,
            stats: savedStats,
            notchRect: notchRect
        )
        primarySim.reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        primaryColony = ColonyInstance(index: 0, displayIndex: savedSettings.displayIndex, simulation: primarySim)
        studioController = SpiderStudioWindowController(viewModel: viewModel)
        storeManager.onEntitlementChanged = { [weak self] unlocked in
            guard let self else { return }
            self.viewModel.setProUnlocked(unlocked)
        }
        setupViewModelCallbacks()
        updateAutoHide()
        setupOverlayWindow(for: primaryColony, frame: primaryRect)
        syncSecondaryColony(with: savedSettings)
        syncDropRecords()
        setupMenuBarItem()
        setupMainMenu()
        quitCleanlyOnSignal()
        setupGlobalHotkeys()
        setupTrackpadMonitor()
        observeSystemEvents()
        updateTimerCadence()
        updateScreenShareTimer()

        if !UserDefaults.standard.bool(forKey: hasLaunchedKey) {
            primaryColony.simulation.bugs.livelyTimeLeft = 240
            primaryColony.simulation.makeEntrance()
            updateTimerCadence()
            // Once she has walked in and waved.
            DispatchQueue.main.asyncAfter(deadline: .now() + 4.5) { [weak self] in
                self?.introduceHer()
            }
        }
        if UserDefaults.standard.object(forKey: firstLaunchKey) == nil {
            UserDefaults.standard.set(Date(), forKey: firstLaunchKey)
        }
    }

    // MARK: - Notes

    private func introduceHer() {
        isIntroductionDue = false
        guard popover?.isShown != true, controlsWindow?.isVisible != true else {
            UserDefaults.standard.set(true, forKey: hasLaunchedKey)
            return
        }
        let openControls = { [weak self] in
            guard let self else { return }
            if let button = self.statusItem?.button, self.menuBarIconIsOnScreen(button) {
                self.showPopover(from: button)
            } else {
                self.showControlsWindow()
            }
        }
        var text = "This is Copper. Rest your pointer near her and she waves. Hold ⌥ and drag to pick her up."
        if let button = statusItem?.button, !menuBarIconIsOnScreen(button) {
            text += " For her controls, open SpiderMac again."
        }
        let shown = showNote(text, [
            .init(title: "Show Controls", isMain: true, action: openControls),
            .init(title: "OK", action: {})
        ], for: 300)
        // Out of sight, for example under a fullscreen app. It comes once she can be seen, or at the next launch.
        isIntroductionDue = !shown
        if shown { UserDefaults.standard.set(true, forKey: hasLaunchedKey) }
    }

    /// Asks once whether to open at login, while somebody is there to see it.
    private func askToKeepHer() {
        let isSomebodyThere = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!) < 20
        foldSecondaryStatsIntoPrimary()
        guard Asking.toKeepHer(caught: primaryColony.simulation.stats.bugsCaught, since: UserDefaults.standard.object(forKey: firstLaunchKey) as? Date, now: Date(), asked: UserDefaults.standard.bool(forKey: keepHerAskedKey), opensAtLogin: MacOSSystemBridge.isLaunchAtLoginEnabled),
              isSomebodyThere, !note.isVisible, !anyColonyDragging, !isAnyWindowOpen else { return }
        let shown = showNote("She’s settled in. Keep her here after a restart?", [
            .init(title: "Keep Her", isMain: true) { [weak self] in
                if MacOSSystemBridge.setLaunchAtLogin(true) {
                    self?.showNote("She’ll be here when you’re back.", for: 4)
                }
            },
            .init(title: "Not Now", action: {})
        ], for: 60)
        if shown { UserDefaults.standard.set(true, forKey: keepHerAskedKey) }
    }

    private var isAnyWindowOpen: Bool {
        popover?.isShown == true || controlsWindow?.isVisible == true || studioController?.isVisible == true || upgradeController?.isVisible == true || showOffController.isVisible
    }

    /// Puts a note beside the first web's spider. Returns false when she is out of sight.
    @discardableResult
    private func showNote(_ text: String, _ choices: [SpiderNote.Choice] = [], for seconds: Double? = nil) -> Bool {
        guard let colony = primaryColony, isShown(colony), colony.simulation.hasSpiders else { return false }
        let spot = simulationToGlobal(colony.simulation.spider.position, in: colony)
        guard let screen = screen(at: spot) ?? colony.overlayWindow?.screen, !coveredDisplays.contains(where: { $0.intersects(screen.frame) }) else { return false }
        note.show(text, choices, beside: spot, clearOf: 46 * colony.simulation.settings.sizeScale, in: screen.visibleFrame, for: seconds)
        return true
    }

    /// Apple decides whether its rating window really appears, and never more than three times a year.
    private func askForRatingIfDue(in controller: NSViewController?) {
        let defaults = UserDefaults.standard
        guard let controller, Asking.forRating(
            caught: primaryColony.simulation.stats.bugsCaught,
            since: defaults.object(forKey: firstLaunchKey) as? Date,
            now: Date(),
            asked: defaults.bool(forKey: ratingAskedKey)
        ) else { return }
        // Not on top of whatever they opened the controls for.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            guard let self, controller.view.window?.isVisible == true, !UserDefaults.standard.bool(forKey: self.ratingAskedKey) else { return }
            UserDefaults.standard.set(true, forKey: self.ratingAskedKey)
            AppStore.requestReview(in: controller)
        }
    }

    /// Opening the app again is the way back in when the menu bar icon is hidden. Always a window: a popover that
    /// opens without a click on the icon ignores Esc and clicks elsewhere.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showControlsWindow()
        popover?.close()
        return false
    }

    /// macOS keeps an auto-hidden menu bar out for as long as a menu bar popover is open, even once its app is gone.
    /// Only a restart clears that, so close it before quitting.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard popover?.isShown == true || studioController?.isVisible == true else { return .terminateNow }
        popover?.close()
        // Saves a name still being typed.
        studioController?.close()
        // A timer, because the main queue stands still when the signal handler below is what got us here.
        let reply = Timer(timeInterval: 0.15, repeats: false) { _ in
            MainActor.assumeIsolated { NSApp.reply(toApplicationShouldTerminate: true) }
        }
        RunLoop.main.add(reply, forMode: .common)
        return .terminateLater
    }

    /// `kill` and updaters send SIGTERM. Quit properly instead of dropping dead.
    private func quitCleanlyOnSignal() {
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler { NSApp.terminate(nil) }
        source.resume()
        terminateSignal = source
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
        foldSecondaryStatsIntoPrimary()
        if let primary = primaryColony {
            saveSettings(viewModel.saved)
            saveStats(primary.simulation.stats)
        }
    }

    // MARK: - Multi-Colony Geometry Helpers

    private struct ColonyLayoutClamping {
        let clampWidth: Bool
        let clampHeight: Bool
        static let none = ColonyLayoutClamping(clampWidth: false, clampHeight: false)
    }

    /// Computes width/height clamping when two colonies share a display so their windows
    /// can never overlap horizontally, vertically, or diagonally on any screen size.
    private func layoutClamping(_ settings: SpiderSettings) -> ColonyLayoutClamping {
        guard let sec = settings.secondaryColony else { return .none }
        let screens = max(1, NSScreen.screens.count)
        let secDisplay = min(max(0, sec.displayIndex), screens - 1)
        guard secDisplay == min(max(0, settings.displayIndex), screens - 1) else { return .none }
        if settings.homeCorner.isTop == sec.homeCorner.isTop {
            // Same horizontal edge (topLeft+topRight or bottomLeft+bottomRight)
            return ColonyLayoutClamping(clampWidth: true, clampHeight: false)
        } else {
            // Opposite horizontal edges (vertical pair or diagonal pair)
            return ColonyLayoutClamping(clampWidth: true, clampHeight: true)
        }
    }

    /// Names each display so it can be recognised after it moves in the list. Same order as NSScreen.screens.
    private static var connectedDisplayIDs: [String] {
        NSScreen.screens.map(identity)
    }

    private static func identity(of screen: NSScreen) -> String {
        let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? 0
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue() else { return "display \(number)" }
        return CFUUIDCreateString(nil, uuid) as String
    }

    private func screen(forDisplayIndex displayIndex: Int) -> NSScreen? {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return NSScreen.main }
        let clamped = min(max(0, displayIndex), screens.count - 1)
        return screens[clamped]
    }

    private func computeOverlayFrame(
        for settings: SpiderSettings,
        displayIndex: Int,
        clamping: ColonyLayoutClamping
    ) -> NSRect? {
        guard let targetScreen = screen(forDisplayIndex: displayIndex) else { return nil }
        let vf = targetScreen.visibleFrame
        // For top-anchored webs, extend all the way to the physical top edge (screen.frame.maxY)
        // so webs reach the top of notched MacBook displays and cradle cleanly around the camera notch.
        let topEdgeY = targetScreen.frame.maxY

        switch settings.territorySpan {
        case .corner:
            let maxW = clamping.clampWidth ? min(400.0, vf.width * 0.46) : 400.0
            let maxH = clamping.clampHeight ? min(400.0, vf.height * 0.46) : 400.0
            let size = min(min(maxW, maxH), min(vf.width, vf.height) * 0.65)
            let x = settings.homeCorner.isLeft ? vf.minX : (vf.maxX - size)
            let y = settings.homeCorner.isTop ? (topEdgeY - size) : vf.minY
            return NSRect(x: x, y: y, width: size, height: size)

        case .halfTop:
            var w = vf.width * (clamping.clampWidth ? 0.48 : 0.54)
            // Beside the camera notch, not under it.
            if settings.homeCorner.isTop, let beside = settings.homeCorner.isLeft ? targetScreen.auxiliaryTopLeftArea : targetScreen.auxiliaryTopRightArea, beside.width > 200 {
                w = min(w, beside.width)
            }
            let h = min(380.0, vf.height * (clamping.clampHeight ? 0.46 : 0.52))
            let x = settings.homeCorner.isLeft ? vf.minX : (vf.maxX - w)
            let y = settings.homeCorner.isTop ? (topEdgeY - h) : vf.minY
            return NSRect(x: x, y: y, width: w, height: h)

        case .fullTop:
            let h = min(380.0, vf.height * 0.52)
            let y = settings.homeCorner.isTop ? (topEdgeY - h) : vf.minY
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
            let y = settings.homeCorner.isTop ? (screens[0].frame.maxY - bandH) : primaryVF.minY
            return NSRect(x: minX, y: y, width: maxX - minX, height: bandH)
        }
    }

    /// Counts the top row of pixels, which `NSRect.contains` leaves out.
    private func screen(at point: NSPoint) -> NSScreen? {
        NSScreen.screens.first { NSMouseInRect(point, $0.frame, false) }
    }

    private func screenContainingCursor() -> NSScreen? {
        return screen(at: NSEvent.mouseLocation)
            ?? primaryColony?.overlayWindow?.screen
            ?? NSScreen.main
            ?? NSScreen.screens.first
    }

    /// The notch in overlay coordinates, from the screen's safe area.
    private func computeNotchRect(
        in overlayFrame: NSRect,
        territorySpan: TerritorySpan,
        displayIndex: Int
    ) -> Rect2? {
        let screens: [NSScreen]
        if territorySpan == .allMonitors {
            screens = NSScreen.screens
        } else if let target = screen(forDisplayIndex: displayIndex) {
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
            // In All Displays the band hangs from the top of every display, so the notch is always at the top of the band.
            let isTopBand = territorySpan == .allMonitors && overlayFrame.maxY == screens[0].frame.maxY
            let globalNotch = NSRect(x: notchMinX, y: isTopBand ? overlayFrame.maxY - topInset : notchBottomY, width: notchMaxX - notchMinX, height: topInset)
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

    private func cancelActiveDrag(for colony: ColonyInstance) {
        colony.canvasView?.cancelActiveDrag()
        for sec in colony.secondaryOverlays {
            sec.canvas.cancelActiveDrag()
        }
        colony.isGlobalTwoFingerDragging = false
        if colony.isDraggingSpider {
            colony.isDraggingSpider = false
            _ = colony.simulation.endInteractiveDrag()
            updateVisibility(of: colony)
        }
        for w in colony.allWindows {
            w.ignoresMouseEvents = true
        }
    }

    private func cancelAllActiveDrags() {
        for colony in allColonies {
            cancelActiveDrag(for: colony)
        }
    }

    // MARK: - Secondary Colony Lifecycle

    private func foldSecondaryStatsIntoPrimary() {
        guard let sec = secondaryColony, let primary = primaryColony else { return }
        let cur = sec.simulation.stats
        let prev = sec.lastReportedStats
        let dBugs = max(0, cur.bugsCaught - prev.bugsCaught)
        let dSpun = max(0, cur.strandsSpun - prev.strandsSpun)
        let dRep = max(0, cur.strandsRepaired - prev.strandsRepaired)
        let dVenom = max(0, cur.venomShots - prev.venomShots)
        let dMolts = max(0, cur.molts - prev.molts)
        if dBugs > 0 || dSpun > 0 || dRep > 0 || dVenom > 0 || dMolts > 0 {
            primary.simulation.stats.bugsCaught += dBugs
            primary.simulation.stats.strandsSpun += dSpun
            primary.simulation.stats.strandsRepaired += dRep
            primary.simulation.stats.venomShots += dVenom
            primary.simulation.stats.molts += dMolts
            sec.lastReportedStats = cur
        }
    }

    private func syncSecondaryColony(with masterSettings: SpiderSettings) {
        guard let secConfig = masterSettings.secondaryColony,
              let secSettings = masterSettings.settingsForSecondaryColony() else {
            if let existing = secondaryColony {
                foldSecondaryStatsIntoPrimary()
                cancelActiveDrag(for: existing)
                existing.teardownWindows()
                secondaryColony = nil
            }
            return
        }

        let secDisplay = min(max(0, secConfig.displayIndex), max(1, NSScreen.screens.count) - 1)
        let clamping = layoutClamping(masterSettings)
        let targetFrame = computeOverlayFrame(
            for: secSettings,
            displayIndex: secDisplay,
            clamping: clamping
        ) ?? NSRect(x: 0, y: 0, width: 400, height: 400)

        if let existing = secondaryColony {
            let oldSettings = existing.simulation.settings
            let layoutExplicitlyChanged =
                oldSettings.homeCorner != secSettings.homeCorner ||
                oldSettings.territorySpan != secSettings.territorySpan ||
                existing.displayIndex != secDisplay ||
                (oldSettings.stayWhereDropped && !secSettings.stayWhereDropped && existing.isSettledAtDropPoint)
            let frameChanged =
                abs(existing.simulationFrame.width - targetFrame.width) > 1.0 ||
                abs(existing.simulationFrame.height - targetFrame.height) > 1.0 ||
                abs(existing.simulationFrame.origin.x - targetFrame.origin.x) > 1.0 ||
                abs(existing.simulationFrame.origin.y - targetFrame.origin.y) > 1.0

            existing.displayIndex = secDisplay
            if layoutExplicitlyChanged {
                existing.isSettledAtDropPoint = false
                cancelActiveDrag(for: existing)
                existing.isExpandedForDrag = false
                existing.preDragWindowFrame = nil
                applyOverlayFrames(for: existing, simFrame: targetFrame, settings: secSettings)
                let notch = computeNotchRect(in: targetFrame, territorySpan: secSettings.territorySpan, displayIndex: secDisplay)
                existing.simulation.resize(
                    bounds: Rect2(x: 0, y: 0, width: Double(targetFrame.width), height: Double(targetFrame.height)),
                    notchRect: notch
                )
            } else if existing.isExpandedForDrag {
                if !existing.isSettledAtDropPoint {
                    existing.frameAfterDrag = targetFrame
                }
            } else if !existing.isSettledAtDropPoint && frameChanged {
                applyOverlayFrames(for: existing, simFrame: targetFrame, settings: secSettings)
                let notch = computeNotchRect(in: targetFrame, territorySpan: secSettings.territorySpan, displayIndex: secDisplay)
                existing.simulation.resize(
                    bounds: Rect2(x: 0, y: 0, width: Double(targetFrame.width), height: Double(targetFrame.height)),
                    notchRect: notch
                )
            }
            existing.simulation.applySettings(secSettings)
            existing.refreshAll()
        } else {
            let localBounds = Rect2(x: 0, y: 0, width: Double(targetFrame.width), height: Double(targetFrame.height))
            let notch = computeNotchRect(in: targetFrame, territorySpan: secSettings.territorySpan, displayIndex: secDisplay)
            var sim = WorldSimulation(
                bounds: localBounds,
                settings: secSettings,
                stats: SpiderStats(),
                notchRect: notch
            )
            sim.reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            let instance = ColonyInstance(index: 1, displayIndex: secDisplay, simulation: sim)
            secondaryColony = instance
            setupOverlayWindow(for: instance, frame: targetFrame)
        }
    }

    // MARK: - Setup

    private func setupViewModelCallbacks() {
        viewModel.onSettingsChanged = { [weak self] rawSettings in
            guard let self else { return }
            let liveMonitors = max(1, NSScreen.screens.count)
            let newSettings = rawSettings.effective(isPro: self.storeManager.isPro, monitorCount: liveMonitors)
            self.viewModel.syncSanitizedSettings(newSettings, monitorCount: liveMonitors)

            let oldSettings = self.primaryColony.simulation.settings
            if !newSettings.interactiveDragEnabled {
                for c in self.allColonies where c.isDraggingSpider && !c.isGlobalTwoFingerDragging {
                    self.cancelActiveDrag(for: c)
                }
            }
            if !newSettings.trackpadGesturesEnabled {
                for c in self.allColonies where c.isGlobalTwoFingerDragging {
                    self.cancelActiveDrag(for: c)
                }
            }

            let clamping = self.layoutClamping(newSettings)
            if let newPrimaryFrame = self.computeOverlayFrame(
                for: newSettings,
                displayIndex: newSettings.displayIndex,
                clamping: clamping
            ) {
                let layoutExplicitlyChanged =
                    oldSettings.homeCorner != newSettings.homeCorner ||
                    oldSettings.territorySpan != newSettings.territorySpan ||
                    oldSettings.displayIndex != newSettings.displayIndex ||
                    (oldSettings.stayWhereDropped && !newSettings.stayWhereDropped && self.primaryColony.isSettledAtDropPoint)
                let frameChanged =
                    abs(self.primaryColony.simulationFrame.width - newPrimaryFrame.width) > 1.0 ||
                    abs(self.primaryColony.simulationFrame.height - newPrimaryFrame.height) > 1.0 ||
                    abs(self.primaryColony.simulationFrame.origin.x - newPrimaryFrame.origin.x) > 1.0 ||
                    abs(self.primaryColony.simulationFrame.origin.y - newPrimaryFrame.origin.y) > 1.0

                self.primaryColony.displayIndex = newSettings.displayIndex
                if layoutExplicitlyChanged {
                    self.primaryColony.isSettledAtDropPoint = false
                    self.cancelActiveDrag(for: self.primaryColony)
                    self.primaryColony.isExpandedForDrag = false
                    self.primaryColony.preDragWindowFrame = nil
                    self.applyOverlayFrames(for: self.primaryColony, simFrame: newPrimaryFrame, settings: newSettings)
                    let notch = self.computeNotchRect(
                        in: newPrimaryFrame,
                        territorySpan: newSettings.territorySpan,
                        displayIndex: newSettings.displayIndex
                    )
                    self.primaryColony.simulation.resize(
                        bounds: Rect2(x: 0, y: 0, width: Double(newPrimaryFrame.width), height: Double(newPrimaryFrame.height)),
                        notchRect: notch
                    )
                } else if self.primaryColony.isExpandedForDrag {
                    if !self.primaryColony.isSettledAtDropPoint {
                        self.primaryColony.frameAfterDrag = newPrimaryFrame
                    }
                } else if !self.primaryColony.isSettledAtDropPoint && frameChanged {
                    self.applyOverlayFrames(for: self.primaryColony, simFrame: newPrimaryFrame, settings: newSettings)
                    let notch = self.computeNotchRect(
                        in: newPrimaryFrame,
                        territorySpan: newSettings.territorySpan,
                        displayIndex: newSettings.displayIndex
                    )
                    self.primaryColony.simulation.resize(
                        bounds: Rect2(x: 0, y: 0, width: Double(newPrimaryFrame.width), height: Double(newPrimaryFrame.height)),
                        notchRect: notch
                    )
                }
            }

            self.primaryColony.simulation.applySettings(newSettings)
            self.syncSecondaryColony(with: newSettings)
            self.syncDropRecords()
            self.scheduleSaveSettings(self.viewModel.saved)

            if oldSettings.windowEdgeWebbing != newSettings.windowEdgeWebbing {
                self.syncWindowEdgeTethers()
            }
            if oldSettings.autoHideFullscreen != newSettings.autoHideFullscreen ||
               oldSettings.autoHideScreenShare != newSettings.autoHideScreenShare ||
               oldSettings.isHidden != newSettings.isHidden {
                self.updateAutoHide()
                self.updateScreenShareTimer()
            }
            if oldSettings.trackpadGesturesEnabled != newSettings.trackpadGesturesEnabled ||
               oldSettings.isHidden != newSettings.isHidden {
                self.syncTrackpadMonitor()
            }
            if oldSettings.globalShortcutsEnabled != newSettings.globalShortcutsEnabled {
                self.syncGlobalHotkeys()
            }
            self.updateOverlayVisibility()
            self.updateTimerCadence()
            self.refreshAllOverlays()
        }

        viewModel.onOpenStudio = { [weak self] in
            guard let self else { return }
            self.isVisitingFromAnotherApp = false
            self.popover?.close()
            self.studioController?.show()
            self.controlsWindow?.close()
        }

        viewModel.onShowSomeone = { [weak self] in
            guard let self else { return }
            self.isVisitingFromAnotherApp = false
            self.popover?.close()
            self.showOffController.show(self.viewModel.activeRoster, settings: self.viewModel.settings)
            self.controlsWindow?.close()
        }

        viewModel.onRequestUpgrade = { [weak self] feature in
            guard let self else { return }
            self.isVisitingFromAnotherApp = false
            self.popover?.close()
            self.upgradeController?.show(highlighting: feature, spider: self.viewModel.wantedSpider)
            self.viewModel.wantedSpider = nil
            self.controlsWindow?.close()
        }

        viewModel.onSpawnBug = { [weak self] kind, colonyIdx in
            guard let self else { return }
            let allowedKind = self.storeManager.isPro ? kind : nil
            let allowedColony = self.storeManager.isPro ? colonyIdx : 0
            let target = (allowedColony == 1 ? self.secondaryColony : nil) ?? self.primaryColony!
            _ = target.simulation.spawnBug(kind: allowedKind)
            self.showIfHidden()
            self.updateTimerCadence()
            target.refreshAll()
        }

        viewModel.onSetWebFill = { [weak self] fraction, colonyIdx in
            guard let self else { return }
            let target = (colonyIdx == 1 ? self.secondaryColony : nil) ?? self.primaryColony!
            target.simulation.setWebFill(fraction)
            self.updateTimerCadence()
            target.refreshAll()
        }

        viewModel.onBringHome = { [weak self] colonyIdx in
            guard let self, let colony = colonyIdx == 1 ? self.secondaryColony : self.primaryColony,
                  colony.isSettledAtDropPoint else { return }
            self.dropRecords[colony.index] = nil
            colony.isSettledAtDropPoint = false
            self.viewModel.onSettingsChanged?(self.viewModel.settings)
        }

        viewModel.onQuit = {
            NSApp.terminate(nil)
        }
    }

    private func setupOverlayWindow(for colony: ColonyInstance, frame: NSRect) {
        let window = OverlayWindow(frame: frame)
        let canvas = SpiderCanvasView(frame: NSRect(origin: .zero, size: frame.size))
        canvas.autoresizingMask = [.width, .height]
        wireCanvasCallbacks(canvas, window: window, colony: colony)

        window.contentView = canvas

        colony.overlayWindow = window
        colony.canvasView = canvas
        applyOverlayFrames(for: colony, simFrame: frame, settings: colony.simulation.settings)
        _ = colony.webSnapshot.needsRedraw(
            sim: colony.simulation,
            isDarkMode: canvas.isDarkAppearance,
            size: colony.simulationFrame.size,
            scale: window.backingScaleFactor,
            now: CACurrentMediaTime()
        )
        colony.refreshAll()
        updateOverlayVisibility()
    }

    private func wireCanvasCallbacks(_ canvas: SpiderCanvasView, window: OverlayWindow, colony: ColonyInstance) {
        canvas.renderWeb = { [weak self, weak window, weak colony] ctx, _, isDark in
            guard let self, let window, let colony, !colony.simulation.settings.isHidden else { return }
            let offset = self.renderOffset(for: window.frame, in: colony)
            ctx.saveGState()
            ctx.translateBy(x: offset.x, y: offset.y)
            SpiderRenderer.renderWeb(
                simulation: colony.simulation,
                in: ctx,
                isDarkMode: isDark
            )
            ctx.restoreGState()
        }
        canvas.renderLive = { [weak self, weak window, weak colony] ctx, _, isDark in
            guard let self, let window, let colony, !colony.simulation.settings.isHidden else { return }
            let offset = self.renderOffset(for: window.frame, in: colony)
            ctx.saveGState()
            ctx.translateBy(x: offset.x, y: offset.y)
            SpiderRenderer.renderLive(
                simulation: colony.simulation,
                in: ctx,
                isDarkMode: isDark
            )
            ctx.restoreGState()
        }
        canvas.hitTestSpider = { [weak self, weak window, weak colony] pt in
            guard let self, let window, let colony else { return false }
            let offset = self.renderOffset(for: window.frame, in: colony)
            let simPt = Vec2(x: pt.x - Double(offset.x), y: pt.y - Double(offset.y))
            return colony.simulation.isCursorOverDraggable(simPt)
        }

        canvas.onDragBegan = { [weak self, weak window, weak colony] pt in
            guard let self, let colony else { return }
            let simPt: Vec2
            if let window {
                let offset = self.renderOffset(for: window.frame, in: colony)
                simPt = Vec2(x: pt.x - Double(offset.x), y: pt.y - Double(offset.y))
            } else {
                simPt = self.globalToSimulation(NSEvent.mouseLocation, in: colony)
            }
            colony.isDraggingSpider = true
            if colony.simulation.settings.hapticsEnabled {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            }

            let oldSimFrame = colony.simulationFrame
            if !colony.isExpandedForDrag {
                colony.preDragWindowFrame = oldSimFrame
                colony.frameAfterDrag = nil
            }
            colony.isExpandedForDrag = true
            let fullFrame = self.dragFrame(for: colony)
            let delta = Vec2(
                x: Double(oldSimFrame.origin.x - fullFrame.origin.x),
                y: Double(oldSimFrame.origin.y - fullFrame.origin.y)
            )
            colony.simulationFrame = fullFrame
            self.layOutWindows(for: colony, frames: NSScreen.screens.map(self.roamFrame(of:)))
            colony.simulation.makeRoomForDrag(
                by: delta,
                newBounds: Rect2(x: 0, y: 0, width: Double(fullFrame.width), height: Double(fullFrame.height))
            )
            if colony.simulation.beginInteractiveDrag(at: simPt + delta) {
                UserDefaults.standard.set(true, forKey: "spidermac.hasPickedHerUp")
                self.note.close()
            }
            self.updateTimerCadence()
            colony.refreshAll()
        }

        canvas.onDragMoved = { [weak self, weak colony] _ in
            guard let self, let colony else { return }
            let localPt = self.globalToSimulation(NSEvent.mouseLocation, in: colony)
            colony.simulation.updateInteractiveDrag(to: localPt)
            colony.refreshLive()
        }

        canvas.onDragDelta = { [weak self, weak colony] delta in
            guard let self, let colony else { return }
            let currentPos = colony.simulation.activeDraggedPosition
            var next = colony.simulation.bounds.clamped(currentPos + delta, inset: 12)
            // Displays of different sizes leave gaps; stay on the current one instead of going into them.
            let point = self.simulationToGlobal(next, in: colony)
            if !NSScreen.screens.contains(where: { self.roamFrame(of: $0).contains(point) }),
               let screen = self.screen(at: self.simulationToGlobal(currentPos, in: colony)) {
                let area = self.roamFrame(of: screen).insetBy(dx: 12, dy: 12)
                next.x += Double(min(max(point.x, area.minX), area.maxX) - point.x)
                next.y += Double(min(max(point.y, area.minY), area.maxY) - point.y)
            }
            colony.simulation.updateInteractiveDrag(to: next)
            colony.refreshLive()
        }

        canvas.onResize = { [weak self, weak colony] amount in
            guard let self, let colony, colony.simulation.settings.trackpadGesturesEnabled else { return }
            let nextScale = Math2D.clamp(self.viewModel.settings.sizeScale + amount, min: 0.5, max: 1.5)
            self.viewModel.update { $0.sizeScale = nextScale }
        }

        canvas.onTurn = { [weak self, weak window, weak colony] degrees, pt in
            guard let self, let colony, colony.simulation.settings.trackpadGesturesEnabled else { return }
            let simPt: Vec2
            if let window {
                let offset = self.renderOffset(for: window.frame, in: colony)
                simPt = Vec2(x: pt.x - Double(offset.x), y: pt.y - Double(offset.y))
            } else {
                simPt = pt
            }
            let radians = degrees * .pi / 180.0
            colony.simulation.rotateSpider(by: radians, near: simPt)
            self.updateTimerCadence()
            colony.refreshLive()
        }

        canvas.onDragEnded = { [weak self, weak colony] in
            guard let self, let colony else { return }
            colony.isDraggingSpider = false
            colony.isGlobalTwoFingerDragging = false
            for w in colony.allWindows {
                w.ignoresMouseEvents = true
            }

            let wasSpiderDrag = (colony.simulation.draggedBugId == nil)
            let dropLocal = colony.simulation.activeDraggedPosition
            let dropGlobal = self.simulationToGlobal(dropLocal, in: colony)
            let dropScreen = self.screen(at: dropGlobal) ?? self.screenContainingCursor()

            if wasSpiderDrag && colony.simulation.settings.stayWhereDropped, let screen = dropScreen {
                let vf = screen.visibleFrame
                let boxSize = min(400.0, min(vf.width, vf.height) * 0.65)
                let newX = max(vf.minX, min(vf.maxX - boxSize, dropGlobal.x - boxSize * 0.5))
                let newY = max(vf.minY, min(vf.maxY - boxSize, dropGlobal.y - boxSize * 0.5))
                let newFrame = NSRect(x: newX, y: newY, width: boxSize, height: boxSize)
                let localDrop = Vec2(x: Double(dropGlobal.x - newX), y: Double(dropGlobal.y - newY))
                self.dropRecords[colony.index] = DropRecord(
                    frame: Rect2(x: Double(newX), y: Double(newY), width: Double(boxSize), height: Double(boxSize)),
                    point: localDrop,
                    screenID: Self.identity(of: screen),
                    screenOrigin: Vec2(x: Double(screen.frame.minX), y: Double(screen.frame.minY)),
                    colony: colony.index,
                    settings: self.viewModel.saved
                )
                self.settle(colony, in: newFrame, at: localDrop)
            } else {
                _ = colony.simulation.endInteractiveDrag()
                if !wasSpiderDrag, !colony.simulation.isAnySpiderHeadingHome, colony.isExpandedForDrag, let restore = colony.preDragWindowFrame {
                    self.giveBackDragRoom(for: colony, to: restore)
                }
            }
            self.updateVisibility(of: colony)
            self.updateTimerCadence()
            colony.refreshAll()
        }
    }

    private func giveBackDragRoom(for colony: ColonyInstance, to home: NSRect) {
        let settings = colony.simulation.settings
        let delta = Vec2(
            x: Double(colony.simulationFrame.origin.x - home.origin.x),
            y: Double(colony.simulationFrame.origin.y - home.origin.y)
        )
        colony.isExpandedForDrag = false
        colony.preDragWindowFrame = nil
        applyOverlayFrames(for: colony, simFrame: home, settings: settings)
        colony.simulation.giveBackDragRoom(
            by: delta,
            newBounds: Rect2(x: 0, y: 0, width: Double(home.width), height: Double(home.height))
        )
        if let next = colony.frameAfterDrag, next != home {
            applyOverlayFrames(for: colony, simFrame: next, settings: settings)
            colony.simulation.resize(
                bounds: Rect2(x: 0, y: 0, width: Double(next.width), height: Double(next.height)),
                notchRect: computeNotchRect(in: next, territorySpan: settings.territorySpan, displayIndex: colony.displayIndex)
            )
        }
        colony.frameAfterDrag = nil
    }

    private func settle(_ colony: ColonyInstance, in frame: NSRect, at point: Vec2) {
        colony.isExpandedForDrag = false
        colony.isSettledAtDropPoint = true
        colony.preDragWindowFrame = nil
        colony.simulationFrame = frame
        layOutWindows(for: colony, frames: [frame])
        colony.simulation.settleWebAtDropPoint(
            point,
            newBounds: Rect2(x: 0, y: 0, width: Double(frame.width), height: Double(frame.height))
        )
    }

    /// Where a colony's saved drop is now, or nil while its display is away.
    private func dropFrame(for colony: ColonyInstance) -> NSRect? {
        let origins = Dictionary(NSScreen.screens.map { (Self.identity(of: $0), Vec2(x: Double($0.frame.minX), y: Double($0.frame.minY))) }) { first, _ in first }
        guard let r = dropRecords[colony.index]?.frame(on: origins) else { return nil }
        let frame = NSRect(x: r.x, y: r.y, width: r.width, height: r.height)
        return NSScreen.screens.contains { $0.frame.contains(frame) } ? frame : nil
    }

    /// Forgets drops the user has since undone and puts the rest back once their display is connected.
    private func syncDropRecords() {
        dropRecords = dropRecords.filter { $0.value.isValid(for: viewModel.saved, colony: $0.key) }
        for colony in allColonies where colony.simulation.settings.stayWhereDropped
            && !colony.isSettledAtDropPoint && !colony.isDraggingSpider && !colony.isExpandedForDrag {
            if let frame = dropFrame(for: colony), let record = dropRecords[colony.index] {
                settle(colony, in: frame, at: record.point)
            }
        }
    }

    private func screenBandFrame(for screen: NSScreen, settings: SpiderSettings, bandHeight: CGFloat) -> NSRect {
        let vf = screen.visibleFrame
        let h = min(bandHeight, vf.height)
        let y = settings.homeCorner.isTop ? (screen.frame.maxY - h) : vf.minY
        return NSRect(x: vf.minX, y: y, width: vf.width, height: h)
    }

    /// One band drawn across a window per display. A dropped web is a single box, whatever the area setting says.
    private func spansAllDisplays(_ colony: ColonyInstance) -> Bool {
        colony.index == 0 && !colony.isSettledAtDropPoint
            && colony.simulation.settings.territorySpan == .allMonitors && NSScreen.screens.count > 1
    }

    /// A display from the Dock up to the physical top edge.
    private func roamFrame(of screen: NSScreen) -> NSRect {
        let vf = screen.visibleFrame
        return NSRect(x: vf.minX, y: vf.minY, width: vf.width, height: screen.frame.maxY - vf.minY)
    }

    /// Room for a drag to reach every display. In All Displays the webs keep hanging from their own edges.
    private func dragFrame(for colony: ColonyInstance) -> NSRect {
        let roams = NSScreen.screens.map(roamFrame(of:))
        let all = roams.reduce(colony.simulationFrame) { $0.union($1) }
        guard spansAllDisplays(colony) else { return all }
        let band = colony.simulationFrame
        let height = roams.map(\.height).max() ?? band.height
        let y = colony.simulation.settings.homeCorner.isTop ? band.maxY - height : band.minY
        return NSRect(x: band.minX, y: y, width: band.width, height: height)
    }

    /// One window per frame, reusing the ones already open.
    private func layOutWindows(for colony: ColonyInstance, frames: [NSRect]) {
        guard let first = frames.first else { return }
        colony.overlayWindow?.setFrame(first, display: false)
        while colony.secondaryOverlays.count > frames.count - 1 {
            colony.secondaryOverlays.removeLast().window.orderOut(nil)
        }
        for (idx, frame) in frames.dropFirst().enumerated() {
            if idx < colony.secondaryOverlays.count {
                colony.secondaryOverlays[idx].window.setFrame(frame, display: false)
            } else {
                let window = OverlayWindow(frame: frame)
                let canvas = SpiderCanvasView(frame: NSRect(origin: .zero, size: frame.size))
                canvas.autoresizingMask = [.width, .height]
                wireCanvasCallbacks(canvas, window: window, colony: colony)
                window.contentView = canvas
                colony.secondaryOverlays.append((window: window, canvas: canvas))
            }
        }
        updateVisibility(of: colony)
    }

    private func renderOffset(for windowFrame: NSRect, in colony: ColonyInstance) -> CGPoint {
        let dx = colony.simulationFrame.minX - windowFrame.minX
        let dy: CGFloat
        if spansAllDisplays(colony) {
            dy = colony.simulation.settings.homeCorner.isTop ? (windowFrame.height - colony.simulationFrame.height) : 0
        } else {
            dy = colony.simulationFrame.minY - windowFrame.minY
        }
        return CGPoint(x: dx, y: dy)
    }

    private func globalToSimulation(_ globalPt: NSPoint, in colony: ColonyInstance) -> Vec2 {
        if spansAllDisplays(colony) {
            let sc = screen(at: globalPt) ?? NSScreen.screens.first
            let localX = Double(globalPt.x - colony.simulationFrame.minX)
            if let sc {
                let localY = colony.simulation.settings.homeCorner.isTop
                    ? Double(colony.simulationFrame.height - (sc.frame.maxY - globalPt.y))
                    : Double(globalPt.y - sc.visibleFrame.minY)
                return Vec2(x: localX, y: localY)
            }
            return Vec2(x: localX, y: Double(globalPt.y - colony.simulationFrame.minY))
        }
        return Vec2(
            x: Double(globalPt.x - colony.simulationFrame.minX),
            y: Double(globalPt.y - colony.simulationFrame.minY)
        )
    }

    private func simulationToGlobal(_ pt: Vec2, in colony: ColonyInstance) -> NSPoint {
        let frame = colony.simulationFrame
        let x = frame.minX + CGFloat(pt.x)
        // Displays above one another share the same x, so go by the one the cursor is on.
        let candidates = NSScreen.screens.filter { ($0.frame.minX..<$0.frame.maxX).contains(x) }
        guard spansAllDisplays(colony),
              let screen = candidates.first(where: { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) }) ?? candidates.first else {
            return NSPoint(x: x, y: frame.minY + CGFloat(pt.y))
        }
        let y = colony.simulation.settings.homeCorner.isTop
            ? screen.frame.maxY - frame.height + CGFloat(pt.y)
            : screen.visibleFrame.minY + CGFloat(pt.y)
        return NSPoint(x: x, y: y)
    }

    private func applyOverlayFrames(for colony: ColonyInstance, simFrame: NSRect, settings: SpiderSettings) {
        colony.simulationFrame = simFrame
        let screens = NSScreen.screens
        let spansAll = colony.index == 0 && !colony.isSettledAtDropPoint && settings.territorySpan == .allMonitors && screens.count > 1
        layOutWindows(for: colony, frames: spansAll
            ? screens.map { screenBandFrame(for: $0, settings: settings, bandHeight: simFrame.height) }
            : [simFrame])
    }

    private func refreshAllOverlays() {
        for colony in allColonies {
            colony.refreshAll()
        }
    }

    /// A bug nobody can see is no use.
    private func showIfHidden() {
        if viewModel.settings.isHidden { viewModel.update { $0.isHidden = false } }
    }

    private func setupGlobalHotkeys() {
        systemBridge.onToggleHide = { [weak self] in
            guard let self else { return }
            self.viewModel.update { $0.isHidden.toggle() }
        }
        systemBridge.onSpawnBug = { [weak self] in
            guard let self else { return }
            let target = (self.viewModel.selectedColonyIndex == 1 ? self.secondaryColony : nil) ?? self.primaryColony!
            _ = target.simulation.spawnBug()
            self.showIfHidden()
            self.updateTimerCadence()
            target.refreshAll()
        }
        syncGlobalHotkeys()
    }

    private func syncGlobalHotkeys() {
        if viewModel.settings.globalShortcutsEnabled {
            systemBridge.registerGlobalHotkeys()
        } else {
            systemBridge.unregisterGlobalHotkeys()
        }
        viewModel.unavailableHotkeys = systemBridge.unavailableHotkeys
    }

    /// Watches trackpad gestures over spiders and bugs without ever taking the mouse.
    private func setupTrackpadMonitor() {
        syncTrackpadMonitor()
    }

    private func syncTrackpadMonitor() {
        let shouldMonitor = primaryColony.simulation.settings.trackpadGesturesEnabled
            && !primaryColony.simulation.settings.isHidden
        if shouldMonitor {
            if trackpadMonitor == nil {
                trackpadMonitor = NSEvent.addGlobalMonitorForEvents(
                    matching: .scrollWheel
                ) { [weak self] event in
                    MainActor.assumeIsolated {
                        self?.handleTrackpadGestureEvent(event)
                    }
                }
            }
        } else {
            if let mon = trackpadMonitor {
                NSEvent.removeMonitor(mon)
                trackpadMonitor = nil
            }
        }
    }

    private func handleTrackpadGestureEvent(_ event: NSEvent) {
        guard primaryColony.simulation.settings.trackpadGesturesEnabled,
              !isHiddenEverywhere,
              event.hasPreciseScrollingDeltas, event.momentumPhase.isEmpty else { return }

        let mouseGlobal = NSEvent.mouseLocation

        // If a colony is already in a two-finger drag, route scroll updates straight to it.
        if let draggingColony = allColonies.first(where: { $0.isGlobalTwoFingerDragging }) {
            switch event.phase {
            case .changed:
                draggingColony.canvasView?.onDragDelta?(SpiderCanvasView.dragDelta(for: event))
            case .ended, .cancelled:
                draggingColony.isGlobalTwoFingerDragging = false
                draggingColony.canvasView?.onDragEnded?()
            default:
                break
            }
            return
        }

        guard !coveredDisplays.contains(where: { NSMouseInRect(mouseGlobal, $0, false) }) else { return }

        // With ⌥ or ⌘ held, the canvas takes the slide as resizing or turning.
        guard event.modifierFlags.isDisjoint(with: [.option, .command]) else { return }

        // Otherwise route to the first colony whose spider/bug is under the cursor.
        for colony in allColonies {
            guard let window = colony.overlayWindow else { continue }
            let pt = globalToSimulation(mouseGlobal, in: colony)
            let offset = renderOffset(for: window.frame, in: colony)
            let canvasPt = Vec2(x: pt.x + Double(offset.x), y: pt.y + Double(offset.y))

            if event.phase == .began && !anyColonyDragging && colony.simulation.isCursorOverDraggable(pt) {
                colony.isGlobalTwoFingerDragging = true
                colony.canvasView?.onDragBegan?(canvasPt)
                return
            }
        }
    }

    /// Menu bar apps never show this, but ⌘C, ⌘V, ⌘W and the rest only work if a menu has them.
    private func setupMainMenu() {
        let app = NSMenu()
        app.addItem(withTitle: "Quit SpiderMac", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")

        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        window.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")

        let main = NSMenu()
        for menu in [app, edit, window] {
            let item = NSMenuItem()
            item.submenu = menu
            main.addItem(item)
        }
        NSApp.mainMenu = main
    }

    private func setupMenuBarItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = makeMenuBarSpiderIcon()
            button.image?.isTemplate = true
            button.action = #selector(togglePopover(_:))
            button.target = self
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.toolTip = "SpiderMac"
        }
        self.statusItem = item
    }

    private static func rememberFrontApp() {
        if let app = NSWorkspace.shared.frontmostApplication, app != .current {
            MacOSSystemBridge.previousApp = app
        }
    }

    private func observeSystemEvents() {
        Self.rememberFrontApp()
        let screenObs = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.note.close()
                self?.handleScreenChange()
            }
        }
        observerTokens.append(screenObs)

        observerTokens.append(NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            let window = note.object as? NSWindow
            MainActor.assumeIsolated {
                if MacOSSystemBridge.isOwnWindow(window) { self?.ownWindowLostKeyboardAt = CACurrentMediaTime() }
            }
        })

        let wsCenter = NSWorkspace.shared.notificationCenter
        let appObs = wsCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            // Go by the app this is about. NSWorkspace.frontmostApplication and NSApp.isActive lag a moment behind.
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated {
                guard let self else { return }
                if let app, app != .current {
                    MacOSSystemBridge.previousApp = app
                    // A popover that never got the keyboard does not notice the user leaving.
                    self.popover?.close()
                }
                self.updateAutoHide()
                self.syncWindowEdgeTethers()
            }
        }
        let spaceObs = wsCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.updateAutoHide()
                self?.syncWindowEdgeTethers()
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
                let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
                for colony in self.allColonies {
                    colony.simulation.reduceMotion = reduceMotion
                }
                self.updateTimerCadence()
                self.refreshAllOverlays()
            }
        }
        observerTokens.append(motionObs)

        let sleepObs = wsCenter.addObserver(
            forName: NSWorkspace.screensDidSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.isScreenAsleep = true
                self.tickTimer?.invalidate()
                self.tickTimer = nil
                self.screenShareTimer?.invalidate()
                self.screenShareTimer = nil
            }
        }
        let wakeObs = wsCenter.addObserver(
            forName: NSWorkspace.screensDidWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.isScreenAsleep = false
                self.lastTickTime = CACurrentMediaTime()
                self.updateScreenShareTimer()
                self.updateTimerCadence()
                self.refreshAllOverlays()
            }
        }
        observerTokens.append(sleepObs)
        observerTokens.append(wakeObs)
    }

    private func handleScreenChange() {
        cancelAllActiveDrags()
        let monitorCount = max(1, NSScreen.screens.count)
        viewModel.updateDisplays(Self.connectedDisplayIDs)
        let currentSettings = viewModel.settings
        let clamping = layoutClamping(currentSettings)

        for colony in allColonies {
            let targetSettings = (colony.index == 1)
                ? (currentSettings.settingsForSecondaryColony() ?? colony.simulation.settings)
                : currentSettings
            let dispIdx = (colony.index == 1)
                ? min(max(0, currentSettings.secondaryColony?.displayIndex ?? 0), monitorCount - 1)
                : currentSettings.displayIndex
            colony.displayIndex = dispIdx
            if colony.isSettledAtDropPoint && !colony.isExpandedForDrag && dropFrame(for: colony) == colony.simulationFrame {
                continue
            }
            colony.isSettledAtDropPoint = false

            guard let frame = computeOverlayFrame(
                for: targetSettings,
                displayIndex: dispIdx,
                clamping: clamping
            ) else {
                for w in colony.allWindows { w.orderOut(nil) }
                continue
            }
            colony.isExpandedForDrag = false
            colony.preDragWindowFrame = nil
            applyOverlayFrames(for: colony, simFrame: frame, settings: targetSettings)
            let notch = computeNotchRect(in: frame, territorySpan: targetSettings.territorySpan, displayIndex: dispIdx)
            colony.simulation.resize(
                bounds: Rect2(x: 0, y: 0, width: Double(frame.width), height: Double(frame.height)),
                notchRect: notch
            )
        }
        syncDropRecords()
        updateOverlayVisibility()
        updateAutoHide()
        updateTimerCadence()
        refreshAllOverlays()
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem?.button else { return }
        if let event = NSApp.currentEvent,
           event.type == .rightMouseUp || (event.type == .leftMouseUp && event.modifierFlags.contains(.control)) {
            // Handing the keyboard back while the menu is up would close it.
            isShowingMenu = true
            popover?.close()
            showStatusBarContextMenu(from: button)
            isShowingMenu = false
            MacOSSystemBridge.giveFocusBack(evenWithWindowsOpen: isVisitingFromAnotherApp)
            return
        }
        if popover?.isShown == true {
            closePopoverOnPurpose()
        } else if CACurrentMediaTime() - closedUnderPointerAt < 0.2 {
            // The press already closed it, so its release must not open it again. That release follows within
            // 0.07 s. A deliberate second click takes at least 0.3 s.
            closedUnderPointerAt = 0
        } else if let window = controlsWindow, window.isKeyWindow {
            // The controls are already open in front, so the icon closes them.
            window.performClose(sender)
        } else {
            controlsWindow?.orderOut(nil)
            showPopover(from: button)
        }
    }

    private func showControlsWindow() {
        // The window has the keyboard now, whatever the popover it replaces was opened over.
        isVisitingFromAnotherApp = false
        if controlsWindow == nil {
            let win = EscapableWindow()
            let hosting = NSHostingController(rootView: MenuPopoverView(viewModel: viewModel, escape: win.escape))
            win.contentViewController = hosting
            win.title = "SpiderMac"
            win.styleMask = [.titled, .closable]
            win.isReleasedWhenClosed = false
            win.delegate = self
            win.setContentSize(hosting.view.fittingSize)
            controlsWindow = win
        }
        if let win = controlsWindow, !win.isVisible, let area = NSScreen.main?.visibleFrame {
            win.setFrameOrigin(NSPoint(x: area.midX - win.frame.width / 2, y: area.midY - win.frame.height / 2))
        }
        viewModel.stats = primaryColony.simulation.stats
        if controlsWindow?.isVisible == false { viewModel.timesOpened += 1 }
        storeManager.checkAgainIfFree()
        NSApp.activate(ignoringOtherApps: true)
        controlsWindow?.makeKeyAndOrderFront(nil)
        controlsWindow?.orderFrontRegardless()
        note.close()
        askForRatingIfDue(in: controlsWindow?.contentViewController)
    }

    /// Icons that do not fit are parked behind or left of the notch. A popover from a menu bar that hides itself
    /// closes again at once or never gets the keyboard.
    private func menuBarIconIsOnScreen(_ button: NSStatusBarButton) -> Bool {
        guard let window = button.window, let screen = window.screen, window.occlusionState.contains(.visible) else { return false }
        guard let rightOfNotch = screen.auxiliaryTopRightArea else { return true }
        return window.frame.minX >= rightOfNotch.minX - 1
    }

    private func showPopover(from button: NSStatusBarButton) {
        if popover == nil {
            let hosting = NSHostingController(rootView: MenuPopoverView(viewModel: viewModel, escape: popoverEscape))
            hosting.sizingOptions = [.preferredContentSize]
            let pop = NSPopover()
            // Closed by watchForLeaving(). A transient popover closes itself on the press of the icon, before the
            // click arrives, and never sees Esc while a picker is open on top.
            pop.behavior = .applicationDefined
            pop.hasFullSizeContent = true
            // The closing animation would swallow a click on the icon that comes right after.
            pop.animates = false
            pop.delegate = self
            pop.contentViewController = hosting
            self.popover = pop
        }
        guard let popover else { return }
        foldSecondaryStatsIntoPrimary()
        if viewModel.stats != primaryColony.simulation.stats {
            viewModel.stats = primaryColony.simulation.stats
        }
        viewModel.timesOpened += 1
        storeManager.checkAgainIfFree()
        // Pressing the icon can bring the other app forward for a moment, so a window that had the keyboard
        // until just now still counts as the one in use.
        isVisitingFromAnotherApp = !MacOSSystemBridge.isOwnWindow(NSApp.keyWindow) && CACurrentMediaTime() - ownWindowLostKeyboardAt > 0.5
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        // macOS turns down plain activate() here, and then the first click on a menu does nothing.
        NSApp.activate(ignoringOtherApps: true)
        popover.contentViewController?.view.window?.makeKey()
        watchForLeaving()
        note.close()
        askForRatingIfDue(in: popover.contentViewController)
    }

    private func closePopoverOnPurpose() {
        isClosingOnPurpose = true
        popover?.close()
    }

    /// Closes the popover on Esc or on a click anywhere else.
    private func watchForLeaving() {
        guard popoverMonitors.isEmpty else { return }
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        let elsewhere = NSEvent.addGlobalMonitorForEvents(matching: clicks) { [weak self] _ in
            MainActor.assumeIsolated {
                // macOS also reports clicks in SpiderMac's own windows here once the popover has been reopened.
                // Those belong to the monitor below, and the icon has its own handler.
                let pointer = NSEvent.mouseLocation
                guard let self, self.statusItem?.button?.window?.frame.contains(pointer) != true,
                      !NSApp.windows.contains(where: { $0.isVisible && !($0 is OverlayWindow) && $0.frame.contains(pointer) }) else { return }
                self.popover?.close()
            }
        }
        let here = NSEvent.addLocalMonitorForEvents(matching: clicks.union(.keyDown)) { [weak self] event in
            let isEscape = event.type == .keyDown && event.keyCode == 53, isClick = event.type != .keyDown, windowNumber = event.windowNumber
            let isHandled = MainActor.assumeIsolated {
                guard let self, let popover = self.popover, popover.isShown else { return false }
                if isEscape, self.popoverEscape.closeTop?() != true { self.closePopoverOnPurpose() }
                // The icon closes the popover itself. Closing on the press too would make the release open it again.
                if isClick, self.statusItem?.button?.window?.frame.contains(NSEvent.mouseLocation) != true {
                    let own = [popover.contentViewController?.view.window, self.statusItem?.button?.window]
                    let isInside = sequence(first: NSApp.window(withWindowNumber: windowNumber), next: { $0?.parent }).prefix { $0 != nil }.contains { window in own.contains { $0 === window } }
                    if !isInside {
                        self.isVisitingFromAnotherApp = false
                        popover.close()
                    }
                }
                return isEscape
            }
            return isHandled ? nil : event
        }
        popoverMonitors = [elsewhere, here].compactMap { $0 }
    }

    private func showStatusBarContextMenu(from button: NSStatusBarButton) {
        let menu = NSMenu()
        let toggleTitle = primaryColony.simulation.settings.isHidden ? "Show Spiders" : "Hide Spiders"
        let toggleItem = NSMenuItem(title: toggleTitle, action: #selector(toggleHiddenFromMenu(_:)), keyEquivalent: "")
        toggleItem.target = self
        menu.addItem(toggleItem)
        if !viewModel.activeRoster.isEmpty {
            let showItem = NSMenuItem(title: "Show Someone…", action: #selector(showSomeoneFromMenu(_:)), keyEquivalent: "")
            showItem.target = self
            menu.addItem(showItem)
        }
        menu.addItem(.separator())
        let quitItem = NSMenuItem(title: "Quit SpiderMac", action: #selector(quitFromMenu(_:)), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
    }

    @objc private func showSomeoneFromMenu(_ sender: AnyObject?) {
        viewModel.onShowSomeone?()
    }

    @objc private func toggleHiddenFromMenu(_ sender: AnyObject?) {
        viewModel.update { $0.isHidden.toggle() }
    }

    @objc private func quitFromMenu(_ sender: AnyObject?) {
        NSApp.terminate(nil)
    }

    /// The controls window.
    func windowWillClose(_ notification: Notification) {
        MacOSSystemBridge.giveFocusBack(closing: notification.object as? NSWindow)
    }

    func popoverDidClose(_ notification: Notification) {
        let wasOnPurpose = isClosingOnPurpose
        isClosingOnPurpose = false
        if !wasOnPurpose, statusItem?.button?.window?.frame.contains(NSEvent.mouseLocation) == true {
            closedUnderPointerAt = CACurrentMediaTime()
        }
        popoverMonitors.forEach(NSEvent.removeMonitor)
        popoverMonitors = []
        guard !isShowingMenu else { return }
        let wasClosedWithIconOrEsc = wasOnPurpose || CACurrentMediaTime() - closedUnderPointerAt < 0.05
        if wasClosedWithIconOrEsc, !isVisitingFromAnotherApp, let window = NSApp.windows.first(where: { $0.isVisible && MacOSSystemBridge.isOwnWindow($0) }) {
            // Pressing a menu bar icon brings the app behind it forward. Back to the window that was in use.
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }
        guard !wasOnPurpose else {
            // Esc or the icon: at once, or the hand-back swallows a quick second click on the icon.
            MacOSSystemBridge.giveFocusBack(evenWithWindowsOpen: isVisitingFromAnotherApp)
            return
        }
        // Wait and see. If the popover closed because of a click in another app, or to make way for Spider Studio,
        // that has the keyboard by then and must keep it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self, self.popover?.isShown != true, !self.isShowingMenu else { return }
            MacOSSystemBridge.giveFocusBack(evenWithWindowsOpen: self.isVisitingFromAnotherApp)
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
        if isScreenAsleep || !allColonies.contains(where: isShown) {
            tickTimer?.invalidate()
            tickTimer = nil
            isTimerHighRate = false
            return
        }

        let wantHighRate = allColonies.contains { isShown($0) && ($0.simulation.needsActiveRendering || $0.isDraggingSpider) }
        let wantLowRes = primaryColony.simulation.settings.lowResMode
        // Quick enough under the cursor to catch an ⌥-click on a resting spider.
        let isHovering = primaryColony.simulation.settings.interactiveDragEnabled
            && allColonies.contains { isShown($0) && $0.simulation.isCursorOverDraggable($0.simulation.cursorPosition) }
        let idleInterval = isHovering ? 1.0 / 30.0 : 0.20
        let targetInterval = wantHighRate ? (wantLowRes ? (1.0 / 15.0) : (1.0 / 36.0)) : idleInterval
        if let existing = tickTimer,
           wantHighRate == isTimerHighRate,
           abs(existing.timeInterval - targetInterval) < 0.002 {
            return
        }

        tickTimer?.invalidate()
        isTimerHighRate = wantHighRate
        lastTickTime = CACurrentMediaTime()

        let interval = targetInterval
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.tick()
            }
        }
        timer.tolerance = interval < 0.1 ? 0.006 : 0.06
        RunLoop.main.add(timer, forMode: .common)
        tickTimer = timer
    }

    private func tick() {
        let now = CACurrentMediaTime()
        let rawDt = max(1.0 / 240.0, now - lastTickTime)
        lastTickTime = now

        guard allColonies.contains(where: isShown) else {
            updateTimerCadence()
            return
        }

        let mouseGlobal = NSEvent.mouseLocation
        let flags = NSEvent.modifierFlags
        let lureActive = flags.contains(.control)
        let canModifierDrag = primaryColony.simulation.settings.interactiveDragEnabled
            && (flags.contains(.option) || flags.contains(.command))
        var claimedMouseCapture = false

        for colony in allColonies where isShown(colony) {
            let localPt = globalToSimulation(mouseGlobal, in: colony)
            colony.simulation.updateCursor(to: localPt, dt: min(0.25, rawDt))
            colony.simulation.isLureActive = lureActive
            colony.simulation.isAboutToGrab = canModifierDrag && !anyColonyDragging

            let isTwoFingerActive = colony.isGlobalTwoFingerDragging || (colony.canvasView?.isTwoFingerDragging ?? false)
                || colony.secondaryOverlays.contains { $0.canvas.isTwoFingerDragging }
            if colony.isDraggingSpider && !isTwoFingerActive && NSEvent.pressedMouseButtons == 0 {
                // This can run just before the mouse-up arrives, so it has to count as letting go.
                colony.canvasView?.cancelActiveDrag()
                for sec in colony.secondaryOverlays { sec.canvas.cancelActiveDrag() }
                colony.canvasView?.onDragEnded?()
            }

            let isModifierDragging = colony.isDraggingSpider && !colony.isGlobalTwoFingerDragging
            // Only when a click would pick something up. Anything wider swallows ⌘-clicks meant for the app below.
            let canCaptureModifierGesture = canModifierDrag && !anyColonyDragging && colony.simulation.isCursorOverDraggable(localPt)
            // A slide keeps going when she changes size or turns away from the pointer. It ends with the key.
            let canvases = [colony.canvasView].compactMap { $0 } + colony.secondaryOverlays.map(\.canvas)
            if !canModifierDrag { canvases.forEach { $0.endSlide() } }
            let isSliding = canvases.contains { $0.isSliding }
            let shouldCapture = !claimedMouseCapture && (
                isModifierDragging || isSliding || canCaptureModifierGesture
            )
            if shouldCapture { claimedMouseCapture = true }

            for w in colony.allWindows {
                let captureThis = shouldCapture && (isModifierDragging || isSliding || NSMouseInRect(mouseGlobal, w.frame, false))
                if w.ignoresMouseEvents == captureThis {
                    w.ignoresMouseEvents = !captureThis
                    w.backgroundColor = captureThis ? NSColor(white: 0, alpha: 0.001) : .clear
                }
            }

            if colony.simulation.needsActiveRendering || colony.isDraggingSpider {
                colony.simulation.advance(dt: rawDt)
                triggerOptionalFeedback(for: colony.simulation.lastFrameEvents)
                if colony.simulation.lastFrameEvents.bugCaught {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.askToKeepHer() }
                }

                colony.refreshLive()
                if let canvasView = colony.canvasView,
                   colony.webSnapshot.needsRedraw(
                       sim: colony.simulation,
                       isDarkMode: canvasView.isDarkAppearance,
                       size: colony.simulationFrame.size,
                       scale: canvasView.window?.backingScaleFactor ?? 1,
                       now: now
                   ) {
                    colony.refreshWeb()
                }
            } else {
                colony.simulation.advanceIdleTime(dt: rawDt)
            }

            // Shrink expanded drag window once every spider in this colony is back home (runs even if idle/cancelled).
            if colony.isExpandedForDrag && !colony.isDraggingSpider,
               let targetFrame = colony.preDragWindowFrame,
               colony.simulation.allSpidersHome(in: Rect2(
                   x: Double(targetFrame.origin.x - colony.simulationFrame.origin.x),
                   y: Double(targetFrame.origin.y - colony.simulationFrame.origin.y),
                   width: Double(targetFrame.width),
                   height: Double(targetFrame.height)
               )) {
                giveBackDragRoom(for: colony, to: targetFrame)
                colony.refreshAll()
            }
        }

        // At rest too, or a finished web would never notice the window in front.
        windowEdgeCheckCounter += 1
        if windowEdgeCheckCounter >= 18 {
            windowEdgeCheckCounter = 0
            syncWindowEdgeTethers()
        }

        updateTimerCadence()

        statsSyncCounter += 1
        if statsSyncCounter >= 100 {
            statsSyncCounter = 0
            foldSecondaryStatsIntoPrimary()
            if lastSavedStats != primaryColony.simulation.stats {
                lastSavedStats = primaryColony.simulation.stats
                saveStats(primaryColony.simulation.stats)
            }
            if (popover?.isShown == true || controlsWindow?.isVisible == true) && viewModel.stats != primaryColony.simulation.stats {
                viewModel.stats = primaryColony.simulation.stats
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
            if primaryColony.simulation.settings.hapticsEnabled {
                NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
            }
            if primaryColony.simulation.settings.soundEnabled {
                let sound = events.bugCaught ? popSound : tinkSound
                sound?.stop()
                sound?.play()
            }
        } else if events.webPlucked && primaryColony.simulation.settings.soundEnabled {
            lastFeedbackTime = now
            tinkSound?.stop()
            tinkSound?.play()
        }
    }

    private func syncWindowEdgeTethers() {
        for colony in allColonies {
            guard !colony.isDraggingSpider else { continue }
            if !colony.simulation.web.windowTethers.isEmpty {
                colony.simulation.web.updateWindowEdgeTethers(windowTopEdge: nil)
            }
            if colony.simulation.settings.windowEdgeWebbing {
                colony.simulation.activeWindowTopEdge = colony.allWindows.lazy.compactMap { window in
                    guard let edge = MacOSSystemBridge.frontmostWindowTopEdge(inWindowFrame: window.frame) else { return nil }
                    let offset = self.renderOffset(for: window.frame, in: colony)
                    return (edge.minX - Double(offset.x), edge.maxX - Double(offset.x), edge.y - Double(offset.y))
                }.first
            } else {
                colony.simulation.activeWindowTopEdge = nil
            }
        }
    }

    private func updateScreenShareTimer() {
        let settings = primaryColony.simulation.settings
        if (settings.autoHideScreenShare || settings.autoHideFullscreen) && !primaryColony.simulation.settings.isHidden && !isScreenAsleep {
            guard screenShareTimer == nil else { return }
            let timer = Timer(timeInterval: 2.0, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.updateAutoHide()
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

    private func updateAutoHide() {
        let settings = primaryColony.simulation.settings
        guard !settings.isHidden, !anyColonyDragging, !isScreenAsleep else { return }

        let sharing = settings.autoHideScreenShare && MacOSSystemBridge.isScreenSharingActive()
        let covered = settings.autoHideFullscreen ? fullscreenDisplays() : []
        if sharing != isHiddenForSharing || covered != coveredDisplays {
            isHiddenForSharing = sharing
            coveredDisplays = covered
            updateOverlayVisibility()
            updateTimerCadence()
            refreshAllOverlays()
        }
    }

    /// Frames of the displays a fullscreen window fills.
    private func fullscreenDisplays() -> [NSRect] {
        guard let infoList = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]],
              let primaryH = NSScreen.screens.first?.frame.height else {
            return []
        }

        let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let desktopLayer = Int(CGWindowLevelForKey(.desktopIconWindow))
        // Front to back.
        var appWindows: [(id: CGWindowID, rect: NSRect, pid: pid_t)] = []
        var desktops: [NSRect] = []

        for info in infoList {
            guard let layer = info[kCGWindowLayer as String] as? Int,
                  layer == 0 || layer == desktopLayer,
                  let id = info[kCGWindowNumber as String] as? CGWindowID,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t,
                  pid != ProcessInfo.processInfo.processIdentifier,
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let boundsDict = info[kCGWindowBounds as String] as? [String: CGFloat],
                  let x = boundsDict["X"],
                  let yTop = boundsDict["Y"],
                  let w = boundsDict["Width"],
                  let h = boundsDict["Height"] else {
                continue
            }
            let rect = NSRect(x: x, y: primaryH - yTop - h, width: w, height: h)
            if layer == desktopLayer {
                desktops.append(rect)
            } else {
                appWindows.append((id, rect, pid))
            }
        }

        // Only known for the app in front, so remember it for when another one is.
        let frontHidesDock = !NSApp.currentSystemPresentationOptions.isDisjoint(with: [.hideDock, .autoHideDock])
        ownFullscreenWindows.formIntersection(appWindows.map(\.id))

        return NSScreen.screens.filter { screen in
            // With the menu bar and Dock hidden, a maximized window is as big as a fullscreen one.
            let maximizedFills = screen.visibleFrame.height >= screen.frame.height - 8
            let desktopVisible = desktops.contains { $0.contains(NSPoint(x: screen.frame.midX, y: screen.frame.midY)) }
            let here = appWindows.filter { screen.frame.contains(NSPoint(x: $0.rect.midX, y: $0.rect.midY)) }
            return here.enumerated().contains { index, window in
                let part = window.rect.intersection(screen.frame)
                if frontHidesDock && window.pid == frontPID && part.width >= screen.frame.width - 2 {
                    ownFullscreenWindows.insert(window.id)
                }
                return FullscreenRule.isFullscreen(
                    windowWidth: Double(part.width),
                    windowHeight: Double(part.height),
                    screenWidth: Double(screen.frame.width),
                    screenHeight: Double(screen.frame.height),
                    notchInset: Double(screen.safeAreaInsets.top),
                    desktopVisible: desktopVisible,
                    isOnTop: index == 0 || window.pid == frontPID,
                    mayBeMaximized: maximizedFills && !ownFullscreenWindows.contains(window.id)
                ) && NSRunningApplication(processIdentifier: window.pid)?.activationPolicy == .regular
            }
        }.map(\.frame)
    }

    private var isHiddenEverywhere: Bool {
        viewModel.settings.isHidden || isHiddenForSharing
    }

    /// A colony being dragged keeps its windows, or it would stop getting the mouse.
    private func isCovered(_ window: NSWindow, of colony: ColonyInstance) -> Bool {
        !colony.isDraggingSpider && coveredDisplays.contains { $0.contains(NSPoint(x: window.frame.midX, y: window.frame.midY)) }
    }

    private func isShown(_ colony: ColonyInstance) -> Bool {
        !isHiddenEverywhere && colony.allWindows.contains { !isCovered($0, of: colony) }
    }

    private func updateOverlayVisibility() {
        if isHiddenEverywhere { cancelAllActiveDrags() }
        for colony in allColonies { updateVisibility(of: colony) }
        if isHiddenEverywhere || coveredDisplays.contains(where: { $0.contains(note.middle) }) { note.close() }
        if isIntroductionDue, primaryColony.map(isShown) == true {
            isIntroductionDue = false
            // She only walks in now.
            DispatchQueue.main.asyncAfter(deadline: .now() + 4.5) { [weak self] in self?.introduceHer() }
        }
    }

    private func updateVisibility(of colony: ColonyInstance) {
        for window in colony.allWindows {
            if isHiddenEverywhere || isCovered(window, of: colony) {
                window.orderOut(nil)
            } else if !window.isVisible {
                window.orderFrontRegardless()
            }
        }
    }

    // MARK: - Persistence

    private func loadSettings() -> SpiderSettings {
        guard let data = UserDefaults.standard.data(forKey: settingsKey) else {
            return .firstRun
        }
        guard var decoded = try? JSONDecoder().decode(SpiderSettings.self, from: data) else {
            UserDefaults.standard.set(data, forKey: "\(settingsKey).backup")
            return SpiderSettings()
        }
        // Launching the app means wanting to see her. Staying hidden would look like nothing happened.
        decoded.isHidden = false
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

    /// M1 · Descending Drop template icon hanging cleanly from the top edge of the macOS menu bar.
    /// I2c · Wide-Legged Minimal 18x18 template spider icon for the macOS menu bar.
    private func makeMenuBarSpiderIcon() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let color = NSColor.black.cgColor
            ctx.saveGState()
            ctx.setFillColor(color)
            ctx.setStrokeColor(color)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.setLineWidth(1.22)

            let legs: [(CGPoint, CGPoint, CGPoint)] = [
                (CGPoint(x: 8.2, y: 11.0), CGPoint(x: 4.4, y: 15.8), CGPoint(x: 1.8, y: 14.6)),
                (CGPoint(x: 7.9, y: 10.4), CGPoint(x: 2.6, y: 12.2), CGPoint(x: 1.0, y: 9.2)),
                (CGPoint(x: 7.9, y: 9.8),  CGPoint(x: 2.6, y: 7.4),  CGPoint(x: 1.2, y: 4.2)),
                (CGPoint(x: 8.2, y: 9.2),  CGPoint(x: 4.4, y: 4.0),  CGPoint(x: 2.6, y: 1.4))
            ]
            for (h, k, f) in legs {
                for side in [-1.0 as CGFloat, 1.0 as CGFloat] {
                    let m: (CGPoint) -> CGPoint = { p in CGPoint(x: 9.0 + (p.x - 9.0) * side, y: p.y) }
                    ctx.beginPath()
                    ctx.move(to: m(h))
                    ctx.addLine(to: m(k))
                    ctx.addLine(to: m(f))
                    ctx.strokePath()
                }
            }

            // Compact cephalothorax + tapered teardrop abdomen
            ctx.fillEllipse(in: CGRect(x: 7.5, y: 9.5, width: 3.0, height: 3.0))
            let abd = CGMutablePath()
            abd.move(to: CGPoint(x: 9.0, y: 9.1))
            abd.addCurve(to: CGPoint(x: 9.0, y: 2.4), control1: CGPoint(x: 5.5, y: 8.2), control2: CGPoint(x: 6.2, y: 3.4))
            abd.addCurve(to: CGPoint(x: 9.0, y: 9.1), control1: CGPoint(x: 11.8, y: 3.4), control2: CGPoint(x: 12.5, y: 8.2))
            abd.closeSubpath()
            ctx.addPath(abd)
            ctx.fillPath()
            ctx.restoreGState()
            return true
        }
        image.isTemplate = true
        return image
    }
}
