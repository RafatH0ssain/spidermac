import Foundation

public enum BugKind: String, CaseIterable, Identifiable, Sendable {
    case gnat
    case mosquito
    case moth
    case firefly
    case ladybug
    case dragonfly
    case butterfly
    case bumblebee
    case goldenBeetle
    case glitchBug

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .gnat: return "Gnat"
        case .mosquito: return "Mosquito"
        case .moth: return "Moth"
        case .firefly: return "Firefly"
        case .ladybug: return "Ladybug"
        case .dragonfly: return "Dragonfly"
        case .butterfly: return "Butterfly"
        case .bumblebee: return "Bumblebee"
        case .goldenBeetle: return "Golden Beetle ★"
        case .glitchBug: return "Glitch Bug ★"
        }
    }

    public var isSpecial: Bool {
        switch self {
        case .butterfly, .bumblebee, .goldenBeetle, .glitchBug: return true
        default: return false
        }
    }
}

public enum BugState: Equatable, Sendable {
    case flying
    case dragged
    case trapped(nodeIndex: Int)
    case wrapped(progress: Double)
    case eaten(progress: Double)
    case consumed
}

public struct DesktopBug: Equatable, Sendable {
    public let id: Int
    public let kind: BugKind
    public var position: Vec2
    public var velocity: Vec2
    public var state: BugState
    public var wingPhase: Double
    public var struggleTimer: Double
    public var life: Double
    public var wanderPhase: Double
    /// How much silk covers it, 0 to 1.
    public var silk: Double = 0
    /// Turns the spider has rolled it through.
    public var roll: Double = 0
}

public struct BugSystem: Sendable {
    public private(set) var bugs: [DesktopBug] = []
    private var nextId: Int = 1
    private var spawnCooldown: Double = 14.0
    private var rngState: UInt64 = 0x5EED_CAFE_1234_5678

    public init(seed: UInt64 = 0x5EED_CAFE_1234_5678) {
        self.rngState = seed == 0 ? 1 : seed
    }

    private mutating func nextRandomUnit() -> Double {
        // xorshift64*
        var x = rngState
        x ^= x >> 12
        x ^= x << 25
        x ^= x >> 27
        rngState = x
        let v = x &* 2685821657736338717
        return Double(v >> 11) / Double(1 << 53)
    }

    @discardableResult
    public mutating func spawnBug(
        in bounds: Rect2,
        corner: HomeCorner,
        webHub: Vec2,
        waypoints: [Vec2] = [],
        kind: BugKind? = nil,
        reduceMotion: Bool = false
    ) -> DesktopBug {
        let chosenKind: BugKind
        if let kind {
            chosenKind = kind
        } else {
            let r = nextRandomUnit()
            if r < 0.22 {
                chosenKind = .gnat
            } else if r < 0.36 {
                chosenKind = .mosquito
            } else if r < 0.50 {
                chosenKind = .moth
            } else if r < 0.62 {
                chosenKind = .firefly
            } else if r < 0.72 {
                chosenKind = .ladybug
            } else if r < 0.81 {
                chosenKind = .dragonfly
            } else if r < 0.88 {
                chosenKind = .butterfly
            } else if r < 0.94 {
                chosenKind = .bumblebee
            } else if r < 0.975 {
                chosenKind = .goldenBeetle
            } else {
                chosenKind = .glitchBug
            }
        }

        // Enters from the bottom, left, right, or anywhere along the width.
        let targetPoint: Vec2
        if !waypoints.isEmpty {
            let idx = Int(nextRandomUnit() * Double(waypoints.count)) % waypoints.count
            targetPoint = waypoints[idx]
        } else {
            targetPoint = webHub
        }

        let edgeRoll = nextRandomUnit()
        let startPos: Vec2
        if edgeRoll < 0.55 {
            let rx = bounds.minX + 16 + nextRandomUnit() * max(10, bounds.width - 32)
            let ry = corner.isTop ? (bounds.minY + 10) : (bounds.maxY - 10)
            startPos = Vec2(x: rx, y: ry)
        } else if edgeRoll < 0.78 {
            let ry = bounds.minY + 16 + nextRandomUnit() * max(10, bounds.height - 32)
            startPos = Vec2(x: bounds.minX + 10, y: ry)
        } else {
            let ry = bounds.minY + 16 + nextRandomUnit() * max(10, bounds.height - 32)
            startPos = Vec2(x: bounds.maxX - 10, y: ry)
        }

        let dirToTarget = (targetPoint - startPos).normalized
        let speedScale = reduceMotion ? 0.6 : 1.0
        let speed: Double
        switch chosenKind {
        case .gnat: speed = 70
        case .mosquito: speed = 88
        case .moth: speed = 54
        case .firefly: speed = 44
        case .ladybug: speed = 48
        case .dragonfly: speed = 105
        case .butterfly: speed = 46
        case .bumblebee: speed = 58
        case .goldenBeetle: speed = 64
        case .glitchBug: speed = 76
        }

        let bug = DesktopBug(
            id: nextId,
            kind: chosenKind,
            position: startPos,
            velocity: dirToTarget * speed * speedScale,
            state: .flying,
            wingPhase: nextRandomUnit() * 6.28,
            struggleTimer: 0,
            life: 32.0,
            wanderPhase: nextRandomUnit() * 6.28
        )
        nextId += 1
        bugs.append(bug)
        return bug
    }

