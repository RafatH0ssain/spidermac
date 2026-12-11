import Foundation

public enum WeavePhase: Equatable, Sendable {
    case movingToStart
    case spinningToEnd
}

public enum SpiderActivity: Equatable, Sendable {
    case weaving(strandId: Int, isRepair: Bool, phase: WeavePhase)
    case perched
    case roaming(target: Vec2)
    case investigating(target: Vec2, timer: Double)
    case stalking(target: Vec2, hopCooldown: Double)
    case fleeing(timer: Double)
    case hunting(bugId: Int, wrapProgress: Double)
    case rappelling(anchor: Vec2, targetY: Double, returning: Bool)
    case webZipping(target: Vec2, anchor: Vec2)
    case dangling(anchor: Vec2)
    case sleeping
}

public struct VenomProjectile: Equatable, Sendable {
    public var position: Vec2
    public var velocity: Vec2
    public var target: Vec2
    public var life: Double
}

public struct VenomSplatter: Equatable, Sendable {
    public let position: Vec2
    public let radius: Double
    public var life: Double
    public let maxLife: Double
}

public struct SpiderAgent: Sendable {
    public var position: Vec2
    public var velocity: Vec2 = .zero
    public var heading: Double = 0
    public var headTilt: Double = 0
    public var eyeSquint: Double = 0 // -0.35 wide (startled), 0 neutral, +0.55 narrowed (stalking/hunting)
    public var calmOpacity: Double = 1.0 // Ink Minimal dims softly when user works fast
    public var lookTarget: Vec2
    public var activity: SpiderActivity = .perched
    public var ik: SpiderIK = SpiderIK()
    public var breathPhase: Double = 0
    public var draglineAnchor: Vec2? = nil
    public var webZipLineEnd: Vec2? = nil
    public var hopOffset: Double = 0
    public var hopVelocity: Double = 0
    public var idleTimer: Double = 0

    public var venomProjectiles: [VenomProjectile] = []
    public var venomSplatters: [VenomSplatter] = []
    public var bioPulse: Double = 0 // Radioactive Origin flare on venom shot / spidey sense

    private var repairDelay: Double = 0
    private var venomCooldown: Double = 0
    private var quirkCooldown: Double = 3.5
    private var shakeCooldown: Double = 0

    public init(position: Vec2, heading: Double = 0) {
        self.position = position
        self.heading = heading
        self.lookTarget = position + Vec2.fromAngle(heading, length: 40)
    }

    public var isDangling: Bool {
        if case .dangling = activity { return true }
        return false
    }

    public var isSleeping: Bool {
        if case .sleeping = activity { return true }
        return false
    }

    public var isMoving: Bool {
        if velocity.lengthSquared > 1.2 || hopOffset > 0.1 || isDangling {
            return true
        }
        if !venomProjectiles.isEmpty || !venomSplatters.isEmpty || bioPulse > 0.05 {
            return true
        }
        switch activity {
        case .perched, .sleeping:
            return false
        default:
            return true
        }
    }

    public mutating func beginDangle(at cursor: Vec2, anchor: Vec2) {
        activity = .dangling(anchor: anchor)
        draglineAnchor = anchor
        webZipLineEnd = nil
        position = cursor
        velocity = .zero
    }

    public mutating func updateDangle(to cursor: Vec2) {
        guard case .dangling = activity else { return }
        velocity = (cursor - position) * 10.0
        position = cursor
    }

    public mutating func releaseDangle() {
        guard case .dangling = activity else { return }
        activity = .fleeing(timer: 1.4)
    }

