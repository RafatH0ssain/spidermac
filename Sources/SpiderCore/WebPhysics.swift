import Foundation

public struct WebSystem: Sendable {
    public internal(set) var nodes: [WebNode] = []
    public internal(set) var strands: [WebStrand] = []
    public internal(set) var hubNodeIndex: Int = 0
    public internal(set) var patrolWaypoints: [Vec2] = []
    public internal(set) var retreatPosition: Vec2 = .zero
    public internal(set) var cornerAnchor: Vec2 = .zero
    public internal(set) var webRadius: Double = 210
    public internal(set) var kineticEnergy: Double = 0
    public internal(set) var buildQueue: [Int] = []
    public internal(set) var hasStabilimentum: Bool = false
    public internal(set) var cachedCocoons: [CachedCocoon] = []
    public internal(set) var shedMolts: [ShedMolt] = []
    public internal(set) var windowTethers: [WindowTether] = []
    public internal(set) var isUniformCanopy: Bool = false
    /// The camera notch in overlay coordinates, nil on displays without one.
    public internal(set) var notchRect: Rect2? = nil
    var sagDirectionY: Double = -1.0
    var ambientWindTime: Double = 0
    var needsPhysicsWake: Bool = true
    private var shakeTimeLeft = 0.0
    private var shakeStrength = 0.0
    var rngState: UInt64 = 0xA5A5_1234_9876_5432

    mutating func randUnit() -> Double {
        var x = rngState
        if x == 0 { x = 0x9E37_79B9_7F4A_7C15 }
        x ^= x >> 12
        x ^= x << 25
        x ^= x >> 27
        rngState = x
        let v = x &* 2685821657736338717
        return Double(v >> 11) / Double(1 << 53)
    }

    mutating func randRange(_ lo: Double, _ hi: Double) -> Double {
        lo + randUnit() * (hi - lo)
    }

    public struct DanglingThread: Equatable, Sendable {
        public let anchorNode: Int
        public var tip: Vec2
        public var prevTip: Vec2
        public let length: Double
        public var life: Double
    }
    public internal(set) var danglingThreads: [DanglingThread] = []

    public init() {}

