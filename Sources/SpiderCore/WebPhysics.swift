import Foundation

public struct WebNode: Equatable, Sendable {
    public let id: Int
    public var position: Vec2
    public var prevPosition: Vec2
    public var restPosition: Vec2
    public var isPinned: Bool
    public let isHub: Bool
    public let ringIndex: Int
    public let spokeIndex: Int
    public var mass: Double

    public init(
        id: Int,
        position: Vec2,
        isPinned: Bool,
        isHub: Bool = false,
        ringIndex: Int = 0,
        spokeIndex: Int = -1,
        mass: Double = 1.0
    ) {
        self.id = id
        self.position = position
        self.prevPosition = position
        self.restPosition = position
        self.isPinned = isPinned
        self.isHub = isHub
        self.ringIndex = ringIndex
        self.spokeIndex = spokeIndex
        self.mass = mass
    }

    public var velocity: Vec2 {
        position - prevPosition
    }
}

public enum StrandKind: Equatable, Sendable {
    case anchor
    case spoke
    case spiral
    case bridge
}

public struct WebStrand: Equatable, Sendable {
    public let id: Int
    public let a: Int
    public let b: Int
    public let restLength: Double
    public let kind: StrandKind
    public var isBuilt: Bool
    public var isTorn: Bool
    public let catenarySag: Double
    public var vibrationAmp: Double
    public var vibrationVel: Double
    public var glow: Double

    public init(
        id: Int,
        a: Int,
        b: Int,
        restLength: Double,
        kind: StrandKind,
        catenarySag: Double = 0.0,
        isBuilt: Bool = false,
        isTorn: Bool = false
    ) {
        self.id = id
        self.a = a
        self.b = b
        self.restLength = restLength
        self.kind = kind
        self.catenarySag = catenarySag
        self.isBuilt = isBuilt
        self.isTorn = isTorn
        self.vibrationAmp = 0
        self.vibrationVel = 0
        self.glow = 0
    }

    public var isActive: Bool {
        isBuilt && !isTorn
    }
}

public enum VibrationSource: Equatable, Sendable {
    case cursor
    case bug
    case tear
}

public struct WebVibrationEvent: Equatable, Sendable {
    public let position: Vec2
    public let intensity: Double
    public let nodeIndex: Int
    public let source: VibrationSource
}

public struct CachedCocoon: Equatable, Sendable {
    public let position: Vec2
    public let radius: Double
    public var life: Double
}

public struct WebSystem: Sendable {
    public private(set) var nodes: [WebNode] = []
    public private(set) var strands: [WebStrand] = []
    public private(set) var hubNodeIndex: Int = 0
    public private(set) var secondaryHubPosition: Vec2? = nil
    public private(set) var clusterHubPositions: [Vec2] = []
    public private(set) var bridgeWaypoints: [Vec2] = []
    public private(set) var retreatPosition: Vec2 = .zero
    public private(set) var cornerAnchor: Vec2 = .zero
    public private(set) var webRadius: Double = 210
    public private(set) var kineticEnergy: Double = 0
    public private(set) var buildQueue: [Int] = []
    public private(set) var hasStabilimentum: Bool = false
    public private(set) var cachedCocoons: [CachedCocoon] = []
    private var ambientWindTime: Double = 0

    public struct DanglingThread: Equatable, Sendable {
        public let anchorNode: Int
        public var tip: Vec2
        public var prevTip: Vec2
        public let length: Double
        public var life: Double
    }
    public private(set) var danglingThreads: [DanglingThread] = []

    public init() {}