    /// Fires a burst of glowing radioactive venom droplets toward a threatening cursor.
    public mutating func fireVenom(at target: Vec2, stats: inout SpiderStats) {
        let dir = (target - position).normalized
        guard dir.lengthSquared > 0.01 else { return }
        heading = dir.angle
        bioPulse = 1.0
        venomCooldown = 1.8
        stats.venomShots += 1

        for spread in [-0.14, 0.0, 0.14] {
            let shotDir = dir.rotated(by: spread)
            let speed = 380.0 + abs(spread) * 180.0
            venomProjectiles.append(VenomProjectile(
                position: position + shotDir * 8.0,
                velocity: shotDir * speed,
                target: target + shotDir.perpendicular() * (spread * 55.0),
                life: 0.85
            ))
        }
    }

    public mutating func step(
        dt: Double,
        bounds: Rect2,
        cursor: Vec2,
        cursorSpeed: Double,
        vibrations: [WebVibrationEvent],
        settings: SpiderSettings,
        web: inout WebSystem,
        bugs: inout BugSystem,
        stats: inout SpiderStats
    ) {
        let profile = settings.species.profile
        breathPhase += dt * 2.2
        venomCooldown = max(0, venomCooldown - dt)
        quirkCooldown = max(0, quirkCooldown - dt)
        shakeCooldown = max(0, shakeCooldown - dt)
        bioPulse = max(0, bioPulse - dt * 1.8)

        stepVenom(dt: dt)

        // Ink Minimal quirk: smoothly dim when user is actively moving fast, brighten when calm
        if profile.autoDimsOnWork {
            let targetOpacity = cursorSpeed > 320 ? 0.22 : 1.0
            calmOpacity = Math2D.lerp(calmOpacity, targetOpacity, t: min(1.0, dt * 3.5))
        } else {
            calmOpacity = 1.0
        }

        // Hop arc physics
        if hopOffset > 0 || hopVelocity > 0 {
            hopOffset += hopVelocity * dt
            hopVelocity -= 420.0 * dt
            if hopOffset <= 0 {
                hopOffset = 0
                hopVelocity = 0
            }
        }

        if settings.isPaused {
            activity = .sleeping
            velocity = .zero
            ik.update(
                bodyPosition: position, heading: heading, velocity: .zero,
                species: settings.species, sizeScale: settings.sizeScale,
                isDangling: false, isSleeping: true, dt: dt
            )
            return
        }

        if case .dangling(let anchor) = activity {
            draglineAnchor = anchor
            lookTarget = cursor
            eyeSquint = Math2D.lerp(eyeSquint, -0.35, t: min(1.0, dt * 8))
            ik.update(
                bodyPosition: position, heading: heading, velocity: velocity,
                species: settings.species, sizeScale: settings.sizeScale,
                isDangling: true, isSleeping: false, dt: dt
            )
            return
        }

        let distToCursor = position.distance(to: cursor)
        let distCursorToHub = cursor.distance(to: web.hubPosition)
        let effectiveCuriosity = Math2D.clamp((settings.curiosity + profile.curiosityBias) * 0.5, min: 0.05, max: 1.0)
        let fleeSpeedThreshold = Math2D.lerp(820.0, 380.0, t: profile.shynessBias * (1.15 - settings.curiosity * 0.5))
        let dangerRadius = 82.0 * settings.sizeScale

        // --- Species Quirk 4: Radioactive Origin shoots venom if cursor threatens web or tears it! ---
        if profile.shootsVenom && venomCooldown <= 0 {
            let toreWeb = vibrations.contains(where: { $0.source == .tear })
            let threateningWeb = distCursorToHub < web.webRadius * 0.65 && cursorSpeed > 180
            if toreWeb || threateningWeb {
                fireVenom(at: cursor, stats: &stats)
            }
        }

        // 1. High-priority reaction: fast cursor swipe nearby
        if distToCursor < dangerRadius && cursorSpeed > fleeSpeedThreshold {
            if settings.species == .inkMinimal {
                // Ink Minimal never panics—glides calmly aside
                let away = (position - cursor).normalized
                activity = .roaming(target: bounds.clamped(position + away * 65, inset: 16))
            } else if case .fleeing = activity {
                // already fleeing
            } else {
                activity = .fleeing(timer: 1.9)
                draglineAnchor = web.retreatPosition
                webZipLineEnd = nil
            }
        }

        // 2. React to trapped bugs or web vibrations
        if case .fleeing = activity {
            // stay safe while startled
        } else if let trappedBug = bugs.nearestTrappedBug(to: position) {
            if case .hunting(let currentId, _) = activity, currentId == trappedBug.id {
                // continue hunting
            } else {
                activity = .hunting(bugId: trappedBug.id, wrapProgress: 0)
            }
        } else if settings.species == .jumpingSpider || settings.species == .suitSpider,
                  let nearbyFlyingBug = bugs.bugs.first(where: { $0.state == .flying && $0.position.distance(to: position) < 145 }) {
            // Jumping Spider & Suit Spider actively hunt nearby flying bugs!
            if case .hunting = activity {
                // already hunting
            } else {
                activity = .hunting(bugId: nearbyFlyingBug.id, wrapProgress: 0)
            }
        } else if let strongest = vibrations.max(by: { $0.intensity < $1.intensity }) {
            switch strongest.source {
            case .tear:
                repairDelay = 2.6
                if profile.shootsVenom && venomCooldown <= 0 {
                    fireVenom(at: cursor, stats: &stats)
                }
                if profile.shynessBias > 0.5 && distToCursor < 140 {
                    activity = .fleeing(timer: 1.6)
                } else {
                    activity = .investigating(target: strongest.position, timer: 2.2)
                }
            case .cursor:
                if strongest.intensity > 0.16 {
                    // Orb Weaver defense quirk: shakes the web back when plucked!
                    if settings.species == .orbWeaver && shakeCooldown <= 0 {
                        web.shakeWebDefense(intensity: 3.4)
                        shakeCooldown = 2.4
                    }
                    if case .hunting = activity {
                        // don't interrupt meal
                    } else {
                        activity = .investigating(target: strongest.position, timer: 2.0)
                    }
                }
            case .bug:
                activity = .investigating(target: strongest.position, timer: 2.5)
            }
        }

        // 3. State Machine Execution
        var desiredSquint = 0.0
        var desiredHeadTilt = 0.0

        switch activity {
        case .perched:
            idleTimer += dt
            draglineAnchor = nil
            webZipLineEnd = nil

            let hub = web.hubPosition
            if position.distance(to: hub) > 6.0 {
                moveToward(hub, speed: profile.walkSpeed * 0.78, dt: dt)
            } else {
                velocity = .zero
            }

            let awarenessRadius = max(web.webRadius * 1.5, 220)
            if distToCursor < awarenessRadius {
                lookTarget = cursor
                let targetAngle = (cursor - position).angle
                heading = Math2D.lerpAngle(heading, targetAngle, t: min(1.0, dt * 4.5))
                if settings.species == .jumpingSpider {
                    // Curious jumping spider head tilt!
                    desiredHeadTilt = sin(breathPhase * 1.3) * 0.18
                }
                if distToCursor < awarenessRadius * 0.85 && distToCursor > 44 && cursorSpeed < 220 && effectiveCuriosity > 0.45 && idleTimer > 0.65 {
                    activity = .stalking(target: cursor, hopCooldown: 0.7)
                    idleTimer = 0
                }
            } else {
                lookTarget = position + Vec2.fromAngle(heading, length: 50)
            }

            if repairDelay > 0 { repairDelay -= dt }

            if let nextUnbuilt = web.nextStrandToBuild(), idleTimer > 0.3 {
                activity = .weaving(strandId: nextUnbuilt, isRepair: false, phase: .movingToStart)
                idleTimer = 0
            } else if repairDelay <= 0, let nextTorn = web.nextStrandToRepair(), idleTimer > 0.7 {
                activity = .weaving(strandId: nextTorn, isRepair: true, phase: .movingToStart)
                idleTimer = 0
            } else if quirkCooldown <= 0 && idleTimer > 2.2 {
                // Trigger species-specific idle territory quirks!
                triggerIdleQuirk(bounds: bounds, cursor: cursor, settings: settings, web: web)
            }

        case .roaming(let target):
            draglineAnchor = nil
            webZipLineEnd = nil
            lookTarget = target
            let dist = moveToward(target, speed: profile.walkSpeed, dt: dt)
            if dist < 10.0 {
                velocity = .zero
                activity = .perched
                idleTimer = 0
                quirkCooldown = 5.0
            }

        case .rappelling(let anchor, let targetY, let returning):
            draglineAnchor = anchor
            webZipLineEnd = nil
            desiredSquint = 0.25
            let target = returning ? anchor : Vec2(x: anchor.x, y: targetY)
            let speed = returning ? profile.sprintSpeed * 0.9 : profile.walkSpeed * 0.85
            lookTarget = target
            let dist = moveToward(target, speed: speed, dt: dt)
            if dist < 8.0 {
                if returning {
                    draglineAnchor = nil
                    activity = .perched
                    idleTimer = 0
                    quirkCooldown = 7.0
                } else {
                    // Pause briefly dangling on silk line, then climb back up
                    activity = .rappelling(anchor: anchor, targetY: targetY, returning: true)
                }
            }

        case .webZipping(let target, let anchor):
            draglineAnchor = anchor
            webZipLineEnd = target
            desiredSquint = 0.45
            lookTarget = target
            let dist = moveToward(target, speed: profile.sprintSpeed * 1.45, dt: dt)
            if dist < 10.0 {
                draglineAnchor = nil
                webZipLineEnd = nil
                activity = .perched
                idleTimer = 0
                quirkCooldown = 5.5
            }

        case .weaving(let strandId, let isRepair, let phase):
            guard strandId < web.strands.count else {
                activity = .perched
                break
            }
            let strand = web.strands[strandId]
            let posA = web.nodes[strand.a].position
            let posB = web.nodes[strand.b].position
            let weaveSpeed = profile.walkSpeed * 1.35

            switch phase {
            case .movingToStart:
                draglineAnchor = nil
                lookTarget = posA
                if moveToward(posA, speed: weaveSpeed, dt: dt) < 6.5 {
                    activity = .weaving(strandId: strandId, isRepair: isRepair, phase: .spinningToEnd)
                    draglineAnchor = posA
                }
            case .spinningToEnd:
                draglineAnchor = posA
                lookTarget = posB
                if moveToward(posB, speed: weaveSpeed, dt: dt) < 6.5 {
                    if isRepair {
                        web.repairStrand(strandId)
                        stats.strandsRepaired += 1
                    } else {
                        web.markStrandBuilt(strandId)
                        stats.strandsSpun += 1
                    }
                    draglineAnchor = nil
                    if !isRepair, let nextId = web.nextStrandToBuild() {
                        activity = .weaving(strandId: nextId, isRepair: false, phase: .movingToStart)
                    } else if isRepair, let nextTorn = web.nextStrandToRepair() {
                        activity = .weaving(strandId: nextTorn, isRepair: true, phase: .movingToStart)
                    } else {
                        activity = .perched
                        idleTimer = 0
                    }
                }
            }

        case .investigating(let target, var timer):
            draglineAnchor = nil
            webZipLineEnd = nil
            desiredSquint = 0.35
            lookTarget = target
            timer -= dt
            let dist = moveToward(target, speed: profile.sprintSpeed * 0.88, dt: dt)
            if dist < 15.0 {
                velocity = .zero
                heading = Math2D.lerpAngle(heading, (cursor - position).angle, t: min(1.0, dt * 6.5))
                if distToCursor < 52 && cursorSpeed > 180 {
                    activity = .fleeing(timer: 1.4)
                    break
                }
            }
            if timer <= 0 {
                activity = .perched
                idleTimer = 0
            } else {
                activity = .investigating(target: target, timer: timer)
            }

        case .stalking(_, var hopCooldown):
            draglineAnchor = nil
            webZipLineEnd = nil
            desiredSquint = 0.55
            lookTarget = cursor

            if !bounds.contains(cursor) {
                activity = .perched
                idleTimer = 0
                break
            }

            if distToCursor < 32 {
                velocity = .zero
                heading = Math2D.lerpAngle(heading, (cursor - position).angle, t: min(1.0, dt * 8.0))
                if settings.species == .jumpingSpider {
                    desiredHeadTilt = 0.22
                }
                if cursorSpeed > 240 {
                    activity = .fleeing(timer: 1.4)
                }
            } else {
                let creepTarget = cursor + (position - cursor).normalized * 34.0
                let stalkSpeed = profile.walkSpeed * (profile.canHop ? 1.08 : 0.80)
                _ = moveToward(creepTarget, speed: stalkSpeed, dt: dt)

                hopCooldown -= dt
                if profile.canHop && hopCooldown <= 0 && distToCursor < 115 && distToCursor > 44 && hopOffset == 0 {
                    hopVelocity = 125.0
                    hopCooldown = 1.9
                }
                activity = .stalking(target: cursor, hopCooldown: hopCooldown)
            }

        case .fleeing(var timer):
            desiredSquint = -0.35 // Wide-eyed startled!
            let retreat = web.retreatPosition
            draglineAnchor = retreat
            webZipLineEnd = nil
            lookTarget = retreat
            timer -= dt
            let dist = moveToward(retreat, speed: profile.sprintSpeed, dt: dt)
            if dist < 10.0 {
                velocity = .zero
                draglineAnchor = nil
                heading = Math2D.lerpAngle(heading, (cursor - position).angle, t: min(1.0, dt * 6.0))
                if timer <= 0 {
                    activity = .perched
                    idleTimer = 0
                } else {
                    activity = .fleeing(timer: timer)
                }
            } else {
                activity = .fleeing(timer: timer)
            }

        case .hunting(let bugId, var wrapProgress):
            desiredSquint = 0.60
            draglineAnchor = nil
            guard let bug = bugs.bugs.first(where: { $0.id == bugId }) else {
                webZipLineEnd = nil
                activity = .perched
                idleTimer = 0
                break
            }
            lookTarget = bug.position
            // Suit Spider web-snipes flying bugs with a visible taut silk shot!
            if profile.canWebZip && position.distance(to: bug.position) > 22 {
                webZipLineEnd = bug.position
            } else {
                webZipLineEnd = nil
            }
            let huntSpeed = profile.canWebZip ? profile.sprintSpeed * 1.25 : profile.sprintSpeed
            let dist = moveToward(bug.position, speed: huntSpeed, dt: dt)
            if dist < 15.0 {
                velocity = .zero
                webZipLineEnd = nil
                heading = Math2D.normalizeAngle(heading + dt * 10.0)
                wrapProgress += dt * 0.85
                bugs.setBugWrapped(id: bugId, progress: wrapProgress)
                if wrapProgress >= 1.0 {
                    stats.bugsCaught += 1
                    if settings.species == .orbWeaver {
                        web.addCachedCocoon(near: bug.position)
                    }
                    activity = .perched
                    idleTimer = 0
                } else {
                    activity = .hunting(bugId: bugId, wrapProgress: wrapProgress)
                }
            } else {
                activity = .hunting(bugId: bugId, wrapProgress: wrapProgress)
            }

        case .dangling, .sleeping:
            break
        }

        eyeSquint = Math2D.lerp(eyeSquint, desiredSquint, t: min(1.0, dt * 7.0))
        headTilt = Math2D.lerp(headTilt, desiredHeadTilt, t: min(1.0, dt * 6.0))
        position = bounds.clamped(position, inset: 10)

        if hopOffset == 0 {
            web.applyWeight(at: position, radius: 30 * settings.sizeScale, forceY: -100 * settings.sizeScale, dt: dt)
        }

        ik.update(
            bodyPosition: position,
            heading: heading,
            velocity: velocity,
            species: settings.species,
            sizeScale: settings.sizeScale,
            isDangling: false,
            isSleeping: false,
            dt: dt
        )
    }

