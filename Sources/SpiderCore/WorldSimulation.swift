import Foundation

public struct WorldSimulation: Sendable {
    public var bounds: Rect2
    /// The camera notch in overlay coordinates, nil on displays without one.
    public var notchRect: Rect2? = nil
    /// Top titlebar edge of the frontmost app window in overlay coordinates, for Window-Edge Patrol.
    public var activeWindowTopEdge: (minX: Double, maxX: Double, y: Double)? = nil
    /// Non-nil when the web was settled at a drop point via Stay Where Dropped (keeps circular floating web on fill/regen).
    public private(set) var floatingWebCenter: Vec2? = nil
    public var settings: SpiderSettings
    /// Mirrors the macOS Reduce Motion setting. Not saved.
    public var reduceMotion: Bool = false
    public var stats: SpiderStats
    public var web: WebSystem
    public var spider: SpiderAgent
    /// Set when the first spider is a custom one.
    public var primaryCustomId: UUID? = nil
    /// The second and third spiders.
    public var companions: [(agent: SpiderAgent, species: SpiderSpecies, customId: UUID?)] = []
    public var bugs: BugSystem

    public private(set) var cursorPosition: Vec2
    public private(set) var prevCursorPosition: Vec2
    private var lastSteppedCursorPosition: Vec2
    public private(set) var cursorSpeed: Double = 0
    public var isLureActive: Bool = false
    public private(set) var draggedBugId: Int? = nil
    /// Which companion is being dragged; nil means the first spider.
    public private(set) var draggedCompanionIndex: Int? = nil
    public private(set) var lastFrameEvents: FrameFeedbackEvents = FrameFeedbackEvents()
    public private(set) var elapsedTime: Double = 0
    /// 0..1 intensity of radioactive interference around the cursor near a Radioactive spider.
    public private(set) var cursorRadiation: Double = 0
    /// Position of the closest Radioactive spider irradiating the cursor, if within snap-arc range.
    public private(set) var cursorRadiationSource: Vec2? = nil
    /// Custom preset ID of the Radioactive spider irradiating the cursor, if any.
    public private(set) var cursorRadiationCustomId: UUID? = nil
    /// The web's own area while a drag has the simulation covering every display.
    public private(set) var homeBounds: Rect2?
    /// True while the drag key is down but nothing is held yet. Spiders near the cursor hold still for it.
    public var isAboutToGrab = false
    private var heldStillFor = 0.0
    private var untilNextPatrol = 12.0
    private var untilNextHello = 90.0
    public private(set) var cursorIsotopes: [IsotopeMote] = []
    private var cursorIsotopeCooldown: Double = 0

    public struct FrameFeedbackEvents: Equatable, Sendable {
        public var webPlucked: Bool = false
        public var webTorn: Bool = false
        public var bugCaught: Bool = false
        public var venomFired: Bool = false

        func merged(with other: FrameFeedbackEvents) -> FrameFeedbackEvents {
            FrameFeedbackEvents(
                webPlucked: webPlucked || other.webPlucked,
                webTorn: webTorn || other.webTorn,
                bugCaught: bugCaught || other.bugCaught,
                venomFired: venomFired || other.venomFired
            )
        }
    }

