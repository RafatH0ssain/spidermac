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
        case .goldenBeetle: return "Golden Beetle"
        case .glitchBug: return "Glitch Bug"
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
    public var heading: Double = 0
    /// How hard it is beating its wings, 0 to 1. Trapped bugs struggle in bouts.
    public var exertion: Double = 1
    public var hasWings = true
    /// Spat out by a spider, which leaves it alone from then on.
    public var isRejected = false
    var trappedTime: Double = 0
    /// Cannot stick to the web again until this runs out.
    var slipTimer: Double = 0
    var hasDefended = false
}

/// Something a bug leaves behind: wing scales, dropped wings, a drained husk.
public struct BugDebris: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case scale, wing, husk, drop, puff, cube, stonePuff
    }
    public let kind: Kind
    public let bug: BugKind
    public var position: Vec2
    public var velocity: Vec2
    public var angle: Double
    public var spin: Double
    public var silk: Double = 0
    public var life: Double
    public let maxLife: Double
    var cubeGroundY: Double? = nil
    var hasBounced = false
}

extension DesktopBug {
    /// Brightness of a firefly's lamp, 0 to 1.
    public var fireflyGlow: Double {
        switch state {
        case .wrapped, .eaten:
            // Wrapped males fall back to slow single pulses.
            return pow(max(0, sin(life * 2.2)), 2) * 0.75
        case .trapped:
            return 0.35 + 0.65 * abs(sin(life * 6.0))
        default:
            return pow(max(0, sin(wanderPhase * 0.9)), 3)
        }
    }
}

public struct BugSystem: Sendable {
    public private(set) var bugs: [DesktopBug] = []
    public private(set) var debris: [BugDebris] = []
    private var nextId: Int = 1
    private var spawnCooldown: Double = 14.0
    /// Seconds left in which bugs come more often, so a new user soon sees her hunt.
    public var livelyTimeLeft: Double = 0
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
        let speed = BugHabits.habits(of: chosenKind).speed

