import Foundation

public enum WeavePhase: Equatable, Sendable {
    case movingToStart
    case spinningToEnd
}

public enum PeekPhase: Equatable, Sendable {
    case dartingOut
    case hidden
    case peekingBack
}

public enum SpiderActivity: Equatable, Sendable {
    case weaving(strandId: Int, isRepair: Bool, phase: WeavePhase)
    case perched
    case grooming(timer: Double)
    case waving(timer: Double)
    case peeking(edgePos: Vec2, timer: Double, phase: PeekPhase)
    case roaming(target: Vec2)
    case silkPatrol(target: Vec2)
    case investigating(target: Vec2, timer: Double)
    case stalking(target: Vec2, hopCooldown: Double)
    case fleeing(timer: Double)
    case hunting(bugId: Int, wrapProgress: Double)
    case rappelling(anchor: Vec2, targetY: Double, returning: Bool)
    case webZipping(target: Vec2)
    case pendulumSwing(anchor: Vec2, ropeLength: Double, timer: Double)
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

public struct InkRipple: Equatable, Sendable {
    public let position: Vec2
    public var radius: Double
    public let maxRadius: Double
    public var life: Double
    public let maxLife: Double
}

public struct SpiderAgent: Sendable {
    public var position: Vec2
    public var velocity: Vec2 = .zero
    public var heading: Double = 0
    /// Secondary articulated spring angle for the abdomen — lags naturally behind cephalothorax turns!
    public var abdomenAngle: Double = 0
    public var headTilt: Double = 0
    public var eyeSquint: Double = 0
    public var calmOpacity: Double = 1.0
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
    public var inkRipples: [InkRipple] = []
    public var bioPulse: Double = 0

    private var repairDelay: Double = 0
    private var venomCooldown: Double = 0
    private var quirkCooldown: Double = 3.2
    private var shakeCooldown: Double = 0
    private var burstPhase: Double = 0
    private var gentleHoverTimer: Double = 0
    private var rippleCooldown: Double = 0