    public mutating func generateLayout(
        in bounds: Rect2,
        corner: HomeCorner,
        territorySpan: TerritorySpan = .corner,
        species: SpiderSpecies,
        sizeScale: Double,
        prebuildFraction: Double = 0.0
    ) {
        nodes.removeAll()
        strands.removeAll()
        buildQueue.removeAll()
        danglingThreads.removeAll()
        cachedCocoons.removeAll()
        bridgeWaypoints.removeAll()
        clusterHubPositions.removeAll()
        secondaryHubPosition = nil
        kineticEnergy = 0

        let profile = species.profile
        hasStabilimentum = profile.hasStabilimentum

        let maxAllowed = min(bounds.width, bounds.height) * 0.86
        let radius = Math2D.clamp(profile.webRadius * (0.78 + 0.22 * sizeScale), min: 85, max: maxAllowed)
        self.webRadius = radius

        let cornerPt = corner.cornerPoint(in: bounds)
        self.cornerAnchor = cornerPt

        let inward = corner.inwardDiagonal
        // Nestled tightly into the corner with NO artificial diagonal corner-to-hub tether!
        let hubOffset = radius * (profile.prefersHammock ? 0.24 : 0.27)
        let hubPos = bounds.clamped(cornerPt + inward * hubOffset, inset: 12)
        self.retreatPosition = bounds.clamped(cornerPt + inward * 14, inset: 6)

        // Primary corner orb web
        hubNodeIndex = buildCornerWeb(
            in: bounds,
            corner: corner,
            hubPos: hubPos,
            radius: radius,
            spokeCount: max(5, profile.spokeCount),
            ringCount: max(3, profile.ringCount),
            catenarySag: profile.catenarySag,
            isPrimary: true
        )

        // Multi-zone Territory Webbing for Half Top / Full Top / All Monitors!
        if territorySpan != .corner && bounds.width > radius * 1.45 {
            buildTopEdgeBridgeWebs(
                in: bounds,
                homeCorner: corner,
                territorySpan: territorySpan,
                radius: radius,
                profile: profile
            )
        }

        let prebuildCount = Int(Double(buildQueue.count) * Math2D.clamp(prebuildFraction, min: 0, max: 1))
        for i in 0..<prebuildCount {
            strands[buildQueue[i]].isBuilt = true
        }
    }

    @discardableResult
    private mutating func buildCornerWeb(
        in bounds: Rect2,
        corner: HomeCorner,
        hubPos: Vec2,
        radius: Double,
        spokeCount: Int,
        ringCount: Int,
        catenarySag: Double,
        isPrimary: Bool
    ) -> Int {
        let localHubIdx = nodes.count
        nodes.append(WebNode(id: localHubIdx, position: hubPos, isPinned: false, isHub: isPrimary, ringIndex: 0, spokeIndex: -1, mass: 1.5))
        clusterHubPositions.append(hubPos)

        let cornerPt = corner.cornerPoint(in: bounds)
        let sweep = corner.sweepAngles

        // Add two short wall-anchor spokes from hub straight into the two corner walls (no long diagonal kite string!)
        let wallDirH = Vec2(x: corner.isLeft ? -1 : 1, y: 0)
        let wallDirV = Vec2(x: 0, y: corner.isTop ? 1 : -1)
        for wallDir in [wallDirH, wallDirV] {
            let wallDist = abs(wallDir.x) > 0.5
                ? abs(cornerPt.x - hubPos.x)
                : abs(cornerPt.y - hubPos.y)
            let wallAnchorPos = bounds.clamped(hubPos + wallDir * max(12, wallDist), inset: 1)
            let anchorIdx = nodes.count
            nodes.append(WebNode(id: anchorIdx, position: wallAnchorPos, isPinned: true, isHub: false, ringIndex: 0, spokeIndex: -1, mass: 1.0))
            let strandId = strands.count
            strands.append(WebStrand(
                id: strandId,
                a: localHubIdx,
                b: anchorIdx,
                restLength: hubPos.distance(to: wallAnchorPos),
                kind: .anchor,
                catenarySag: 0,
                isBuilt: true
            ))
        }

        var ringNodes: [[Int]] = Array(repeating: [], count: spokeCount)

        for s in 0..<spokeCount {
            let frac = Double(s) / Double(spokeCount - 1)
            let angleJitter = (s == 0 || s == spokeCount - 1) ? 0.0 : sin(Double(s) * 2.67 + 0.9) * 0.045
            let angle = Math2D.lerp(sweep.start, sweep.end, t: frac) + angleJitter
            let dir = Vec2.fromAngle(angle)

            let outerPos: Vec2
            if s == 0 || s == spokeCount - 1 {
                outerPos = bounds.clamped(cornerPt + dir * radius, inset: 2)
            } else {
                let organic = 0.86 + 0.16 * sin(Double(s) * 1.93 + 0.4)
                outerPos = bounds.clamped(hubPos + dir * (radius * 0.72 * organic), inset: 4)
            }

            var prevNodeIdx = localHubIdx
            for r in 1...ringCount {
                let t = pow(Double(r) / Double(ringCount), 1.28)
                var pos = Vec2.lerp(hubPos, outerPos, t: t)
                let isOuter = (r == ringCount)
                if !isOuter {
                    let jitter = sin(Double(s * 11 + r * 7)) * 1.6
                    pos += dir.perpendicular() * jitter
                }
                let nodeIdx = nodes.count
                nodes.append(WebNode(
                    id: nodeIdx,
                    position: pos,
                    isPinned: isOuter,
                    isHub: false,
                    ringIndex: r,
                    spokeIndex: s,
                    mass: isOuter ? 1.0 : 0.9
                ))
                ringNodes[s].append(nodeIdx)

                let strandId = strands.count
                strands.append(WebStrand(
                    id: strandId,
                    a: prevNodeIdx,
                    b: nodeIdx,
                    restLength: nodes[prevNodeIdx].position.distance(to: pos),
                    kind: (s == 0 || s == spokeCount - 1) ? .anchor : .spoke,
                    catenarySag: 0,
                    isBuilt: false
                ))
                buildQueue.append(strandId)
                prevNodeIdx = nodeIdx
            }
        }

        // Concentric catenary spiral rings
        for r in 0..<ringCount {
            let isOutermost = (r == ringCount - 1)
            let forward = (r % 2 == 0)
            let spokePairs: [Int] = forward ? Array(0..<(spokeCount - 1)) : Array((0..<(spokeCount - 1)).reversed())
            for s in spokePairs {
                let a = ringNodes[s][r]
                let b = ringNodes[s + 1][r]
                let strandId = strands.count
                let sag = isOutermost
                    ? catenarySag * 0.45
                    : catenarySag * (0.82 + 0.35 * sin(Double(r * 3 + s)))
                strands.append(WebStrand(
                    id: strandId,
                    a: a,
                    b: b,
                    restLength: nodes[a].position.distance(to: nodes[b].position),
                    kind: isOutermost ? .anchor : .spiral,
                    catenarySag: sag,
                    isBuilt: false
                ))
                buildQueue.append(strandId)
            }
        }

        return localHubIdx
    }