    private mutating func triggerIdleQuirk(
        bounds: Rect2,
        cursor: Vec2,
        settings: SpiderSettings,
        web: WebSystem
    ) {
        let profile = settings.species.profile
        if profile.canRappel && settings.homeCorner.isTop {
            // Radioactive Origin: rappel down from top edge on a vertical silk line!
            let dropDist = min(145.0, bounds.height * 0.45)
            let targetY = max(bounds.minY + 35, position.y - dropDist)
            activity = .rappelling(anchor: position, targetY: targetY, returning: false)
            idleTimer = 0
            quirkCooldown = 9.0
        } else if profile.canWebZip && bounds.width > 420 {
            // Suit Spider: web-zip across the top territory!
            let farX = abs(position.x - bounds.minX) > abs(position.x - bounds.maxX)
                ? bounds.minX + 60
                : bounds.maxX - 60
            let zipTarget = Vec2(x: farX, y: bounds.maxY - 42)
            activity = .webZipping(target: zipTarget, anchor: position)
            idleTimer = 0
            quirkCooldown = 8.0
        } else if settings.species == .jumpingSpider && bounds.width > 380 {
            // Jumping Spider: patrol curiously along the top edge of the territory
            let patrolX = bounds.minX + 45 + (bounds.width - 90) * (0.5 + 0.42 * sin(breathPhase * 3.7))
            let patrolY = settings.homeCorner.isTop ? bounds.maxY - 26 : bounds.minY + 26
            activity = .roaming(target: Vec2(x: patrolX, y: patrolY))
            idleTimer = 0
            quirkCooldown = 6.5
        } else {
            quirkCooldown = 5.0
        }
    }

