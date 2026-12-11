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
}

public struct WebStrand: Equatable, Sendable {
    public let id: Int
    public let a: Int
    public let b: Int
    public let restLength: Double
    public let kind: StrandKind
    public var isBuilt: Bool
    public var isTorn: Bool
    public var tension: Double
    public var glow: Double

    public init(
        id: Int,
        a: Int,
        b: Int,
        restLength: Double,
        kind: StrandKind,
        isBuilt: Bool = false,
        isTorn: Bool = false
    ) {
        self.id = id
        self.a = a
        self.b = b
        self.restLength = restLength
        self.kind = kind
        self.isBuilt = isBuilt
        self.isTorn = isTorn
        self.tension = 0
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

public struct WebSystem: Sendable {
    public private(set) var nodes: [WebNode] = []
    public private(set) var strands: [WebStrand] = []
    public private(set) var hubNodeIndex: Int = 0
    public private(set) var retreatPosition: Vec2 = .zero
    public private(set) var cornerAnchor: Vec2 = .zero
    public private(set) var webRadius: Double = 220
    public private(set) var kineticEnergy: Double = 0
    public private(set) var buildQueue: [Int] = []

    /// Dangling loose ends left behind when a strand tears.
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
        species: SpiderSpecies,
        sizeScale: Double,
        prebuildFraction: Double = 0.0
    ) {
        nodes.removeAll()
        strands.removeAll()
        buildQueue.removeAll()
        danglingThreads.removeAll()
        kineticEnergy = 0

        let profile = species.profile
        let maxAllowed = min(bounds.width, bounds.height) * 0.42
        let radius = Math2D.clamp(profile.webRadius * (0.75 + 0.25 * sizeScale), min: 110, max: maxAllowed)
        self.webRadius = radius

        let cornerPt = corner.cornerPoint(in: bounds)
        self.cornerAnchor = cornerPt

        let inward = corner.inwardDiagonal
        // Hub sits slightly inside the corner so spokes fan cleanly to both screen edges.
        let hubOffset = radius * (profile.prefersHammock ? 0.30 : 0.34)
        let hubPos = bounds.clamped(cornerPt + inward * hubOffset, inset: 14)

        // Retreat sits tucked near the corner tip.
        self.retreatPosition = bounds.clamped(cornerPt + inward * 24, inset: 10)

        let spokeCount = max(4, profile.spokeCount)
        let ringCount = max(2, profile.ringCount)
        let sweep = corner.sweepAngles

        // Node 0: Hub
        hubNodeIndex = 0
        nodes.append(WebNode(id: 0, position: hubPos, isPinned: false, isHub: true, ringIndex: 0, spokeIndex: -1, mass: 1.4))

        // Node 1: Corner anchor pinned directly at screen corner
        let cornerNodeIdx = nodes.count
        nodes.append(WebNode(id: cornerNodeIdx, position: cornerPt, isPinned: true, isHub: false, ringIndex: 0, spokeIndex: -1, mass: 1.0))

        // Add corner support strand from corner to hub
        let cornerStrandId = strands.count
        strands.append(WebStrand(
            id: cornerStrandId,
            a: cornerNodeIdx,
            b: hubNodeIndex,
            restLength: cornerPt.distance(to: hubPos),
            kind: .anchor,
            isBuilt: true
        ))

        // Create spokes fanning from corner edge to adjacent edge
        // ringNodes[spoke][ring] -> node index (ring 0 is innermost, ringCount is outer pinned anchor)
        var ringNodes: [[Int]] = Array(repeating: [], count: spokeCount)

        for s in 0..<spokeCount {
            let frac = Double(s) / Double(spokeCount - 1)
            // Keep edge spokes flush with screen borders, interior spokes smoothly fanned
            let angle = Math2D.lerp(sweep.start, sweep.end, t: frac)
            let dir = Vec2.fromAngle(angle)

            // Compute outer anchor point from corner along edge or out to radius
            let outerPos: Vec2
            if s == 0 || s == spokeCount - 1 {
                outerPos = bounds.clamped(cornerPt + dir * radius, inset: 2)
            } else {
                // Organic subtle radius variation per spoke
                let organic = 0.90 + 0.14 * sin(Double(s) * 2.17 + 0.6)
                let candidate = hubPos + dir * (radius * 0.72 * organic)
                outerPos = bounds.clamped(candidate, inset: 4)
            }

            var prevNodeIdx = hubNodeIndex
            for r in 1...ringCount {
                let t = Double(r) / Double(ringCount)
                // Slightly denser rings near center, wider toward edge
                let curvedT = pow(t, 1.12)
                var pos = Vec2.lerp(hubPos, outerPos, t: curvedT)
                let isOuter = (r == ringCount)
                if !isOuter {
                    // Subtle organic irregularity
                    let jitter = sin(Double(s * 7 + r * 13)) * 2.5
                    pos += dir.perpendicular() * jitter
                }
                let nodeIdx = nodes.count
                // Pin outer anchors and the two edge spokes' outermost nodes so web stays taut in corner
                let isPinned = isOuter
                nodes.append(WebNode(
                    id: nodeIdx,
                    position: pos,
                    isPinned: isPinned,
                    isHub: false,
                    ringIndex: r,
                    spokeIndex: s,
                    mass: isOuter ? 1.0 : 0.85
                ))
                ringNodes[s].append(nodeIdx)

                let strandId = strands.count
                let restLen = nodes[prevNodeIdx].position.distance(to: pos)
                strands.append(WebStrand(
                    id: strandId,
                    a: prevNodeIdx,
                    b: nodeIdx,
                    restLength: restLen,
                    kind: (s == 0 || s == spokeCount - 1) ? .anchor : .spoke,
                    isBuilt: false
                ))
                buildQueue.append(strandId)
                prevNodeIdx = nodeIdx
            }
        }

        // Connect concentric spiral rings between adjacent spokes
        for r in 0..<ringCount {
            let isOutermost = (r == ringCount - 1)
            let forward = (r % 2 == 0)
            let spokePairs: [Int] = forward ? Array(0..<(spokeCount - 1)) : Array((0..<(spokeCount - 1)).reversed())
            for s in spokePairs {
                let a = ringNodes[s][r]
                let b = ringNodes[s + 1][r]
                let restLen = nodes[a].position.distance(to: nodes[b].position)
                let strandId = strands.count
                strands.append(WebStrand(
                    id: strandId,
                    a: a,
                    b: b,
                    restLength: restLen,
                    kind: isOutermost ? .anchor : .spiral,
                    isBuilt: false
                ))
                buildQueue.append(strandId)
            }
        }

        // Optionally pre-build initial fraction so user sees a partial or full web immediately
        let prebuildCount = Int(Double(buildQueue.count) * Math2D.clamp(prebuildFraction, min: 0, max: 1))
        for i in 0..<prebuildCount {
            strands[buildQueue[i]].isBuilt = true
        }
    }

    public mutating func clearAllStrands() {
        for i in strands.indices {
            if strands[i].kind != .anchor {
                strands[i].isBuilt = false
                strands[i].isTorn = false
            }
        }
        danglingThreads.removeAll()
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

    public var unbuiltStrandCount: Int {
        strands.reduce(0) { $0 + ((!$1.isBuilt && !$1.isTorn) ? 1 : 0) }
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
        strands[id].glow = 0.6
    }

    public mutating func repairStrand(_ id: Int) {
        guard id >= 0 && id < strands.count else { return }
        strands[id].isTorn = false
        strands[id].isBuilt = true
        strands[id].glow = 0.85
    }

    public mutating func pluckNode(_ nodeIndex: Int, impulse: Vec2) {
        guard nodeIndex >= 0 && nodeIndex < nodes.count, !nodes[nodeIndex].isPinned else { return }
        // In Verlet integration, subtracting impulse from prevPosition adds velocity
        nodes[nodeIndex].prevPosition -= impulse
    }

    public mutating func applyWeight(at position: Vec2, radius: Double, forceY: Double, dt: Double) {
        let rSq = radius * radius
        for i in nodes.indices where !nodes[i].isPinned {
            let dSq = nodes[i].position.distanceSquared(to: position)
            if dSq < rSq {
                let falloff = 1.0 - sqrt(dSq) / radius
                nodes[i].position.y += forceY * falloff * dt * dt
            }
        }
    }

    /// Interacts cursor movement segment with active web strands.
    /// Gentle brushes pluck & ripple the web; fast swipes tear non-anchor spiral strands.
    public mutating func interactWithCursor(
        from prev: Vec2,
        to curr: Vec2,
        speed: Double,
        tearSpeedThreshold: Double = 980.0
    ) -> [WebVibrationEvent] {
        var events: [WebVibrationEvent] = []
        let delta = curr - prev
        guard delta.lengthSquared > 0.25 else { return events }

        let pluckRadius = 11.0
        var strongestEvent: WebVibrationEvent?

        for i in strands.indices {
            guard strands[i].isActive else { continue }
            let aPos = nodes[strands[i].a].position
            let bPos = nodes[strands[i].b].position

            let crossed = Math2D.segmentsIntersect(prev, curr, aPos, bPos)
            let distInfo = Math2D.pointToSegmentDistance(point: curr, a: aPos, b: bPos)
            let touched = crossed || distInfo.distance < pluckRadius

            guard touched else { continue }

            if speed >= tearSpeedThreshold && strands[i].kind == .spiral && crossed {
                // Tear the strand cleanly
                strands[i].isTorn = true
                let snapImpulse = delta.normalized * min(6.5, speed * 0.004)
                pluckNode(strands[i].a, impulse: snapImpulse)
                pluckNode(strands[i].b, impulse: snapImpulse)

                // Spawn short dangling silk ends
                let mid = Vec2.lerp(aPos, bPos, t: 0.45)
                if danglingThreads.count < 24 {
                    danglingThreads.append(DanglingThread(
                        anchorNode: strands[i].a,
                        tip: mid,
                        prevTip: mid - snapImpulse * 0.4,
                        length: max(6, aPos.distance(to: mid) * 0.85),
                        life: 8.0
                    ))
                    danglingThreads.append(DanglingThread(
                        anchorNode: strands[i].b,
                        tip: mid,
                        prevTip: mid - snapImpulse * 0.4,
                        length: max(6, bPos.distance(to: mid) * 0.85),
                        life: 8.0
                    ))
                }

                let ev = WebVibrationEvent(
                    position: distInfo.closest,
                    intensity: 1.0,
                    nodeIndex: strands[i].a,
                    source: .tear
                )
                events.append(ev)
            } else {
                // Pluck the strand with a scaled velocity impulse
                let clampedSpeed = Math2D.clamp(speed, min: 30, max: tearSpeedThreshold)
                let strength = (clampedSpeed / tearSpeedThreshold) * (crossed ? 4.8 : 2.6)
                let impulse = delta.normalized * strength
                let weightB = distInfo.t
                let weightA = 1.0 - weightB

                pluckNode(strands[i].a, impulse: impulse * (0.4 + 0.6 * weightA))
                pluckNode(strands[i].b, impulse: impulse * (0.4 + 0.6 * weightB))
                strands[i].glow = max(strands[i].glow, min(1.0, strength * 0.25))

                let intensity = Math2D.clamp(strength / 4.8, min: 0.12, max: 0.95)
                let ev = WebVibrationEvent(
                    position: distInfo.closest,
                    intensity: intensity,
                    nodeIndex: weightA >= weightB ? strands[i].a : strands[i].b,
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

    public func findSnagNode(near position: Vec2, radius: Double = 18.0) -> Int? {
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

    public mutating func step(dt: Double) {
        let clampedDt = Math2D.clamp(dt, min: 1.0 / 240.0, max: 1.0 / 30.0)
        let damping = 0.955
        let gravity = -16.0 // Subtle downward sag in AppKit (+Y up) coordinates
        let restoreStiffness = 0.018

        // 1. Verlet integration
        for i in nodes.indices {
            if nodes[i].isPinned {
                nodes[i].prevPosition = nodes[i].position
                continue
            }
            let current = nodes[i].position
            let velocity = (current - nodes[i].prevPosition) * damping
            nodes[i].prevPosition = current

            // Gentle elastic memory toward rest position so web holds its organic geometry
            let restore = (nodes[i].restPosition - current) * restoreStiffness
            nodes[i].position = current + velocity + restore + Vec2(x: 0, y: gravity * clampedDt * clampedDt)
        }

        // 2. Distance constraint relaxation
        let iterations = 4
        for _ in 0..<iterations {
            for s in strands.indices where strands[s].isActive {
                let idxA = strands[s].a
                let idxB = strands[s].b
                let posA = nodes[idxA].position
                let posB = nodes[idxB].position
                let delta = posB - posA
                let dist = delta.length
                guard dist > 1e-6 else { continue }

                let diff = (dist - strands[s].restLength) / dist
                let stiffness = strands[s].kind == .anchor ? 0.85 : 0.65
                let correction = delta * (diff * 0.5 * stiffness)

                let pinA = nodes[idxA].isPinned
                let pinB = nodes[idxB].isPinned

                if !pinA && !pinB {
                    nodes[idxA].position += correction
                    nodes[idxB].position -= correction
                } else if !pinA {
                    nodes[idxA].position += correction * 2.0
                } else if !pinB {
                    nodes[idxB].position -= correction * 2.0
                }

                strands[s].tension = Math2D.clamp(abs(dist - strands[s].restLength) / max(1.0, strands[s].restLength) * 8.0, min: 0, max: 1)
            }
        }

        // Decay strand pluck glow & calculate total kinetic energy
        for s in strands.indices {
            strands[s].glow = max(0, strands[s].glow - clampedDt * 1.4)
        }

        var energy = 0.0
        for node in nodes where !node.isPinned {
            energy += node.velocity.lengthSquared
        }
        kineticEnergy = energy

        // 3. Step dangling severed threads
        for i in (0..<danglingThreads.count).reversed() {
            danglingThreads[i].life -= clampedDt
            if danglingThreads[i].life <= 0 {
                danglingThreads.remove(at: i)
                continue
            }
            let anchorPos = nodes[danglingThreads[i].anchorNode].position
            let curr = danglingThreads[i].tip
            let vel = (curr - danglingThreads[i].prevTip) * 0.96
            danglingThreads[i].prevTip = curr
            var next = curr + vel + Vec2(x: 0, y: -240.0 * clampedDt * clampedDt)
            let diff = next - anchorPos
            let dist = diff.length
            if dist > danglingThreads[i].length && dist > 1e-6 {
                next = anchorPos + diff * (danglingThreads[i].length / dist)
            }
            danglingThreads[i].tip = next
        }
    }
}