    public func bugId(at point: Vec2, hitRadius: Double = 24.0) -> Int? {
        let rSq = hitRadius * hitRadius
        return bugs.first(where: { $0.position.distanceSquared(to: point) <= rSq && $0.state != .consumed })?.id
    }

    public mutating func beginDrag(id: Int, at point: Vec2) {
        guard let idx = bugs.firstIndex(where: { $0.id == id }) else { return }
        bugs[idx].state = .dragged
        bugs[idx].position = point
        bugs[idx].velocity = .zero
        bugs[idx].life = max(bugs[idx].life, 25.0)
    }

    public mutating func updateDrag(id: Int, to point: Vec2) {
        guard let idx = bugs.firstIndex(where: { $0.id == id }) else { return }
        bugs[idx].position = point
    }

    @discardableResult
    public mutating func endDrag(id: Int, web: inout WebSystem) -> WebVibrationEvent? {
        guard let idx = bugs.firstIndex(where: { $0.id == id }) else { return nil }
        let pos = bugs[idx].position
        // A bug dropped on the web sticks straight away and plucks the silk, so spiders come over.
        if let snagNode = web.findSnagNode(near: pos, radius: 28.0) {
            bugs[idx].state = .trapped(nodeIndex: snagNode)
            bugs[idx].velocity = .zero
            bugs[idx].struggleTimer = 0.0
            bugs[idx].life = max(bugs[idx].life, 28.0)
            web.pluckNode(snagNode, impulse: Vec2(x: 2.4, y: -2.4))
            return WebVibrationEvent(
                position: web.nodes[snagNode].position,
                intensity: 0.95,
                nodeIndex: snagNode,
                source: .bug
            )
        } else {
            bugs[idx].state = .flying
            bugs[idx].silk = 0
            bugs[idx].velocity = Vec2(x: 20, y: 15)
            return nil
        }
    }

    public mutating func setBugWrapped(id: Int, progress: Double) {
        guard let idx = bugs.firstIndex(where: { $0.id == id }) else { return }
        bugs[idx].state = progress >= 1.0 ? .consumed : .wrapped(progress: progress)
        bugs[idx].life = max(bugs[idx].life, 12.0)
    }

    public mutating func setBugSilk(id: Int, silk: Double, roll: Double) {
        guard let idx = bugs.firstIndex(where: { $0.id == id }) else { return }
        bugs[idx].silk = max(bugs[idx].silk, min(1.0, silk))
        bugs[idx].roll = roll
    }

    /// Holds the prey at the spider's mouth while it shrinks.
    public mutating func setBugEaten(id: Int, progress: Double, mouth: Vec2, roll: Double, dt: Double) {
        guard let idx = bugs.firstIndex(where: { $0.id == id }) else { return }
        bugs[idx].state = progress >= 1.0 ? .consumed : .eaten(progress: progress)
        bugs[idx].position = Vec2.lerp(bugs[idx].position, mouth, t: min(1.0, dt * 14.0))
        bugs[idx].roll = roll
        bugs[idx].life = max(bugs[idx].life, 12.0)
    }

    public mutating func shiftAllCoordinates(by delta: Vec2) {
        for i in bugs.indices {
            bugs[i].position += delta
        }
    }

    public mutating func releaseTrappedBugs() {
        for i in bugs.indices {
            if case .trapped = bugs[i].state {
                bugs[i].state = .flying
            }
        }
    }

    public func nearestTrappedBug(to position: Vec2, excluding claimedIds: Set<Int> = []) -> DesktopBug? {
        var best: DesktopBug? = nil
        var bestDistSq = Double.infinity
        for bug in bugs {
            guard !claimedIds.contains(bug.id) else { continue }
            switch bug.state {
            case .trapped, .wrapped, .eaten:
                let dSq = bug.position.distanceSquared(to: position)
                if dSq < bestDistSq {
                    bestDistSq = dSq
                    best = bug
                }
            default:
                continue
            }
        }
        return best
    }

