import Foundation

public struct WorldSimulation: Sendable {
    public var bounds: Rect2
    public var settings: SpiderSettings
    public var stats: SpiderStats
    public var web: WebSystem
    public var spider: SpiderAgent
    /// Optional companion spiders (for Colony Mode: 2 or 3 spiders sharing the same canopy!)
    public var companions: [(agent: SpiderAgent, species: SpiderSpecies)] = []
    public var bugs: BugSystem

    public private(set) var cursorPosition: Vec2
    public private(set) var prevCursorPosition: Vec2
    private var lastSteppedCursorPosition: Vec2
    public private(set) var cursorSpeed: Double = 0
    public var isLureActive: Bool = false
    public private(set) var draggedBugId: Int? = nil
    public private(set) var lastFrameEvents: FrameFeedbackEvents = FrameFeedbackEvents()
    public private(set) var elapsedTime: Double = 0

    public struct FrameFeedbackEvents: Equatable, Sendable {
        public var webPlucked: Bool = false
        public var webTorn: Bool = false
        public var bugCaught: Bool = false
        public var venomFired: Bool = false
    }

    public init(
        bounds: Rect2,
        settings: SpiderSettings = SpiderSettings(),
        stats: SpiderStats = SpiderStats(),
        prebuildWebFraction: Double = 0.25
    ) {
        self.bounds = bounds
        self.settings = settings
        self.stats = stats
        self.web = WebSystem()
        self.web.generateLayout(
            in: bounds,
            corner: settings.homeCorner,
            territorySpan: settings.territorySpan,
            species: settings.species,
            sizeScale: settings.sizeScale,
            prebuildFraction: prebuildWebFraction
        )
        let startHeading = settings.homeCorner.inwardDiagonal.angle
        self.spider = SpiderAgent(position: self.web.hubPosition, heading: startHeading)
        self.spider.ik.reset(
            bodyPosition: self.web.hubPosition,
            heading: startHeading,
            species: settings.species,
            sizeScale: settings.sizeScale,
            web: self.web
        )
        self.bugs = BugSystem()
        self.cursorPosition = Vec2(x: -9999, y: -9999)
        self.prevCursorPosition = self.cursorPosition
        self.lastSteppedCursorPosition = self.cursorPosition
        syncCompanions()
    }

    private mutating func syncCompanions() {
        let roster = settings.activeSpecies.isEmpty ? [settings.species] : settings.activeSpecies
        let desiredCompanions = Array(roster.dropFirst())
        let currentSpecies = companions.map { $0.species }
        guard currentSpecies != desiredCompanions else { return }

        companions.removeAll()
        for (i, sp) in desiredCompanions.enumerated() {
            let wp = perchForSpider(index: i + 1, total: roster.count)
            let h = settings.homeCorner.inwardDiagonal.angle
            var agent = SpiderAgent(position: wp, heading: h)
            agent.ik.reset(bodyPosition: wp, heading: h, species: sp, sizeScale: settings.sizeScale * 0.94, web: web)
            companions.append((agent: agent, species: sp))
        }
    }

    private func perchForSpider(index: Int, total: Int) -> Vec2 {
        if web.patrolWaypoints.count >= total && total > 1 {
            // Spread spiders evenly across distinct canopy arches so they never overlap!
            let step = Double(web.patrolWaypoints.count - 1) / Double(total - 1)
            let wpIdx = min(web.patrolWaypoints.count - 1, Int(round(Double(index) * step)))
            return web.patrolWaypoints[wpIdx]
        }
        if index == 0 { return web.hubPosition }
        let angle = Double(index) * 1.35 + (settings.homeCorner.isLeft ? -0.6 : 2.5)
        let offset = Vec2.fromAngle(angle, length: 78.0 * settings.sizeScale)
        return bounds.clamped(web.hubPosition + offset, inset: 48)
    }