    private mutating func stepVenom(dt: Double) {
        for i in (0..<venomProjectiles.count).reversed() {
            venomProjectiles[i].life -= dt
            venomProjectiles[i].position += venomProjectiles[i].velocity * dt
            // Slight gravity arc
            venomProjectiles[i].velocity.y -= 180.0 * dt
            let hitTarget = venomProjectiles[i].position.distance(to: venomProjectiles[i].target) < 14.0
            if hitTarget || venomProjectiles[i].life <= 0 {
                let p = venomProjectiles[i].position
                venomProjectiles.remove(at: i)
                if venomSplatters.count < 18 {
                    venomSplatters.append(VenomSplatter(position: p, radius: 4.5, life: 2.2, maxLife: 2.2))
                    venomSplatters.append(VenomSplatter(position: p + Vec2(x: 6, y: -4), radius: 2.4, life: 1.8, maxLife: 1.8))
                    venomSplatters.append(VenomSplatter(position: p + Vec2(x: -5, y: 5), radius: 2.0, life: 1.6, maxLife: 1.6))
                }
            }
        }

        for i in (0..<venomSplatters.count).reversed() {
            venomSplatters[i].life -= dt
            if venomSplatters[i].life <= 0 {
                venomSplatters.remove(at: i)
            }
        }
    }

    @discardableResult
    private mutating func moveToward(_ target: Vec2, speed: Double, dt: Double) -> Double {
        let delta = target - position
        let dist = delta.length
        guard dist > 1e-4 else {
            velocity = .zero
            return 0
        }
        let stepDist = min(dist, speed * dt)
        let dir = delta / dist
        velocity = dir * (stepDist / max(1e-5, dt))
        position += dir * stepDist
        heading = Math2D.lerpAngle(heading, dir.angle, t: min(1.0, dt * 10.5))
        return dist - stepDist
    }
}
