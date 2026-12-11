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
    public private(set) var patrolWaypoints: [Vec2] = []
    public private(set) var retreatPosition: Vec2 = .zero
    public private(set) var cornerAnchor: Vec2 = .zero
    public private(set) var webRadius: Double = 210
    public private(set) var kineticEnergy: Double = 0
    public private(set) var buildQueue: [Int] = []
    public private(set) var hasStabilimentum: Bool = false
    public private(set) var cachedCocoons: [CachedCocoon] = []
    public private(set) var isUniformCanopy: Bool = false
    private var sagDirectionY: Double = -1.0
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
        prebuildFraction: Double = 0.25
    ) {
        nodes.removeAll()
        strands.removeAll()
        buildQueue.removeAll()
        danglingThreads.removeAll()
        cachedCocoons.removeAll()
        patrolWaypoints.removeAll()
        kineticEnergy = 0

        let profile = species.profile
        hasStabilimentum = profile.hasStabilimentum && territorySpan == .corner
        sagDirectionY = corner.isTop ? -1.0 : 1.0

        let cornerPt = corner.cornerPoint(in: bounds)
        self.cornerAnchor = cornerPt

        if territorySpan == .corner {
            isUniformCanopy = false
            buildCornerOrbWeb(in: bounds, corner: corner, profile: profile, sizeScale: sizeScale)
        } else {
            isUniformCanopy = true
            buildUniformCanopyWeb(in: bounds, corner: corner, profile: profile, sizeScale: sizeScale)
        }

        setBuiltFraction(prebuildFraction)
    }

    /// Instantly sets how much of the web is built (0.0 = bare anchor, 0.25, 0.5, 1.0 = complete)
    /// so the user can either watch the spider weave slowly or populate the web on demand.
    public mutating func setBuiltFraction(_ fraction: Double) {
        let clamped = Math2D.clamp(fraction, min: 0, max: 1)
        let targetCount = Int(round(Double(buildQueue.count) * clamped))
        for (i, strandId) in buildQueue.enumerated() {
            strands[strandId].isBuilt = (i < targetCount)
            strands[strandId].isTorn = false
            strands[strandId].vibrationAmp = 0
            strands[strandId].vibrationVel = 0
            if i < targetCount {
                strands[strandId].glow = 0.25
            }
        }
        danglingThreads.removeAll()
    }

    public var builtFraction: Double {
        guard !buildQueue.isEmpty else { return 1.0 }
        let count = buildQueue.reduce(0) { $0 + (strands[$1].isActive ? 1 : 0) }
        return Double(count) / Double(buildQueue.count)
    }

    // MARK: - 1. Corner Orb Web (Compact Corner Mode)

    private mutating func buildCornerOrbWeb(
        in bounds: Rect2,
        corner: HomeCorner,
        profile: SpeciesProfile,
        sizeScale: Double
    ) {
        let maxAllowed = min(bounds.width, bounds.height) * 0.86
        let radius = Math2D.clamp(profile.webRadius * (0.78 + 0.22 * sizeScale), min: 85, max: maxAllowed)
        self.webRadius = radius

        let cornerPt = corner.cornerPoint(in: bounds)
        let inward = corner.inwardDiagonal
        let hubOffset = radius * (profile.prefersHammock ? 0.24 : 0.28)
        let hubPos = bounds.clamped(cornerPt + inward * hubOffset, inset: 12)
        self.retreatPosition = bounds.clamped(cornerPt + inward * 14, inset: 6)

        hubNodeIndex = nodes.count
        nodes.append(WebNode(id: hubNodeIndex, position: hubPos, isPinned: false, isHub: true, ringIndex: 0, spokeIndex: -1, mass: 1.5))
        patrolWaypoints.append(hubPos)

        // Two clean wall anchors straight to the two corner edges (no diagonal kite-string)
        let wallDirH = Vec2(x: corner.isLeft ? -1 : 1, y: 0)
        let wallDirV = Vec2(x: 0, y: corner.isTop ? 1 : -1)
        for wallDir in [wallDirH, wallDirV] {
            let wallDist = abs(wallDir.x) > 0.5 ? abs(cornerPt.x - hubPos.x) : abs(cornerPt.y - hubPos.y)
            let wallAnchorPos = bounds.clamped(hubPos + wallDir * max(12, wallDist), inset: 1)
            let anchorIdx = nodes.count
            nodes.append(WebNode(id: anchorIdx, position: wallAnchorPos, isPinned: true, isHub: false, ringIndex: 0, spokeIndex: -1, mass: 1.0))
            strands.append(WebStrand(
                id: strands.count, a: hubNodeIndex, b: anchorIdx,
                restLength: hubPos.distance(to: wallAnchorPos),
                kind: .anchor, catenarySag: 0, isBuilt: true
            ))
        }

        let spokeCount = max(5, profile.spokeCount)
        let ringCount = max(3, profile.ringCount)
        let sweep = corner.sweepAngles
        var ringNodes: [[Int]] = Array(repeating: [], count: spokeCount)

        for s in 0..<spokeCount {
            let frac = Double(s) / Double(spokeCount - 1)
            let angleJitter = (s == 0 || s == spokeCount - 1) ? 0.0 : sin(Double(s) * 2.67 + 0.9) * 0.04
            let angle = Math2D.lerp(sweep.start, sweep.end, t: frac) + angleJitter
            let dir = Vec2.fromAngle(angle)

            let outerPos: Vec2
            if s == 0 || s == spokeCount - 1 {
                outerPos = bounds.clamped(cornerPt + dir * radius, inset: 2)
            } else {
                let organic = 0.88 + 0.14 * sin(Double(s) * 1.93 + 0.4)
                outerPos = bounds.clamped(hubPos + dir * (radius * 0.72 * organic), inset: 4)
            }

            var prevNodeIdx = hubNodeIndex
            for r in 1...ringCount {
                let t = pow(Double(r) / Double(ringCount), 1.25)
                var pos = Vec2.lerp(hubPos, outerPos, t: t)
                let isOuter = (r == ringCount)
                if !isOuter {
                    pos += dir.perpendicular() * (sin(Double(s * 11 + r * 7)) * 1.5)
                }
                let nodeIdx = nodes.count
                nodes.append(WebNode(id: nodeIdx, position: pos, isPinned: isOuter, isHub: false, ringIndex: r, spokeIndex: s, mass: isOuter ? 1.0 : 0.9))
                ringNodes[s].append(nodeIdx)

                let strandId = strands.count
                strands.append(WebStrand(
                    id: strandId, a: prevNodeIdx, b: nodeIdx,
                    restLength: nodes[prevNodeIdx].position.distance(to: pos),
                    kind: (s == 0 || s == spokeCount - 1) ? .anchor : .spoke,
                    catenarySag: 0, isBuilt: false
                ))
                buildQueue.append(strandId)
                prevNodeIdx = nodeIdx
            }
        }

        for r in 0..<ringCount {
            let isOutermost = (r == ringCount - 1)
            let forward = (r % 2 == 0)
            let spokePairs: [Int] = forward ? Array(0..<(spokeCount - 1)) : Array((0..<(spokeCount - 1)).reversed())
            for s in spokePairs {
                let a = ringNodes[s][r]
                let b = ringNodes[s + 1][r]
                let strandId = strands.count
                let sag = isOutermost ? profile.catenarySag * 0.45 : profile.catenarySag * (0.85 + 0.3 * sin(Double(r * 3 + s)))
                strands.append(WebStrand(
                    id: strandId, a: a, b: b,
                    restLength: nodes[a].position.distance(to: nodes[b].position),
                    kind: isOutermost ? .anchor : .spiral,
                    catenarySag: sag, isBuilt: false
                ))
                buildQueue.append(strandId)
            }
        }
    }

    // MARK: - 2. Uniform Continuous Canopy Web (Half Top / Full Top / All Displays)

    /// Builds ONE seamless, uniform, scalloped silk canopy spanning the entire given width — zero big awkward gaps!
    private mutating func buildUniformCanopyWeb(
        in bounds: Rect2,
        corner: HomeCorner,
        profile: SpeciesProfile,
        sizeScale: Double
    ) {
        let edgeY = corner.isTop ? (bounds.maxY - 2.0) : (bounds.minY + 2.0)
        let sagDir: Double = corner.isTop ? -1.0 : 1.0
        let width = bounds.width
        let baseDepth = Math2D.clamp(
            (profile.prefersHammock ? 92.0 : 152.0) * (0.82 + 0.18 * sizeScale),
            min: 78,
            max: bounds.height * 0.62
        )
        self.webRadius = baseDepth

        // Uniform column spacing (~75–95pt) across the whole width so there are never empty gaps
        let colCount = max(6, min(26, Int(round(width / 82.0)) + 1))
        let rowCount = profile.prefersHammock ? 4 : 6

        var grid: [[Int]] = Array(repeating: [], count: colCount)

        for c in 0..<colCount {
            let frac = Double(c) / Double(colCount - 1)
            let x = Math2D.lerp(bounds.minX + 4, bounds.maxX - 4, t: frac)

            // Gentle, uniform natural undulation — slightly deeper near the edges/corners, seamless across the middle
            let cornerBoost = (1.0 - sin(frac * .pi)) * 0.28
            let gentleWave = 0.08 * sin(Double(c) * 1.45 + 0.3)
            let colDepth = baseDepth * (0.84 + cornerBoost + gentleWave)

            for r in 0...rowCount {
                let t = pow(Double(r) / Double(rowCount), 1.18)
                let jitterX = (r == 0 || c == 0 || c == colCount - 1) ? 0.0 : sin(Double(c * 7 + r * 13)) * 3.5
                let pos = Vec2(
                    x: Math2D.clamp(x + jitterX, min: bounds.minX + 2, max: bounds.maxX - 2),
                    y: edgeY + sagDir * (colDepth * t)
                )
                let isPinned = (r == 0) || (r == rowCount && (c == 0 || c == colCount - 1))
                let nodeIdx = nodes.count
                nodes.append(WebNode(
                    id: nodeIdx,
                    position: pos,
                    isPinned: isPinned,
                    isHub: false,
                    ringIndex: r,
                    spokeIndex: c,
                    mass: isPinned ? 1.0 : 0.85
                ))
                grid[c].append(nodeIdx)

                // Vertical/radial support rib from top edge downward
                if r > 0 {
                    let prevIdx = grid[c][r - 1]
                    let strandId = strands.count
                    strands.append(WebStrand(
                        id: strandId,
                        a: prevIdx,
                        b: nodeIdx,
                        restLength: nodes[prevIdx].position.distance(to: pos),
                        kind: (c == 0 || c == colCount - 1) ? .anchor : .spoke,
                        catenarySag: 0,
                        isBuilt: false
                    ))
                    buildQueue.append(strandId)
                }
            }

            // Waypoints distributed smoothly across the entire canopy so the spider roams/jumps everywhere!
            if c % 2 == 1 {
                let midRow = max(1, rowCount / 2)
                patrolWaypoints.append(nodes[grid[c][midRow]].position)
            }
        }

        // Order horizontal scalloped capture rows starting from the home corner side outward so
        // the spider expands its canopy organically across the screen!
        let colOrder: [Int] = corner.isLeft
            ? Array(0..<(colCount - 1))
            : Array((0..<(colCount - 1)).reversed())

        // Reorder buildQueue so the spider weaves column-by-column outward from its home corner
        buildQueue.removeAll()

        for (stepIdx, c) in colOrder.enumerated() {
            // Add the vertical rib strands of this column
            for r in 0..<rowCount {
                let a = grid[c][r]
                let b = grid[c][r + 1]
                if let idx = strands.firstIndex(where: { $0.a == a && $0.b == b }) {
                    buildQueue.append(idx)
                }
            }
            // Add horizontal scalloped silk strands connecting this column to the next
            let rows = (stepIdx % 2 == 0) ? Array(1...rowCount) : Array((1...rowCount).reversed())
            for r in rows {
                let a = grid[c][r]
                let b = grid[c + 1][r]
                let isBottomEdge = (r == rowCount)
                let strandId = strands.count
                strands.append(WebStrand(
                    id: strandId,
                    a: a,
                    b: b,
                    restLength: nodes[a].position.distance(to: nodes[b].position),
                    kind: isBottomEdge ? .anchor : .spiral,
                    catenarySag: isBottomEdge ? 0.18 : 0.11,
                    isBuilt: false
                ))
                buildQueue.append(strandId)
            }
        }

        // Set hub & retreat inside the home corner side of the canopy
        let homeCol = corner.isLeft ? min(1, colCount - 1) : max(0, colCount - 2)
        let homeRow = max(1, rowCount / 2)
        hubNodeIndex = grid[homeCol][homeRow]
        let retreatCol = corner.isLeft ? 0 : (colCount - 1)
        retreatPosition = nodes[grid[retreatCol][1]].position
    }

    public mutating func clearAllStrands() {
        setBuiltFraction(0.0)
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
        for strand in strands where strand.isActive && strand.kind == .spiral {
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
        if strand.catenarySag > 0 {
            if isUniformCanopy {
                // Scalloped arch curving cleanly upward toward the top edge (or downward if bottom-anchored)
                let span = a.distance(to: b)
                let wind = sin(ambientWindTime * 1.1 + Double(strand.id) * 0.7) * 0.9
                ctrl.y -= sagDirectionY * min(16.0, span * strand.catenarySag)
                ctrl.x += wind
            } else {
                ctrl += (hubPosition - mid) * strand.catenarySag
            }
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