    /// Generates a rich, cohesive multi-tier silk canopy across the ENTIRE given territory:
    /// catenary bridge highways, hanging mid-span web clusters, cross-bracing threads, and an opposite-corner web.
    private mutating func buildTopEdgeBridgeWebs(
        in bounds: Rect2,
        homeCorner: HomeCorner,
        territorySpan: TerritorySpan,
        radius: Double,
        profile: SpeciesProfile
    ) {
        let edgeY = homeCorner.isTop ? (bounds.maxY - 2.0) : (bounds.minY + 2.0)
        let sagDir: Double = homeCorner.isTop ? -1.0 : 1.0
        let startX = homeCorner.isLeft ? min(bounds.maxX - 40, bounds.minX + radius * 0.65) : max(bounds.minX + 40, bounds.maxX - radius * 0.65)
        let endX = homeCorner.isLeft ? (bounds.maxX - 28) : (bounds.minX + 28)

        let spanDist = abs(endX - startX)
        guard spanDist > 90 else { return }

        // 1. Multi-tier catenary bridge highways + hanging mid-span cobweb clusters across the whole width
        let clusterCount: Int
        switch territorySpan {
        case .corner: clusterCount = 0
        case .halfTop: clusterCount = max(1, Int(spanDist / 260.0))
        case .fullTop: clusterCount = max(2, min(4, Int(spanDist / 320.0)))
        case .allMonitors: clusterCount = max(3, min(7, Int(spanDist / 340.0)))
        }

        var prevUpperAnchor: Int? = nil
        var prevHubNode: Int? = hubNodeIndex

        for c in 1...max(1, clusterCount) {
            let frac = Double(c) / Double(clusterCount + 1)
            let cx = Math2D.lerp(startX, endX, t: frac)
            // Organic varied depth across the territory (not stuck in a flat line at the very top!)
            let depthFrac = 0.24 + 0.22 * abs(sin(Double(c) * 1.85 + 0.4))
            let hubDrop = Math2D.clamp(bounds.height * depthFrac, min: 52, max: bounds.height * 0.56)
            let clusterHubPos = Vec2(x: cx, y: edgeY + sagDir * hubDrop)
            let clusterRadius = Math2D.clamp(radius * (0.42 + 0.14 * sin(Double(c) * 2.1)), min: 58, max: bounds.height * 0.48)

            // Build a hanging semi-orb web cluster anchored to the top/bottom edge!
            let clusterHubIdx = buildHangingClusterWeb(
                in: bounds,
                hubPos: clusterHubPos,
                edgeY: edgeY,
                sagDir: sagDir,
                radius: clusterRadius,
                spokeCount: 7,
                ringCount: 5,
                catenarySag: profile.catenarySag
            )
            bridgeWaypoints.append(clusterHubPos)

            // Connect previous hub to this hanging cluster hub with a graceful sagging bridge silk line
            if let prevHub = prevHubNode {
                let midBridge = Vec2(
                    x: (nodes[prevHub].position.x + clusterHubPos.x) * 0.5,
                    y: (nodes[prevHub].position.y + clusterHubPos.y) * 0.5 + sagDir * 18.0
                )
                let midIdx = nodes.count
                nodes.append(WebNode(id: midIdx, position: midBridge, isPinned: false, isHub: false, ringIndex: 0, spokeIndex: -1, mass: 0.75))
                bridgeWaypoints.append(midBridge)

                let s1 = strands.count
                strands.append(WebStrand(
                    id: s1, a: prevHub, b: midIdx,
                    restLength: nodes[prevHub].position.distance(to: midBridge),
                    kind: .bridge, catenarySag: 0.09, isBuilt: true
                ))
                let s2 = strands.count
                strands.append(WebStrand(
                    id: s2, a: midIdx, b: clusterHubIdx,
                    restLength: midBridge.distance(to: clusterHubPos),
                    kind: .bridge, catenarySag: 0.09, isBuilt: true
                ))

                // Delicate guy-thread from midBridge up to the screen edge
                let guyAnchorPos = Vec2(x: midBridge.x + sin(Double(c) * 2.4) * 16, y: edgeY)
                let guyAnchorIdx = nodes.count
                nodes.append(WebNode(id: guyAnchorIdx, position: guyAnchorPos, isPinned: true, isHub: false, ringIndex: 0, spokeIndex: -1, mass: 1.0))
                strands.append(WebStrand(
                    id: strands.count, a: guyAnchorIdx, b: midIdx,
                    restLength: guyAnchorPos.distance(to: midBridge),
                    kind: .bridge, catenarySag: 0.0, isBuilt: true
                ))

                // Second upper silk garland closer to the top edge for layered depth
                let upperAnchorPos = Vec2(x: cx, y: edgeY + sagDir * 8.0)
                let upperIdx = nodes.count
                nodes.append(WebNode(id: upperIdx, position: upperAnchorPos, isPinned: true, isHub: false, ringIndex: 0, spokeIndex: -1, mass: 1.0))
                if let prevUpper = prevUpperAnchor {
                    strands.append(WebStrand(
                        id: strands.count, a: prevUpper, b: upperIdx,
                        restLength: nodes[prevUpper].position.distance(to: upperAnchorPos),
                        kind: .bridge, catenarySag: 0.10, isBuilt: true
                    ))
                }
                prevUpperAnchor = upperIdx
            }
            prevHubNode = clusterHubIdx
        }

        // 2. Opposite-corner satellite web in Full Top / All Monitors + connecting bridge to last cluster
        if territorySpan == .fullTop || territorySpan == .allMonitors {
            let oppositeCorner: HomeCorner
            switch homeCorner {
            case .topRight: oppositeCorner = .topLeft
            case .topLeft: oppositeCorner = .topRight
            case .bottomRight: oppositeCorner = .bottomLeft
            case .bottomLeft: oppositeCorner = .bottomRight
            }
            let miniRadius = radius * 0.62
            let oppPt = oppositeCorner.cornerPoint(in: bounds)
            let oppHub = bounds.clamped(oppPt + oppositeCorner.inwardDiagonal * (miniRadius * 0.27), inset: 12)
            secondaryHubPosition = oppHub
            let oppHubIdx = buildCornerWeb(
                in: bounds,
                corner: oppositeCorner,
                hubPos: oppHub,
                radius: miniRadius,
                spokeCount: 7,
                ringCount: 6,
                catenarySag: profile.catenarySag,
                isPrimary: false
            )
            bridgeWaypoints.append(oppHub)

            if let prevHub = prevHubNode {
                strands.append(WebStrand(
                    id: strands.count, a: prevHub, b: oppHubIdx,
                    restLength: nodes[prevHub].position.distance(to: oppHub),
                    kind: .bridge, catenarySag: 0.09, isBuilt: true
                ))
            }
        }
    }