    public mutating func resize(bounds newBounds: Rect2) {
        guard newBounds != bounds, newBounds.width > 80, newBounds.height > 80 else { return }
        bounds = newBounds
        rebuildWeb(prebuildFraction: 0.25)
    }

    public mutating func applySettings(_ newSettings: SpiderSettings) {
        let needsLayoutRebuild =
            newSettings.homeCorner != settings.homeCorner ||
            newSettings.species != settings.species ||
            newSettings.territorySpan != settings.territorySpan ||
            abs(newSettings.sizeScale - settings.sizeScale) > 0.01

        let rosterChanged = newSettings.activeSpecies != settings.activeSpecies
        settings = newSettings
        if needsLayoutRebuild {
            rebuildWeb(prebuildFraction: 0.25)
        } else if rosterChanged {
            syncCompanions()
        }
    }

    public mutating func setWebFill(_ fraction: Double) {
        if fraction <= 0.01 {
            rebuildWeb(prebuildFraction: 0.0)
        } else {
            web.setBuiltFraction(fraction)
            if case .weaving = spider.activity {
                spider.activity = .perched
                spider.draglineAnchor = nil
            }
            for i in companions.indices {
                if case .weaving = companions[i].agent.activity {
                    companions[i].agent.activity = .perched
                    companions[i].agent.draglineAnchor = nil
                }
            }
        }
    }

    public mutating func rebuildWeb(prebuildFraction: Double = 0.0) {
        bugs.releaseTrappedBugs()
        web.generateLayout(
            in: bounds,
            corner: settings.homeCorner,
            territorySpan: settings.territorySpan,
            species: settings.species,
            sizeScale: settings.sizeScale,
            prebuildFraction: prebuildFraction
        )
        let heading = settings.homeCorner.inwardDiagonal.angle
        spider = SpiderAgent(position: web.hubPosition, heading: heading)
        spider.ik.reset(
            bodyPosition: web.hubPosition,
            heading: heading,
            species: settings.species,
            sizeScale: settings.sizeScale,
            web: web
        )
        companions.removeAll()
        syncCompanions()
    }

    public mutating func clearWeb() {
        web.clearAllStrands()
        spider.activity = .perched
        spider.draglineAnchor = nil
        for i in companions.indices {
            companions[i].agent.activity = .perched
            companions[i].agent.draglineAnchor = nil
        }
    }

    @discardableResult
    public mutating func spawnBug(kind: BugKind? = nil) -> DesktopBug {
        bugs.spawnBug(in: bounds, corner: settings.homeCorner, webHub: web.hubPosition, waypoints: web.patrolWaypoints, kind: kind)
    }

    /// Translates all world coordinates when the overlay window temporarily expands or shrinks (e.g. full-screen Option-drag!).
    public mutating func shiftOrigin(by delta: Vec2, newBounds: Rect2) {
        bounds = newBounds
        web.shiftAllCoordinates(by: delta)
        bugs.shiftAllCoordinates(by: delta)
        spider.shiftAllCoordinates(by: delta)
        for i in companions.indices {
            companions[i].agent.shiftAllCoordinates(by: delta)
            companions[i].agent.ik.reset(
                bodyPosition: companions[i].agent.position,
                heading: companions[i].agent.heading,
                species: companions[i].species,
                sizeScale: settings.sizeScale * 0.92,
                web: web
            )
        }
        if cursorPosition.x > -5000 {
            cursorPosition += delta
            prevCursorPosition += delta
            lastSteppedCursorPosition += delta
        }
        spider.ik.reset(
            bodyPosition: spider.position,
            heading: spider.heading,
            species: settings.species,
            sizeScale: settings.sizeScale,
            web: web
        )
        companions.removeAll()
        syncCompanions()
    }

