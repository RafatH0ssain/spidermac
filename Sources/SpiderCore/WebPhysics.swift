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
    public var position: Vec2
    public let radius: Double
    public var life: Double
}

public struct ShedMolt: Equatable, Sendable {
    public var position: Vec2
    public let heading: Double
    public var life: Double
    public let maxLife: Double
}

/// Delicate silk tether anchoring the web to the top edge of an active macOS window (stretches and snaps if the window moves).
public struct WindowTether: Equatable, Sendable {
    public let webNodeIndex: Int
    public var windowPoint: Vec2
    public let restLength: Double
    public var tension: Double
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
    public private(set) var shedMolts: [ShedMolt] = []
    public private(set) var windowTethers: [WindowTether] = []
    public private(set) var isUniformCanopy: Bool = false
    /// Overlay-local MacBook camera housing notch rectangle (nil on external / non-notch displays).
    public private(set) var notchRect: Rect2? = nil
    private var sagDirectionY: Double = -1.0
    private var ambientWindTime: Double = 0
    private var needsPhysicsWake: Bool = true
    private var rngState: UInt64 = 0xA5A5_1234_9876_5432

    private mutating func randUnit() -> Double {
        var x = rngState
        if x == 0 { x = 0x9E37_79B9_7F4A_7C15 }
        x ^= x >> 12
        x ^= x << 25
        x ^= x >> 27
        rngState = x
        let v = x &* 2685821657736338717
        return Double(v >> 11) / Double(1 << 53)
    }