    /// Builds an organic hanging semi-orb web suspended from the top (or bottom) edge mid-screen.
    @discardableResult
    private mutating func buildHangingClusterWeb(
        in bounds: Rect2,
        hubPos: Vec2,
        edgeY: Double,
        sagDir: Double,
        radius: Double,
        spokeCount: Int,
        ringCount: Int,
        catenarySag: Double
    ) -> Int {
        let localHubIdx = nodes.count
        nodes.append(WebNode(id: localHubIdx, position: hubPos, isPinned: false, isHub: false, ringIndex: 0, spokeIndex: -1, mass: 1.2))
        clusterHubPositions.append(hubPos)

        // Two diagonal anchor cables suspending the hub from the screen edge
        for side in [-1.0, 1.0] {
            let anchorPos = bounds.clamped(Vec2(x: hubPos.x + side * radius * 0.85, y: edgeY), inset: 2)
            let anchorIdx = nodes.count
            nodes.append(WebNode(id: anchorIdx, position: anchorPos, isPinned: true, isHub: false, ringIndex: 0, spokeIndex: -1, mass: 1.0))
            strands.append(WebStrand(
                id: strands.count, a: localHubIdx, b: anchorIdx,
                restLength: hubPos.distance(to: anchorPos),
                kind: .anchor, catenarySag: 0, isBuilt: true
            ))
        }

        // Fan spokes downward (or upward if bottom-anchored) across a ~150° hanging arc
        let centerAngle = sagDir < 0 ? (1.5 * .pi) : (0.5 * .pi)
        let halfSpread = 0.44 * .pi
        var ringNodes: [[Int]] = Array(repeating: [], count: spokeCount)

        for s in 0..<spokeCount {
            let frac = Double(s) / Double(spokeCount - 1)
            let angle = (centerAngle - halfSpread) + frac * (halfSpread * 2.0) + sin(Double(s) * 2.3) * 0.04
            let dir = Vec2.fromAngle(angle)
            let organic = 0.84 + 0.20 * sin(Double(s) * 1.7 + hubPos.x * 0.01)
            let outerPos = bounds.clamped(hubPos + dir * (radius * organic), inset: 6)

            var prevNodeIdx = localHubIdx
            for r in 1...ringCount {
                let t = pow(Double(r) / Double(ringCount), 1.25)
                let pos = Vec2.lerp(hubPos, outerPos, t: t)
                let isOuter = (r == ringCount)
                let nodeIdx = nodes.count
                nodes.append(WebNode(
                    id: nodeIdx,
                    position: pos,
                    isPinned: isOuter,
                    isHub: false,
                    ringIndex: r,
                    spokeIndex: s,
                    mass: isOuter ? 1.0 : 0.85
                ))
                ringNodes[s].append(nodeIdx)

                let strandId = strands.count
                strands.append(WebStrand(
                    id: strandId,
                    a: prevNodeIdx,
                    b: nodeIdx,
                    restLength: nodes[prevNodeIdx].position.distance(to: pos),
                    kind: (s == 0 || s == spokeCount - 1) ? .anchor : .spoke,
                    catenarySag: 0,
                    isBuilt: false
                ))
                buildQueue.append(strandId)
                prevNodeIdx = nodeIdx
            }
        }

        for r in 0..<ringCount {
            let isOutermost = (r == ringCount - 1)
            for s in 0..<(spokeCount - 1) {
                let a = ringNodes[s][r]
                let b = ringNodes[s + 1][r]
                let strandId = strands.count
                strands.append(WebStrand(
                    id: strandId,
                    a: a,
                    b: b,
                    restLength: nodes[a].position.distance(to: nodes[b].position),
                    kind: isOutermost ? .anchor : .spiral,
                    catenarySag: isOutermost ? catenarySag * 0.5 : catenarySag,
                    isBuilt: false
                ))
                buildQueue.append(strandId)
            }
        }

        return localHubIdx
    }