    public init(
        bounds: Rect2,
        settings: SpiderSettings = SpiderSettings(),
        stats: SpiderStats = SpiderStats(),
        prebuildWebFraction: Double? = nil,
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
            prebuildFraction: prebuildWebFraction ?? syncedSettings.startingWebFraction,
            notchRect: notchRect
        )
        let startHeading = syncedSettings.homeCorner.inwardDiagonal.angle
        self.spider = SpiderAgent(position: self.web.hubPosition, heading: startHeading, agentIndex: 0)
        self.spider.ik.reset(
            bodyPosition: self.web.hubPosition,
            heading: startHeading,
            species: syncedSettings.species,
            sizeScale: syncedSettings.sizeScale,
            web: self.web
        )
        self.bugs = BugSystem()
        self.cursorPosition = Vec2(x: -9999, y: -9999)
        self.prevCursorPosition = self.cursorPosition
        self.lastSteppedCursorPosition = self.cursorPosition
        syncCompanions()
    }

    /// True when at least one spider is active on screen (false = web-only mode).
    public var hasSpiders: Bool { !settings.activeRoster.isEmpty }

    private mutating func syncCompanions() {
        let resolvedSlots = Array(settings.activeRoster.prefix(3))
        if resolvedSlots.isEmpty {
            primaryCustomId = nil
            draggedCompanionIndex = nil
            companions.removeAll()
            return
        }

        if case .custom(let cid) = resolvedSlots[0] {
            primaryCustomId = cid
        } else {
            primaryCustomId = nil
        }
        spider.variantIndex = CustomSpiderPreset.curatedVariantIndex(for: primaryCustomId.flatMap { CustomSpiderPreset.resolve(id: $0, in: settings.customSpiders) }) ?? 0
        spider.teleportsInsteadOfJumping = (primaryCustomId == CustomSpiderPreset.phantomWarpBotID)
        spider.spitsBlockyVenom = (primaryCustomId == CustomSpiderPreset.venomCyberBotID)
        spider.suitVariant = Self.suitVariant(for: primaryCustomId)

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
            agent.variantIndex = CustomSpiderPreset.curatedVariantIndex(for: entry.customId.flatMap { CustomSpiderPreset.resolve(id: $0, in: settings.customSpiders) }) ?? 0
            agent.teleportsInsteadOfJumping = (entry.customId == CustomSpiderPreset.phantomWarpBotID)
            agent.spitsBlockyVenom = (entry.customId == CustomSpiderPreset.venomCyberBotID)
            agent.suitVariant = Self.suitVariant(for: entry.customId)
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

    private static func suitVariant(for customId: UUID?) -> SuitVariant {
        switch customId {
        case CustomSpiderPreset.symbioteSuitID: return .symbiote
        case CustomSpiderPreset.stealthCrimsonSuitID: return .stealth
        default: return .classic
        }
    }

    private func perchForSpider(index: Int, total: Int) -> Vec2 {
        let inset = min(min(bounds.width, bounds.height) * 0.22, 16.0 * max(0.5, settings.sizeScale))
        if web.patrolWaypoints.count >= total && total > 1 {
            // Spread the spiders across the canopy from the home corner.
            let step = Double(web.patrolWaypoints.count - 1) / Double(total - 1)
            let rawIdx = min(web.patrolWaypoints.count - 1, Int(round(Double(index) * step)))
            let wpIdx = settings.homeCorner.isLeft ? rawIdx : (web.patrolWaypoints.count - 1 - rawIdx)
            let candidate = bounds.clamped(web.patrolWaypoints[wpIdx], inset: inset)
            if index == 0 || candidate.distance(to: web.hubPosition) >= 64.0 * max(0.5, settings.sizeScale) {
                return candidate
            }
        }
        if index == 0 { return bounds.clamped(web.hubPosition, inset: inset) }
        // In a corner web, fan them out into the screen with guaranteed separation.
        let inward = settings.homeCorner.inwardDiagonal.angle
        let spreadAngle = inward + (index % 2 == 1 ? -0.78 : 0.78) + Double(index / 2) * 0.28
        let radius = (78.0 + Double(index - 1) * 28.0) * max(0.5, settings.sizeScale)
        let offset = Vec2.fromAngle(spreadAngle, length: radius)
        return bounds.clamped(web.hubPosition + offset, inset: inset)
    }

    /// Pushes overlapping spiders apart while matching SpiderBrain's edge/notch clearance.
    private mutating func resolveSpiderCollisions() {
        guard !companions.isEmpty else { return }
        let minDist = 40.0 * max(0.5, settings.sizeScale)
        let legSafeMargin = min(min(bounds.width, bounds.height) * 0.22, 14.0 * max(0.5, settings.sizeScale))

        func clampSafe(_ p: Vec2) -> Vec2 {
            var res = bounds.clamped(p, inset: legSafeMargin)
            if let notch = web.notchRect, notch.minY < bounds.maxY - 2.0 {
                let clearY = max(bounds.minY + legSafeMargin, notch.minY - 16.0)
                if res.x > notch.minX - 14.0 && res.x < notch.maxX + 14.0 && res.y > clearY && res.y <= notch.maxY {
                    res.y = clearY
                }
            }
            return res
        }

        func isExempt(_ activity: SpiderActivity) -> Bool {
            switch activity {
            case .dangling, .leaping, .pouncing, .wallClimbing, .peeking, .menuBarPeeking: return true
            default: return false
            }
        }

        func isWeaving(_ activity: SpiderActivity) -> Bool {
            if case .weaving = activity { return true }
            return false
        }

        func separatePair(_ a: inout Vec2, _ b: inout Vec2, pairMinDist: Double, fallbackAngle: Double) -> Bool {
            let diff = b - a
            let d = diff.length
            guard d < pairMinDist else { return false }
            let dir = d > 0.05 ? (diff / d) : Vec2.fromAngle(fallbackAngle)
            let deficit = pairMinDist - d
            let half = deficit * 0.52
            a = clampSafe(a - dir * half)
            b = clampSafe(b + dir * half)

            // If one is against an edge, slide the other inward/away so they don't compress into a wall.
            let newDiff = b - a
            let newD = newDiff.length
            if newD < pairMinDist {
                let rem = pairMinDist - newD + 1.0
                let inward = (bounds.center - a).normalized
                let pushDir = newD > 0.05 ? ((newDiff / newD) + inward * 0.35).normalized : inward
                let tryB = clampSafe(b + pushDir * rem)
                if tryB.distance(to: a) >= pairMinDist - 0.5 {
                    b = tryB
                } else {
                    a = clampSafe(a - pushDir * rem)
                }
            }
            return true
        }

        let origPrimary = spider.position
        let origCompanions = companions.map { $0.agent.position }
        let weaveMinDist = 28.0 * max(0.5, settings.sizeScale)

        for _ in 0..<4 {
            if !isExempt(spider.activity) {
                for i in companions.indices where !isExempt(companions[i].agent.activity) {
                    let distReq = (isWeaving(spider.activity) || isWeaving(companions[i].agent.activity)) ? weaveMinDist : minDist
                    _ = separatePair(&spider.position, &companions[i].agent.position, pairMinDist: distReq, fallbackAngle: Double(i + 1) * 2.094)
                }
            }
            if companions.count >= 2 {
                for i in 0..<(companions.count - 1) where !isExempt(companions[i].agent.activity) {
                    for j in (i + 1)..<companions.count where !isExempt(companions[j].agent.activity) {
                        var posA = companions[i].agent.position
                        var posB = companions[j].agent.position
                        let distReq = (isWeaving(companions[i].agent.activity) || isWeaving(companions[j].agent.activity)) ? weaveMinDist : minDist
                        if separatePair(&posA, &posB, pairMinDist: distReq, fallbackAngle: Double(i + j + 1) * 1.73) {
                            companions[i].agent.position = posA
                            companions[j].agent.position = posB
                        }
                    }
                }
            }
        }

        // Move the legs along with the body so the pose holds.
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
        homeBounds = nil
        guard newBounds != bounds || newNotch != notchRect || floatingWebCenter != nil, newBounds.width > 80, newBounds.height > 80 else { return }
        bounds = newBounds
        notchRect = newNotch
        floatingWebCenter = nil
        rebuildWeb(prebuildFraction: settings.startingWebFraction)
    }

    public mutating func applySettings(_ newSettings: SpiderSettings) {
        var synced = newSettings
        if let firstSlot = synced.activeRoster.first {
            synced.species = firstSlot.resolvedSpecies(in: synced.customSpiders)
        }
        let spanChanged = synced.territorySpan != settings.territorySpan
        let speciesChanged = synced.species != settings.species
        let wasEmpty = settings.activeRoster.isEmpty
        // Web only regenerates when Area (territorySpan) or Corner (homeCorner) changes — never when adding/swapping spiders.
        let needsLayoutRebuild =
            synced.homeCorner != settings.homeCorner ||
            spanChanged

        let oldScale = settings.sizeScale
        let scaleChanged = synced.sizeScale != oldScale
        let rosterChanged =
            synced.activeSpecies != settings.activeSpecies ||
            synced.activeRoster != settings.activeRoster ||
            synced.customSpiders != settings.customSpiders
        settings = synced
        if needsLayoutRebuild {
            floatingWebCenter = nil
            rebuildWeb(prebuildFraction: spanChanged ? 1.0 : settings.startingWebFraction)
        } else {
            if rosterChanged || speciesChanged {
                syncCompanions()
                if hasSpiders && (speciesChanged || wasEmpty) {
                    if wasEmpty {
                        spider.position = perchForSpider(index: 0, total: settings.activeRoster.count)
                        spider.velocity = .zero
                        spider.activity = .perched
                        spider.draglineAnchor = nil
                    }
                    spider.ik.reset(
                        bodyPosition: spider.position,
                        heading: spider.heading,
                        species: settings.species,
                        sizeScale: settings.sizeScale,
                        web: web
                    )
                }
            }
            if scaleChanged {
                rescaleWebInPlace(from: oldScale, to: settings.sizeScale)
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

    /// Scales existing web nodes, waypoints, and spider positions proportionally without tearing down built strands.
    private mutating func rescaleWebInPlace(from oldScale: Double, to newScale: Double) {
        guard oldScale > 0.05 else { return }
        // A dropped web grows around its own center, by the same rule generateFloatingWeb sizes it with.
        let center = floatingWebCenter
        let ratio = center == nil ? newScale / oldScale : (0.45 + 0.55 * newScale) / (0.45 + 0.55 * oldScale)
        let corner = settings.homeCorner
        let isCanopy = settings.territorySpan != .corner
        let home = homeBounds ?? bounds
        let anchorX = corner.isLeft ? home.minX : home.maxX
        let anchorY = corner.isTop ? home.maxY : home.minY

        func scaledPoint(_ pt: Vec2) -> Vec2 {
            if let center {
                return home.clamped(center + (pt - center) * ratio, inset: 2.0)
            }
            let nx = isCanopy ? pt.x : (anchorX + (pt.x - anchorX) * ratio)
            let ny = anchorY + (pt.y - anchorY) * ratio
            return home.clamped(Vec2(x: nx, y: ny), inset: 2.0)
        }

        for i in web.nodes.indices {
            web.nodes[i].position = scaledPoint(web.nodes[i].position)
            web.nodes[i].restPosition = scaledPoint(web.nodes[i].restPosition)
            web.nodes[i].prevPosition = web.nodes[i].position
        }
        for i in web.strands.indices {
            let a = web.nodes[web.strands[i].a].restPosition
            let b = web.nodes[web.strands[i].b].restPosition
            web.strands[i].restLength = a.distance(to: b)
        }
        web.retreatPosition = scaledPoint(web.retreatPosition)
        web.webRadius = max(55.0, web.webRadius * ratio)
        for i in web.patrolWaypoints.indices {
            web.patrolWaypoints[i] = scaledPoint(web.patrolWaypoints[i])
        }
        for i in web.cachedCocoons.indices {
            web.cachedCocoons[i].position = scaledPoint(web.cachedCocoons[i].position)
        }
        for i in web.shedMolts.indices {
            web.shedMolts[i].position = scaledPoint(web.shedMolts[i].position)
        }
        // Spiders out on a drag stay where they are.
        guard homeBounds == nil else { return }
        spider.position = scaledPoint(spider.position)
        for i in companions.indices {
            companions[i].agent.position = scaledPoint(companions[i].agent.position)
        }
    }

    public mutating func setWebFill(_ fraction: Double) {
        // Every click on 0% / 25% / 50% / 100% generates a fresh organic web variation at that fill level.
        rebuildWeb(prebuildFraction: Math2D.clamp(fraction, min: 0.0, max: 1.0))
    }

    public mutating func rebuildWeb(prebuildFraction: Double = 0.0) {
        bugs.releaseTrappedBugs()
        if let center = floatingWebCenter {
            web.generateFloatingWeb(
                in: homeBounds ?? bounds,
                center: center,
                species: settings.species,
                sizeScale: settings.sizeScale,
                prebuildFraction: prebuildFraction
            )
        } else {
            web.generateLayout(
                in: homeBounds ?? bounds,
                corner: settings.homeCorner,
                territorySpan: settings.territorySpan,
                species: settings.species,
                sizeScale: settings.sizeScale,
                prebuildFraction: prebuildFraction,
                notchRect: notchRect
            )
        }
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


    @discardableResult
    public mutating func spawnBug(kind: BugKind? = nil) -> DesktopBug {
        bugs.spawnBug(in: bounds, corner: settings.homeCorner, webHub: web.hubPosition, waypoints: web.patrolWaypoints, kind: kind, reduceMotion: reduceMotion)
    }

    /// Widens the area for a drag. The web keeps belonging to `homeBounds` until the room is given back.
    public mutating func makeRoomForDrag(by delta: Vec2, newBounds: Rect2) {
        homeBounds = homeBounds ?? bounds
        shiftOrigin(by: delta, newBounds: newBounds)
    }

    public mutating func giveBackDragRoom(by delta: Vec2, newBounds: Rect2) {
        homeBounds = nil
        shiftOrigin(by: delta, newBounds: newBounds)
        // Crowded out of the perch, a spider can settle just past the edge, where it would be cut off.
        let inset = 14.0 * max(0.5, settings.sizeScale)
        spider.position = newBounds.clamped(spider.position, inset: inset)
        for i in companions.indices {
            companions[i].agent.position = newBounds.clamped(companions[i].agent.position, inset: inset)
        }
    }

    /// Moves everything when the overlay window changes size, such as during a drag.
    public mutating func shiftOrigin(by delta: Vec2, newBounds: Rect2) {
        bounds = newBounds
        if let home = homeBounds {
            homeBounds = Rect2(x: home.x + delta.x, y: home.y + delta.y, width: home.width, height: home.height)
        }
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
        if let center = floatingWebCenter {
            floatingWebCenter = center + delta
        }
        if let src = cursorRadiationSource {
            cursorRadiationSource = src + delta
        }
        for i in cursorIsotopes.indices {
            cursorIsotopes[i].position += delta
        }
        spider.ik.reset(
            bodyPosition: spider.position,
            heading: spider.heading,
            species: settings.species,
            sizeScale: settings.sizeScale,
            web: web
        )
    }

    public var isAnySpiderHeadingHome: Bool {
        guard hasSpiders else { return false }
        return spider.isHeadingHome || companions.contains { $0.agent.isHeadingHome }
    }

    /// True once every spider is sitting in `territory`. Any resting outside it start for home.
    public mutating func allSpidersHome(in territory: Rect2) -> Bool {
        guard hasSpiders else { return true }
        let total = 1 + companions.count
        let homeRadius = max(80.0, 46.0 * max(0.5, settings.sizeScale) * 1.5)
        func isHome(_ agent: SpiderAgent, perch: Vec2) -> Bool {
            territory.contains(agent.position) || agent.position.distance(to: perch) < homeRadius
        }
        /// Resting, or busy somewhere on its own web.
        func isSettledIn(_ agent: SpiderAgent) -> Bool {
            switch agent.activity {
            case .perched: return true
            case .weaving, .grooming, .waving, .silkPatrol, .feeding, .chomping, .sleeping: return !agent.isHeadingHome && territory.contains(agent.position)
            default: return false
            }
        }
        var allHome = true
        if case .perched = spider.activity, !isHome(spider, perch: perchForSpider(index: 0, total: total)) {
            spider.headHome()
        }
        for i in companions.indices {
            if case .perched = companions[i].agent.activity,
               !isHome(companions[i].agent, perch: perchForSpider(index: i + 1, total: total)) {
                companions[i].agent.headHome()
            }
            if !isSettledIn(companions[i].agent) { allHome = false }
        }
        if !isSettledIn(spider) { allHome = false }
        return allHome
    }

    /// Builds a web where the spider was dropped (Stay Where Dropped).
    public mutating func settleWebAtDropPoint(_ point: Vec2, newBounds: Rect2) {
        bounds = newBounds
        homeBounds = nil
        floatingWebCenter = point
        bugs.releaseTrappedBugs()
        web.generateFloatingWeb(
            in: newBounds,
            center: point,
            species: settings.species,
            sizeScale: settings.sizeScale,
            prebuildFraction: 0.75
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
        spider.notice(pointer: newPosition)
        for i in companions.indices { companions[i].agent.notice(pointer: newPosition) }
    }

    /// Keeps the bug timers going while idle, sub-stepping physics to avoid tunneling without slowing spawn cadence.
    public mutating func advanceIdleTime(dt: Double) {
        guard !settings.isHidden else { return }
        let totalDt = Math2D.clamp(dt, min: 0.0, max: 0.5)
        elapsedTime += totalDt
        updateWindowPatrol(dt: totalDt)
        updateHello(dt: totalDt)
        if settings.ambientBugsEnabled {
            var remaining = totalDt
            while remaining > 1e-6 {
                let chunk = min(1.0 / 20.0, remaining)
                _ = bugs.step(dt: chunk, bounds: bounds, settings: settings, web: &web, reduceMotion: reduceMotion)
                remaining -= chunk
            }
        }
    }

    public func isCursorOverSpider(_ point: Vec2, extraRadius: Double = 0) -> Bool {
        guard hasSpiders else { return false }
        let primaryRadius = 26.0 * settings.sizeScale + extraRadius
        if !spider.isVanished && point.distance(to: spider.position) <= primaryRadius { return true }
        for comp in companions {
            if !comp.agent.isVanished && point.distance(to: comp.agent.position) <= 26.0 * settings.sizeScale * comp.agent.scaleMultiplier + extraRadius {
                return true
            }
        }
        return false
    }

    public func isCursorOverDraggable(_ point: Vec2) -> Bool {
        if isCursorOverSpider(point) { return true }
        return bugs.bugId(at: point, hitRadius: 24.0) != nil
    }

    /// Position of whatever is being dragged.
    public var activeDraggedPosition: Vec2 {
        if let bugId = draggedBugId, let bug = bugs.bugs.first(where: { $0.id == bugId }) {
            return bug.position
        }
        if let ci = draggedCompanionIndex, ci < companions.count {
            return companions[ci].agent.position
        }
        return spider.position
    }

    /// Picks up whatever is under `point`. Returns true for a spider, false for a bug.
    @discardableResult
    public mutating func beginInteractiveDrag(at point: Vec2) -> Bool {
        if let bugId = bugs.bugId(at: point, hitRadius: 24.0) {
            draggedBugId = bugId
            draggedCompanionIndex = nil
            bugs.beginDrag(id: bugId, at: point)
            return false
        }
        draggedBugId = nil
        guard hasSpiders else {
            draggedCompanionIndex = nil
            return false
        }
        for i in companions.indices {
            if !companions[i].agent.isVanished && point.distance(to: companions[i].agent.position) <= 26.0 * settings.sizeScale * companions[i].agent.scaleMultiplier {
                draggedCompanionIndex = i
                companions[i].agent.beginDangle(at: point, anchor: perchForSpider(index: i + 1, total: 1 + companions.count))
                return true
            }
        }
        guard !spider.isVanished else {
            draggedCompanionIndex = nil
            return false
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

    /// Lets go. Returns true if it was a spider.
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
        guard hasSpiders else { return }
        let hitRadius = 64.0 * max(0.8, settings.sizeScale)
        if let point {
            for i in companions.indices {
                if point.distance(to: companions[i].agent.position) <= hitRadius {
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
        guard hasSpiders else { return }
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
        if hasSpiders && spider.isMoving { return true }
        if hasSpiders && settings.species == .jumpingSpider && bounds.contains(cursorPosition) && spider.isAboutToGreet(cursorPosition) { return true }
        if companions.contains(where: { $0.agent.isMoving }) { return true }
        if !bugs.bugs.isEmpty || !bugs.debris.isEmpty { return true }
        if cursorRadiation > 0.02 || !cursorIsotopes.isEmpty { return true }
        if web.kineticEnergy > 0.03 || web.needsPhysicsWake { return true }
        if !web.danglingThreads.isEmpty { return true }
        if hasSpiders && (web.nextStrandToBuild() != nil || web.nextStrandToRepair() != nil) { return true }
        let wakeRadius = max(web.webRadius * 1.45, 220)
        if cursorSpeed > 4.0 && hasSpiders {
            if cursorPosition.distance(to: spider.position) < wakeRadius { return true }
            if companions.contains(where: { cursorPosition.distance(to: $0.agent.position) < wakeRadius }) { return true }
        }
        return false
    }

    /// Steps through a whole display frame. `step` is capped at 1/20 s, so slower frame rates need more than one.
    public mutating func advance(dt: Double) {
        let total = Math2D.clamp(dt, min: 1.0 / 240.0, max: 0.1)
        let count = max(1, Int((total * 20.0).rounded(.up)))
        var events = FrameFeedbackEvents()
        for _ in 0..<count {
            step(dt: total / Double(count))
            events = events.merged(with: lastFrameEvents)
        }
        lastFrameEvents = events
    }

    /// The very first launch: she comes in from the edge of the screen and says hello.
    public mutating func makeEntrance() {
        guard hasSpiders else { return }
        let inset = 14.0 * settings.sizeScale, corner = settings.homeCorner.cornerPoint(in: bounds)
        // Down the side of the screen, clear of the menu bar.
        let edge = bounds.clamped(Vec2(x: corner.x, y: web.hubPosition.y + (settings.homeCorner.isTop ? -150 : 150)), inset: inset)
        let spot = bounds.clamped(web.hubPosition + settings.homeCorner.inwardDiagonal * 46, inset: inset)
        spider.walkIn(from: edge, to: spot, species: settings.species, sizeScale: settings.sizeScale, web: web)
        untilNextHello = 3.0
    }

    /// Jumping spiders wave now and then with nobody near, also when the colony is at rest.
    private mutating func updateHello(dt: Double) {
        guard settings.species == .jumpingSpider, hasSpiders, !reduceMotion else { return }
        untilNextHello -= dt
        guard untilNextHello <= 0 else { return }
        untilNextHello = spider.sayHello() ? .random(in: 180...300) : 1.0
    }

    /// Sends one spider down to the front window about once a minute, also when the colony is at rest.
    private mutating func updateWindowPatrol(dt: Double) {
        guard settings.windowEdgeWebbing, !reduceMotion, hasSpiders, homeBounds == nil, let edge = activeWindowTopEdge else { return }
        untilNextPatrol -= dt
        guard untilNextPatrol <= 0 else { return }
        // Nobody free, or the window is out of reach. Look again shortly.
        untilNextPatrol = 3.0
        guard !spider.isWindowPatrolling, !companions.contains(where: { $0.agent.isWindowPatrolling }) else { return }
        for index in (0...companions.count).shuffled() {
            let started = index == 0
                ? spider.startWindowPatrol(along: edge, bounds: bounds, sizeScale: settings.sizeScale)
                : companions[index - 1].agent.startWindowPatrol(along: edge, bounds: bounds, sizeScale: settings.sizeScale)
            if started {
                untilNextPatrol = .random(in: 45...90)
                return
            }
        }
    }

    private func holdsStill(_ agent: SpiderAgent) -> Bool {
        // The drag keys are typing keys too, so a long hold lets go of the spiders again.
        isAboutToGrab && heldStillFor < 4.0 && !agent.isDangling && agent.position.distance(to: cursorPosition) < 80
    }

    /// During a drag only the spiders that are out get the extra room. The others would climb off the top of their display.
    private func roamingArea(of agent: SpiderAgent) -> Rect2 {
        guard let homeBounds, !agent.isDangling, !agent.isHeadingHome, homeBounds.contains(agent.position) else { return bounds }
        switch agent.activity {
        case .hunting, .pouncing, .feeding: return bounds
        default: return homeBounds
        }
    }

    public mutating func step(dt: Double) {
        guard !settings.isHidden else { return }
        let clampedDt = Math2D.clamp(dt, min: 1.0 / 240.0, max: 1.0 / 20.0)
        elapsedTime += clampedDt
        heldStillFor = isAboutToGrab ? heldStillFor + clampedDt : 0
        updateWindowPatrol(dt: clampedDt)
        updateHello(dt: clampedDt)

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

        if !hasSpiders {
            cursorRadiation = max(0, cursorRadiation - clampedDt * 1.2)
            cursorRadiationSource = nil
            cursorRadiationCustomId = nil
            cursorIsotopes.removeAll()
            lastFrameEvents = FrameFeedbackEvents(
                webPlucked: pluckedWeb,
                webTorn: toreWeb,
                bugCaught: false,
                venomFired: false
            )
            return
        }

        let totalSpiders = 1 + companions.count
        var claimedStrands: Set<Int> = []
        var claimedBugIds: Set<Int> = []
        if case .weaving(let id, _, _) = spider.activity { claimedStrands.insert(id) }
        if let bugId = spider.preyId { claimedBugIds.insert(bugId) }
        for comp in companions {
            if case .weaving(let id, _, _) = comp.agent.activity { claimedStrands.insert(id) }
            if let bugId = comp.agent.preyId { claimedBugIds.insert(bugId) }
        }

        let initialPrimaryPos = spider.position
        let initialCompanionPositions = companions.map { $0.agent.position }
        let primaryPerch = perchForSpider(index: 0, total: totalSpiders)

        if !holdsStill(spider) {
            spider.step(
                dt: clampedDt,
                bounds: roamingArea(of: spider),
                cursor: cursorPosition,
                cursorSpeed: cursorSpeed,
                isLureActive: isLureActive,
                homePerch: primaryPerch,
                otherSpiders: initialCompanionPositions,
                claimedStrands: claimedStrands,
                claimedBugIds: claimedBugIds,
                vibrations: vibrations,
                settings: settings,
                web: &web,
                bugs: &bugs,
                stats: &stats,
                reduceMotion: reduceMotion,
                windowTopEdge: settings.windowEdgeWebbing ? activeWindowTopEdge : nil
            )
        }
        if case .weaving(let id, _, _) = spider.activity { claimedStrands.insert(id) }
        if let bugId = spider.preyId { claimedBugIds.insert(bugId) }

        for i in companions.indices where !holdsStill(companions[i].agent) {
            var compSettings = settings
            compSettings.species = companions[i].species
            compSettings.sizeScale = settings.sizeScale * companions[i].agent.scaleMultiplier

            var others = [initialPrimaryPos]
            for j in initialCompanionPositions.indices where j != i {
                others.append(initialCompanionPositions[j])
            }
            let compPerch = perchForSpider(index: i + 1, total: totalSpiders)

            companions[i].agent.step(
                dt: clampedDt,
                bounds: roamingArea(of: companions[i].agent),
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
                reduceMotion: reduceMotion,
                windowTopEdge: settings.windowEdgeWebbing ? activeWindowTopEdge : nil
            )
            if case .weaving(let id, _, _) = companions[i].agent.activity { claimedStrands.insert(id) }
            if let bugId = companions[i].agent.preyId { claimedBugIds.insert(bugId) }
        }

        resolveSpiderCollisions()
        stepCursorRadiation(dt: clampedDt)

        // Every eight bugs the spider molts.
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

    private mutating func stepCursorRadiation(dt: Double) {
        for i in (0..<cursorIsotopes.count).reversed() {
            cursorIsotopes[i].life -= dt
            if cursorIsotopes[i].life <= 0 {
                cursorIsotopes.remove(at: i)
            } else {
                cursorIsotopes[i].position += cursorIsotopes[i].velocity * dt
                cursorIsotopes[i].velocity = cursorIsotopes[i].velocity * pow(0.92, dt * 60.0)
            }
        }

        let auraRadius = 140.0 * max(0.8, settings.sizeScale)
        let arcRadius = 78.0 * max(0.8, settings.sizeScale)
        var closestDist = Double.greatestFiniteMagnitude
        var closestPos: Vec2? = nil
        var closestCustomId: UUID? = nil

        // Bioluminescent variant quirks: Abyssal Mint gently lures nearby flying bugs; Ultraviolet shimmers brighter near bugs.
        if !bugs.bugs.isEmpty {
            let bioSpiders: [(pos: Vec2, variant: Int, isPrimary: Bool, compIndex: Int)] = {
                var list: [(Vec2, Int, Bool, Int)] = []
                if settings.species == .radioactiveOrigin {
                    list.append((spider.position, spider.variantIndex, true, -1))
                }
                for (i, comp) in companions.enumerated() where comp.species == .radioactiveOrigin {
                    list.append((comp.agent.position, comp.agent.variantIndex, false, i))
                }
                return list
            }()
            for bio in bioSpiders {
                if bio.variant == 1 {
                    // Abyssal Mint Lure Pulse: gently attracts nearby flying bugs toward its web
                    let lureRadius = 185.0 * max(0.75, settings.sizeScale)
                    bugs.lureFlyingBugs(toward: bio.pos, radius: lureRadius, strength: 42.0, dt: dt)
                } else if bio.variant == 2 {
                    // Ultraviolet Spore Shimmer: glows brighter when any bug approaches
                    let nearBug = bugs.bugs.contains { $0.position.distance(to: bio.pos) < 140.0 * max(0.75, settings.sizeScale) }
                    if nearBug {
                        if bio.isPrimary {
                            spider.bioPulse = max(spider.bioPulse, 0.55)
                        } else if bio.compIndex >= 0 && bio.compIndex < companions.count {
                            companions[bio.compIndex].agent.bioPulse = max(companions[bio.compIndex].agent.bioPulse, 0.55)
                        }
                    }
                }
            }
        }

        if bounds.contains(cursorPosition) && !reduceMotion {
            if settings.species == .radioactiveOrigin {
                let d = cursorPosition.distance(to: spider.position)
                if d < closestDist {
                    closestDist = d
                    closestPos = spider.position
                    closestCustomId = primaryCustomId
                }
            }
            for comp in companions where comp.species == .radioactiveOrigin {
                let d = cursorPosition.distance(to: comp.agent.position)
                if d < closestDist {
                    closestDist = d
                    closestPos = comp.agent.position
                    closestCustomId = comp.customId
                }
            }
        }

        if closestDist < auraRadius, let src = closestPos {
            let proximity = Math2D.clamp(1.0 - closestDist / auraRadius, min: 0, max: 1)
            cursorRadiation = max(cursorRadiation * pow(0.96, dt * 60.0), Math2D.lerp(cursorRadiation, proximity, t: min(1.0, dt * 12.0)))
            cursorRadiationSource = closestDist < arcRadius ? src : nil
            cursorRadiationCustomId = closestCustomId
        } else {
            cursorRadiation = max(0, cursorRadiation - dt * 0.65)
            cursorRadiationSource = nil
            if cursorRadiation <= 0.01 {
                cursorRadiationCustomId = nil
            }
        }

        cursorIsotopeCooldown = max(0, cursorIsotopeCooldown - dt)
        if cursorRadiation > 0.12 && !reduceMotion && bounds.contains(cursorPosition) && cursorIsotopeCooldown <= 0 {
            let phase = elapsedTime * 13.7 + Double(cursorIsotopes.count) * 2.1
            let angle = phase.truncatingRemainder(dividingBy: 2.0 * .pi)
            let radius = 4.0 + 7.0 * abs(sin(phase * 1.4))
            let speed = 14.0 + min(32.0, cursorSpeed * 0.08)
            cursorIsotopes.append(IsotopeMote(
                position: cursorPosition + Vec2.fromAngle(angle, length: radius),
                velocity: Vec2.fromAngle(angle + 0.5, length: speed) + Vec2(x: 0, y: 8.0),
                radius: 1.0 + 0.7 * abs(cos(phase * 2.3)),
                life: 0.58,
                maxLife: 0.58
            ))
            if cursorIsotopes.count > 18 {
                cursorIsotopes.removeFirst(cursorIsotopes.count - 18)
            }
            cursorIsotopeCooldown = cursorSpeed > 40 ? 0.055 : 0.11
        }
    }
}