    public init(position: Vec2, heading: Double = 0) {
        self.position = position
        self.heading = heading
        self.abdomenAngle = heading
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
        if velocity.lengthSquared > 1.0 || hopOffset > 0.1 || isDangling {
            return true
        }
        if !venomProjectiles.isEmpty || !venomSplatters.isEmpty || !inkRipples.isEmpty || bioPulse > 0.05 {
            return true
        }
        if abs(Math2D.normalizeAngle(heading - abdomenAngle)) > 0.03 {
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

    public mutating func updateDangle(to cursor: Vec2, dt: Double = 1.0 / 60.0) {
        guard case .dangling = activity else { return }
        let safeDt = max(1.0 / 240.0, dt)
        let instVel = (cursor - position) / safeDt
        velocity = Vec2.lerp(velocity, instVel, t: 0.45)
        position = cursor
    }

    /// Apple-style velocity handoff: releasing a dragged spider launches it into a real silk pendulum swing!
    public mutating func releaseDangle() {
        guard case .dangling(let anchor) = activity else { return }
        let ropeLen = Math2D.clamp(position.distance(to: anchor), min: 35, max: 240)
        // Clamp fling speed so it swings gracefully without flying off screen
        let clampedSpeed = min(420.0, velocity.length)
        velocity = velocity.length > 1.0 ? velocity.normalized * clampedSpeed : .zero
        activity = .pendulumSwing(anchor: anchor, ropeLength: ropeLen, timer: 1.8)
    }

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
        burstPhase += dt * 6.5
        venomCooldown = max(0, venomCooldown - dt)
        quirkCooldown = max(0, quirkCooldown - dt)
        shakeCooldown = max(0, shakeCooldown - dt)
        rippleCooldown = max(0, rippleCooldown - dt)
        bioPulse = max(0, bioPulse - dt * 1.8)

        stepVenom(dt: dt)
        stepInkRipples(dt: dt)

        // Ink Minimal quirk: smoothly dim when user works fast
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
            abdomenAngle = Math2D.lerpAngle(abdomenAngle, heading, t: min(1.0, dt * 6.0))
            ik.update(
                bodyPosition: position, heading: heading, velocity: .zero,
                species: settings.species, sizeScale: settings.sizeScale,
                posture: .sleeping, dt: dt
            )
            return
        }

        if case .dangling(let anchor) = activity {
            draglineAnchor = anchor
            webZipLineEnd = nil
            lookTarget = cursor
            eyeSquint = Math2D.lerp(eyeSquint, -0.35, t: min(1.0, dt * 8))
            abdomenAngle = Math2D.lerpAngle(abdomenAngle, heading, t: min(1.0, dt * 8.0))
            ik.update(
                bodyPosition: position, heading: heading, velocity: velocity,
                species: settings.species, sizeScale: settings.sizeScale,
                posture: .dangling, dt: dt
            )
            return
        }

        let distToCursor = position.distance(to: cursor)
        let distCursorToHub = cursor.distance(to: web.hubPosition)
        let effectiveCuriosity = Math2D.clamp((settings.curiosity + profile.curiosityBias) * 0.5, min: 0.05, max: 1.0)
        let fleeSpeedThreshold = Math2D.lerp(820.0, 380.0, t: profile.shynessBias * (1.15 - settings.curiosity * 0.5))
        let dangerRadius = 82.0 * settings.sizeScale

        // --- Gentle "boop" hover detection (curious non-threatening cursor right near spider) ---
        if distToCursor < 56 * settings.sizeScale && cursorSpeed < 75 && bounds.contains(cursor) {
            gentleHoverTimer += dt
            if gentleHoverTimer > 0.55 {
                gentleHoverTimer = 0
                if settings.species == .jumpingSpider {
                    activity = .waving(timer: 1.7)
                } else if settings.species == .orbWeaver && shakeCooldown <= 0 {
                    web.shakeWebDefense(intensity: 3.0)
                    shakeCooldown = 2.5
                } else if settings.species == .radioactiveOrigin && venomCooldown <= 0 {
                    bioPulse = 1.0
                }
            }
        } else {
            gentleHoverTimer = max(0, gentleHoverTimer - dt * 2.0)
        }

        // --- Radioactive Origin shoots venom if cursor threatens web or tears it ---
        if profile.shootsVenom && venomCooldown <= 0 {
            let toreWeb = vibrations.contains(where: { $0.source == .tear })
            let threateningWeb = distCursorToHub < web.webRadius * 0.65 && cursorSpeed > 180
            if toreWeb || threateningWeb {
                fireVenom(at: cursor, stats: &stats)
            }
        }

        // 1. High-priority reaction: very hard swipe right over spider -> Spook & Peek-Back off screen edge!
        if distToCursor < dangerRadius && cursorSpeed > fleeSpeedThreshold {
            if settings.species == .inkMinimal {
                let away = (position - cursor).normalized
                spawnInkRipple()
                activity = .roaming(target: bounds.clamped(position + away * 65, inset: 16))
            } else if cursorSpeed > fleeSpeedThreshold * 1.55 && settings.homeCorner.isTop {
                // Dart completely off the top edge, pause, then cautiously peek back out!
                let edgeX = Math2D.clamp(position.x, min: bounds.minX + 36, max: bounds.maxX - 36)
                activity = .peeking(edgePos: Vec2(x: edgeX, y: bounds.maxY + 18), timer: 2.0, phase: .dartingOut)
                draglineAnchor = nil
                webZipLineEnd = nil
            } else if case .fleeing = activity {
                // already fleeing
            } else {
                activity = .fleeing(timer: 1.9)
                draglineAnchor = nil
                webZipLineEnd = nil
            }
        }

        // 2. React to trapped bugs or web vibrations
        if case .fleeing = activity {
            // stay safe
        } else if case .peeking = activity {
            // stay hidden/peeking
        } else if let trappedBug = bugs.nearestTrappedBug(to: position) {
            if case .hunting(let currentId, _) = activity, currentId == trappedBug.id {
                // continue hunting
            } else {
                activity = .hunting(bugId: trappedBug.id, wrapProgress: 0)
            }
        } else if (settings.species == .jumpingSpider || settings.species == .suitSpider),
                  let nearbyFlyingBug = bugs.bugs.first(where: { $0.state == .flying && $0.position.distance(to: position) < 145 }) {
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
        var limbPosture: LimbPosture = .normal
        var allowOutOfBounds = false

        switch activity {
        case .perched:
            idleTimer += dt
            draglineAnchor = nil
            webZipLineEnd = nil

            let hub = web.hubPosition
            if position.distance(to: hub) > 6.0 {
                moveTowardRealistic(hub, speed: profile.walkSpeed * 0.80, useBursts: true, dt: dt, species: settings.species)
            } else {
                velocity = .zero
            }

            let awarenessRadius = max(web.webRadius * 1.5, 220)
            if distToCursor < awarenessRadius && bounds.contains(cursor) {
                lookTarget = cursor
                let targetAngle = (cursor - position).angle
                turnToward(targetAngle, maxRate: 4.5, dt: dt)
                if settings.species == .jumpingSpider {
                    desiredHeadTilt = sin(breathPhase * 1.3) * 0.20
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
                triggerIdleQuirk(bounds: bounds, cursor: cursor, settings: settings, web: web)
            }

        case .grooming(var timer):
            draglineAnchor = nil
            webZipLineEnd = nil
            velocity = .zero
            limbPosture = .grooming
            timer -= dt
            if timer <= 0 {
                activity = .perched
                idleTimer = 0
                quirkCooldown = 6.5
            } else {
                activity = .grooming(timer: timer)
            }

        case .waving(var timer):
            draglineAnchor = nil
            webZipLineEnd = nil
            velocity = .zero
            limbPosture = .waving
            desiredHeadTilt = sin(breathPhase * 3.0) * 0.24
            lookTarget = cursor
            turnToward((cursor - position).angle, maxRate: 7.0, dt: dt)
            timer -= dt
            if timer <= 0 {
                activity = .perched
                idleTimer = 0
            } else {
                activity = .waving(timer: timer)
            }

        case .peeking(let edgePos, var timer, let phase):
            allowOutOfBounds = true
            draglineAnchor = nil
            webZipLineEnd = nil
            switch phase {
            case .dartingOut:
                desiredSquint = -0.35
                let dist = moveTowardRealistic(edgePos, speed: profile.sprintSpeed * 1.15, useBursts: false, dt: dt, species: settings.species)
                if dist < 6.0 {
                    velocity = .zero
                    activity = .peeking(edgePos: edgePos, timer: 1.8, phase: .hidden)
                }
            case .hidden:
                velocity = .zero
                timer -= dt
                if timer <= 0 {
                    // Cautiously peek front legs & eyes back down from the top edge!
                    activity = .peeking(edgePos: Vec2(x: edgePos.x, y: bounds.maxY - 6), timer: 1.6, phase: .peekingBack)
                } else {
                    activity = .peeking(edgePos: edgePos, timer: timer, phase: .hidden)
                }
            case .peekingBack:
                limbPosture = .probing
                lookTarget = cursor
                let dist = moveTowardRealistic(edgePos, speed: profile.walkSpeed * 0.55, useBursts: false, dt: dt, species: settings.species)
                if dist < 5.0 {
                    velocity = .zero
                    turnToward((cursor - position).angle, maxRate: 4.0, dt: dt)
                    timer -= dt
                    if timer <= 0 {
                        activity = .perched
                        idleTimer = 0
                    } else {
                        activity = .peeking(edgePos: edgePos, timer: timer, phase: .peekingBack)
                    }
                }
            }

        case .roaming(let target):
            draglineAnchor = nil
            webZipLineEnd = nil
            lookTarget = target
            let dist = moveTowardRealistic(target, speed: profile.walkSpeed, useBursts: true, dt: dt, species: settings.species)
            if dist < 10.0 {
                velocity = .zero
                activity = .grooming(timer: 2.0)
                idleTimer = 0
                quirkCooldown = 5.5
            }

        case .silkPatrol(let target):
            draglineAnchor = nil
            webZipLineEnd = nil
            limbPosture = .probing
            lookTarget = target
            let dist = moveTowardRealistic(target, speed: profile.walkSpeed * 0.85, useBursts: true, dt: dt, species: settings.species)
            if dist < 10.0 {
                velocity = .zero
                // Pause and groom or inspect along the bridge line before heading back
                activity = .grooming(timer: 1.8)
                idleTimer = 0
                quirkCooldown = 6.0
            }

        case .rappelling(let anchor, let targetY, let returning):
            // Reel-in silk: ONLY drawn above the spider to anchor; vanishes below!
            draglineAnchor = nil
            webZipLineEnd = anchor
            desiredSquint = 0.22
            let target = returning ? anchor : Vec2(x: anchor.x, y: targetY)
            let speed = returning ? profile.sprintSpeed * 0.92 : profile.walkSpeed * 0.82
            lookTarget = target
            let dist = moveTowardRealistic(target, speed: speed, useBursts: false, dt: dt, species: settings.species)
            if dist < 8.0 {
                if returning {
                    webZipLineEnd = nil
                    activity = .perched
                    idleTimer = 0
                    quirkCooldown = 7.5
                } else {
                    activity = .rappelling(anchor: anchor, targetY: targetY, returning: true)
                }
            }

        case .webZipping(let target):
            // Reel-in fix: silk exists ONLY ahead of the spider (spider -> target), vanishing behind!
            draglineAnchor = nil
            webZipLineEnd = target
            desiredSquint = 0.45
            lookTarget = target
            let dist = moveTowardRealistic(target, speed: profile.sprintSpeed * 1.48, useBursts: false, dt: dt, species: settings.species)
            if dist < 10.0 {
                webZipLineEnd = nil
                activity = .perched
                idleTimer = 0
                quirkCooldown = 5.5
            }

        case .pendulumSwing(let anchor, let ropeLength, var timer):
            // Real pendulum physics along silk tether!
            draglineAnchor = nil
            webZipLineEnd = anchor
            limbPosture = .dangling
            desiredSquint = 0.25
            timer -= dt

            // Gravity + air drag
            velocity.y -= 520.0 * dt
            velocity = velocity * (1.0 - min(0.5, dt * 1.4))
            var nextPos = position + velocity * dt

            // Constrain to taut silk tether from anchor
            let toSpider = nextPos - anchor
            let dist = toSpider.length
            if dist > ropeLength && dist > 1e-4 {
                let normal = toSpider / dist
                nextPos = anchor + normal * ropeLength
                let radialVel = velocity.dot(normal)
                if radialVel > 0 {
                    velocity -= normal * radialVel
                }
            }

            position = bounds.clamped(nextPos, inset: 10)
            let targetHeading = (anchor - position).angle
            turnToward(targetHeading, maxRate: 8.0, dt: dt)
            lookTarget = anchor

            if timer <= 0 || (velocity.length < 18 && timer < 1.2) {
                // Reel cleanly back up the silk line to the anchor!
                activity = .webZipping(target: anchor)
            } else {
                activity = .pendulumSwing(anchor: anchor, ropeLength: ropeLength, timer: timer)
            }

        case .weaving(let strandId, let isRepair, let phase):
            guard strandId < web.strands.count else {
                activity = .perched
                break
            }
            let strand = web.strands[strandId]
            let posA = web.nodes[strand.a].position
            let posB = web.nodes[strand.b].position
            let weaveSpeed = profile.walkSpeed * 1.32

            switch phase {
            case .movingToStart:
                draglineAnchor = nil
                webZipLineEnd = nil
                lookTarget = posA
                if moveTowardRealistic(posA, speed: weaveSpeed, useBursts: false, dt: dt, species: settings.species) < 6.5 {
                    activity = .weaving(strandId: strandId, isRepair: isRepair, phase: .spinningToEnd)
                    draglineAnchor = posA
                }
            case .spinningToEnd:
                draglineAnchor = posA
                webZipLineEnd = nil
                lookTarget = posB
                if moveTowardRealistic(posB, speed: weaveSpeed * 0.92, useBursts: false, dt: dt, species: settings.species) < 6.5 {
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
            limbPosture = .probing
            desiredSquint = 0.35
            lookTarget = target
            timer -= dt
            let dist = moveTowardRealistic(target, speed: profile.sprintSpeed * 0.88, useBursts: true, dt: dt, species: settings.species)
            if dist < 15.0 {
                velocity = .zero
                turnToward((cursor - position).angle, maxRate: 6.5, dt: dt)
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
            limbPosture = .probing
            desiredSquint = 0.55
            lookTarget = cursor

            if !bounds.contains(cursor) {
                activity = .perched
                idleTimer = 0
                break
            }

            if distToCursor < 32 {
                velocity = .zero
                turnToward((cursor - position).angle, maxRate: 7.5, dt: dt)
                if settings.species == .jumpingSpider {
                    desiredHeadTilt = 0.24
                }
                if cursorSpeed > 240 {
                    activity = .fleeing(timer: 1.4)
                }
            } else {
                let creepTarget = cursor + (position - cursor).normalized * 34.0
                let stalkSpeed = profile.walkSpeed * (profile.canHop ? 1.08 : 0.80)
                _ = moveTowardRealistic(creepTarget, speed: stalkSpeed, useBursts: true, dt: dt, species: settings.species)

                hopCooldown -= dt
                if profile.canHop && hopCooldown <= 0 && distToCursor < 115 && distToCursor > 44 && hopOffset == 0 {
                    hopVelocity = 128.0
                    hopCooldown = 1.9
                }
                activity = .stalking(target: cursor, hopCooldown: hopCooldown)
            }

        case .fleeing(var timer):
            desiredSquint = -0.35
            let retreat = web.retreatPosition
            draglineAnchor = nil
            webZipLineEnd = nil
            lookTarget = retreat
            timer -= dt
            let dist = moveTowardRealistic(retreat, speed: profile.sprintSpeed, useBursts: false, dt: dt, species: settings.species)
            if dist < 10.0 {
                velocity = .zero
                turnToward((cursor - position).angle, maxRate: 6.0, dt: dt)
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
            if profile.canWebZip && position.distance(to: bug.position) > 22 {
                webZipLineEnd = bug.position
            } else {
                webZipLineEnd = nil
            }
            let huntSpeed = profile.canWebZip ? profile.sprintSpeed * 1.25 : profile.sprintSpeed
            let dist = moveTowardRealistic(bug.position, speed: huntSpeed, useBursts: false, dt: dt, species: settings.species)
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

        // Smooth secondary spring lag on the abdomen behind cephalothorax heading
        abdomenAngle = Math2D.lerpAngle(abdomenAngle, heading, t: min(1.0, dt * 6.5))
        eyeSquint = Math2D.lerp(eyeSquint, desiredSquint, t: min(1.0, dt * 7.0))
        headTilt = Math2D.lerp(headTilt, desiredHeadTilt, t: min(1.0, dt * 6.0))

        if !allowOutOfBounds {
            position = bounds.clamped(position, inset: 10)
        }

        if hopOffset == 0 && !allowOutOfBounds {
            web.applyWeight(at: position, radius: 30 * settings.sizeScale, forceY: -100 * settings.sizeScale, dt: dt)
        }

        ik.update(
            bodyPosition: position,
            heading: heading,
            velocity: velocity,
            species: settings.species,
            sizeScale: settings.sizeScale,
            posture: limbPosture,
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
        let roll = abs(sin(breathPhase * 7.31 + Double(position.x) * 0.03))

        // 1. Grooming (all species occasionally groom their front legs!)
        if roll < 0.24 {
            activity = .grooming(timer: 2.2)
            idleTimer = 0
            quirkCooldown = 7.0
            return
        }

        // 2. Patrol along top-edge bridge silk lines or visit secondary satellite web!
        if !web.bridgeWaypoints.isEmpty && roll < 0.56 {
            let idx = Int(roll * 100.0) % web.bridgeWaypoints.count
            let wp = web.bridgeWaypoints[idx]
            if profile.canWebZip {
                // Suit Spider swings or web-zips across the top bar!
                if roll < 0.40 {
                    let swingAnchor = Vec2(x: (position.x + wp.x) * 0.5, y: bounds.maxY - 6)
                    let rope = Math2D.clamp(position.distance(to: swingAnchor), min: 50, max: 180)
                    velocity = Vec2(x: (wp.x > position.x ? 220 : -220), y: -40)
                    activity = .pendulumSwing(anchor: swingAnchor, ropeLength: rope, timer: 1.5)
                } else {
                    activity = .webZipping(target: wp)
                }
            } else {
                activity = .silkPatrol(target: wp)
            }
            idleTimer = 0
            quirkCooldown = 6.5
            return
        }

        // 3. Species signature idle quirks
        if profile.canRappel && settings.homeCorner.isTop {
            let dropDist = min(145.0, bounds.height * 0.48)
            let targetY = max(bounds.minY + 35, position.y - dropDist)
            activity = .rappelling(anchor: position, targetY: targetY, returning: false)
            idleTimer = 0
            quirkCooldown = 9.0
        } else if profile.canWebZip && bounds.width > 380 {
            let farX = abs(position.x - bounds.minX) > abs(position.x - bounds.maxX)
                ? bounds.minX + 60
                : bounds.maxX - 60
            activity = .webZipping(target: Vec2(x: farX, y: bounds.maxY - 40))
            idleTimer = 0
            quirkCooldown = 7.5
        } else if settings.species == .jumpingSpider && bounds.width > 360 {
            let patrolX = bounds.minX + 45 + (bounds.width - 90) * (0.5 + 0.42 * sin(breathPhase * 3.7))
            let patrolY = settings.homeCorner.isTop ? bounds.maxY - 26 : bounds.minY + 26
            activity = .roaming(target: Vec2(x: patrolX, y: patrolY))
            idleTimer = 0
            quirkCooldown = 6.0
        } else {
            quirkCooldown = 5.0
        }
    }

    private mutating func turnToward(_ targetAngle: Double, maxRate: Double, dt: Double) {
        let diff = Math2D.normalizeAngle(targetAngle - heading)
        let maxStep = maxRate * dt
        let step = Math2D.clamp(diff, min: -maxStep, max: maxStep)
        heading = Math2D.normalizeAngle(heading + step)
    }

    /// Realistic arachnid locomotion: turns before accelerating, moves in organic scuttle micro-bursts with subtle lateral sway.
    @discardableResult
    private mutating func moveTowardRealistic(
        _ target: Vec2,
        speed: Double,
        useBursts: Bool,
        dt: Double,
        species: SpiderSpecies
    ) -> Double {
        let delta = target - position
        let dist = delta.length
        guard dist > 1e-4 else {
            velocity = .zero
            return 0
        }

        let dir = delta / dist
        let targetAngle = dir.angle
        let angleError = abs(Math2D.normalizeAngle(targetAngle - heading))

        // Turn with natural angular velocity (fast enough to feel crisp, slow enough to pivot-step!)
        let maxTurnRate = species == .inkMinimal ? 7.5 : 10.5
        turnToward(targetAngle, maxRate: maxTurnRate, dt: dt)

        // Ink Minimal emits a delicate fading ripple on sharp turns
        if species == .inkMinimal && angleError > 0.9 && rippleCooldown <= 0 {
            spawnInkRipple()
        }

        // Turn-before-accelerate: slow forward speed when facing away from target so it pivots cleanly!
        let alignFactor = Math2D.clamp(1.0 - (angleError / 1.45), min: 0.14, max: 1.0)

        // Organic scuttle micro-burst cadence (pulsed speed instead of flat robotic glide)
        let burstFactor: Double
        if useBursts && species != .inkMinimal {
            let pulse = 0.5 + 0.5 * sin(burstPhase)
            burstFactor = 0.42 + 0.72 * pow(pulse, 0.75)
        } else {
            burstFactor = 1.0
        }

        let effectiveSpeed = speed * alignFactor * burstFactor
        let stepDist = min(dist, effectiveSpeed * dt)

        // Subtle lateral body sway synced to stride
        let sway = (useBursts && dist > 16) ? dir.perpendicular() * (sin(burstPhase * 2.0) * 0.45) : .zero
        let moveVec = dir * stepDist + sway * min(1.0, dt * 15.0)
        velocity = moveVec / max(1e-5, dt)
        position += moveVec
        return max(0, dist - stepDist)
    }

    private mutating func spawnInkRipple() {
        rippleCooldown = 0.55
        if inkRipples.count < 6 {
            inkRipples.append(InkRipple(position: position, radius: 5, maxRadius: 24, life: 0.85, maxLife: 0.85))
        }
    }

    private mutating func stepInkRipples(dt: Double) {
        for i in (0..<inkRipples.count).reversed() {
            inkRipples[i].life -= dt
            if inkRipples[i].life <= 0 {
                inkRipples.remove(at: i)
            } else {
                let p = 1.0 - (inkRipples[i].life / inkRipples[i].maxLife)
                inkRipples[i].radius = Math2D.lerp(5, inkRipples[i].maxRadius, t: p)
            }
        }
    }

    private mutating func stepVenom(dt: Double) {
        for i in (0..<venomProjectiles.count).reversed() {
            venomProjectiles[i].life -= dt
            venomProjectiles[i].position += venomProjectiles[i].velocity * dt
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
}