    public mutating func clearAllStrands() {
        for i in strands.indices {
            if strands[i].kind != .anchor {
                strands[i].isBuilt = false
                strands[i].isTorn = false
                strands[i].vibrationAmp = 0
                strands[i].vibrationVel = 0
            }
        }
        danglingThreads.removeAll()
        cachedCocoons.removeAll()
    }

    public mutating func addCachedCocoon(near pos: Vec2) {
        if cachedCocoons.count >= 4 {
            cachedCocoons.removeFirst()
        }
        let offset = Vec2(
            x: cos(Double(cachedCocoons.count) * 2.1) * 14.0,
            y: sin(Double(cachedCocoons.count) * 2.1) * 14.0
        )
        cachedCocoons.append(CachedCocoon(
            position: Vec2.lerp(retreatPosition, pos, t: 0.25) + offset,
            radius: 4.5,
            life: 180.0
        ))
    }

    public mutating func shakeWebDefense(intensity: Double = 3.2) {
        for i in strands.indices where strands[i].isActive {
            let sign = (i % 2 == 0) ? 1.0 : -1.0
            strands[i].vibrationVel += intensity * sign
            strands[i].glow = max(strands[i].glow, 0.45)
        }
    }

    public var hubPosition: Vec2 {
        guard hubNodeIndex < nodes.count else { return .zero }
        return nodes[hubNodeIndex].position
    }

