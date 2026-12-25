import Foundation

extension WebSystem {
    // MARK: - Unevenness

    /// Where along a spoke each turn of the spiral crosses it, from 0 at the hub to 1 at the frame.
    /// `drift` shifts a whole turn, the rest is this spoke's own. Both stay under half a gap, so turns never cross.
    private mutating func crossings(drift: [Double], exponent: Double) -> [Double] {
        let count = Double(drift.count)
        return drift.indices.map { turn in
            turn == drift.count - 1 ? 1 : pow((Double(turn + 1) + drift[turn] + randRange(-0.35, 0.35)) / count, exponent)
        }
    }

    /// Puts the ends of the spokes in order around the hub and keeps neighbours apart. Two that swap places
    /// or lie on top of each other leave a hook in the frame.
    private static func fannedOut(_ ends: [Vec2], around hub: Vec2, middle: Double) -> [Vec2] {
        var fan = ends.map { (angle: Math2D.normalizeAngle(($0 - hub).angle - middle), reach: $0.distance(to: hub)) }.sorted { $0.angle < $1.angle }
        for s in 1..<fan.count { fan[s].angle = max(fan[s].angle, fan[s - 1].angle + 0.09) }
        return fan.map { hub + Vec2.fromAngle($0.angle + middle, length: $0.reach) }
    }

    // MARK: - Building order

    /// Real spiders lay spokes from side to side so the web never pulls to one side,
    /// and close each stretch of the frame once the spokes beside it are up.
    /// `frame[s]` ties spoke `s` to the next one; `closed` means the last ties back to the first.
    private static func balancedOrder(spokes: [[Int]], frame: [Int], guys: [Int] = [], closed: Bool) -> [Int] {
        let count = spokes.count
        var laid = closed ? [0] : [0, count - 1]
        var gaps = [(0, closed ? count : count - 1)]
        while !gaps.isEmpty {
            let (low, high) = gaps.removeFirst()
            guard high - low > 1 else { continue }
            let middle = (low + high) / 2
            laid.append(middle)
            gaps += [(low, middle), (middle, high)]
        }
        var order: [Int] = [], up: Set<Int> = []
        for (step, spoke) in laid.enumerated() {
            order += spokes[spoke]
            up.insert(spoke)
            if step == 2 { order += guys }
            for piece in [(spoke + count - 1) % count, spoke] where piece < frame.count && up.contains(piece) && up.contains((piece + 1) % count) {
                order.append(frame[piece])
            }
        }
        return order
    }

    // MARK: - Corner web