    private mutating func randRange(_ lo: Double, _ hi: Double) -> Double {
        lo + randUnit() * (hi - lo)
    }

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
        prebuildFraction: Double = 0.25,
        notchRect: Rect2? = nil
    ) {
        nodes.removeAll()
        strands.removeAll()
        buildQueue.removeAll()
        danglingThreads.removeAll()
        cachedCocoons.removeAll()
        shedMolts.removeAll()
        windowTethers.removeAll()
        patrolWaypoints.removeAll()
        self.notchRect = notchRect
        kineticEnergy = 0
        needsPhysicsWake = true

        let profile = species.profile
        // Fresh random seed on every build so each web is different.
        rngState = UInt64.random(in: 1...UInt64.max)
        hasStabilimentum = profile.hasStabilimentum && territorySpan == .corner
        sagDirectionY = corner.isTop ? -1.0 : 1.0

        let cornerPt = corner.cornerPoint(in: bounds)
        self.cornerAnchor = cornerPt

        if territorySpan == .corner {
            isUniformCanopy = false
            buildCornerOrbWeb(in: bounds, corner: corner, profile: profile, sizeScale: sizeScale)
        } else {
            isUniformCanopy = true
            buildUniformCanopyWeb(in: bounds, corner: corner, profile: profile, sizeScale: sizeScale, notchRect: notchRect)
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
        let maxAllowed = min(bounds.width, bounds.height) * 0.72
        let radius = Math2D.clamp(profile.webRadius * (0.76 + 0.22 * sizeScale) * randRange(0.88, 1.12), min: 80, max: maxAllowed)
        self.webRadius = radius

        let cornerPt = corner.cornerPoint(in: bounds)
        let inward = corner.inwardDiagonal
        let hubOffset = radius * (profile.prefersHammock ? randRange(0.22, 0.30) : randRange(0.25, 0.34))
        let hubJitter = Vec2(x: randRange(-10, 10), y: randRange(-10, 10))
        let hubPos = bounds.clamped(cornerPt + inward * hubOffset + hubJitter, inset: 46)
        self.retreatPosition = bounds.clamped(cornerPt + inward * 24, inset: 22)

        hubNodeIndex = nodes.count
        nodes.append(WebNode(id: hubNodeIndex, position: hubPos, isPinned: false, isHub: true, ringIndex: 0, spokeIndex: -1, mass: 1.5))
        patrolWaypoints.append(hubPos)

        // Two wall anchors straight to the two corner edges (no diagonal kite-string).
        let wallDirH = Vec2(x: corner.isLeft ? -1 : 1, y: 0)
        let wallDirV = Vec2(x: 0, y: corner.isTop ? 1 : -1)
        for wallDir in [wallDirH, wallDirV] {
            let wallDist = abs(wallDir.x) > 0.5 ? abs(cornerPt.x - hubPos.x) : abs(cornerPt.y - hubPos.y)
            let wallAnchorPos = bounds.clamped(hubPos + wallDir * max(12, wallDist), inset: 2)
            let anchorIdx = nodes.count
            nodes.append(WebNode(id: anchorIdx, position: wallAnchorPos, isPinned: true, isHub: false, ringIndex: 0, spokeIndex: -1, mass: 1.0))
            strands.append(WebStrand(
                id: strands.count, a: hubNodeIndex, b: anchorIdx,
                restLength: hubPos.distance(to: wallAnchorPos),
                kind: .anchor, catenarySag: 0, isBuilt: true
            ))
        }

        let spokeCount = max(5, profile.spokeCount + (randUnit() < 0.30 ? -1 : (randUnit() > 0.55 ? 2 : 0)))
        let ringCount = max(4, profile.ringCount + (randUnit() < 0.30 ? -1 : (randUnit() > 0.65 ? 1 : 0)))
        let radialCurveExp = randRange(1.06, 1.38)
        let sweep = corner.sweepAngles
        var ringNodes: [[Int]] = Array(repeating: [], count: spokeCount)
        var ringStrandIds: [[Int]] = Array(repeating: [], count: ringCount)
        var spokeStrandIds: [Int] = []

        for s in 0..<spokeCount {
            let frac = Double(s) / Double(spokeCount - 1)
            let angleJitter = (s == 0 || s == spokeCount - 1) ? 0.0 : randRange(-0.11, 0.11)
            let angle = Math2D.lerp(sweep.start, sweep.end, t: frac) + angleJitter
            let dir = Vec2.fromAngle(angle)

            let outerPos: Vec2
            if s == 0 || s == spokeCount - 1 {
                outerPos = bounds.clamped(cornerPt + dir * (radius * randRange(0.86, 1.12)), inset: 4)
            } else {
                let organic = randRange(0.70, 1.12)
                outerPos = bounds.clamped(hubPos + dir * (radius * 0.74 * organic), inset: 42)
            }

            var prevNodeIdx = hubNodeIndex
            for r in 1...ringCount {
                let t = pow(Double(r) / Double(ringCount), radialCurveExp * randRange(0.95, 1.06))
                var pos = Vec2.lerp(hubPos, outerPos, t: t)
                let isOuter = (r == ringCount)
                if !isOuter {
                    pos += dir.perpendicular() * randRange(-4.2, 4.2)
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
                spokeStrandIds.append(strandId)
                prevNodeIdx = nodeIdx
            }
        }

        for r in 0..<ringCount {
            let isOutermost = (r == ringCount - 1)
            let forward = (r % 2 == 0)
            let spokePairs: [Int] = forward ? Array(0..<(spokeCount - 1)) : Array((0..<(spokeCount - 1)).reversed())
            for s in spokePairs {
                // Occasional organic gap on interior spirals gives handmade realism
                if !isOutermost && r > 1 && randUnit() < 0.07 { continue }
                let a = ringNodes[s][r]
                let b = ringNodes[s + 1][r]
                let strandId = strands.count
                let sag = isOutermost ? profile.catenarySag * randRange(0.55, 0.95) : profile.catenarySag * randRange(0.75, 1.55)
                strands.append(WebStrand(
                    id: strandId, a: a, b: b,
                    restLength: nodes[a].position.distance(to: nodes[b].position),
                    kind: isOutermost ? .anchor : .spiral,
                    catenarySag: sag, isBuilt: false
                ))
                ringStrandIds[r].append(strandId)
            }
        }

        buildQueue.append(contentsOf: spokeStrandIds)
        for r in stride(from: ringCount - 1, through: 0, by: -1) {
            buildQueue.append(contentsOf: ringStrandIds[r])
        }

        // Secondary tension guy-wires anchoring outer web sectors to the monitor bezel + delicate diagonal cross-ties
        if spokeCount >= 5 && ringCount >= 3 {
            let edgeY = corner.isTop ? bounds.maxY : bounds.minY
            let edgeX = corner.isLeft ? bounds.minX : bounds.maxX
            let outerMidS = spokeCount / 2
            let outerNode = ringNodes[outerMidS][ringCount - 1]
            let topGuyPos = Vec2(x: Math2D.clamp(nodes[outerNode].position.x + randRange(-26, 26), min: bounds.minX + 6, max: bounds.maxX - 6), y: edgeY)
            let sideGuyPos = Vec2(x: edgeX, y: Math2D.clamp(nodes[outerNode].position.y + randRange(-26, 26), min: bounds.minY + 6, max: bounds.maxY - 6))
            for guyPos in [topGuyPos, sideGuyPos] {
                let guyIdx = nodes.count
                nodes.append(WebNode(id: guyIdx, position: guyPos, isPinned: true, isHub: false, ringIndex: ringCount, spokeIndex: -1, mass: 1.0))
                let sid = strands.count
                strands.append(WebStrand(
                    id: sid, a: outerNode, b: guyIdx,
                    restLength: nodes[outerNode].position.distance(to: guyPos),
                    kind: .bridge, catenarySag: randRange(0.08, 0.16), isBuilt: false
                ))
                buildQueue.append(sid)
            }

            // 1–2 delicate diagonal silk cross-ties inside mid-rings for organic complexity
            let tieCount = randUnit() < 0.5 ? 1 : 2
            for _ in 0..<tieCount {
                let sA = Int(randUnit() * Double(spokeCount - 1))
                let rA = max(1, Int(randUnit() * Double(ringCount - 2)))
                let nodeA = ringNodes[sA][rA]
                let nodeB = ringNodes[sA + 1][min(ringCount - 1, rA + 1)]
                let sid = strands.count
                strands.append(WebStrand(
                    id: sid, a: nodeA, b: nodeB,
                    restLength: nodes[nodeA].position.distance(to: nodes[nodeB].position),
                    kind: .bridge, catenarySag: randRange(0.10, 0.22), isBuilt: false
                ))
                buildQueue.append(sid)
            }
        }
    }

    // MARK: - 2. Uniform Continuous Canopy Web (Half Top / Full Top / All Displays + MacBook Notch-Aware)

    /// Builds a continuous ceiling-draped cobweb canopy across the full width using
    /// angled radial fans, flowing scalloped arches, inter-arch silk bridges, and MacBook notch cradling.
    private mutating func buildUniformCanopyWeb(
        in bounds: Rect2,
        corner: HomeCorner,
        profile: SpeciesProfile,
        sizeScale: Double,
        notchRect: Rect2?
    ) {
        let edgeY = corner.isTop ? bounds.maxY : bounds.minY
        let sagDir: Double = corner.isTop ? -1.0 : 1.0
        let baseDepth = Math2D.clamp(
            (profile.prefersHammock ? 98.0 : 162.0) * (0.82 + 0.18 * sizeScale),
            min: 76,
            max: bounds.height - 58
        )
        self.webRadius = baseDepth

        // Determine if a MacBook display notch sits along the top edge.
        let activeNotch: Rect2? = {
            guard corner.isTop, let n = notchRect, n.width > 20 else { return nil }
            let clampedMinX = max(bounds.minX + 36, n.minX)
            let clampedMaxX = min(bounds.maxX - 36, n.maxX)
            guard clampedMaxX - clampedMinX > 24 else { return nil }
            return Rect2(x: clampedMinX, y: n.y, width: clampedMaxX - clampedMinX, height: n.height)
        }()

        // Build arch specs: (leftX, rightX, isNotchCradle)
        struct ArchSpec {
            let leftX: Double
            let rightX: Double
            let isNotchCradle: Bool
        }
        var archSpecs: [ArchSpec] = []

        func appendRandomArches(from x0: Double, to x1: Double) {
            let spanW = x1 - x0
            guard spanW > 28 else { return }
            let count = max(1, min(6, Int(round(spanW / randRange(135, 195)))))
            var weights: [Double] = []
            for _ in 0..<count { weights.append(randRange(0.62, 1.48)) }
            let totalW = weights.reduce(0, +)
            var acc = 0.0
            var prevX = x0
            for (i, w) in weights.enumerated() {
                acc += w
                let nextX = (i == count - 1) ? x1 : Math2D.lerp(x0, x1, t: acc / totalW)
                archSpecs.append(ArchSpec(leftX: prevX, rightX: nextX, isNotchCradle: false))
                prevX = nextX
            }
        }

        if let notch = activeNotch {
            appendRandomArches(from: bounds.minX + 6, to: notch.minX)
            archSpecs.append(ArchSpec(leftX: notch.minX, rightX: notch.maxX, isNotchCradle: true))
            appendRandomArches(from: notch.maxX, to: bounds.maxX - 6)
        } else {
            appendRandomArches(from: bounds.minX + 6, to: bounds.maxX - 6)
        }

        let archCount = archSpecs.count
        let ringCount = profile.prefersHammock ? 4 : (randUnit() < 0.45 ? 5 : 6)
        var prevRightEdgeNodes: [Int] = []
        var prevRightAnchorIdx: Int? = nil
        var prevArchGrid: [[Int]] = []
        var allArchColumnOrder: [[Int]] = []

        for a in 0..<archCount {
            let spec = archSpecs[a]
            let leftX = spec.leftX
            let rightX = spec.rightX
            let midX = (leftX + rightX) * 0.5
            let archWidth = rightX - leftX
            let spokesPerArch = spec.isNotchCradle
                ? 5
                : (randUnit() < 0.30 ? 4 : (randUnit() < 0.72 ? 5 : 6))

            // If this arch cradles a MacBook notch, anchor flush to the notch's bottom bezel so nothing hides behind hardware.
            let notchBottomY: Double
            if spec.isNotchCradle, let notch = activeNotch {
                notchBottomY = min(edgeY, max(bounds.minY + 90, notch.minY))
            } else {
                notchBottomY = edgeY
            }
            let localEdgeY = spec.isNotchCradle ? notchBottomY : edgeY

            let archDepth: Double
            if spec.isNotchCradle {
                // Scalloped hammock cradling under the MacBook notch.
                archDepth = min(bounds.height - 54, baseDepth * randRange(0.72, 0.96))
            } else {
                // Give each scallop its own drop, with occasional shallow arches to break up the rhythm.
                let shallowArchFactor = randUnit() < 0.25 ? randRange(0.52, 0.72) : 1.0
                archDepth = min(bounds.height - 54, baseDepth * randRange(0.70, 1.30) * shallowArchFactor)
            }

            // Pin apex flush against the top edge (or bottom of the MacBook notch), leaving no gap.
            let apexPos = Vec2(
                x: Math2D.clamp(midX + randRange(-archWidth * 0.20, archWidth * 0.20), min: leftX + 10, max: rightX - 10),
                y: localEdgeY
            )
            let apexIdx = nodes.count
            nodes.append(WebNode(id: apexIdx, position: apexPos, isPinned: true, isHub: false, ringIndex: 0, spokeIndex: a, mass: 1.0))

            var archStrands: [Int] = []

            let leftAnchorIdx: Int
            if spec.isNotchCradle && notchBottomY < edgeY - 2.0 {
                // Pin to the MacBook notch's bottom-left corner and tie a vertical guy-line up along the notch side.
                leftAnchorIdx = nodes.count
                nodes.append(WebNode(id: leftAnchorIdx, position: Vec2(x: leftX, y: notchBottomY), isPinned: true, isHub: false, ringIndex: 0, spokeIndex: a, mass: 1.0))
                if let topSide = prevRightAnchorIdx {
                    let guyId = strands.count
                    strands.append(WebStrand(
                        id: guyId, a: topSide, b: leftAnchorIdx,
                        restLength: nodes[topSide].position.distance(to: nodes[leftAnchorIdx].position),
                        kind: .anchor, catenarySag: 0.04, isBuilt: false
                    ))
                    archStrands.append(guyId)
                }
            } else if let shared = prevRightAnchorIdx {
                leftAnchorIdx = shared
            } else {
                leftAnchorIdx = nodes.count
                nodes.append(WebNode(id: leftAnchorIdx, position: Vec2(x: leftX, y: localEdgeY), isPinned: true, isHub: false, ringIndex: 0, spokeIndex: a, mass: 1.0))
            }

            let rightAnchorIdx: Int
            if spec.isNotchCradle && notchBottomY < edgeY - 2.0 {
                // Pin to the notch bottom-right corner and add a top-right side anchor so the next arch starts at the top bar.
                rightAnchorIdx = nodes.count
                nodes.append(WebNode(id: rightAnchorIdx, position: Vec2(x: rightX, y: notchBottomY), isPinned: true, isHub: false, ringIndex: 0, spokeIndex: a, mass: 1.0))
                let topRightNotchIdx = nodes.count
                nodes.append(WebNode(id: topRightNotchIdx, position: Vec2(x: rightX, y: edgeY), isPinned: true, isHub: false, ringIndex: 0, spokeIndex: a, mass: 1.0))
                let guyId = strands.count
                strands.append(WebStrand(
                    id: guyId, a: rightAnchorIdx, b: topRightNotchIdx,
                    restLength: nodes[rightAnchorIdx].position.distance(to: nodes[topRightNotchIdx].position),
                    kind: .anchor, catenarySag: 0.04, isBuilt: false
                ))
                archStrands.append(guyId)
                prevRightAnchorIdx = topRightNotchIdx
            } else {
                rightAnchorIdx = nodes.count
                nodes.append(WebNode(id: rightAnchorIdx, position: Vec2(x: rightX, y: localEdgeY), isPinned: true, isHub: false, ringIndex: 0, spokeIndex: a, mass: 1.0))
                prevRightAnchorIdx = rightAnchorIdx
            }

            var archGrid: [[Int]] = Array(repeating: [], count: spokesPerArch)
            let canReusePrevEdge = !prevRightEdgeNodes.isEmpty && !spec.isNotchCradle && !(a > 0 && archSpecs[a - 1].isNotchCradle)

            for s in 0..<spokesPerArch {
                let sFrac = Double(s) / Double(spokesPerArch - 1)
                let targetX = Math2D.lerp(leftX, rightX, t: sFrac)
                let spokeDepth = archDepth * (0.58 + 0.44 * sin(sFrac * .pi) * randRange(0.78, 1.22))
                let outerPos = Vec2(
                    x: Math2D.clamp(targetX + randRange(-16, 16), min: bounds.minX + 6, max: bounds.maxX - 6),
                    y: Math2D.clamp(localEdgeY + sagDir * spokeDepth, min: bounds.minY + 46, max: localEdgeY - 4)
                )

                var prevIdx = (s == 0) ? leftAnchorIdx : ((s == spokesPerArch - 1) ? rightAnchorIdx : apexIdx)
                let spokeRoot = nodes[prevIdx].position
                let spokeExp = randRange(1.04, 1.32)
                for r in 1...ringCount {
                    let nodeIdx: Int
                    if s == 0 && canReusePrevEdge && r - 1 < prevRightEdgeNodes.count {
                        nodeIdx = prevRightEdgeNodes[r - 1]
                    } else {
                        let t = pow(Double(r) / Double(ringCount), spokeExp)
                        let organicShift = Vec2(x: randRange(-5.2, 5.2), y: randRange(-3.6, 3.6))
                        let rawPos = Vec2.lerp(spokeRoot, outerPos, t: t) + organicShift
                        var pos = Vec2(
                            x: Math2D.clamp(rawPos.x, min: bounds.minX + 2, max: bounds.maxX - 2),
                            y: Math2D.clamp(rawPos.y, min: bounds.minY + 46, max: localEdgeY)
                        )
                        // Keep organic jitter from pushing a node behind the MacBook camera notch hardware.
                        if let notch = activeNotch, pos.x > notch.minX && pos.x < notch.maxX && pos.y > notch.minY {
                            if spec.isNotchCradle {
                                pos.y = notch.minY
                            } else {
                                pos.x = (pos.x - notch.minX) < (notch.maxX - pos.x) ? notch.minX : notch.maxX
                            }
                        }
                        let isPinned = (r == ringCount && (a == 0 && s == 0 || a == archCount - 1 && s == spokesPerArch - 1))
                        nodeIdx = nodes.count
                        nodes.append(WebNode(
                            id: nodeIdx, position: pos, isPinned: isPinned,
                            isHub: false, ringIndex: r, spokeIndex: s, mass: isPinned ? 1.0 : 0.85
                        ))
                    }
                    archGrid[s].append(nodeIdx)

                    if !(s == 0 && canReusePrevEdge) {
                        let strandId = strands.count
                        strands.append(WebStrand(
                            id: strandId, a: prevIdx, b: nodeIdx,
                            restLength: nodes[prevIdx].position.distance(to: nodes[nodeIdx].position),
                            kind: (s == 0 || s == spokesPerArch - 1) ? .anchor : .spoke,
                            catenarySag: 0, isBuilt: false
                        ))
                        archStrands.append(strandId)
                    }
                    prevIdx = nodeIdx
                }
            }

            for r in 0..<ringCount {
                let isOuterEdge = (r == ringCount - 1)
                for s in 0..<(spokesPerArch - 1) {
                    // Occasional missing inner cross-strand breaks grid uniformity.
                    if !isOuterEdge && r > 0 && randUnit() < 0.10 { continue }
                    let nodeA = archGrid[s][r]
                    let nodeB = archGrid[s + 1][r]
                    let strandId = strands.count
                    strands.append(WebStrand(
                        id: strandId, a: nodeA, b: nodeB,
                        restLength: nodes[nodeA].position.distance(to: nodes[nodeB].position),
                        kind: isOuterEdge ? .anchor : .spiral,
                        catenarySag: isOuterEdge ? randRange(0.18, 0.32) : randRange(0.08, 0.21),
                        isBuilt: false
                    ))
                    archStrands.append(strandId)
                }
            }

            // Delicate diagonal sub-filament inside wider arches for layered cobweb complexity
            if spokesPerArch >= 4 && ringCount >= 4 && randUnit() < 0.65 {
                let sDiag = Int(randUnit() * Double(spokesPerArch - 2))
                let rDiag = 1 + Int(randUnit() * Double(ringCount - 3))
                let nA = archGrid[sDiag][rDiag]
                let nB = archGrid[sDiag + 1][rDiag + 1]
                let diagId = strands.count
                strands.append(WebStrand(
                    id: diagId, a: nA, b: nB,
                    restLength: nodes[nA].position.distance(to: nodes[nB].position),
                    kind: .bridge, catenarySag: randRange(0.12, 0.24), isBuilt: false
                ))
                archStrands.append(diagId)
            }

            // Gossamer inter-arch cross-bridges swooping between adjacent arches (and linking the notch cradle to neighbors).
            if !prevArchGrid.isEmpty && prevArchGrid.count >= 2 && archGrid.count >= 2 {
                let prevSpoke = prevArchGrid[prevArchGrid.count - 2]
                let currSpoke = archGrid[1]
                let bridgeRing = min(ringCount - 1, max(1, ringCount - 2))
                if bridgeRing < prevSpoke.count && bridgeRing < currSpoke.count {
                    let bA = prevSpoke[bridgeRing]
                    let bB = currSpoke[bridgeRing]
                    let bridgeId = strands.count
                    strands.append(WebStrand(
                        id: bridgeId, a: bA, b: bB,
                        restLength: nodes[bA].position.distance(to: nodes[bB].position),
                        kind: .bridge,
                        catenarySag: randRange(0.20, 0.34),
                        isBuilt: false
                    ))
                    archStrands.append(bridgeId)
                }
            }

            prevRightEdgeNodes = archGrid[spokesPerArch - 1]
            prevArchGrid = archGrid
            allArchColumnOrder.append(archStrands)

            let midSpoke = spokesPerArch / 2
            let midRing = max(1, ringCount / 2)
            patrolWaypoints.append(nodes[archGrid[midSpoke][midRing]].position)
        }

        // Order buildQueue starting from the home corner arch outward across the screen
        let archIndices: [Int] = corner.isLeft ? Array(0..<archCount) : Array((0..<archCount).reversed())
        buildQueue.removeAll()
        for idx in archIndices {
            buildQueue.append(contentsOf: allArchColumnOrder[idx])
        }

        // Hub & retreat live in the home corner arch
        let homeWaypoint = corner.isLeft ? patrolWaypoints.first : patrolWaypoints.last
        if let wp = homeWaypoint, let closestNode = nodes.indices.min(by: { nodes[$0].position.distanceSquared(to: wp) < nodes[$1].position.distanceSquared(to: wp) }) {
            hubNodeIndex = closestNode
        }
        retreatPosition = bounds.clamped(corner.cornerPoint(in: bounds) + corner.inwardDiagonal * 18, inset: 8)
    }

    /// Finds the closest point on the drawn curved Bézier silk arc of any active strand,
    /// so spider tarsus tips land on visible web strings instead of floating off the curve.
    public func nearestPointOnActiveStrand(
        to idealPoint: Vec2,
        hip: Vec2,
        maxReach: Double,
        bodyPosition: Vec2,
        heading: Double,
        side: Double,
        searchRadius: Double = 38.0
    ) -> Vec2? {
        var bestPoint: Vec2? = nil
        var bestScore = searchRadius * searchRadius
        let maxReachSq = maxReach * maxReach
        let minReachSq = 36.0
        let pad = searchRadius + 18.0
        // Hoist trig out of the inner loop.
        let cosNegH = cos(-heading)
        let sinNegH = sin(-heading)

        for strand in strands where strand.isActive {
            let a = nodes[strand.a].position
            let b = nodes[strand.b].position
            // AABB reject without a square root
            let minX = min(a.x, b.x) - pad
            let maxX = max(a.x, b.x) + pad
            if idealPoint.x < minX || idealPoint.x > maxX { continue }
            let minY = min(a.y, b.y) - pad
            let maxY = max(a.y, b.y) + pad
            if idealPoint.y < minY || idealPoint.y > maxY { continue }

            let ctrl = controlPoint(for: strand)
            var p0 = a
            for step in 1...4 {
                let t = Double(step) * 0.25
                let omt = 1.0 - t
                let p1 = a * (omt * omt) + ctrl * (2.0 * omt * t) + b * (t * t)
                let info = Math2D.pointToSegmentDistanceSquared(point: idealPoint, a: p0, b: p1)
                if info.distanceSquared < bestScore {
                    let cand = info.closest
                    let hipDistSq = cand.distanceSquared(to: hip)
                    if hipDistSq >= minReachSq && hipDistSq <= maxReachSq {
                        let dx = cand.x - bodyPosition.x
                        let dy = cand.y - bodyPosition.y
                        let localY = dx * sinNegH + dy * cosNegH
                        if localY * side > 1.5 {
                            bestScore = info.distanceSquared
                            bestPoint = cand
                        }
                    }
                }
                p0 = p1
            }
        }
        return bestPoint
    }

    /// Generates a standalone local orb web centered around an arbitrary drop point (for Stay Where Dropped).
    public mutating func generateFloatingWeb(
        in bounds: Rect2,
        center: Vec2,
        species: SpiderSpecies,
        sizeScale: Double,
        prebuildFraction: Double = 0.25
    ) {
        nodes.removeAll()
        strands.removeAll()
        buildQueue.removeAll()
        danglingThreads.removeAll()
        cachedCocoons.removeAll()
        shedMolts.removeAll()
        windowTethers.removeAll()
        patrolWaypoints.removeAll()
        kineticEnergy = 0
        isUniformCanopy = false

        let profile = species.profile
        rngState = UInt64.random(in: 1...UInt64.max)
        hasStabilimentum = profile.hasStabilimentum
        // Keep the floating web inside the window margin so spider legs do not clip at window borders.
        let maxSafeRadius = max(55.0, min(bounds.width, bounds.height) * 0.5 - 52.0)
        let radius = Math2D.clamp(profile.webRadius * 0.54 * (0.8 + 0.2 * sizeScale), min: 55, max: maxSafeRadius)
        self.webRadius = radius

        let hubPos = bounds.clamped(center, inset: 56)
        self.cornerAnchor = hubPos
        self.retreatPosition = hubPos

        hubNodeIndex = nodes.count
        nodes.append(WebNode(id: hubNodeIndex, position: hubPos, isPinned: false, isHub: true, ringIndex: 0, spokeIndex: -1, mass: 1.5))
        patrolWaypoints.append(hubPos)

        let spokeCount = max(6, profile.spokeCount + (randUnit() < 0.4 ? -1 : 0))
        let ringCount = max(4, min(6, profile.ringCount))
        var ringNodes: [[Int]] = Array(repeating: [], count: spokeCount)
        var ringStrandIds: [[Int]] = Array(repeating: [], count: ringCount)
        var spokeStrandIds: [Int] = []

        for s in 0..<spokeCount {
            let angle = (Double(s) / Double(spokeCount)) * 2.0 * .pi + randRange(-0.14, 0.14)
            let dir = Vec2.fromAngle(angle)
            let outerPos = bounds.clamped(hubPos + dir * (radius * randRange(0.78, 1.08)), inset: 46)

            var prevIdx = hubNodeIndex
            for r in 1...ringCount {
                let t = pow(Double(r) / Double(ringCount), 1.2)
                let pos = Vec2.lerp(hubPos, outerPos, t: t)
                let isOuter = (r == ringCount)
                let nodeIdx = nodes.count
                nodes.append(WebNode(id: nodeIdx, position: pos, isPinned: isOuter, isHub: false, ringIndex: r, spokeIndex: s, mass: isOuter ? 1.0 : 0.85))
                ringNodes[s].append(nodeIdx)

                let strandId = strands.count
                strands.append(WebStrand(
                    id: strandId, a: prevIdx, b: nodeIdx,
                    restLength: nodes[prevIdx].position.distance(to: pos),
                    kind: .spoke, catenarySag: 0, isBuilt: false
                ))
                spokeStrandIds.append(strandId)
                prevIdx = nodeIdx
            }
        }

        for r in 0..<ringCount {
            let isOuter = (r == ringCount - 1)
            for s in 0..<spokeCount {
                let a = ringNodes[s][r]
                let b = ringNodes[(s + 1) % spokeCount][r]
                let strandId = strands.count
                strands.append(WebStrand(
                    id: strandId, a: a, b: b,
                    restLength: nodes[a].position.distance(to: nodes[b].position),
                    kind: isOuter ? .anchor : .spiral,
                    catenarySag: isOuter ? profile.catenarySag * 0.5 : profile.catenarySag,
                    isBuilt: false
                ))
                ringStrandIds[r].append(strandId)
            }
        }

        buildQueue.append(contentsOf: spokeStrandIds)
        for r in stride(from: ringCount - 1, through: 0, by: -1) {
            buildQueue.append(contentsOf: ringStrandIds[r])
        }

        setBuiltFraction(prebuildFraction)
    }

    /// Updates silk tethers anchored to the active macOS window top edge; snaps to dangling silk if dragged too far.
    public mutating func updateWindowEdgeTethers(windowTopEdge: (minX: Double, maxX: Double, y: Double)?) {
        guard let edge = windowTopEdge else {
            // Window moved away or closed -> snap existing tethers into dangling threads.
            for tether in windowTethers where tether.webNodeIndex < nodes.count {
                let anchor = nodes[tether.webNodeIndex].position
                if danglingThreads.count < 20 {
                    danglingThreads.append(DanglingThread(
                        anchorNode: tether.webNodeIndex,
                        tip: Vec2.lerp(anchor, tether.windowPoint, t: 0.55),
                        prevTip: Vec2.lerp(anchor, tether.windowPoint, t: 0.55),
                        length: max(10, tether.restLength * 0.6),
                        life: 5.5
                    ))
                }
                pluckNode(tether.webNodeIndex, impulse: Vec2(x: 0, y: 1.6))
            }
            windowTethers.removeAll()
            return
        }

        // Check existing tethers for stretching / snapping
        for i in (0..<windowTethers.count).reversed() {
            let idx = windowTethers[i].webNodeIndex
            guard idx < nodes.count else {
                windowTethers.remove(at: i)
                continue
            }
            let webPt = nodes[idx].position
            let clampedX = Math2D.clamp(windowTethers[i].windowPoint.x, min: edge.minX, max: edge.maxX)
            let newWinPt = Vec2(x: clampedX, y: edge.y)
            let dist = webPt.distance(to: newWinPt)
            if dist > windowTethers[i].restLength * 1.65 || dist > 155.0 {
                // Stretched past breaking point -> snap.
                if danglingThreads.count < 20 {
                    danglingThreads.append(DanglingThread(
                        anchorNode: idx,
                        tip: Vec2.lerp(webPt, newWinPt, t: 0.5),
                        prevTip: Vec2.lerp(webPt, newWinPt, t: 0.5),
                        length: max(10, dist * 0.45),
                        life: 5.5
                    ))
                }
                pluckNode(idx, impulse: Vec2(x: 0, y: 2.0))
                windowTethers.remove(at: i)
            } else {
                windowTethers[i].windowPoint = newWinPt
                windowTethers[i].tension = Math2D.clamp((dist - windowTethers[i].restLength) / max(1, windowTethers[i].restLength), min: 0, max: 1)
            }
        }

        // Attach up to 2 delicate tethers from lower web nodes down to the window top edge
        if windowTethers.count < 2 && builtStrandCount > 10 {
            var activeNodeFlags = Array(repeating: false, count: nodes.count)
            for s in strands where s.isActive {
                if s.a < activeNodeFlags.count { activeNodeFlags[s.a] = true }
                if s.b < activeNodeFlags.count { activeNodeFlags[s.b] = true }
            }
            var candidates: [(Int, Double)] = []
            for node in nodes where !node.isPinned && node.position.x >= edge.minX + 10 && node.position.x <= edge.maxX - 10 {
                let dy = node.position.y - edge.y
                if dy > 16 && dy < 115 && node.id < activeNodeFlags.count && activeNodeFlags[node.id] {
                    let alreadyAttached = windowTethers.contains(where: { $0.webNodeIndex == node.id })
                    if !alreadyAttached {
                        candidates.append((node.id, dy))
                    }
                }
            }
            candidates.sort { $0.1 < $1.1 }
            for (nodeId, dy) in candidates.prefix(2 - windowTethers.count) {
                let wp = Vec2(x: nodes[nodeId].position.x + randRange(-12, 12), y: edge.y)
                windowTethers.append(WindowTether(
                    webNodeIndex: nodeId,
                    windowPoint: Vec2(x: Math2D.clamp(wp.x, min: edge.minX, max: edge.maxX), y: edge.y),
                    restLength: max(18, dy),
                    tension: 0
                ))
            }
        }
    }

    public mutating func clearAllStrands() {
        setBuiltFraction(0.0)
        cachedCocoons.removeAll()
        shedMolts.removeAll()
        windowTethers.removeAll()
    }

    public mutating func shiftAllCoordinates(by delta: Vec2) {
        for i in nodes.indices {
            nodes[i].position += delta
            nodes[i].prevPosition += delta
            nodes[i].restPosition += delta
        }
        for i in patrolWaypoints.indices {
            patrolWaypoints[i] += delta
        }
        for i in danglingThreads.indices {
            danglingThreads[i].tip += delta
            danglingThreads[i].prevTip += delta
        }
        for i in cachedCocoons.indices {
            cachedCocoons[i].position += delta
        }
        for i in windowTethers.indices {
            windowTethers[i].windowPoint += delta
        }
        for i in shedMolts.indices {
            shedMolts[i].position += delta
        }
        retreatPosition += delta
        cornerAnchor += delta
        if let n = notchRect {
            notchRect = Rect2(x: n.x + delta.x, y: n.y + delta.y, width: n.width, height: n.height)
        }
        needsPhysicsWake = true
    }

    public mutating func addShedMolt(at position: Vec2, heading: Double) {
        if shedMolts.count >= 3 {
            shedMolts.removeFirst()
        }
        shedMolts.append(ShedMolt(position: position, heading: heading, life: 24.0, maxLife: 24.0))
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
        var shook = false
        for i in strands.indices where strands[i].isActive {
            let sign = (i % 2 == 0) ? 1.0 : -1.0
            strands[i].vibrationVel += intensity * sign
            strands[i].glow = max(strands[i].glow, 0.45)
            shook = true
        }
        if shook {
            needsPhysicsWake = true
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

    public func nextStrandToBuild(excluding claimed: Set<Int> = []) -> Int? {
        for id in buildQueue {
            if !strands[id].isBuilt && !strands[id].isTorn && !claimed.contains(id) {
                return id
            }
        }
        return nil
    }

    public func nextStrandToRepair(excluding claimed: Set<Int> = []) -> Int? {
        for id in buildQueue {
            if strands[id].isTorn && !claimed.contains(id) {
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
        needsPhysicsWake = true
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
                needsPhysicsWake = true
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
        let pluckRadiusSq = pluckRadius * pluckRadius
        let segMinX = min(prev.x, curr.x) - pluckRadius
        let segMaxX = max(prev.x, curr.x) + pluckRadius
        let segMinY = min(prev.y, curr.y) - pluckRadius
        let segMaxY = max(prev.y, curr.y) + pluckRadius
        var strongestEvent: WebVibrationEvent?

        for i in strands.indices {
            guard strands[i].isActive else { continue }
            let aPos = nodes[strands[i].a].position
            let bPos = nodes[strands[i].b].position
            // Fast AABB reject before segment intersection / distance
            if max(aPos.x, bPos.x) < segMinX || min(aPos.x, bPos.x) > segMaxX ||
               max(aPos.y, bPos.y) < segMinY || min(aPos.y, bPos.y) > segMaxY {
                continue
            }

            let crossed = Math2D.segmentsIntersect(prev, curr, aPos, bPos)
            let distInfo = Math2D.pointToSegmentDistanceSquared(point: curr, a: aPos, b: bPos)
            guard crossed || distInfo.distanceSquared < pluckRadiusSq else { continue }
            needsPhysicsWake = true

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
                }
                if danglingThreads.count < 20 {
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
            if position.x < min(aPos.x, bPos.x) - radius || position.x > max(aPos.x, bPos.x) + radius ||
               position.y < min(aPos.y, bPos.y) - radius || position.y > max(aPos.y, bPos.y) + radius {
                continue
            }
            let info = Math2D.pointToSegmentDistanceSquared(point: position, a: aPos, b: bPos)
            if info.distanceSquared < bestDistSq {
                bestDistSq = info.distanceSquared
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
                // Scalloped arch curving upward toward the top edge (or downward if bottom-anchored).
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
        let clampedDt = Math2D.clamp(dt, min: 1.0 / 240.0, max: 1.0 / 20.0)
        ambientWindTime += clampedDt

        // Short-circuit the expensive Verlet and 3x constraint solver when the web is settled.
        if !needsPhysicsWake && kineticEnergy < 1e-4 && danglingThreads.isEmpty {
            for s in strands.indices where strands[s].glow > 0 {
                strands[s].glow = max(0, strands[s].glow - clampedDt * 1.6)
            }
            for i in (0..<cachedCocoons.count).reversed() {
                cachedCocoons[i].life -= clampedDt
                if cachedCocoons[i].life <= 0 { cachedCocoons.remove(at: i) }
            }
            for i in (0..<shedMolts.count).reversed() {
                shedMolts[i].life -= clampedDt
                if shedMolts[i].life <= 0 { shedMolts.remove(at: i) }
            }
            return
        }
        needsPhysicsWake = false

        // Frame-rate independent damping & restore stiffness
        let step60 = clampedDt * 60.0
        let damping = pow(0.90, step60)
        let restoreStiffness = min(0.45, 0.14 * step60)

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
                let damp = 11.0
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
        for i in (0..<shedMolts.count).reversed() {
            shedMolts[i].life -= clampedDt
            if shedMolts[i].life <= 0 {
                shedMolts.remove(at: i)
            }
        }
    }
}