    public var builtStrandCount: Int {
        strands.reduce(0) { $0 + ($1.isActive ? 1 : 0) }
    }

    public var tornStrandCount: Int {
        strands.reduce(0) { $0 + ($1.isTorn ? 1 : 0) }
    }

    public func nextStrandToBuild() -> Int? {
        for id in buildQueue {
            if !strands[id].isBuilt && !strands[id].isTorn {
                return id
            }
        }
        return nil
    }

    public func nextStrandToRepair() -> Int? {
        for id in buildQueue {
            if strands[id].isTorn {
                return id
            }
        }
        return nil
    }

    public mutating func markStrandBuilt(_ id: Int) {
        guard id >= 0 && id < strands.count else { return }
        strands[id].isBuilt = true
        strands[id].isTorn = false
        strands[id].glow = 0.55
    }

    public mutating func repairStrand(_ id: Int) {
        guard id >= 0 && id < strands.count else { return }
        strands[id].isTorn = false
        strands[id].isBuilt = true
        strands[id].glow = 0.8
    }

    public mutating func pluckNode(_ nodeIndex: Int, impulse: Vec2) {
        guard nodeIndex >= 0 && nodeIndex < nodes.count, !nodes[nodeIndex].isPinned else { return }
        let clamped = impulse.length > 2.2 ? impulse.normalized * 2.2 : impulse
        nodes[nodeIndex].prevPosition -= clamped
        for s in strands.indices where strands[s].isActive && (strands[s].a == nodeIndex || strands[s].b == nodeIndex) {
            strands[s].vibrationVel += clamped.length * 1.4
            strands[s].glow = max(strands[s].glow, 0.55)
        }
    }

    public mutating func applyWeight(at position: Vec2, radius: Double, forceY: Double, dt: Double) {
        let rSq = radius * radius
        for i in nodes.indices where !nodes[i].isPinned {
            let dSq = nodes[i].position.distanceSquared(to: position)
            if dSq < rSq {
                let falloff = 1.0 - sqrt(dSq) / radius
                nodes[i].position.y += forceY * 0.45 * falloff * dt * dt
            }
        }
    }

