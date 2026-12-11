import Foundation

public enum WeavePhase: Equatable, Sendable {
    case movingToStart
    case spinningToEnd
}

public enum SpiderActivity: Equatable, Sendable {
    case weaving(strandId: Int, isRepair: Bool, phase: WeavePhase)
    case perched
    case investigating(target: Vec2, timer: Double)
    case stalking(target: Vec2, hopCooldown: Double)
    case fleeing(timer: Double)
    case hunting(bugId: Int, wrapProgress: Double)
    case dangling(anchor: Vec2)
    case sleeping
}

public struct SpiderAgent: Sendable {
    public var position: Vec2
    public var velocity: Vec2 = .zero
    public var heading: Double = 0
    public var lookTarget: Vec2
    public var activity: SpiderActivity = .perched
    public var ik: SpiderIK = SpiderIK()
    public var breathPhase: Double = 0
    public var draglineAnchor: Vec2? = nil
    public var hopOffset: Double = 0
    public var hopVelocity: Double = 0
    public var idleTimer: Double = 0
    private var repairDelay: Double = 0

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
        if velocity.lengthSquared > 1.5 || hopOffset > 0.1 || isDangling {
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

        // Update vertical hop arc (Jumping / Radioactive / Suit spiders)
        if hopOffset > 0 || hopVelocity > 0 {
            hopOffset += hopVelocity * dt
            hopVelocity -= 380.0 * dt
            if hopOffset <= 0 {
                hopOffset = 0
                hopVelocity = 0
            }
        }

        if settings.isPaused {
            activity = .sleeping
            velocity = .zero
            ik.update(
                bodyPosition: position,
                heading: heading,
                velocity: .zero,
                species: settings.species,
                sizeScale: settings.sizeScale,
                isDangling: false,
                isSleeping: true,
                dt: dt
            )
            return
        }

        // If user is currently dragging/dangling the spider, only update IK flail
        if case .dangling(let anchor) = activity {
            draglineAnchor = anchor
            lookTarget = cursor
            ik.update(
                bodyPosition: position,
                heading: heading,
                velocity: velocity,
                species: settings.species,
                sizeScale: settings.sizeScale,
                isDangling: true,
                isSleeping: false,
                dt: dt
            )
            return
        }

        let distToCursor = position.distance(to: cursor)
        let effectiveCuriosity = Math2D.clamp((settings.curiosity + profile.curiosityBias) * 0.5, min: 0.05, max: 1.0)
        let fleeSpeedThreshold = Math2D.lerp(760.0, 360.0, t: profile.shynessBias * (1.15 - settings.curiosity * 0.5))
        let dangerRadius = 85.0 * settings.sizeScale

        // 1. High-priority reaction: fast cursor swipe nearby -> flee to corner retreat
        if distToCursor < dangerRadius && cursorSpeed > fleeSpeedThreshold {
            if case .fleeing = activity {
                // already fleeing
            } else {
                activity = .fleeing(timer: 2.2)
                draglineAnchor = web.retreatPosition
            }
        }

        // 2. React to web vibrations (bug struggle takes top priority over cursor pluck)
        if case .fleeing = activity {
            // stay safe while startled
        } else if let trappedBug = bugs.nearestTrappedBug(to: position) {
            if case .hunting(let currentId, _) = activity, currentId == trappedBug.id {
                // continue hunting same bug
            } else {
                activity = .hunting(bugId: trappedBug.id, wrapProgress: 0)
            }
        } else if let strongest = vibrations.max(by: { $0.intensity < $1.intensity }) {
            switch strongest.source {
            case .tear:
                // Tear startles shy spiders, makes bold ones rush to inspect
                if profile.shynessBias > 0.52 && distToCursor < 150 {
                    activity = .fleeing(timer: 1.8)
                } else {
                    activity = .investigating(target: strongest.position, timer: 2.4)
                }
                repairDelay = 3.0
            case .cursor:
                if strongest.intensity > 0.18 {
                    if case .hunting = activity {
                        // don't interrupt a meal
                    } else {
                        activity = .investigating(target: strongest.position, timer: 2.2)
                    }
                }
            case .bug:
                activity = .investigating(target: strongest.position, timer: 2.5)
            }
        }

        // 3. Execute current state machine
        switch activity {
        case .perched:
            idleTimer += dt
            draglineAnchor = nil

            // Gently settle toward hub position
            let hub = web.hubPosition
            let hubDist = position.distance(to: hub)
            if hubDist > 6.0 {
                moveToward(hub, speed: profile.walkSpeed * 0.75, dt: dt)
            } else {
                velocity = .zero
            }

            // Track cursor with eyes & slight body turn if nearby
            let awarenessRadius = web.webRadius * 1.45
            if distToCursor < awarenessRadius {
                lookTarget = cursor
                let targetAngle = (cursor - position).angle
                heading = Math2D.lerpAngle(heading, targetAngle, t: min(1.0, dt * 4.0))

                // If cursor lingers slowly near the web, stalk it based on curiosity
                if distToCursor < web.webRadius * 1.15 && distToCursor > 44 && cursorSpeed < 240 && effectiveCuriosity > 0.45 && idleTimer > 0.6 {
                    activity = .stalking(target: cursor, hopCooldown: 0.7)
                    idleTimer = 0
                }
            } else {
                lookTarget = position + Vec2.fromAngle(heading, length: 50)
            }

            // Check if there are unbuilt strands or torn strands waiting for repair
            if repairDelay > 0 {
                repairDelay -= dt
            }
            if let nextUnbuilt = web.nextStrandToBuild(), idleTimer > 0.35 {
                activity = .weaving(strandId: nextUnbuilt, isRepair: false, phase: .movingToStart)
                idleTimer = 0
            } else if repairDelay <= 0, let nextTorn = web.nextStrandToRepair(), idleTimer > 0.8 {
                activity = .weaving(strandId: nextTorn, isRepair: true, phase: .movingToStart)
                idleTimer = 0
            }

        case .weaving(let strandId, let isRepair, let phase):
            guard strandId < web.strands.count else {
                activity = .perched
                break
            }
            let strand = web.strands[strandId]
            let posA = web.nodes[strand.a].position
            let posB = web.nodes[strand.b].position
            let weaveSpeed = profile.walkSpeed * 1.25

            switch phase {
            case .movingToStart:
                draglineAnchor = nil
                lookTarget = posA
                if moveToward(posA, speed: weaveSpeed, dt: dt) < 6.0 {
                    activity = .weaving(strandId: strandId, isRepair: isRepair, phase: .spinningToEnd)
                    draglineAnchor = posA
                }
            case .spinningToEnd:
                draglineAnchor = posA
                lookTarget = posB
                if moveToward(posB, speed: weaveSpeed * 0.92, dt: dt) < 6.0 {
                    if isRepair {
                        web.repairStrand(strandId)
                        stats.strandsRepaired += 1
                    } else {
                        web.markStrandBuilt(strandId)
                        stats.strandsSpun += 1
                    }
                    draglineAnchor = nil
                    // Chain immediately to the next strand if building fresh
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
            lookTarget = target
            timer -= dt
            let dist = moveToward(target, speed: profile.sprintSpeed * 0.88, dt: dt)
            if dist < 16.0 {
                velocity = .zero
                heading = Math2D.lerpAngle(heading, (cursor - position).angle, t: min(1.0, dt * 6.0))
                // Realized it's a giant cursor -> back off or stalk
                if distToCursor < 55 && cursorSpeed > 180 {
                    activity = .fleeing(timer: 1.5)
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
            lookTarget = cursor
            let maxRoam = web.webRadius * (profile.prefersHammock ? 1.55 : 1.15)
            let distFromCorner = cursor.distance(to: web.cornerAnchor)

            if distFromCorner > maxRoam || distToCursor < 32 {
                if distToCursor < 32 {
                    // Close enough—pause and watch curiously
                    velocity = .zero
                    heading = Math2D.lerpAngle(heading, (cursor - position).angle, t: min(1.0, dt * 8.0))
                    if cursorSpeed > 260 {
                        activity = .fleeing(timer: 1.6)
                    }
                } else {
                    activity = .perched
                    idleTimer = 0
                }
            } else {
                // Creep toward cursor; jumping/spider-man variants can do playful little hops
                let creepTarget = cursor + (position - cursor).normalized * 36.0
                let stalkSpeed = profile.walkSpeed * (profile.canHop ? 1.05 : 0.78)
                _ = moveToward(creepTarget, speed: stalkSpeed, dt: dt)

                hopCooldown -= dt
                if profile.canHop && hopCooldown <= 0 && distToCursor < 110 && distToCursor > 45 && hopOffset == 0 {
                    hopVelocity = 115.0
                    hopCooldown = 2.0
                }
                activity = .stalking(target: cursor, hopCooldown: hopCooldown)
            }

        case .fleeing(var timer):
            let retreat = web.retreatPosition
            draglineAnchor = retreat
            lookTarget = retreat
            timer -= dt
            let dist = moveToward(retreat, speed: profile.sprintSpeed, dt: dt)
            if dist < 10.0 {
                velocity = .zero
                draglineAnchor = nil
                // Turn back to watch the screen from safety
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
            draglineAnchor = nil
            guard let bug = bugs.bugs.first(where: { $0.id == bugId }) else {
                activity = .perched
                idleTimer = 0
                break
            }
            lookTarget = bug.position
            let dist = moveToward(bug.position, speed: profile.sprintSpeed, dt: dt)
            if dist < 14.0 {
                velocity = .zero
                // Spin rapidly around the bug to wrap it in silk
                heading = Math2D.normalizeAngle(heading + dt * 9.5)
                wrapProgress += dt * 0.75
                bugs.setBugWrapped(id: bugId, progress: wrapProgress)
                if wrapProgress >= 1.0 {
                    stats.bugsCaught += 1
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

        // Clamp spider safely inside screen bounds
        position = bounds.clamped(position, inset: 8)

        // Apply spider's physical weight to the web so strands sag subtly beneath it
        if hopOffset == 0 {
            web.applyWeight(at: position, radius: 34 * settings.sizeScale, forceY: -140 * settings.sizeScale, dt: dt)
        }

        // Update 8-leg IK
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
        heading = Math2D.lerpAngle(heading, dir.angle, t: min(1.0, dt * 10.0))
        return dist - stepDist
    }
}