    public mutating func generateLayout(
        in bounds: Rect2,
        corner: HomeCorner,
        territorySpan: TerritorySpan = .corner,
        species: SpiderSpecies,
        sizeScale: Double,
        prebuildFraction: Double = 0.75,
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
        // A new seed each build, so no two webs match.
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

    /// Sets how much of the web is built, from 0 (bare anchor) to 1,
    /// always respecting topological support so no floating/disconnected strands appear.
    public mutating func setBuiltFraction(_ fraction: Double) {
        let clamped = Math2D.clamp(fraction, min: 0, max: 1)
        let targetCount = Int(round(Double(buildQueue.count) * clamped))
        for strandId in buildQueue {
            strands[strandId].isBuilt = false
            strands[strandId].isTorn = false
            strands[strandId].vibrationAmp = 0
            strands[strandId].vibrationVel = 0
        }
        if targetCount > 0 {
            var supported = supportedNodeFlags()
            var built = 0
            var madeProgress = true
            while built < targetCount && madeProgress {
                madeProgress = false
                for strandId in buildQueue where !strands[strandId].isBuilt {
                    if isStrandReadyToBuild(strandId, supported: supported) {
                        strands[strandId].isBuilt = true
                        strands[strandId].glow = 0.25
                        supported[strands[strandId].a] = true
                        supported[strands[strandId].b] = true
                        built += 1
                        madeProgress = true
                        if built >= targetCount { break }
                    }
                }
            }
        }
        danglingThreads.removeAll()
        needsPhysicsWake = true
    }

    public var builtFraction: Double {
        guard !buildQueue.isEmpty else { return 1.0 }
        let count = buildQueue.reduce(0) { $0 + (strands[$1].isActive ? 1 : 0) }
        return Double(count) / Double(buildQueue.count)
    }

    /// Closest point on a strand as it is drawn (curved), so feet land on
    /// visible silk.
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
        let cosNegH = cos(-heading)
        let sinNegH = sin(-heading)

        for strand in strands where strand.isActive {
            let a = nodes[strand.a].position
            let b = nodes[strand.b].position
            // Cheap bounding-box check first.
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

    /// Follows the front window with the tethers and snaps any that stretch too far.
    public mutating func updateWindowEdgeTethers(windowTopEdge: (minX: Double, maxX: Double, y: Double)?) {
        guard let edge = windowTopEdge else {
            // The window is gone, so the tethers fall.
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

        // At most two, from the lowest nodes.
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

    /// Leaves a wrapped parcel hanging where it was caught.
    public mutating func addCachedCocoon(at position: Vec2) {
        if cachedCocoons.count >= 4 {
            cachedCocoons.removeFirst()
        }
        cachedCocoons.append(CachedCocoon(position: position, radius: 5.8, life: 180.0))
    }

    /// A widow bounces her whole web to scare something off. With Reduce Motion only the silk hums.
    public mutating func shakeWebDefense(intensity: Double = 3.2, reduceMotion: Bool = false) {
        if !reduceMotion {
            shakeTimeLeft = 1.05
            shakeStrength = intensity
        }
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

    /// Computes which nodes are currently connected to true structural roots via active strands.
    public func supportedNodeFlags() -> [Bool] {
        var supported = Array(repeating: false, count: nodes.count)
        guard !nodes.isEmpty else { return supported }
        var adjacency: [[Int]] = Array(repeating: [], count: nodes.count)
        for s in strands where s.isActive {
            if s.a < nodes.count && s.b < nodes.count {
                adjacency[s.a].append(s.b)
                adjacency[s.b].append(s.a)
            }
        }
        var queue: [Int] = []
        queue.reserveCapacity(nodes.count)
        for node in nodes where node.ringIndex == 0 && (node.isPinned || node.isHub) {
            supported[node.id] = true
            queue.append(node.id)
        }
        var head = 0
        while head < queue.count {
            let cur = queue[head]
            head += 1
            for next in adjacency[cur] where !supported[next] {
                supported[next] = true
                queue.append(next)
            }
        }
        return supported
    }

    /// True if `strandId` has sufficient anchored/built structural support to be spun now.
    public func isStrandReadyToBuild(_ strandId: Int, supported: [Bool]) -> Bool {
        guard strandId >= 0 && strandId < strands.count else { return false }
        let s = strands[strandId]
        guard s.a < supported.count && s.b < supported.count else { return false }
        let nodeA = nodes[s.a]
        let nodeB = nodes[s.b]
        let isRadialSkeleton = (nodeA.ringIndex != nodeB.ringIndex) && (s.kind == .spoke || s.kind == .anchor)
        let isWallGuyLine = s.kind == .bridge && ((nodeA.isPinned && nodeA.spokeIndex == -1) || (nodeB.isPinned && nodeB.spokeIndex == -1))
        if isRadialSkeleton || isWallGuyLine {
            return supported[s.a] || supported[s.b]
        }
        // Cross strands (spirals, outer framing rings, inter-arch bridges) need BOTH supporting endpoints built.
        return supported[s.a] && supported[s.b]
    }

    /// Picks the best (start, end) node order for spinning `strandId`: always starts from a supported endpoint.
    public func preferredEndpoints(for strandId: Int, from position: Vec2) -> (start: Int, end: Int) {
        let s = strands[strandId]
        let supported = supportedNodeFlags()
        let aSup = s.a < supported.count && supported[s.a]
        let bSup = s.b < supported.count && supported[s.b]
        if aSup && !bSup { return (s.a, s.b) }
        if !aSup && bSup { return (s.b, s.a) }
        let distA = nodes[s.a].position.distanceSquared(to: position)
        let distB = nodes[s.b].position.distanceSquared(to: position)
        return distA <= distB ? (s.a, s.b) : (s.b, s.a)
    }

    public func nextStrandToBuild(excluding claimed: Set<Int> = [], avoiding others: [Vec2] = [], clearance: Double = 0) -> Int? {
        let supported = supportedNodeFlags()
        var fallback: Int? = nil
        let clearSq = clearance * clearance
        for id in buildQueue {
            if !strands[id].isBuilt && !strands[id].isTorn && !claimed.contains(id) && isStrandReadyToBuild(id, supported: supported) {
                if others.isEmpty || clearance <= 0 {
                    return id
                }
                let s = strands[id]
                let mid = (nodes[s.a].position + nodes[s.b].position) * 0.5
                let crowded = others.contains { $0.distanceSquared(to: mid) < clearSq }
                if !crowded {
                    return id
                }
                if fallback == nil { fallback = id }
            }
        }
        return fallback
    }

    public func nextStrandToRepair(excluding claimed: Set<Int> = [], avoiding others: [Vec2] = [], clearance: Double = 0) -> Int? {
        let supported = supportedNodeFlags()
        var fallback: Int? = nil
        let clearSq = clearance * clearance
        for id in buildQueue {
            if strands[id].isTorn && !claimed.contains(id) && isStrandReadyToBuild(id, supported: supported) {
                if others.isEmpty || clearance <= 0 {
                    return id
                }
                let s = strands[id]
                let mid = (nodes[s.a].position + nodes[s.b].position) * 0.5
                let crowded = others.contains { $0.distanceSquared(to: mid) < clearSq }
                if !crowded {
                    return id
                }
                if fallback == nil { fallback = id }
            }
        }
        return fallback
    }

    public mutating func markStrandBuilt(_ id: Int) {
        guard id >= 0 && id < strands.count else { return }
        strands[id].isBuilt = true
        strands[id].isTorn = false
        strands[id].glow = 0.55
        needsPhysicsWake = true
    }

    public mutating func repairStrand(_ id: Int) {
        guard id >= 0 && id < strands.count else { return }
        strands[id].isTorn = false
        strands[id].isBuilt = true
        strands[id].glow = 0.8
        needsPhysicsWake = true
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
            // Cheap bounding-box check first.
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
                // Arches curve toward the edge the web hangs from.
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

        // Nothing to solve once the web has settled.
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
        shakeTimeLeft = max(0, shakeTimeLeft - clampedDt)

        // Scale with the time step so the frame rate does not matter.
        let step60 = clampedDt * 60.0
        let damping = pow(0.90, step60)
        let restoreStiffness = min(0.45, 0.14 * step60)
        var bounce = Vec2.zero
        if shakeTimeLeft > 0, !nodes.isEmpty {
            let middle = nodes.reduce(Vec2.zero) { $0 + $1.restPosition } / Double(nodes.count), hub = hubPosition
            let away = hub.distance(to: middle) > 1 ? (middle - hub).normalized : Vec2(x: 0, y: -1)
            bounce = away * (sin(shakeTimeLeft * 2 * .pi * 6.0) * shakeStrength * 0.55 * min(1, max(0, shakeTimeLeft - 0.25) * 5) * step60)
        }

        for i in nodes.indices {
            if nodes[i].isPinned {
                nodes[i].prevPosition = nodes[i].position
                continue
            }
            let current = nodes[i].position
            let velocity = (current - nodes[i].prevPosition) * damping
            nodes[i].prevPosition = current
            let restore = (nodes[i].restPosition - current) * restoreStiffness
            nodes[i].position = current + velocity + restore + bounce
        }

        // The silk hangs loose while it is shaken. Stiff threads could snap over into a new shape and stay kinked.
        for _ in 0..<(shakeTimeLeft > 0 ? 0 : 3) {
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