    public mutating func interactWithCursor(
        from prev: Vec2,
        to curr: Vec2,
        speed: Double,
        tearSpeedThreshold: Double = 1050.0
    ) -> [WebVibrationEvent] {
        var events: [WebVibrationEvent] = []
        let delta = curr - prev
        guard delta.lengthSquared > 0.25 else { return events }

        let pluckRadius = 10.0
        var strongestEvent: WebVibrationEvent?

        for i in strands.indices {
            guard strands[i].isActive else { continue }
            let aPos = nodes[strands[i].a].position
            let bPos = nodes[strands[i].b].position

            let crossed = Math2D.segmentsIntersect(prev, curr, aPos, bPos)
            let distInfo = Math2D.pointToSegmentDistance(point: curr, a: aPos, b: bPos)
            guard crossed || distInfo.distance < pluckRadius else { continue }

            if speed >= tearSpeedThreshold && strands[i].kind == .spiral && crossed {
                strands[i].isTorn = true
                strands[i].vibrationAmp = 0
                strands[i].vibrationVel = 0

                let snapImpulse = delta.normalized * min(2.2, speed * 0.0015)
                pluckNode(strands[i].a, impulse: snapImpulse)
                pluckNode(strands[i].b, impulse: snapImpulse)

                let mid = Vec2.lerp(aPos, bPos, t: 0.45)
                if danglingThreads.count < 20 {
                    danglingThreads.append(DanglingThread(
                        anchorNode: strands[i].a,
                        tip: mid,
                        prevTip: mid - snapImpulse * 0.3,
                        length: max(5, aPos.distance(to: mid) * 0.82),
                        life: 7.0
                    ))
                    danglingThreads.append(DanglingThread(
                        anchorNode: strands[i].b,
                        tip: mid,
                        prevTip: mid - snapImpulse * 0.3,
                        length: max(5, bPos.distance(to: mid) * 0.82),
                        life: 7.0
                    ))
                }

                events.append(WebVibrationEvent(
                    position: distInfo.closest,
                    intensity: 1.0,
                    nodeIndex: strands[i].a,
                    source: .tear
                ))
            } else {
                let clampedSpeed = Math2D.clamp(speed, min: 25, max: tearSpeedThreshold)
                let strength = (clampedSpeed / tearSpeedThreshold) * (crossed ? 4.2 : 2.2)
                let strandDir = (bPos - aPos).normalized
                let sideSign = delta.cross(strandDir) >= 0 ? 1.0 : -1.0

                strands[i].vibrationVel = Math2D.clamp(
                    strands[i].vibrationVel + strength * sideSign,
                    min: -5.5,
                    max: 5.5
                )
                strands[i].glow = max(strands[i].glow, min(0.95, strength * 0.28))

                let micro = delta.normalized * min(0.75, strength * 0.16)
                if !nodes[strands[i].a].isPinned {
                    nodes[strands[i].a].prevPosition -= micro * 0.5
                }
                if !nodes[strands[i].b].isPinned {
                    nodes[strands[i].b].prevPosition -= micro * 0.5
                }

                let intensity = Math2D.clamp(strength / 4.2, min: 0.14, max: 0.92)
                let ev = WebVibrationEvent(
                    position: distInfo.closest,
                    intensity: intensity,
                    nodeIndex: distInfo.t < 0.5 ? strands[i].a : strands[i].b,
                    source: .cursor
                )
                if strongestEvent == nil || ev.intensity > strongestEvent!.intensity {
                    strongestEvent = ev
                }
            }
        }

        if let strongest = strongestEvent {
            events.append(strongest)
        }
        return events
    }

    public func findSnagNode(near position: Vec2, radius: Double = 15.0) -> Int? {
        var bestNode: Int?
        var bestDistSq = radius * radius
        for strand in strands where strand.isActive && (strand.kind == .spiral || strand.kind == .bridge) {
            let aPos = nodes[strand.a].position
            let bPos = nodes[strand.b].position
            let info = Math2D.pointToSegmentDistance(point: position, a: aPos, b: bPos)
            let dSq = info.distance * info.distance
            if dSq < bestDistSq {
                bestDistSq = dSq
                bestNode = info.t < 0.5 ? strand.a : strand.b
            }
        }
        return bestNode
    }