    public mutating func step(
        dt: Double,
        bounds: Rect2,
        settings: SpiderSettings,
        web: inout WebSystem,
        reduceMotion: Bool = false
    ) -> [WebVibrationEvent] {
        var events: [WebVibrationEvent] = []
        let speedScale = reduceMotion ? 0.6 : 1.0

        if settings.ambientBugsEnabled && bugs.count < 3 {
            spawnCooldown -= dt * max(0.1, settings.bugFrequency)
            if spawnCooldown <= 0 {
                _ = spawnBug(in: bounds, corner: settings.homeCorner, webHub: web.hubPosition, waypoints: web.patrolWaypoints, reduceMotion: reduceMotion)
                spawnCooldown = 16.0 + nextRandomUnit() * 20.0
            }
        }

        for i in (0..<bugs.count).reversed() {
            let wingRate: Double
            switch bugs[i].state {
            case .wrapped(let progress): wingRate = max(0, 1.0 - progress * 1.2)
            case .eaten: wingRate = 0
            default: wingRate = 1
            }
            bugs[i].wingPhase += dt * (bugs[i].kind == .moth ? 26.0 : 42.0) * wingRate
            bugs[i].wanderPhase += dt * 2.8
            bugs[i].life -= dt

            switch bugs[i].state {
            case .flying:
                // Steer gently toward the nearest canopy waypoint or web hub.
                let nearestTarget = web.patrolWaypoints.min(by: {
                    $0.distanceSquared(to: bugs[i].position) < $1.distanceSquared(to: bugs[i].position)
                }) ?? web.hubPosition
                let toWeb = nearestTarget - bugs[i].position
                let dist = toWeb.length
                let desiredDir: Vec2
                if dist > 40 {
                    desiredDir = toWeb.normalized
                } else {
                    desiredDir = Vec2.fromAngle(bugs[i].wanderPhase)
                }
                let jitterMul: Double
                switch bugs[i].kind {
                case .mosquito: jitterMul = 1.1
                case .butterfly: jitterMul = 0.85
                case .glitchBug: jitterMul = 1.35
                default: jitterMul = 0.52
                }
                let jitter = Vec2(
                    x: cos(bugs[i].wanderPhase * 1.9),
                    y: sin(bugs[i].wanderPhase * 2.3)
                ) * jitterMul

                // Dragonflies dart, then hover.
                var speed: Double
                switch bugs[i].kind {
                case .gnat: speed = 68
                case .mosquito: speed = 86
                case .moth: speed = 54
                case .firefly: speed = 44
                case .ladybug: speed = 48
                case .dragonfly:
                    let hover = sin(bugs[i].wanderPhase * 0.9) > 0.45
                    speed = hover ? 10.0 : 112.0
                case .butterfly: speed = 46
                case .bumblebee: speed = 58
                case .goldenBeetle: speed = 62
                case .glitchBug: speed = 74
                }

                if bugs[i].kind == .glitchBug && nextRandomUnit() < 0.035 {
                    bugs[i].position = bounds.clamped(
                        bugs[i].position + Vec2(x: (nextRandomUnit() - 0.5) * 28, y: (nextRandomUnit() - 0.5) * 20),
                        inset: 12
                    )
                }
                let targetVel = (desiredDir + jitter).normalized * speed * speedScale
                bugs[i].velocity = Vec2.lerp(bugs[i].velocity, targetVel, t: min(1.0, dt * 2.5))
                bugs[i].position += bugs[i].velocity * dt

                if let snagNode = web.findSnagNode(near: bugs[i].position, radius: 15.0) {
                    bugs[i].state = .trapped(nodeIndex: snagNode)
                    bugs[i].velocity = .zero
                    bugs[i].struggleTimer = 0.0
                    bugs[i].life = max(bugs[i].life, 25.0)
                    web.pluckNode(snagNode, impulse: Vec2(x: 2.2, y: -2.2))
                    events.append(WebVibrationEvent(
                        position: web.nodes[snagNode].position,
                        intensity: 0.9,
                        nodeIndex: snagNode,
                        source: .bug
                    ))
                } else if bugs[i].life <= 0 || !bounds.contains(bugs[i].position) {
                    bugs.remove(at: i)
                }

            case .trapped(let nodeIndex):
                guard nodeIndex < web.nodes.count else {
                    bugs.remove(at: i)
                    continue
                }
                let nodePos = web.nodes[nodeIndex].position
                bugs[i].struggleTimer += dt
                let shake = Vec2(
                    x: sin(bugs[i].struggleTimer * 36.0) * 1.8,
                    y: cos(bugs[i].struggleTimer * 29.0) * 1.8
                )
                bugs[i].position = nodePos + shake
                web.applyWeight(at: nodePos, radius: 28, forceY: -120, dt: dt)

                // Tug the web now and then so the spider can feel the struggle.
                let tugInterval = (bugs[i].kind == .bumblebee || bugs[i].kind == .butterfly) ? 0.35 : 0.65
                if bugs[i].struggleTimer > tugInterval {
                    bugs[i].struggleTimer = 0
                    let tugScale = (bugs[i].kind == .bumblebee || bugs[i].kind == .butterfly) ? 5.2 : 3.2
                    let tug = Vec2(
                        x: (nextRandomUnit() - 0.5) * tugScale,
                        y: (nextRandomUnit() - 0.5) * tugScale
                    )
                    web.pluckNode(nodeIndex, impulse: tug)
                    events.append(WebVibrationEvent(
                        position: nodePos,
                        intensity: bugs[i].kind == .bumblebee ? 1.0 : 0.85,
                        nodeIndex: nodeIndex,
                        source: .bug
                    ))
                }

                if bugs[i].life <= 0 {
                    bugs.remove(at: i)
                }

            case .dragged:
                // Held under the cursor until released.
                break

            case .wrapped, .eaten:
                // Wrapped bugs expire even if the spider never came back for them.
                if bugs[i].life <= 0 {
                    bugs.remove(at: i)
                }

            case .consumed:
                bugs.remove(at: i)
            }
        }

        return events
    }
}