    /// Anchors a fresh local web right where the user dropped the spider (when Stay Where Dropped is enabled).
    public mutating func settleWebAtDropPoint(_ point: Vec2, newBounds: Rect2) {
        bounds = newBounds
        bugs.releaseTrappedBugs()
        web.generateFloatingWeb(
            in: newBounds,
            center: point,
            species: settings.species,
            sizeScale: settings.sizeScale,
            prebuildFraction: 0.25
        )
        spider.position = web.hubPosition
        spider.velocity = .zero
        spider.draglineAnchor = nil
        spider.webZipLineEnd = nil
        spider.activity = .perched
        spider.ik.reset(
            bodyPosition: spider.position,
            heading: spider.heading,
            species: settings.species,
            sizeScale: settings.sizeScale,
            web: web
        )
        companions.removeAll()
        syncCompanions()
    }

    public mutating func updateCursor(to newPosition: Vec2, dt: Double) {
        if prevCursorPosition.x < -5000 {
            prevCursorPosition = newPosition
            lastSteppedCursorPosition = newPosition
            cursorPosition = newPosition
            cursorSpeed = 0
            return
        }
        prevCursorPosition = cursorPosition
        cursorPosition = newPosition
        let safeDt = max(1.0 / 240.0, dt)
        let instantSpeed = cursorPosition.distance(to: prevCursorPosition) / safeDt
        cursorSpeed = Math2D.lerp(cursorSpeed, instantSpeed, t: 0.45)
    }

    /// Advances ambient bug timers cheaply during 0-FPS idle sleep without stepping full physics.
    public mutating func advanceIdleTime(dt: Double) {
        guard !settings.isHidden && !settings.isPaused else { return }
        elapsedTime += dt
        if settings.ambientBugsEnabled {
            _ = bugs.step(dt: min(0.5, dt), bounds: bounds, settings: settings, web: &web)
        }
    }

    public func isCursorOverSpider(_ point: Vec2) -> Bool {
        let hitRadius = 26.0 * settings.sizeScale
        return point.distance(to: spider.position) <= hitRadius
    }

    public func isCursorOverDraggable(_ point: Vec2) -> Bool {
        if isCursorOverSpider(point) { return true }
        return bugs.bugId(at: point, hitRadius: 24.0) != nil
    }

    /// Starts dragging either a bug (if directly under cursor) or the spider. Returns true if dragging the spider.
    @discardableResult
    public mutating func beginInteractiveDrag(at point: Vec2) -> Bool {
        if let bugId = bugs.bugId(at: point, hitRadius: 24.0) {
            draggedBugId = bugId
            bugs.beginDrag(id: bugId, at: point)
            return false
        }
        draggedBugId = nil
        spider.beginDangle(at: point, anchor: web.hubPosition)
        return true
    }

    public mutating func updateInteractiveDrag(to point: Vec2, dt: Double = 1.0 / 36.0) {
        if let bugId = draggedBugId {
            bugs.updateDrag(id: bugId, to: point)
        } else {
            spider.updateDangle(to: point, dt: dt)
        }
    }

    /// Ends active drag. Returns true if a spider was being dragged (false if a bug was dropped).
    @discardableResult
    public mutating func endInteractiveDrag() -> Bool {
        if let bugId = draggedBugId {
            draggedBugId = nil
            _ = bugs.endDrag(id: bugId, web: &web)
            return false
        }
        spider.releaseDangle()
        return true
    }

    public mutating func beginSpiderDrag(at point: Vec2) {
        draggedBugId = nil
        spider.beginDangle(at: point, anchor: web.hubPosition)
    }

    public mutating func updateSpiderDrag(to point: Vec2, dt: Double = 1.0 / 60.0) {
        spider.updateDangle(to: point, dt: dt)
    }

    public mutating func endSpiderDrag() {
        spider.releaseDangle()
    }

    public mutating func triggerPlayfulReaction() {
        spider.triggerPlayfulReaction(species: settings.species, web: &web, bounds: bounds)
    }