    public func controlPoint(for strand: WebStrand) -> Vec2 {
        let a = nodes[strand.a].position
        let b = nodes[strand.b].position
        let mid = Vec2.lerp(a, b, t: 0.5)
        let dir = (b - a).normalized
        let normal = dir.perpendicular()

        var ctrl = mid + normal * (strand.vibrationAmp * 2.1)
        if strand.kind == .bridge {
            // Gentle downward catenary sag for top-edge bridge lines
            let span = a.distance(to: b)
            let wind = sin(ambientWindTime * 1.4 + Double(strand.id)) * 1.6
            ctrl.y -= min(18.0, span * strand.catenarySag)
            ctrl.x += wind
        } else if strand.catenarySag > 0 {
            // Pull spiral midpoint inward toward its nearest cluster hub (primary, mid-span hanging, or opposite corner)
            var targetHub = hubPosition
            var bestDistSq = mid.distanceSquared(to: targetHub)
            for candidate in clusterHubPositions {
                let dSq = mid.distanceSquared(to: candidate)
                if dSq < bestDistSq {
                    bestDistSq = dSq
                    targetHub = candidate
                }
            }
            ctrl += (targetHub - mid) * strand.catenarySag
        }
        return ctrl
    }

    public mutating func step(dt: Double) {
        let clampedDt = Math2D.clamp(dt, min: 1.0 / 240.0, max: 1.0 / 30.0)
        ambientWindTime += clampedDt
        let damping = 0.90
        let restoreStiffness = 0.14

        for i in nodes.indices {
            if nodes[i].isPinned {
                nodes[i].prevPosition = nodes[i].position
                continue
            }
            let current = nodes[i].position
            let velocity = (current - nodes[i].prevPosition) * damping
            nodes[i].prevPosition = current
            let restore = (nodes[i].restPosition - current) * restoreStiffness
            nodes[i].position = current + velocity + restore
        }

        for _ in 0..<3 {
            for s in strands.indices where strands[s].isActive {
                let idxA = strands[s].a
                let idxB = strands[s].b
                let posA = nodes[idxA].position
                let posB = nodes[idxB].position
                let delta = posB - posA
                let dist = delta.length
                guard dist > 1e-6 else { continue }
                let diff = (dist - strands[s].restLength) / dist
                let correction = delta * (diff * 0.42)
                if !nodes[idxA].isPinned && !nodes[idxB].isPinned {
                    nodes[idxA].position += correction
                    nodes[idxB].position -= correction
                } else if !nodes[idxA].isPinned {
                    nodes[idxA].position += correction * 2.0
                } else if !nodes[idxB].isPinned {
                    nodes[idxB].position -= correction * 2.0
                }
            }
        }

        var energy = 0.0
        for s in strands.indices {
            if abs(strands[s].vibrationAmp) > 0.001 || abs(strands[s].vibrationVel) > 0.001 {
                let springK = 280.0
                let damp = 7.5
                let accel = -springK * strands[s].vibrationAmp - damp * strands[s].vibrationVel
                strands[s].vibrationVel += accel * clampedDt
                strands[s].vibrationAmp += strands[s].vibrationVel * clampedDt
                energy += abs(strands[s].vibrationAmp) + abs(strands[s].vibrationVel) * 0.1
            } else {
                strands[s].vibrationAmp = 0
                strands[s].vibrationVel = 0
            }
            strands[s].glow = max(0, strands[s].glow - clampedDt * 1.6)
        }

        for node in nodes where !node.isPinned {
            energy += node.velocity.lengthSquared
        }
        kineticEnergy = energy

        for i in (0..<danglingThreads.count).reversed() {
            danglingThreads[i].life -= clampedDt
            if danglingThreads[i].life <= 0 {
                danglingThreads.remove(at: i)
                continue
            }
            let anchorPos = nodes[danglingThreads[i].anchorNode].position
            let curr = danglingThreads[i].tip
            let vel = (curr - danglingThreads[i].prevTip) * 0.94
            danglingThreads[i].prevTip = curr
            var next = curr + vel + Vec2(x: 0, y: -220.0 * clampedDt * clampedDt)
            let diff = next - anchorPos
            let dist = diff.length
            if dist > danglingThreads[i].length && dist > 1e-6 {
                next = anchorPos + diff * (danglingThreads[i].length / dist)
            }
            danglingThreads[i].tip = next
        }

        for i in (0..<cachedCocoons.count).reversed() {
            cachedCocoons[i].life -= clampedDt
            if cachedCocoons[i].life <= 0 {
                cachedCocoons.remove(at: i)
            }
        }
    }
}