    mutating func buildCornerOrbWeb(
        in bounds: Rect2,
        corner: HomeCorner,
        profile: SpeciesProfile,
        sizeScale: Double
    ) {
        let maxAllowed = min(bounds.width, bounds.height) * 0.72
        let radius = Math2D.clamp(profile.webRadius * (0.45 + 0.55 * sizeScale) * randRange(0.88, 1.12), min: 80, max: maxAllowed)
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

        // Anchor to the two edges of the corner, not diagonally.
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
        let drift = (0..<ringCount).map { _ in randRange(-0.12, 0.12) }
        let sweep = corner.sweepAngles
        var ringNodes: [[Int]] = Array(repeating: [], count: spokeCount)
        var ringStrandIds: [[Int]] = Array(repeating: [], count: ringCount)
        var spokeStrandIds: [[Int]] = Array(repeating: [], count: spokeCount)

        var ends: [Vec2] = []
        for s in 0..<spokeCount {
            let frac = Double(s) / Double(spokeCount - 1)
            let angleJitter = (s == 0 || s == spokeCount - 1) ? 0.0 : randRange(-0.11, 0.11)
            let angle = Math2D.lerp(sweep.start, sweep.end, t: frac) + angleJitter
            let dir = Vec2.fromAngle(angle)

            let outerPos: Vec2
            if s == 0 || s == spokeCount - 1 {
                outerPos = bounds.clamped(cornerPt + dir * (radius * randRange(0.86, 1.12)), inset: 4)
            } else {
                let organic = randRange(0.72, 1.10)
                outerPos = bounds.clamped(hubPos + dir * (radius * 0.74 * organic), inset: 42)
            }
            ends.append(outerPos)
        }
        ends = Self.fannedOut(ends, around: hubPos, middle: (sweep.start + sweep.end) / 2).map { bounds.clamped($0, inset: 4) }

        for s in 0..<spokeCount {
            let outerPos = ends[s]
            var prevNodeIdx = hubNodeIndex
            let crossing = crossings(drift: drift, exponent: radialCurveExp)
            for r in 1...ringCount {
                let t = crossing[r - 1]
                let pos = Vec2.lerp(hubPos, outerPos, t: t)
                let isOuter = (r == ringCount)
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
                spokeStrandIds[s].append(strandId)
                prevNodeIdx = nodeIdx
            }
        }

        for r in 0..<ringCount {
            let isOutermost = (r == ringCount - 1)
            let forward = (r % 2 == 0)
            let spokePairs: [Int] = forward ? Array(0..<(spokeCount - 1)) : Array((0..<(spokeCount - 1)).reversed())
            for s in spokePairs {
                // Leave a gap now and then.
                if !isOutermost && r > 1 && randUnit() < 0.10 { continue }
                let a = ringNodes[s][r]
                let b = ringNodes[s + 1][r]
                let strandId = strands.count
                let sag = isOutermost ? profile.catenarySag * randRange(0.45, 1.05) : profile.catenarySag * randRange(0.45, 1.75)
                strands.append(WebStrand(
                    id: strandId, a: a, b: b,
                    restLength: nodes[a].position.distance(to: nodes[b].position),
                    kind: isOutermost ? .anchor : .spiral,
                    catenarySag: sag, isBuilt: false
                ))
                ringStrandIds[r].append(strandId)
            }
        }

        // Guy lines out to the screen edge, up as soon as the middle spoke they hold.
        var guyStrandIds: [Int] = []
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
                guyStrandIds.append(sid)
            }
        }
        let frame = ringStrandIds[ringCount - 1].sorted { nodes[strands[$0].a].spokeIndex < nodes[strands[$1].a].spokeIndex }
        buildQueue.append(contentsOf: Self.balancedOrder(spokes: spokeStrandIds, frame: frame, guys: guyStrandIds, closed: false))
        for r in stride(from: ringCount - 2, through: 0, by: -1) {
            buildQueue.append(contentsOf: ringStrandIds[r])
        }

        if spokeCount >= 5 && ringCount >= 3 {
            // A few stray diagonal threads in the middle rings.
            let tieCount = 2 + Int(randUnit() * 3)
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

    // MARK: - Canopy web

    /// Builds the web along the top of the screen: a row of arches, each with its own
    /// fan of threads, tied to its neighbors and hung around the notch.
    mutating func buildUniformCanopyWeb(
        in bounds: Rect2,
        corner: HomeCorner,
        profile: SpeciesProfile,
        sizeScale: Double,
        notchRect: Rect2?
    ) {
        let edgeY = corner.isTop ? bounds.maxY : bounds.minY
        let sagDir: Double = corner.isTop ? -1.0 : 1.0
        let baseDepth = Math2D.clamp(
            (profile.prefersHammock ? 98.0 : 162.0) * (0.55 + 0.45 * sizeScale),
            min: 76,
            max: bounds.height - 58
        )
        self.webRadius = baseDepth

        let activeNotch: Rect2? = {
            guard corner.isTop, let n = notchRect, n.width > 20 else { return nil }
            let clampedMinX = max(bounds.minX + 36, n.minX)
            let clampedMaxX = min(bounds.maxX - 36, n.maxX)
            guard clampedMaxX - clampedMinX > 24 else { return nil }
            return Rect2(x: clampedMinX, y: n.y, width: clampedMaxX - clampedMinX, height: n.height)
        }()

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
        var archRightSpokeStrands: [[Int]] = []
        var archReusesPrevRight: [Bool] = []

        for a in 0..<archCount {
            let spec = archSpecs[a]
            let leftX = spec.leftX
            let rightX = spec.rightX
            let midX = (leftX + rightX) * 0.5
            let archWidth = rightX - leftX
            let spokesPerArch = spec.isNotchCradle
                ? 5
                : (randUnit() < 0.30 ? 4 : (randUnit() < 0.72 ? 5 : 6))

            // Arches under the notch hang from its bottom edge.
            let notchBottomY: Double
            if spec.isNotchCradle, let notch = activeNotch {
                notchBottomY = min(edgeY, max(bounds.minY + 90, notch.minY))
            } else {
                notchBottomY = edgeY
            }
            let localEdgeY = spec.isNotchCradle ? notchBottomY : edgeY

            let archDepth: Double
            if spec.isNotchCradle {
                archDepth = min(bounds.height - 54, baseDepth * randRange(0.72, 0.96))
            } else {
                // Vary the drop so the arches do not look like bunting.
                let shallowArchFactor = randUnit() < 0.25 ? randRange(0.52, 0.72) : 1.0
                archDepth = min(bounds.height - 54, baseDepth * randRange(0.70, 1.30) * shallowArchFactor)
            }

            // Pin the top flush to the edge.
            let apexPos = Vec2(
                x: Math2D.clamp(midX + randRange(-archWidth * 0.20, archWidth * 0.20), min: leftX + 10, max: rightX - 10),
                y: localEdgeY
            )
            let apexIdx = nodes.count
            nodes.append(WebNode(id: apexIdx, position: apexPos, isPinned: true, isHub: false, ringIndex: 0, spokeIndex: a, mass: 1.0))

            var archStrands: [Int] = []

            let leftAnchorIdx: Int
            if spec.isNotchCradle && notchBottomY < edgeY - 2.0 {
                // Tie to the bottom-left corner of the notch and run a line up its side.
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
                // Same on the right, plus an anchor where the next arch starts.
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
            var rightSpokeIds: [Int] = []
            let canReusePrevEdge = !prevRightEdgeNodes.isEmpty && !spec.isNotchCradle && !(a > 0 && archSpecs[a - 1].isNotchCradle)
            archReusesPrevRight.append(canReusePrevEdge)

            for s in 0..<spokesPerArch {
                let sFrac = Double(s) / Double(spokesPerArch - 1)
                let targetX = Math2D.lerp(leftX, rightX, t: sFrac)
                let spokeDepth = archDepth * (0.58 + 0.44 * sin(sFrac * .pi) * randRange(0.78, 1.22))
                let isFarLeftEdge = (a == 0 && s == 0)
                let isFarRightEdge = (a == archCount - 1 && s == spokesPerArch - 1)
                let outerX: Double
                if isFarLeftEdge {
                    outerX = bounds.minX + 2
                } else if isFarRightEdge {
                    outerX = bounds.maxX - 2
                } else {
                    outerX = Math2D.clamp(targetX + randRange(-14, 14), min: bounds.minX + 6, max: bounds.maxX - 6)
                }
                let rawOuterY = localEdgeY + sagDir * spokeDepth
                let outerY: Double
                if corner.isTop {
                    outerY = Math2D.clamp(rawOuterY, min: bounds.minY + 46, max: localEdgeY - 4)
                } else {
                    outerY = Math2D.clamp(rawOuterY, min: localEdgeY + 4, max: bounds.maxY - 46)
                }
                let outerPos = Vec2(x: outerX, y: outerY)

                var prevIdx = (s == 0) ? leftAnchorIdx : ((s == spokesPerArch - 1) ? rightAnchorIdx : apexIdx)
                let spokeRoot = nodes[prevIdx].position
                let spokeExp = randRange(1.04, 1.32)
                for r in 1...ringCount {
                    let nodeIdx: Int
                    if s == 0 && canReusePrevEdge && r - 1 < prevRightEdgeNodes.count {
                        nodeIdx = prevRightEdgeNodes[r - 1]
                    } else {
                        let t = pow(Double(r) / Double(ringCount), spokeExp)
                        let organicShift = (isFarLeftEdge || isFarRightEdge) ? Vec2.zero : Vec2(x: randRange(-5.2, 5.2), y: randRange(-3.6, 3.6))
                        let rawPos = Vec2.lerp(spokeRoot, outerPos, t: t) + organicShift
                        let clampedY: Double
                        if corner.isTop {
                            clampedY = Math2D.clamp(rawPos.y, min: bounds.minY + 46, max: localEdgeY)
                        } else {
                            clampedY = Math2D.clamp(rawPos.y, min: localEdgeY, max: bounds.maxY - 46)
                        }
                        var pos = Vec2(
                            x: Math2D.clamp(rawPos.x, min: bounds.minX + 2, max: bounds.maxX - 2),
                            y: clampedY
                        )
                        // Keep the jitter from moving a node behind the notch.
                        if let notch = activeNotch, pos.x > notch.minX && pos.x < notch.maxX && pos.y > notch.minY {
                            if spec.isNotchCradle {
                                pos.y = notch.minY
                            } else {
                                pos.x = (pos.x - notch.minX) < (notch.maxX - pos.x) ? notch.minX : notch.maxX
                            }
                        }
                        let isPinned = (r == ringCount && (isFarLeftEdge || isFarRightEdge))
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
                        if s == spokesPerArch - 1 {
                            rightSpokeIds.append(strandId)
                        }
                    }
                    prevIdx = nodeIdx
                }
            }

            // Build outer framing ring first, then inner spirals, so spoke tips never dangle unframed.
            for r in stride(from: ringCount - 1, through: 0, by: -1) {
                let isOuterEdge = (r == ringCount - 1)
                for s in 0..<(spokesPerArch - 1) {
                    // Leave out a cross strand now and then.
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

            // One diagonal thread inside the wider arches.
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

            // Tie neighboring arches together.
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
            archRightSpokeStrands.append(rightSpokeIds)

            let midSpoke = spokesPerArch / 2
            let midRing = max(1, ringCount / 2)
            patrolWaypoints.append(nodes[archGrid[midSpoke][midRing]].position)
        }

        // Build outward from the home corner; when building right-to-left, include the shared boundary spoke
        // before the arch's cross-strands so 75% fills have no vertical seams between arches.
        let archIndices: [Int] = corner.isLeft ? Array(0..<archCount) : Array((0..<archCount).reversed())
        buildQueue.removeAll()
        var queuedSet: Set<Int> = []
        for idx in archIndices {
            if !corner.isLeft && idx > 0 && archReusesPrevRight[idx] {
                for sid in archRightSpokeStrands[idx - 1] where queuedSet.insert(sid).inserted {
                    buildQueue.append(sid)
                }
            }
            for sid in allArchColumnOrder[idx] where queuedSet.insert(sid).inserted {
                buildQueue.append(sid)
            }
        }

        let homeWaypoint = corner.isLeft ? patrolWaypoints.first : patrolWaypoints.last
        if let wp = homeWaypoint, let closestNode = nodes.indices.min(by: { nodes[$0].position.distanceSquared(to: wp) < nodes[$1].position.distanceSquared(to: wp) }) {
            hubNodeIndex = closestNode
        }
        retreatPosition = bounds.clamped(corner.cornerPoint(in: bounds) + corner.inwardDiagonal * 18, inset: 8)
    }

    // MARK: - Dropped web

    /// Builds a small orb web around a point (Stay Where Dropped).
    public mutating func generateFloatingWeb(
        in bounds: Rect2,
        center: Vec2,
        species: SpiderSpecies,
        sizeScale: Double,
        prebuildFraction: Double = 0.75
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
        let maxSafeRadius = max(55.0, min(bounds.width, bounds.height) * 0.5 - 12.0)
        let radius = Math2D.clamp(profile.webRadius * 0.56 * (0.45 + 0.55 * sizeScale), min: 42, max: maxSafeRadius)
        self.webRadius = radius

        let hubInset = max(10.0, 14.0 * sizeScale)
        let hubPos = bounds.clamped(center, inset: hubInset)
        self.cornerAnchor = hubPos
        self.retreatPosition = hubPos

        hubNodeIndex = nodes.count
        nodes.append(WebNode(id: hubNodeIndex, position: hubPos, isPinned: false, isHub: true, ringIndex: 0, spokeIndex: -1, mass: 1.5))
        patrolWaypoints.append(hubPos)

        let spokeCount = max(6, profile.spokeCount + (randUnit() < 0.4 ? -1 : 0))
        let ringCount = max(4, min(6, profile.ringCount))
        var ringNodes: [[Int]] = Array(repeating: [], count: spokeCount)
        var ringStrandIds: [[Int]] = Array(repeating: [], count: ringCount)
        var spokeStrandIds: [[Int]] = Array(repeating: [], count: spokeCount)
        let drift = (0..<ringCount).map { _ in randRange(-0.12, 0.12) }

        for s in 0..<spokeCount {
            let angle = (Double(s) / Double(spokeCount)) * 2.0 * .pi + randRange(-0.14, 0.14)
            let dir = Vec2.fromAngle(angle)
            let outerPos = bounds.clamped(hubPos + dir * (radius * randRange(0.78, 1.08)), inset: 2)

            var prevIdx = hubNodeIndex
            let crossing = crossings(drift: drift, exponent: 1.2)
            for r in 1...ringCount {
                let t = crossing[r - 1]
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
                spokeStrandIds[s].append(strandId)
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
                    catenarySag: profile.catenarySag * (isOuter ? 0.5 : randRange(0.5, 1.5)),
                    isBuilt: false
                ))
                ringStrandIds[r].append(strandId)
            }
        }

        buildQueue.append(contentsOf: Self.balancedOrder(spokes: spokeStrandIds, frame: ringStrandIds[ringCount - 1], closed: true))
        for r in stride(from: ringCount - 2, through: 0, by: -1) {
            buildQueue.append(contentsOf: ringStrandIds[r])
        }

        setBuiltFraction(prebuildFraction)
    }
}