    public var needsActiveRendering: Bool {
        if settings.isHidden || settings.isPaused { return false }
        if isLureActive && bounds.contains(cursorPosition) { return true }
        if spider.isMoving { return true }
        if companions.contains(where: { $0.agent.isMoving }) { return true }
        if !bugs.bugs.isEmpty { return true }
        if web.kineticEnergy > 0.03 { return true }
        if !web.danglingThreads.isEmpty { return true }
        if web.nextStrandToBuild() != nil || web.nextStrandToRepair() != nil { return true }
        if cursorPosition.distance(to: spider.position) < max(web.webRadius * 1.45, 220) && cursorSpeed > 4.0 {
            return true
        }
        return false
    }

    public mutating func step(dt: Double) {
        guard !settings.isHidden else { return }
        let clampedDt = Math2D.clamp(dt, min: 1.0 / 240.0, max: 1.0 / 20.0)
        elapsedTime += clampedDt

        var vibrations = web.interactWithCursor(
            from: lastSteppedCursorPosition,
            to: cursorPosition,
            speed: cursorSpeed
        )
        lastSteppedCursorPosition = cursorPosition
        prevCursorPosition = cursorPosition
        cursorSpeed *= pow(0.86, clampedDt * 60.0)

        let bugVibrations = bugs.step(dt: clampedDt, bounds: bounds, settings: settings, web: &web)
        vibrations.append(contentsOf: bugVibrations)

        web.step(dt: clampedDt)

        let prevBugsCaught = stats.bugsCaught
        let prevVenomShots = stats.venomShots
        let toreWeb = vibrations.contains(where: { $0.source == .tear })
        let pluckedWeb = vibrations.contains(where: { $0.source == .cursor && $0.intensity > 0.25 })

        let totalSpiders = 1 + companions.count
        var claimedStrands: Set<Int> = []
        if case .weaving(let id, _, _) = spider.activity { claimedStrands.insert(id) }
        for comp in companions {
            if case .weaving(let id, _, _) = comp.agent.activity { claimedStrands.insert(id) }
        }

        let companionPositions = companions.map { $0.agent.position }
        let primaryPerch = perchForSpider(index: 0, total: totalSpiders)

        spider.step(
            dt: clampedDt,
            bounds: bounds,
            cursor: cursorPosition,
            cursorSpeed: cursorSpeed,
            isLureActive: isLureActive,
            homePerch: primaryPerch,
            otherSpiders: companionPositions,
            claimedStrands: claimedStrands,
            vibrations: vibrations,
            settings: settings,
            web: &web,
            bugs: &bugs,
            stats: &stats
        )
        if case .weaving(let id, _, _) = spider.activity { claimedStrands.insert(id) }

        // Step companion spiders with distinct perches, claimed strands, and personal-space separation!
        for i in companions.indices {
            var compSettings = settings
            compSettings.species = companions[i].species
            compSettings.sizeScale = settings.sizeScale * 0.94

            var others = [spider.position]
            for j in companions.indices where j != i {
                others.append(companions[j].agent.position)
            }
            let compPerch = perchForSpider(index: i + 1, total: totalSpiders)

            companions[i].agent.step(
                dt: clampedDt,
                bounds: bounds,
                cursor: cursorPosition,
                cursorSpeed: cursorSpeed,
                isLureActive: isLureActive,
                homePerch: compPerch,
                otherSpiders: others,
                claimedStrands: claimedStrands,
                vibrations: vibrations,
                settings: compSettings,
                web: &web,
                bugs: &bugs,
                stats: &stats
            )
            if case .weaving(let id, _, _) = companions[i].agent.activity { claimedStrands.insert(id) }
        }

        // Growth & Molting: every 8 bugs caught (by primary or companions) leaves a translucent shed molt!
        if stats.bugsCaught / 8 > prevBugsCaught / 8 {
            stats.molts += 1
            web.addShedMolt(at: spider.position, heading: spider.heading)
        }

        lastFrameEvents = FrameFeedbackEvents(
            webPlucked: pluckedWeb,
            webTorn: toreWeb,
            bugCaught: stats.bugsCaught > prevBugsCaught,
            venomFired: stats.venomShots > prevVenomShots
        )
    }
}