        let bug = DesktopBug(
            id: nextId,
            kind: chosenKind,
            position: startPos,
            velocity: dirToTarget * speed * speedScale,
            state: .flying,
            wingPhase: nextRandomUnit() * 6.28,
            struggleTimer: 0,
            life: 32.0,
            wanderPhase: nextRandomUnit() * 6.28,
            heading: dirToTarget.angle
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
        if !bugs[idx].isRejected, let snagNode = web.findSnagNode(near: pos, radius: 28.0) {
            bugs[idx].state = .trapped(nodeIndex: snagNode)
            bugs[idx].velocity = .zero
            bugs[idx].struggleTimer = 0.0
            bugs[idx].trappedTime = 0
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
            bugs[idx].life = max(bugs[idx].life, 10.0)
            bugs[idx].silk = 0
            bugs[idx].exertion = 1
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
        bugs[idx].position = Vec2.lerp(bugs[idx].position, mouth, t: min(1.0, dt * 14.0))
        bugs[idx].roll = roll
        bugs[idx].life = max(bugs[idx].life, 12.0)
        if progress > 0.3 && bugs[idx].hasWings {
            // Wings have nothing in them, so they get cut off and dropped.
            bugs[idx].hasWings = false
            switch bugs[idx].kind {
            case .moth, .butterfly, .dragonfly:
                for side in [-1.0, 1.0] { shed(.wing, from: bugs[idx], drift: Vec2(x: side * 11, y: 4), life: 2.6) }
            default: break
            }
        }
        if progress >= 1.0 {
            bugs[idx].state = .consumed
            shed(.husk, from: bugs[idx], drift: Vec2(x: 3, y: 0), life: 2.2)
        } else {
            bugs[idx].state = .eaten(progress: progress)
        }
    }

    /// Puts prey exactly where the spider's legs are holding it.
    public mutating func holdBug(id: Int, at point: Vec2) {
        guard let idx = bugs.firstIndex(where: { $0.id == id }) else { return }
        bugs[idx].position = point
    }

    /// The bug's answer to being tapped: ladybugs bleed a foul yellow drop, beetles spray.
    public mutating func defendBug(id: Int) {
        guard let idx = bugs.firstIndex(where: { $0.id == id }), !bugs[idx].hasDefended else { return }
        bugs[idx].hasDefended = true
        switch bugs[idx].kind {
        case .ladybug:
            for side in [-1.0, 1.0] { shed(.drop, from: bugs[idx], drift: Vec2(x: side * 7, y: 2), life: 1.6) }
        case .goldenBeetle:
            for k in 0..<5 { shed(.puff, from: bugs[idx], drift: Vec2.fromAngle(bugs[idx].heading + Double(k - 2) * 0.35, length: 34), life: 0.9) }
        default: break
        }
    }

    /// Knocks prey free and gives the spider time for a follow-up hit.
    public mutating func knockBackBug(id: Int, from spiderPosition: Vec2, distance: Double, within bounds: Rect2) {
        guard let idx = bugs.firstIndex(where: { $0.id == id }) else { return }
        let origin = bugs[idx].position
        let away = origin - spiderPosition
        let direction = away.lengthSquared > 0.0001 ? away.normalized : Vec2.fromAngle(bugs[idx].heading, length: 1)
        let knockDistance = max(0, distance)
        var displacement = bounds.clamped(origin + direction * knockDistance, inset: 12) - origin
        if displacement.lengthSquared < 0.0001 && knockDistance > 0 {
            // Slide along an edge when the direct knock is already outside.
            let inward = (bounds.center - origin).normalized
            for candidate in [direction.perpendicular(), direction.perpendicular() * -1, inward] {
                let next = bounds.clamped(origin + candidate * knockDistance, inset: 12)
                let candidateDisplacement = next - origin
                let gainsDistance = next.distanceSquared(to: spiderPosition) > origin.distanceSquared(to: spiderPosition)
                if candidateDisplacement.lengthSquared > 0.0001 && gainsDistance {
                    displacement = candidateDisplacement
                    break
                }
            }
        }
        bugs[idx].position = origin + displacement
        let velocityDirection = displacement.lengthSquared > 0.0001 ? displacement.normalized : direction
        bugs[idx].velocity = velocityDirection * min(120, max(55, knockDistance * 4))
        bugs[idx].state = .flying
        bugs[idx].exertion = 1
        bugs[idx].struggleTimer = 0
        bugs[idx].trappedTime = 0
        bugs[idx].slipTimer = max(bugs[idx].slipTimer, 1.6)
        bugs[idx].life = max(bugs[idx].life, 4.0)
    }

    /// The glitch bug skips away once. Returns false if it already has.
    public mutating func blinkBug(id: Int, within bounds: Rect2, usesSilk: Bool = true) -> Bool {
        guard let idx = bugs.firstIndex(where: { $0.id == id }), !bugs[idx].hasDefended else { return false }
        bugs[idx].hasDefended = true
        bugs[idx].silk = usesSilk ? 0.15 : 0
        bugs[idx].position = bounds.clamped(
            bugs[idx].position + Vec2.fromAngle(nextRandomUnit() * 2 * .pi, length: 20),
            inset: 30
        )
        return true
    }

    /// Bursts prey into a short-lived shower of cubes.
    public mutating func consumeBugWithCubes(id: Int, within bounds: Rect2) {
        guard let idx = bugs.firstIndex(where: { $0.id == id }) else { return }
        bugs[idx].state = .consumed
        var source = bugs[idx]
        source.position = bounds.clamped(source.position, inset: 2)
        let groundY = Math2D.clamp(source.position.y - 8, min: bounds.minY + 2, max: bounds.maxY - 2)
        let count = 8 + Int(nextRandomUnit() * 5)
        for i in 0..<count {
            let angle = (Double(i) + 0.15 + nextRandomUnit() * 0.7) / Double(count) * 2 * .pi
            let speed = 34 + nextRandomUnit() * 22
            let drift = Vec2(x: cos(angle) * speed, y: sin(angle) * speed * 0.35 + 22)
            shed(.cube, from: source, drift: drift, life: 0.9)
            debris[debris.count - 1].cubeGroundY = groundY
        }
    }

    /// Four stone cells kicked out from an impact.
    public mutating func emitStonePuff(at point: Vec2) {
        for i in 0..<4 {
            let angle = Double(i) * .pi * 0.5 + .pi * 0.25
            let drift = Vec2.fromAngle(angle, length: 14 + Double(i % 2) * 4)
            shed(.stonePuff, bug: .gnat, at: point, heading: 0, silk: 0, drift: drift, life: 0.45)
        }
    }

    /// Lets go of prey that tastes bad. It flies off.
    public mutating func rejectBug(id: Int, away direction: Double) {
        guard let idx = bugs.firstIndex(where: { $0.id == id }) else { return }
        bugs[idx].isRejected = true
        bugs[idx].state = .flying
        bugs[idx].exertion = 1
        bugs[idx].velocity = Vec2.fromAngle(direction, length: 40)
        bugs[idx].life = 9.0
    }

    private mutating func shed(_ kind: BugDebris.Kind, from bug: DesktopBug, drift: Vec2, life: Double) {
        shed(kind, bug: bug.kind, at: bug.position, heading: bug.heading, silk: bug.silk, drift: drift, life: life)
    }

    private mutating func shed(_ kind: BugDebris.Kind, bug: BugKind, at point: Vec2, heading: Double, silk: Double, drift: Vec2, life: Double) {
        if debris.count >= 24 { debris.removeFirst() }
        debris.append(BugDebris(
            kind: kind,
            bug: bug,
            position: point,
            velocity: drift,
            angle: heading + (nextRandomUnit() - 0.5) * 1.2,
            spin: (nextRandomUnit() - 0.5) * 5.0,
            silk: silk,
            life: life,
            maxLife: life
        ))
    }

    private mutating func stepDebris(dt: Double, bounds: Rect2) {
        guard !debris.isEmpty else { return }
        for i in debris.indices {
            debris[i].life -= dt
            switch debris[i].kind {
            case .puff, .stonePuff:
                debris[i].velocity = debris[i].velocity * max(0, 1.0 - dt * 4.0)
            case .scale, .wing:
                // Light things flutter down.
                debris[i].velocity.x += cos(debris[i].life * 5.0 + debris[i].angle) * 40.0 * dt
                debris[i].velocity.y = Math2D.lerp(debris[i].velocity.y, debris[i].kind == .wing ? -20.0 : -11.0, t: min(1, dt * 2.0))
            case .husk, .drop:
                debris[i].velocity.y -= 60.0 * dt
            case .cube:
                debris[i].velocity.y -= 180.0 * dt
            }
            debris[i].position += debris[i].velocity * dt
            debris[i].angle += debris[i].spin * dt
            if debris[i].kind == .cube {
                let groundY = Math2D.clamp(debris[i].cubeGroundY ?? bounds.minY + 2, min: bounds.minY + 1, max: bounds.maxY - 1)
                debris[i].cubeGroundY = groundY
                if !debris[i].hasBounced && debris[i].position.y <= groundY && debris[i].velocity.y < 0 {
                    // One small bounce, then the cube stays on the ground.
                    debris[i].position.y = groundY
                    debris[i].velocity.y = abs(debris[i].velocity.y) * 0.42
                    debris[i].velocity.x *= 0.68
                    debris[i].hasBounced = true
                } else if debris[i].hasBounced && debris[i].position.y < groundY {
                    debris[i].position.y = groundY
                    debris[i].velocity.y = 0
                }
                debris[i].position.x = Math2D.clamp(debris[i].position.x, min: bounds.minX + 1, max: bounds.maxX - 1)
            }
        }
        debris.removeAll { $0.life <= 0 }
    }

    public mutating func shiftAllCoordinates(by delta: Vec2) {
        for i in bugs.indices {
            bugs[i].position += delta
        }
        for i in debris.indices {
            debris[i].position += delta
            if let groundY = debris[i].cubeGroundY { debris[i].cubeGroundY = groundY + delta.y }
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
            var interval = Math2D.clamp(settings.ambientBugInterval, min: 1.0, max: 600.0)
            if livelyTimeLeft > 0, interval == SpiderSettings.usualBugInterval {
                interval = 25
            }
            livelyTimeLeft = max(0, livelyTimeLeft - dt)
            if spawnCooldown > interval {
                spawnCooldown = interval
            }
            spawnCooldown -= dt * max(0.1, settings.bugFrequency)
            if spawnCooldown <= 0 {
                _ = spawnBug(in: bounds, corner: settings.homeCorner, webHub: web.hubPosition, waypoints: web.patrolWaypoints, reduceMotion: reduceMotion)
                spawnCooldown = interval
            }
        }

        stepDebris(dt: dt, bounds: bounds)

        for i in (0..<bugs.count).reversed() {
            let habits = BugHabits.habits(of: bugs[i].kind)
            switch bugs[i].state {
            case .wrapped(let progress): bugs[i].exertion = max(0, 1.0 - progress * 1.5)
            case .eaten: bugs[i].exertion = 0
            case .flying, .dragged: bugs[i].exertion = 1
            default: break
            }
            bugs[i].wingPhase += dt * habits.wingRate * bugs[i].exertion
            bugs[i].slipTimer = max(0, bugs[i].slipTimer - dt)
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
                let phase = bugs[i].wanderPhase
                var speed = habits.speed
                var heading = desiredDir
                switch bugs[i].kind {
                case .gnat:
                    // Tight zigzags.
                    heading = heading + Vec2(x: cos(phase * 4.7), y: sin(phase * 5.9)) * 1.1
                case .mosquito:
                    // Hangs, drifts, bobs.
                    speed *= 0.65 + 0.45 * sin(phase * 0.7)
                    heading = heading + Vec2(x: cos(phase * 1.3) * 0.5, y: sin(phase * 2.6) * 0.9)
                case .moth:
                    // Loops around its target.
                    heading = heading.rotated(by: sin(phase * 0.55) * 1.35) + Vec2(x: cos(phase * 2.9), y: sin(phase * 3.7)) * 0.6
                case .butterfly:
                    // A few flaps up, a glide down.
                    let flapping = sin(phase * 1.15) > -0.2
                    speed *= flapping ? 1.1 : 0.75
                    heading = heading + Vec2(x: 0, y: flapping ? 0.75 : -0.65) + Vec2(x: cos(phase * 1.7) * 0.4, y: 0)
                case .firefly:
                    // Dips, then swoops up as it flashes.
                    let lit = bugs[i].fireflyGlow
                    speed *= 0.7 + 0.5 * lit
                    heading = heading + Vec2(x: cos(phase * 0.8) * 0.5, y: lit > 0.3 ? 0.9 : -0.35)
                case .ladybug:
                    heading = heading + Vec2(x: cos(phase * 2.1), y: sin(phase * 1.7)) * 0.3
                case .dragonfly:
                    // Darts, then hovers.
                    if sin(phase * 0.9) > 0.45 { speed = 10.0 }
                    heading = heading + Vec2(x: cos(phase * 1.9), y: sin(phase * 2.3)) * 0.4
                case .bumblebee:
                    // A straight line with a slow sway.
                    heading = heading + heading.perpendicular() * (sin(phase * 1.5) * 0.45)
                case .goldenBeetle:
                    heading = heading + heading.perpendicular() * 0.35
                case .glitchBug:
                    heading = heading + Vec2(x: cos(phase * 1.9), y: sin(phase * 2.3)) * 1.35
                }
                if bugs[i].isRejected { heading = Vec2(x: cos(phase * 0.6) * 0.5, y: settings.homeCorner.isTop ? -1 : 1) }

                if bugs[i].kind == .glitchBug && nextRandomUnit() < 0.035 {
                    bugs[i].position = bounds.clamped(
                        bugs[i].position + Vec2(x: (nextRandomUnit() - 0.5) * 28, y: (nextRandomUnit() - 0.5) * 20),
                        inset: 12
                    )
                }
                let targetVel = heading.normalized * speed * speedScale
                bugs[i].velocity = Vec2.lerp(bugs[i].velocity, targetVel, t: min(1.0, dt * 2.5))
                bugs[i].position += bugs[i].velocity * dt
                if bugs[i].velocity.length > 14 {
                    bugs[i].heading = Math2D.lerpAngle(bugs[i].heading, bugs[i].velocity.angle, t: min(1.0, dt * 7.0))
                }

                if !bugs[i].isRejected, bugs[i].slipTimer <= 0, let snagNode = web.findSnagNode(near: bugs[i].position, radius: 15.0) {
                    bugs[i].state = .trapped(nodeIndex: snagNode)
                    bugs[i].velocity = .zero
                    bugs[i].struggleTimer = 0.0
                    bugs[i].trappedTime = 0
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
                bugs[i].trappedTime += dt
                // Fights in bouts, hardest when it first hits.
                let bout = 0.5 + 0.5 * sin(bugs[i].trappedTime * 1.9 + Double(bugs[i].id))
                let fighting = bugs[i].trappedTime < 1.2 || bout < habits.stamina
                bugs[i].exertion = Math2D.lerp(bugs[i].exertion, fighting ? 1.0 : 0.06, t: min(1.0, dt * 7.0))
                let time = bugs[i].trappedTime * habits.thrashRate
                let size = habits.thrash * bugs[i].exertion * (reduceMotion ? 0.4 : 1.0)
                bugs[i].position = nodePos + Vec2(x: sin(time), y: cos(time * 0.81)) * size
                bugs[i].heading += cos(time * 0.37) * size * 0.9 * dt
                web.applyWeight(at: nodePos, radius: 28, forceY: -120, dt: dt)

                // Tug the web now and then so the spider can feel the struggle.
                if bugs[i].struggleTimer > habits.tugEvery && fighting {
                    bugs[i].struggleTimer = 0
                    web.pluckNode(nodeIndex, impulse: Vec2(
                        x: (nextRandomUnit() - 0.5) * habits.tug,
                        y: (nextRandomUnit() - 0.5) * habits.tug
                    ))
                    events.append(WebVibrationEvent(
                        position: nodePos,
                        intensity: min(1.0, 0.7 + habits.tug * 0.06),
                        nodeIndex: nodeIndex,
                        source: .bug
                    ))
                    if bugs[i].kind == .moth || bugs[i].kind == .butterfly {
                        // Loose scales stick to the silk instead of the wing, so now and then one gets away.
                        if !reduceMotion { shed(.scale, from: bugs[i], drift: Vec2(x: (nextRandomUnit() - 0.5) * 20, y: 3), life: 1.8) }
                        if bugs[i].trappedTime > 5.0 && nextRandomUnit() < 0.07 {
                            bugs[i].state = .flying
                            bugs[i].slipTimer = 3.0
                            bugs[i].velocity = Vec2.fromAngle(nextRandomUnit() * 2 * .pi, length: habits.speed)
                        }
                    }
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

    /// Gently steers nearby flying bugs toward a bioluminescent lure point.
    public mutating func lureFlyingBugs(toward target: Vec2, radius: Double, strength: Double, dt: Double) {
        for i in bugs.indices where bugs[i].state == .flying {
            let delta = target - bugs[i].position
            let dist = delta.length
            if dist > 18 && dist < radius {
                bugs[i].velocity += delta.normalized * (strength * dt)
            }
        }
    }
}
