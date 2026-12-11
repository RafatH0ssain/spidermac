import Foundation

public struct WorldSimulation: Sendable {
    public var bounds: Rect2
    /// Optional overlay-local MacBook camera notch rectangle (nil on external / non-notch displays).
    public var notchRect: Rect2? = nil
    public var settings: SpiderSettings
    /// Runtime-only accessibility flag (never persisted) mirroring the macOS Reduce Motion setting.
    public var reduceMotion: Bool = false
    public var stats: SpiderStats
    public var web: WebSystem
    public var spider: SpiderAgent
    /// Optional custom preset ID if the primary spider is a user-created custom spider.
    public var primaryCustomId: UUID? = nil
    /// Optional companion spiders (for Colony Mode: 2 or 3 spiders sharing the same canopy!)
    public var companions: [(agent: SpiderAgent, species: SpiderSpecies, customId: UUID?)] = []
    public var bugs: BugSystem

    public private(set) var cursorPosition: Vec2
    public private(set) var prevCursorPosition: Vec2
    private var lastSteppedCursorPosition: Vec2
    public private(set) var cursorSpeed: Double = 0
    public var isLureActive: Bool = false
    public private(set) var draggedBugId: Int? = nil
    /// Index of companion spider currently being dragged (nil = primary spider when dragging a spider).
    public private(set) var draggedCompanionIndex: Int? = nil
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
        prebuildWebFraction: Double = 0.25,
        notchRect: Rect2? = nil
    ) {
        self.bounds = bounds
        self.notchRect = notchRect
        var syncedSettings = settings
        if let firstSlot = syncedSettings.activeRoster.first {
            syncedSettings.species = firstSlot.resolvedSpecies(in: syncedSettings.customSpiders)
        }
        self.settings = syncedSettings
        self.stats = stats
        self.web = WebSystem()
        self.web.generateLayout(
            in: bounds,
            corner: syncedSettings.homeCorner,
            territorySpan: syncedSettings.territorySpan,
            species: syncedSettings.species,
            sizeScale: syncedSettings.sizeScale,
            prebuildFraction: prebuildWebFraction,
            notchRect: notchRect
        )
        let startHeading = settings.homeCorner.inwardDiagonal.angle
        self.spider = SpiderAgent(position: self.web.hubPosition, heading: startHeading, agentIndex: 0)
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
        let slots: [SpiderSlot] = settings.activeRoster.isEmpty
            ? settings.activeSpecies.map { .builtIn($0) }
            : settings.activeRoster
        let resolvedSlots = slots.isEmpty ? [.builtIn(settings.species)] : Array(slots.prefix(3))

        if case .custom(let cid) = resolvedSlots[0] {
            primaryCustomId = cid
        } else {
            primaryCustomId = nil
        }

        let desiredCompanions: [(species: SpiderSpecies, customId: UUID?)] = resolvedSlots.dropFirst().map { slot in
            let sp = slot.resolvedSpecies(in: settings.customSpiders)
            if case .custom(let cid) = slot {
                return (species: sp, customId: cid)
            }
            return (species: sp, customId: nil)
        }

        let currentKeys = companions.map { ($0.species, $0.customId) }
        let desiredKeys = desiredCompanions.map { ($0.species, $0.customId) }
        let isSame = currentKeys.count == desiredKeys.count &&
            zip(currentKeys, desiredKeys).allSatisfy { $0.0 == $1.0 && $0.1 == $1.1 }
        guard !isSame else { return }

        draggedCompanionIndex = nil
        companions.removeAll()
        for (i, entry) in desiredCompanions.enumerated() {
            let idx = i + 1
            let wp = perchForSpider(index: idx, total: resolvedSlots.count)
            let h = Math2D.normalizeAngle(settings.homeCorner.inwardDiagonal.angle + Double(idx) * 0.85)
            var agent = SpiderAgent(position: wp, heading: h, agentIndex: idx)
            agent.ik.reset(
                bodyPosition: wp,
                heading: h,
                species: entry.species,
                sizeScale: settings.sizeScale * agent.scaleMultiplier,
                web: web
            )
            companions.append((agent: agent, species: entry.species, customId: entry.customId))
        }
        resolveSpiderCollisions()
    }

    private func perchForSpider(index: Int, total: Int) -> Vec2 {
        let inset = min(min(bounds.width, bounds.height) * 0.22, 48.0 * max(0.7, settings.sizeScale))
        if web.patrolWaypoints.count >= total && total > 1 {
            // Spread spiders evenly across distinct canopy arches starting from the home corner!
            let step = Double(web.patrolWaypoints.count - 1) / Double(total - 1)
            let rawIdx = min(web.patrolWaypoints.count - 1, Int(round(Double(index) * step)))
            let wpIdx = settings.homeCorner.isLeft ? rawIdx : (web.patrolWaypoints.count - 1 - rawIdx)
            let candidate = bounds.clamped(web.patrolWaypoints[wpIdx], inset: inset)
            if index == 0 || candidate.distance(to: web.hubPosition) >= 68.0 * max(0.7, settings.sizeScale) {
                return candidate
            }
        }
        if index == 0 { return bounds.clamped(web.hubPosition, inset: inset) }
        // In compact Corner mode, fan companions out cleanly along the inward quadrant so all 3 are distinct!
        let inward = settings.homeCorner.inwardDiagonal.angle
        let spreadAngle = inward + (index % 2 == 1 ? -0.78 : 0.78) + Double(index / 2) * 0.25
        let radius = (88.0 + Double(index - 1) * 26.0) * max(0.75, settings.sizeScale)
        let offset = Vec2.fromAngle(spreadAngle, length: radius)
        return bounds.clamped(web.hubPosition + offset, inset: inset)
    }

    /// Hard post-step pairwise collision solver: guarantees colony spiders can NEVER stack into 1 spider!
    private mutating func resolveSpiderCollisions() {
        guard !companions.isEmpty else { return }
        let minDist = 48.0 * max(0.7, settings.sizeScale)
        let legSafeMargin = min(min(bounds.width, bounds.height) * 0.22, 42.0 * max(0.5, settings.sizeScale))

        func isExempt(_ activity: SpiderActivity) -> Bool {
            switch activity {
            case .dangling, .leaping, .peeking, .menuBarPeeking: return true
            default: return false
            }
        }

        func separatePair(_ a: inout Vec2, _ b: inout Vec2, fallbackAngle: Double) -> Bool {
            let diff = b - a
            let d = diff.length
            guard d < minDist else { return false }
            let dir = d > 0.05 ? (diff / d) : Vec2.fromAngle(fallbackAngle)
            let deficit = minDist - d
            let half = deficit * 0.52
            a = bounds.clamped(a - dir * half, inset: legSafeMargin)
            b = bounds.clamped(b + dir * half, inset: legSafeMargin)

            // If one spider hit a screen edge/corner, push the other spider the remaining distance so they never compress!
            let newDiff = b - a
            let newD = newDiff.length
            if newD < minDist {
                let rem = minDist - newD + 1.0
                let inward = (bounds.center - a).normalized
                let pushDir = newD > 0.05 ? (newDiff / newD) : inward
                let tryB = bounds.clamped(b + pushDir * rem, inset: legSafeMargin)
                if tryB.distance(to: a) >= minDist - 0.5 {
                    b = tryB
                } else {
                    a = bounds.clamped(a - pushDir * rem, inset: legSafeMargin)
                }
            }
            return true
        }

        let origPrimary = spider.position
        let origCompanions = companions.map { $0.agent.position }

        for _ in 0..<4 {
            // Primary vs each companion
            if !isExempt(spider.activity) {
                for i in companions.indices where !isExempt(companions[i].agent.activity) {
                    _ = separatePair(&spider.position, &companions[i].agent.position, fallbackAngle: Double(i + 1) * 2.094)
                }
            }
            // Companion vs companion
            if companions.count >= 2 {
                for i in 0..<(companions.count - 1) where !isExempt(companions[i].agent.activity) {
                    for j in (i + 1)..<companions.count where !isExempt(companions[j].agent.activity) {
                        var posA = companions[i].agent.position
                        var posB = companions[j].agent.position
                        if separatePair(&posA, &posB, fallbackAngle: Double(i + j + 1) * 1.73) {
                            companions[i].agent.position = posA
                            companions[j].agent.position = posB
                        }
                    }
                }
            }
        }

        // Shift cached IK leg coordinates by the exact collision delta (preserves posture & avoids redundant full-web IK pass!)
        let primaryDelta = spider.position - origPrimary
        if primaryDelta.lengthSquared > 1e-4 {
            spider.ik.shiftAllPositions(by: primaryDelta)
        }
        for i in companions.indices {
            let delta = companions[i].agent.position - origCompanions[i]
            if delta.lengthSquared > 1e-4 {
                companions[i].agent.ik.shiftAllPositions(by: delta)
            }
        }
    }

    public mutating func resize(bounds newBounds: Rect2, notchRect newNotch: Rect2? = nil) {
        guard (newBounds != bounds || newNotch != notchRect), newBounds.width > 80, newBounds.height > 80 else { return }
        bounds = newBounds
        notchRect = newNotch
        rebuildWeb(prebuildFraction: 0.25)
    }

    public mutating func applySettings(_ newSettings: SpiderSettings) {
        var synced = newSettings
        if let firstSlot = synced.activeRoster.first {
            synced.species = firstSlot.resolvedSpecies(in: synced.customSpiders)
        }
        let needsLayoutRebuild =
            synced.homeCorner != settings.homeCorner ||
            synced.species != settings.species ||
            synced.territorySpan != settings.territorySpan

        let scaleChanged = abs(synced.sizeScale - settings.sizeScale) > 0.005
        let rosterChanged =
            synced.activeSpecies != settings.activeSpecies ||
            synced.activeRoster != settings.activeRoster ||
            synced.customSpiders != settings.customSpiders
        settings = synced
        if needsLayoutRebuild {
            rebuildWeb(prebuildFraction: 0.25)
        } else {
            if rosterChanged {
                syncCompanions()
            }
            if scaleChanged {
                // Rescale IK smoothly in place without wiping the web (makes pinch-to-resize & size slider butter-smooth!)
                spider.ik.reset(
                    bodyPosition: spider.position,
                    heading: spider.heading,
                    species: settings.species,
                    sizeScale: settings.sizeScale,
                    web: web
                )
                for i in companions.indices {
                    companions[i].agent.ik.reset(
                        bodyPosition: companions[i].agent.position,
                        heading: companions[i].agent.heading,
                        species: companions[i].species,
                        sizeScale: settings.sizeScale * companions[i].agent.scaleMultiplier,
                        web: web
                    )
                }
            }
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
            prebuildFraction: prebuildFraction,
            notchRect: notchRect
        )
        let heading = settings.homeCorner.inwardDiagonal.angle
        spider = SpiderAgent(position: web.hubPosition, heading: heading, agentIndex: 0)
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
        bugs.spawnBug(in: bounds, corner: settings.homeCorner, webHub: web.hubPosition, waypoints: web.patrolWaypoints, kind: kind, reduceMotion: reduceMotion)
    }

    /// Translates all world coordinates when the overlay window temporarily expands or shrinks (e.g. full-screen Option-drag!).
    public mutating func shiftOrigin(by delta: Vec2, newBounds: Rect2) {
        bounds = newBounds
        if let n = notchRect {
            notchRect = Rect2(x: n.x + delta.x, y: n.y + delta.y, width: n.width, height: n.height)
        }
        web.shiftAllCoordinates(by: delta)
        bugs.shiftAllCoordinates(by: delta)
        spider.shiftAllCoordinates(by: delta)
        for i in companions.indices {
            companions[i].agent.shiftAllCoordinates(by: delta)
            companions[i].agent.ik.reset(
                bodyPosition: companions[i].agent.position,
                heading: companions[i].agent.heading,
                species: companions[i].species,
                sizeScale: settings.sizeScale * companions[i].agent.scaleMultiplier,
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
        guard !settings.isHidden else { return }
        elapsedTime += dt
        if settings.ambientBugsEnabled {
            _ = bugs.step(dt: min(0.5, dt), bounds: bounds, settings: settings, web: &web, reduceMotion: reduceMotion)
        }
    }

    public func isCursorOverSpider(_ point: Vec2) -> Bool {
        let primaryRadius = 26.0 * settings.sizeScale
        if point.distance(to: spider.position) <= primaryRadius { return true }
        for comp in companions {
            if point.distance(to: comp.agent.position) <= 26.0 * settings.sizeScale * comp.agent.scaleMultiplier {
                return true
            }
        }
        return false
    }

    public func isCursorOverDraggable(_ point: Vec2) -> Bool {
        if isCursorOverSpider(point) { return true }
        return bugs.bugId(at: point, hitRadius: 24.0) != nil
    }

    /// Position of whichever entity (bug, companion spider, or primary spider) is currently being interactively dragged.
    public var activeDraggedPosition: Vec2 {
        if let bugId = draggedBugId, let bug = bugs.bugs.first(where: { $0.id == bugId }) {
            return bug.position
        }
        if let ci = draggedCompanionIndex, ci < companions.count {
            return companions[ci].agent.position
        }
        return spider.position
    }

    /// Starts dragging a bug, companion spider, or primary spider under `point`. Returns true if dragging a spider.
    @discardableResult
    public mutating func beginInteractiveDrag(at point: Vec2) -> Bool {
        if let bugId = bugs.bugId(at: point, hitRadius: 24.0) {
            draggedBugId = bugId
            draggedCompanionIndex = nil
            bugs.beginDrag(id: bugId, at: point)
            return false
        }
        draggedBugId = nil
        for i in companions.indices {
            if point.distance(to: companions[i].agent.position) <= 26.0 * settings.sizeScale * companions[i].agent.scaleMultiplier {
                draggedCompanionIndex = i
                companions[i].agent.beginDangle(at: point, anchor: web.hubPosition)
                return true
            }
        }
        draggedCompanionIndex = nil
        spider.beginDangle(at: point, anchor: web.hubPosition)
        return true
    }

    public mutating func updateInteractiveDrag(to point: Vec2, dt: Double = 1.0 / 36.0) {
        if let bugId = draggedBugId {
            bugs.updateDrag(id: bugId, to: point)
        } else if let ci = draggedCompanionIndex, ci < companions.count {
            companions[ci].agent.updateDangle(to: point, dt: dt)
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
        if let ci = draggedCompanionIndex, ci < companions.count {
            draggedCompanionIndex = nil
            companions[ci].agent.releaseDangle()
            return true
        }
        draggedCompanionIndex = nil
        spider.releaseDangle()
        return true
    }

    public mutating func beginSpiderDrag(at point: Vec2) {
        draggedBugId = nil
        draggedCompanionIndex = nil
        spider.beginDangle(at: point, anchor: web.hubPosition)
    }

    public mutating func updateSpiderDrag(to point: Vec2, dt: Double = 1.0 / 60.0) {
        spider.updateDangle(to: point, dt: dt)
    }

    public mutating func endSpiderDrag() {
        spider.releaseDangle()
    }

    public mutating func rotateSpider(by radians: Double, near point: Vec2? = nil) {
        if let point {
            for i in companions.indices {
                if point.distance(to: companions[i].agent.position) <= 32.0 * settings.sizeScale {
                    companions[i].agent.heading = Math2D.normalizeAngle(companions[i].agent.heading + radians)
                    companions[i].agent.abdomenAngle = companions[i].agent.heading
                    companions[i].agent.ik.reset(
                        bodyPosition: companions[i].agent.position,
                        heading: companions[i].agent.heading,
                        species: companions[i].species,
                        sizeScale: settings.sizeScale * companions[i].agent.scaleMultiplier,
                        web: web
                    )
                    return
                }
            }
        }
        spider.heading = Math2D.normalizeAngle(spider.heading + radians)
        spider.abdomenAngle = spider.heading
        spider.ik.reset(
            bodyPosition: spider.position,
            heading: spider.heading,
            species: settings.species,
            sizeScale: settings.sizeScale,
            web: web
        )
    }

    public mutating func triggerPlayfulReaction(near point: Vec2? = nil) {
        if let point {
            for i in companions.indices {
                if point.distance(to: companions[i].agent.position) <= 32.0 * settings.sizeScale {
                    companions[i].agent.triggerPlayfulReaction(species: companions[i].species, web: &web, bounds: bounds, reduceMotion: reduceMotion)
                    return
                }
            }
        }
        spider.triggerPlayfulReaction(species: settings.species, web: &web, bounds: bounds, reduceMotion: reduceMotion)
    }

    public var needsActiveRendering: Bool {
        if settings.isHidden { return false }
        if isLureActive && bounds.contains(cursorPosition) { return true }
        if spider.isMoving { return true }
        if companions.contains(where: { $0.agent.isMoving }) { return true }
        if !bugs.bugs.isEmpty { return true }
        if web.kineticEnergy > 0.03 { return true }
        if !web.danglingThreads.isEmpty { return true }
        if web.nextStrandToBuild() != nil || web.nextStrandToRepair() != nil { return true }
        let wakeRadius = max(web.webRadius * 1.45, 220)
        if cursorSpeed > 4.0 {
            if cursorPosition.distance(to: spider.position) < wakeRadius { return true }
            if companions.contains(where: { cursorPosition.distance(to: $0.agent.position) < wakeRadius }) { return true }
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

        let bugVibrations = bugs.step(dt: clampedDt, bounds: bounds, settings: settings, web: &web, reduceMotion: reduceMotion)
        vibrations.append(contentsOf: bugVibrations)

        web.step(dt: clampedDt)

        let prevBugsCaught = stats.bugsCaught
        let prevVenomShots = stats.venomShots
        let toreWeb = vibrations.contains(where: { $0.source == .tear })
        let pluckedWeb = vibrations.contains(where: { $0.source == .cursor && $0.intensity > 0.25 })

        let totalSpiders = 1 + companions.count
        var claimedStrands: Set<Int> = []
        var claimedBugIds: Set<Int> = []
        if case .weaving(let id, _, _) = spider.activity { claimedStrands.insert(id) }
        if case .hunting(let bugId, _) = spider.activity { claimedBugIds.insert(bugId) }
        for comp in companions {
            if case .weaving(let id, _, _) = comp.agent.activity { claimedStrands.insert(id) }
            if case .hunting(let bugId, _) = comp.agent.activity { claimedBugIds.insert(bugId) }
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
            claimedBugIds: claimedBugIds,
            vibrations: vibrations,
            settings: settings,
            web: &web,
            bugs: &bugs,
            stats: &stats,
            reduceMotion: reduceMotion
        )
        if case .weaving(let id, _, _) = spider.activity { claimedStrands.insert(id) }
        if case .hunting(let bugId, _) = spider.activity { claimedBugIds.insert(bugId) }

        // Step companion spiders with distinct perches, claimed strands/bugs, and personal-space separation!
        for i in companions.indices {
            var compSettings = settings
            compSettings.species = companions[i].species
            compSettings.sizeScale = settings.sizeScale * companions[i].agent.scaleMultiplier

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
                claimedBugIds: claimedBugIds,
                vibrations: vibrations,
                settings: compSettings,
                web: &web,
                bugs: &bugs,
                stats: &stats,
                reduceMotion: reduceMotion
            )
            if case .weaving(let id, _, _) = companions[i].agent.activity { claimedStrands.insert(id) }
            if case .hunting(let bugId, _) = companions[i].agent.activity { claimedBugIds.insert(bugId) }
        }

        // Hard pairwise separation guarantee so 2 or 3 spiders NEVER merge into 1!
        resolveSpiderCollisions()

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
