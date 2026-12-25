import Foundation

public struct SpiderAgent: Sendable {
    public let agentIndex: Int
    public let personalitySeed: Double
    public let speedFactor: Double
    public let scaleMultiplier: Double

    public var position: Vec2
    public var velocity: Vec2 = .zero
    public var heading: Double = 0
    public var abdomenAngle: Double = 0
    public var headTilt: Double = 0
    public var eyeSquint: Double = 0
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
    public var hairPuffs: [HairPuff] = []
    public var enderParticles: [EnderParticle] = []
    public var isotopeMotes: [IsotopeMote] = []
    public var bioPulse: Double = 0
    /// When true (Ender Blocky), vanishes and reappears with purple particles instead of jumping.
    public var teleportsInsteadOfJumping: Bool = false
    /// When true (Cave Blocky), spits Minecraft-style pixelated poison droplets at threats.
    public var spitsBlockyVenom: Bool = false
    /// Distinguishes the 3 curated variants of any species (0 = classic, 1 = alt 1, 2 = alt 2).
    public var variantIndex: Int = 0
    /// Distinguishes Origami Spider variants (classic, shadow fold, gilded crane).
    public var suitVariant: SuitVariant = .classic
    /// 1.0 = fully visible, ~0.12 = Stealth Crimson active camouflage.
    public var cloakAlpha: Double = 1.0
    /// 0..1 decaying crimson-gold bio-electric crackle for Stealth Crimson.
    public var venomStrikePulse: Double = 0
    /// 0..1 decaying dark tendril surge for Symbiote Black.
    public var symbioteSurge: Double = 0
    /// 0..1 smoothly decaying post-arrival materialization shimmer for Warp.
    public var warpArrivePulse: Double = 0
    /// Preserves hunted bug ownership across a hop leap so colony-mates don't steal the same prey.
    private var leapHuntBugId: Int? = nil

    /// 0 with the fangs closed, 1 fully open.
    public var fangSpread: Double = 0
    /// How busy the pedipalps are, 0 to 1.
    public var palpActivity: Double = 0
    public var palpPhase: Double = 0
    /// Abdomen swell from the sucking stomach, -1 to 1.
    public var pump: Double = 0
    /// Grows over a meal and fades slowly afterwards.
    public var fullness: Double = 0
    /// True while silk runs from the spinnerets to the back feet.
    public var isCombingSilk = false
    /// Rendering-only stop-motion pose. Simulation positions stay continuous.
    public private(set) var displayPose: SpiderDisplayPose? = nil

    private var repairDelay: Double = 0
    private var venomCooldown: Double = 0
    private var quirkCooldown: Double = 3.5
    private var socialCooldown: Double = 6.0
    private var stalkCooldown: Double = 0
    private var shakeCooldown: Double = 0
    private var gentleHoverTimer: Double = 0
    private var greetCooldown: Double = 0
    private var greetWait: Double = 0
    private static let greetRange = 240.0
    private var puffCooldown: Double = 0
    /// How visible the Crane is once she has settled.
    private static let restingCloak = 0.34
    private var isotopeCooldown: Double = 0
    private var stalkStationaryTimer: Double = 0
    private var moveStallTimer: Double = 0
    private var lastMoveCheckPos: Vec2 = .zero
    private var travelOrbitTimer: Double = 0
    private var bestTargetDist: Double = .greatestFiniteMagnitude
    private var orbitPathLength: Double = 0
    private var orbitWindowTimer: Double = 0
    private var orbitWindowStartPos: Vec2 = .zero
    private var currentOtherSpiders: [Vec2] = []
    private var currentAvoidRadius: Double = 46.0
    private var currentBounds: Rect2 = Rect2(x: 0, y: 0, width: 400, height: 400)
    private var currentNotchRect: Rect2? = nil
    private var currentSafeMargin: Double = 14.0
    private var weavingEndpoints: (strandId: Int, start: Int, end: Int)? = nil
    private var headingAim: Double?
    private var headingAimTimer: Double = 0
    private var wrappingFacingAngle: Double?
    private var strideClock: Double = 0
    /// Set when it was dropped or wandered far from its web.
    public private(set) var isHeadingHome = false
    /// Accumulated seconds spent outside the web/territory (resets to 0 when back on web).
    public private(set) var timeOutsideWeb: Double = 0
    private var homingLegs = 0
    private var reactionDelay: Double = 0
    private var reactionBugId: Int?
    private var reactionTarget: Vec2?
    private var reactionIsHunt = false
    private var reactionTimer = 2.5
    private var perchedTimingFactor = 1.0
    private var displayPoseClock = 0.0
    private var pounceBugId: Int? = nil
    private var pounceHitCount = 0
    private var headTurnTimer = 0.0
    private var headTurnStep = 0.0

    public init(position: Vec2, heading: Double = 0, agentIndex: Int = 0) {
        self.agentIndex = agentIndex
        self.personalitySeed = Double(agentIndex) * 1.6180339887 + 0.23
        self.speedFactor = agentIndex == 0 ? 1.0 : (agentIndex % 2 == 1 ? 0.90 : 1.12)
        self.scaleMultiplier = agentIndex == 0 ? 1.0 : (agentIndex == 1 ? 0.92 : 0.85)
        self.position = position
        self.heading = heading
        self.abdomenAngle = heading
        self.lookTarget = position + Vec2.fromAngle(heading, length: 40)
        // Stagger the timers so spiders of one species do not move in lockstep.
        self.breathPhase = Double(agentIndex) * 2.17 + 0.31
        self.quirkCooldown = 1.1 + Double(agentIndex) * 2.15
        self.idleTimer = Double(agentIndex) * 0.65
    }

    public var isDangling: Bool {
        if case .dangling = activity { return true }
        return false
    }

    /// The bug this spider is after or eating.
    public var preyId: Int? {
        switch activity {
        case .hunting(let bugId, _), .pouncing(let bugId, _, _, _, _, _, _), .feeding(let bugId, _, _): return bugId
        case .leaping: return leapHuntBugId
        default: return nil
        }
    }

    public var isLeaping: Bool {
        switch activity {
        case .leaping, .pouncing: return true
        default: return false
        }
    }

    /// True while Warp has vanished mid-teleport between departure and arrival.
    public var isVanished: Bool {
        guard teleportsInsteadOfJumping && !ik.holdsPoseStill else { return false }
        switch activity {
        case .leaping(_, _, let progress, _, _),
             .pouncing(_, _, _, let progress, _, _, _):
            return progress >= 0 && progress < 1.0
        default:
            return false
        }
    }

    /// Active Warp phase info (progress < 0 is phase-charge; 0..<1 is departure/transit/materialize).
    public var warpState: (start: Vec2, target: Vec2, progress: Double)? {
        guard teleportsInsteadOfJumping && !ik.holdsPoseStill else { return nil }
        switch activity {
        case .leaping(let start, let target, let progress, _, _),
             .pouncing(_, let start, let target, let progress, _, _, _):
            return (start, target, progress)
        default:
            return nil
        }
    }

    public var isSleeping: Bool {
        if case .sleeping = activity { return true }
        return false
    }

    public var isMoving: Bool {
        if velocity.lengthSquared > 1.0 || hopOffset > 0.1 || hopVelocity > 0 || isDangling || isWindowPatrolling {
            return true
        }
        if !venomProjectiles.isEmpty || !venomSplatters.isEmpty || !hairPuffs.isEmpty || !enderParticles.isEmpty || !isotopeMotes.isEmpty || bioPulse > 0.05 || venomStrikePulse > 0.05 || symbioteSurge > 0.05 || warpArrivePulse > 0.02 || isVanished {
            return true
        }
        if headingAim != nil || headTurnTimer > 0 || abs(Math2D.normalizeAngle(heading - abdomenAngle)) > 0.03 {
            return true
        }
        switch activity {
        case .perched, .sleeping:
            // The Crane finishes fading out before she counts as still.
            return suitVariant == .stealth && abs(cloakAlpha - Self.restingCloak) > 0.02
        default:
            return true
        }
    }

    /// Moves every world-space point the spider owns.
    public mutating func shiftAllCoordinates(by delta: Vec2) {
        position += delta
        lookTarget += delta
        if let anchor = draglineAnchor { draglineAnchor = anchor + delta }
        if let zip = webZipLineEnd { webZipLineEnd = zip + delta }
        if let rt = reactionTarget { reactionTarget = rt + delta }
        lastMoveCheckPos += delta
        displayPose = nil
        displayPoseClock = 0

        switch activity {
        case .roaming(let target):
            activity = .roaming(target: target + delta)
        case .silkPatrol(let target):
            activity = .silkPatrol(target: target + delta)
        case .leaping(let start, let target, let progress, let duration, let arcHeight):
            activity = .leaping(start: start + delta, target: target + delta, progress: progress, duration: duration, arcHeight: arcHeight)
        case .pouncing(let bugId, let start, let target, let progress, let duration, let arcHeight, let hitCount):
            activity = .pouncing(bugId: bugId, start: start + delta, target: target + delta, progress: progress, duration: duration, arcHeight: arcHeight, hitCount: hitCount)
        case .wallClimbing(let edge, let top, let returnPoint, let phase):
            activity = .wallClimbing(edge: edge + delta, top: top + delta, returnPoint: returnPoint + delta, phase: phase)
        case .investigating(let target, let timer):
            activity = .investigating(target: target + delta, timer: timer)
        case .stalking(let target, let hopCooldown):
            activity = .stalking(target: target + delta, hopCooldown: hopCooldown)
        case .rappelling(let anchor, let targetY, let returning):
            activity = .rappelling(anchor: anchor + delta, targetY: targetY + delta.y, returning: returning)
        case .windowPatrol(let phase):
            switch phase {
            case .descending(let anchor, let landing):
                activity = .windowPatrol(phase: .descending(anchor: anchor + delta, landing: landing + delta))
            case .walking(let targetX, let y, let minX, let maxX, let passesLeft):
                activity = .windowPatrol(phase: .walking(targetX: targetX + delta.x, y: y + delta.y, minX: minX + delta.x, maxX: maxX + delta.x, passesLeft: passesLeft))
            case .pausing(let timer, let minX, let maxX, let y, let passesLeft):
                activity = .windowPatrol(phase: .pausing(timer: timer, minX: minX + delta.x, maxX: maxX + delta.x, y: y + delta.y, passesLeft: passesLeft))
            case .returning(let anchor):
                activity = .windowPatrol(phase: .returning(anchor: anchor + delta))
            }
        case .webZipping(let target):
            activity = .webZipping(target: target + delta)
        case .pendulumSwing(let anchor, let ropeLength, let timer):
            activity = .pendulumSwing(anchor: anchor + delta, ropeLength: ropeLength, timer: timer)
        case .dangling(let anchor):
            activity = .dangling(anchor: anchor + delta)
        case .menuBarPeeking(let edgePos, let timer, let emerging):
            activity = .menuBarPeeking(edgePos: edgePos + delta, timer: timer, emerging: emerging)
        case .peeking(let edgePos, let timer, let phase):
            activity = .peeking(edgePos: edgePos + delta, timer: timer, phase: phase)
        case .weaving, .perched, .grooming, .waving, .fleeing, .hunting, .feeding, .chomping, .homing, .sleeping:
            break
        }

        for i in venomProjectiles.indices {
            venomProjectiles[i].position += delta
            venomProjectiles[i].target += delta
        }
        for i in venomSplatters.indices {
            venomSplatters[i].position += delta
        }
        for i in hairPuffs.indices {
            hairPuffs[i].position += delta
        }
        for i in enderParticles.indices {
            enderParticles[i].position += delta
        }
        for i in isotopeMotes.indices {
            isotopeMotes[i].position += delta
        }
    }

    public mutating func beginDangle(at cursor: Vec2, anchor: Vec2) {
        activity = .dangling(anchor: anchor)
        isHeadingHome = false
        draglineAnchor = anchor
        webZipLineEnd = nil
        position = cursor
        velocity = .zero
        hopOffset = 0
        hopVelocity = 0
        leapHuntBugId = nil
        displayPose = nil
        displayPoseClock = 0
        pounceBugId = nil
        pounceHitCount = 0
        headTurnTimer = 0
        // A reaction already on its way would pull it out of the hand.
        reactionDelay = 0
        reactionBugId = nil
        reactionTarget = nil
    }

    public mutating func updateDangle(to cursor: Vec2, dt: Double = 1.0 / 60.0) {
        guard case .dangling = activity else { return }
        let safeDt = max(1.0 / 240.0, dt)
        let delta = cursor - position
        let instVel = delta / safeDt
        velocity = Vec2.lerp(velocity, instVel, t: 0.45)
        position = cursor
        if delta.lengthSquared > 1e-4 {
            ik.shiftAllPositions(by: delta)
        }
        displayPose = nil
        displayPoseClock = 0
    }

    public mutating func releaseDangle() {
        guard case .dangling(let anchor) = activity else { return }
        let distance = position.distance(to: anchor)
        let clampedSpeed = min(420.0, velocity.length)
        velocity = velocity.length > 1.0 ? velocity.normalized * clampedSpeed : .zero
        guard distance <= Self.swingReach else {
            // Too far to swing back on one thread.
            headHome()
            return
        }
        activity = .pendulumSwing(anchor: anchor, ropeLength: max(35, distance), timer: 1.8)
    }

    private static let swingReach = 240.0

    /// Starts the trip back to its own perch.
    public mutating func headHome() {
        draglineAnchor = nil
        webZipLineEnd = nil
        isHeadingHome = true
        homingLegs = 0
        activity = .homing(rest: 0.3, legs: 0)
    }

    /// Jumps without trailing silk.
    public mutating func launchLeap(to target: Vec2, reduceMotion: Bool = false, huntBugId: Int? = nil) {
        let dist = position.distance(to: target)
        guard dist > 18 else { return }
        if reduceMotion {
            draglineAnchor = nil
            webZipLineEnd = nil
            leapHuntBugId = nil
            activity = .roaming(target: target)
            return
        }
        let duration = Math2D.clamp(dist / 360.0, min: 0.24, max: 0.62)
        let arcHeight = Math2D.clamp(dist * 0.24, min: 18, max: 58)
        draglineAnchor = nil
        webZipLineEnd = nil
        leapHuntBugId = huntBugId
        // Negative progress is the crouch before takeoff.
        activity = .leaping(start: position, target: target, progress: -Self.crouchTime / duration, duration: duration, arcHeight: arcHeight)
    }

    private static let crouchTime = 0.17
    private static let mossbackCrouchTime = 0.35

    private mutating func beginMossbackPounce(bugId: Int, target: Vec2, reduceMotion: Bool) {
        let dist = position.distance(to: target)
        let isEnderBlink = teleportsInsteadOfJumping && !reduceMotion
        let duration = isEnderBlink
            ? 0.20
            : (reduceMotion
                ? Math2D.clamp(dist / 150.0, min: 0.35, max: 0.85)
                : Math2D.clamp(dist / 430.0, min: 0.20, max: 0.42))
        let arc = (reduceMotion || isEnderBlink) ? 0 : Math2D.clamp(dist * 0.38, min: 16, max: 54)
        let progress = reduceMotion ? 0.0 : -(isEnderBlink ? 0.16 : Self.mossbackCrouchTime) / duration
        pounceBugId = bugId
        draglineAnchor = nil
        webZipLineEnd = nil
        activity = .pouncing(
            bugId: bugId,
            start: position,
            target: target,
            progress: progress,
            duration: duration,
            arcHeight: arc,
            hitCount: pounceHitCount
        )
    }

    /// Starts an idle trip up the nearer vertical edge.
    public mutating func startWallClimb(bounds: Rect2, returnPoint: Vec2? = nil, sizeScale: Double = 1.0) {
        let margin = min(min(bounds.width, bounds.height) * 0.22, 16.0 * max(0.5, sizeScale))
        let leftDistance = abs(position.x - bounds.minX)
        let rightDistance = abs(position.x - bounds.maxX)
        let edgeX = leftDistance <= rightDistance ? bounds.minX + margin : bounds.maxX - margin
        let top = Vec2(x: edgeX, y: bounds.maxY - margin)
        let descent = min(120.0 * sizeScale, bounds.height * 0.45)
        let edgeY = max(bounds.minY + margin, top.y - descent)
        let edge = Vec2(x: edgeX, y: edgeY)
        let home = bounds.clamped(returnPoint ?? position, inset: margin)
        draglineAnchor = nil
        webZipLineEnd = nil
        activity = .wallClimbing(edge: edge, top: top, returnPoint: home, phase: .walking)
        idleTimer = 0
        quirkCooldown = 12.0
    }

    /// Whether she would look up from what she is doing. Never from dinner, or with something in her sights.
    private var canGreet: Bool {
        switch activity {
        case .perched, .grooming, .roaming, .silkPatrol, .weaving, .stalking, .investigating: return true
        default: return false
        }
    }

    /// Also called while she rests. A pointer that went away gets a new hello when it comes back.
    mutating func notice(pointer: Vec2) {
        guard position.distance(to: pointer) > Self.greetRange else { return }
        greetCooldown = 0
        greetWait = 0
    }

    /// A pointer is close and she has not said hello to it yet.
    func isAboutToGreet(_ cursor: Vec2) -> Bool {
        canGreet && greetCooldown <= 0 && position.distance(to: cursor) <= Self.greetRange
    }

    /// Waves without being asked. Returns whether she did.
    mutating func sayHello() -> Bool {
        guard canGreet, !isHeadingHome else { return false }
        velocity = .zero
        activity = .waving(timer: 1.9)
        return true
    }

    /// Comes in from the edge of the screen and walks to `target`.
    mutating func walkIn(from edge: Vec2, to target: Vec2, species: SpiderSpecies, sizeScale: Double, web: WebSystem) {
        position = edge
        heading = (target - edge).angle
        abdomenAngle = heading
        ik.reset(bodyPosition: position, heading: heading, species: species, sizeScale: sizeScale * scaleMultiplier, web: web)
        activity = .roaming(target: target)
        idleTimer = 0
    }

    /// Her signature move, on demand. The marketing clips use it.
    public mutating func triggerPlayfulReaction(species: SpiderSpecies, web: inout WebSystem, bounds: Rect2, reduceMotion: Bool = false) {
        if reduceMotion {
            if case .perched = activity {
                activity = .waving(timer: 0.9)
            }
            return
        }
        switch species {
        case .orbWeaver:
            web.shakeWebDefense(intensity: 4.0)
            hopVelocity = 95.0
        case .jumpingSpider:
            activity = .waving(timer: 1.8)
            hopVelocity = 120.0
        case .tarantula:
            spawnHairPuff()
            aimHeading(at: heading + 0.6)
        case .radioactiveOrigin:
            bioPulse = 1.0
            hopVelocity = 115.0
        case .suitSpider:
            switch suitVariant {
            case .classic:
                activity = .waving(timer: 1.4)
                hopVelocity = 115.0
            case .symbiote:
                symbioteSurge = 1.0
                fangSpread = 1.0
                web.shakeWebDefense(intensity: 4.5)
                let lunge = bounds.clamped(position + Vec2.fromAngle(heading, length: 82), inset: 48)
                activity = .webZipping(target: lunge)
            case .stealth:
                cloakAlpha = 1.0
                venomStrikePulse = 1.0
                let dash = bounds.clamped(position + Vec2.fromAngle(heading + .pi * 0.7, length: 90), inset: 48)
                activity = .roaming(target: dash)
            }
        case .mossback:
            if teleportsInsteadOfJumping {
                let blinkAngle = heading + .pi * 0.65 + sin(breathPhase * 3.7) * 0.9
                let dest = bounds.clamped(position + Vec2.fromAngle(blinkAngle, length: 95), inset: 48)
                launchLeap(to: dest, reduceMotion: reduceMotion)
            } else if spitsBlockyVenom {
                var dummyStats = SpiderStats()
                let ahead = bounds.clamped(position + Vec2.fromAngle(heading, length: 120), inset: 32)
                fireVenom(at: ahead, stats: &dummyStats)
                fangSpread = 1.0
            } else {
                web.shakeWebDefense(intensity: 2.0)
                headTurnTimer = 0.12
                headTurnStep = headTurnStep >= 0 ? -1 : 1
            }
        }
    }

    public mutating func fireVenom(at target: Vec2, stats: inout SpiderStats) {
        let dir = (target - position).normalized
        guard dir.lengthSquared > 0.01 else { return }
        aimHeading(at: dir.angle)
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
        isLureActive: Bool = false,
        homePerch: Vec2? = nil,
        otherSpiders: [Vec2] = [],
        claimedStrands: Set<Int> = [],
        claimedBugIds: Set<Int> = [],
        vibrations: [WebVibrationEvent],
        settings: SpiderSettings,
        web: inout WebSystem,
        bugs: inout BugSystem,
        stats: inout SpiderStats,
        reduceMotion: Bool = false,
        windowTopEdge: (minX: Double, maxX: Double, y: Double)? = nil
    ) {
        let profile = settings.species.profile
        breathPhase += dt * 2.2
        headTurnTimer = max(0, headTurnTimer - dt)
        if settings.species != .mossback || reduceMotion {
            displayPose = nil
            displayPoseClock = 0
        }
        venomCooldown = max(0, venomCooldown - dt)
        quirkCooldown = max(0, quirkCooldown - dt)
        socialCooldown = max(0, socialCooldown - dt)
        stalkCooldown = max(0, stalkCooldown - dt)
        shakeCooldown = max(0, shakeCooldown - dt)
        puffCooldown = max(0, puffCooldown - dt)
        bioPulse = max(0, bioPulse - dt * 1.8)
        fullness = max(0, fullness - dt * 0.004)
        isCombingSilk = false
        ik.holdsPoseStill = reduceMotion

        if let aim = headingAim {
            turnToward(aim, maxRate: 14.0, dt: dt)
            headingAimTimer -= dt
            // Time-limited so it never keeps fighting the turn of whatever activity comes next.
            if headingAimTimer <= 0 || abs(Math2D.normalizeAngle(aim - heading)) < 0.01 { headingAim = nil }
        }

        if reactionDelay > 0 {
            reactionDelay -= dt
            if reactionDelay <= 0 {
                var interruptible = true
                switch activity {
                case .fleeing, .peeking, .leaping, .pouncing, .hunting, .feeding: interruptible = false
                default: break
                }
                if !interruptible {
                    // Dropped: a bug that is still trapped triggers a new reaction once this ends.
                } else if reactionIsHunt, let bugId = reactionBugId, !claimedBugIds.contains(bugId),
                   bugs.bugs.contains(where: { $0.id == bugId && $0.state != .consumed }) {
                    activity = .hunting(bugId: bugId, wrapProgress: 0)
                    pounceBugId = nil
                    pounceHitCount = 0
                    wrappingFacingAngle = nil
                } else if !reactionIsHunt, let target = reactionTarget {
                    activity = .investigating(target: target, timer: reactionTimer)
                }
                reactionBugId = nil
                reactionTarget = nil
            }
        }

        stepVenom(dt: dt)
        stepHairPuffs(dt: dt)
        stepEnderParticles(dt: dt)
        if warpArrivePulse > 0 { warpArrivePulse = max(0, warpArrivePulse - dt * 3.8) }
        stepIsotopeMotes(dt: dt, species: settings.species, scale: settings.sizeScale, reduceMotion: reduceMotion)
        venomStrikePulse = max(0, venomStrikePulse - dt * 1.9)
        symbioteSurge = max(0, symbioteSurge - dt * 1.8)
        updateSuitCloak(species: settings.species, cursor: cursor, cursorSpeed: cursorSpeed, bugs: bugs, dt: dt, reduceMotion: reduceMotion)

        if hopOffset > 0 || hopVelocity > 0 {
            if case .leaping = activity {
                // Leaps manage their own arc.
            } else if case .pouncing = activity {
                // Pounces manage their own arc.
            } else {
                hopOffset += hopVelocity * dt
                hopVelocity -= 420.0 * dt
                if hopOffset <= 0 {
                    hopOffset = 0
                    hopVelocity = 0
                }
            }
        }

        if case .dangling(let anchor) = activity {
            displayPose = nil
            displayPoseClock = 0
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
        let legSafeMargin = min(min(bounds.width, bounds.height) * 0.22, 14.0 * max(0.5, settings.sizeScale))

        if greetCooldown > 0 {
            greetCooldown -= dt
            greetWait = 0
        } else {
            // A shy one never comes over. Stop waiting for her, or the app would not rest while the pointer lies there.
            greetWait += dt
            if greetWait > 12 { greetCooldown = 14 }
        }
        if canGreet && greetCooldown <= 0 && distToCursor < 56 * settings.sizeScale && cursorSpeed < 75 && bounds.contains(cursor) {
            gentleHoverTimer += dt
            if gentleHoverTimer > 0.55 {
                gentleHoverTimer = 0
                if settings.species == .jumpingSpider {
                    // A pointer left lying there gets a hello now and then, not all day.
                    greetCooldown = 14
                    activity = .waving(timer: 1.7)
                } else if settings.species == .orbWeaver && shakeCooldown <= 0 {
                    web.shakeWebDefense(intensity: 3.0, reduceMotion: reduceMotion)
                    shakeCooldown = 2.5
                } else if settings.species == .radioactiveOrigin && venomCooldown <= 0 {
                    bioPulse = 1.0
                }
            }
        } else {
            gentleHoverTimer = max(0, gentleHoverTimer - dt * 2.0)
        }
        // The web can wait when somebody comes to see her.
        if case .weaving = activity, settings.species == .jumpingSpider, greetCooldown <= 0, greetWait > 0.5,
           cursorSpeed < 75, effectiveCuriosity > 0.45, bounds.contains(cursor), distToCursor < 190 {
            activity = .stalking(target: cursor, hopCooldown: 0.7)
            idleTimer = 0
        }

        // Keep spiders from piling up without creating a head-on brick wall.
        if case .weaving = activity {} else { weavingEndpoints = nil }
        if case .leaping = activity {} else { leapHuntBugId = nil }
        let baseScale = settings.sizeScale / max(0.5, scaleMultiplier)
        let minSeparation = 46.0 * max(0.5, baseScale)
        currentOtherSpiders = otherSpiders
        currentAvoidRadius = minSeparation
        currentBounds = bounds
        currentNotchRect = web.notchRect
        currentSafeMargin = legSafeMargin
        let isIdleState: Bool
        switch activity {
        case .perched, .grooming, .waving, .chomping: isIdleState = true
        default: isIdleState = false
        }
        let isExemptFromPush: Bool
        switch activity {
        case .dangling, .leaping, .pouncing, .wallClimbing, .peeking, .menuBarPeeking: isExemptFromPush = true
        default: isExemptFromPush = false
        }
        if !otherSpiders.isEmpty && !isExemptFromPush {
            var push = Vec2.zero
            let pushRadius = isIdleState ? minSeparation : (minSeparation * 0.65)
            let pushSpeed = isIdleState ? 70.0 : 32.0
            for other in otherSpiders {
                let diff = position - other
                let d = diff.length
                if d < pushRadius {
                    let dir = d > 0.5 ? (diff / d) : Vec2.fromAngle(breathPhase * 3.1 + Double(agentIndex) * 2.1 + Double(other.x))
                    let strength = (pushRadius - d) / pushRadius
                    push += dir * (strength * pushSpeed)
                }
            }
            if push.lengthSquared > 1.0 {
                position += push * dt
            }
        }

        // Each spider has its own perch on the canopy.
        let myPerch = homePerch ?? web.hubPosition

        // Track how long this spider has been away from its web/territory.
        let inWebTerritory: Bool = {
            if position.distanceSquared(to: myPerch) <= 85.0 * 85.0 { return true }
            if position.distanceSquared(to: web.hubPosition) <= 115.0 * 115.0 { return true }
            return web.patrolWaypoints.contains { $0.distanceSquared(to: position) <= 68.0 * 68.0 }
        }()
        if inWebTerritory {
            timeOutsideWeb = 0
        } else if !isHeadingHome {
            switch activity {
            case .dangling, .sleeping, .feeding, .chomping:
                break
            default:
                timeOutsideWeb += dt
                // Never let a roaming/jumping spider stray outside its web for more than ~1 minute.
                if timeOutsideWeb >= 50.0 {
                    switch activity {
                    case .leaping, .pouncing, .hunting, .fleeing:
                        break
                    default:
                        headHome()
                    }
                }
            }
        }

        // Control-key lure.
        // Spiders come at it from different angles instead of stacking.
        if isLureActive && bounds.contains(cursor) {
            let flankAngle = Double(agentIndex) * 2.094 + 0.35
            let flankOffset = Vec2.fromAngle(flankAngle, length: 34.0 + Double(agentIndex) * 10.0)
            let lureTarget = bounds.clamped(cursor + flankOffset, inset: legSafeMargin)
            let distToLure = position.distance(to: lureTarget)
            switch activity {
            case .leaping, .pouncing, .stalking:
                break
            case .wallClimbing:
                activity = .stalking(target: lureTarget, hopCooldown: 0.45)
                quirkCooldown = 8.0
            default:
                if distToLure > 42 && distToLure < 170 && (profile.canHop || distToLure > 82) {
                    launchLeap(to: Vec2.lerp(position, lureTarget, t: 0.78), reduceMotion: reduceMotion)
                } else {
                    activity = .stalking(target: lureTarget, hopCooldown: 0.45 + Double(agentIndex) * 0.22)
                }
            }
        }

        // The Suit Spider swings from the cursor.
        if !isLureActive && settings.species == .suitSpider && settings.homeCorner.isTop,
           distToCursor < 110 && cursorSpeed > 260 && cursorSpeed < fleeSpeedThreshold,
           case .perched = activity {
            let swingAnchor = Vec2(x: Math2D.clamp((position.x + cursor.x) * 0.5, min: bounds.minX + 50, max: bounds.maxX - 50), y: bounds.maxY - 8)
            let rope = Math2D.clamp(position.distance(to: swingAnchor), min: 55, max: 175)
            velocity = Vec2(x: (cursor.x > position.x ? 240 : -240), y: -50)
            activity = .pendulumSwing(anchor: swingAnchor, ropeLength: rope, timer: 1.4)
        }

        // Radioactive Origin and Cave Blocky spit venom when the cursor gets close or tears the web.
        if !reduceMotion && !isLureActive && (profile.shootsVenom || spitsBlockyVenom) && venomCooldown <= 0 {
            let toreWeb = vibrations.contains(where: { $0.source == .tear })
            let threateningWeb = distCursorToHub < web.webRadius * 0.65 && cursorSpeed > 180
            if toreWeb || threateningWeb {
                fireVenom(at: cursor, stats: &stats)
            }
        }

        // A fast swipe startles, unless the lure is on or the spider is vanished mid-warp.
        if !isLureActive && !isVanished && distToCursor < dangerRadius && cursorSpeed > fleeSpeedThreshold {
            if settings.species == .tarantula {
                let away = (position - cursor).normalized
                spawnHairPuff(reduceMotion: reduceMotion)
                activity = .roaming(target: bounds.clamped(position + away * 65, inset: 44))
            } else if case .fleeing = activity {
            } else {
                activity = .fleeing(timer: 1.9)
                draglineAnchor = nil
                webZipLineEnd = nil
                pounceBugId = nil
                pounceHitCount = 0
                leapHuntBugId = nil
                reactionDelay = 0
                reactionBugId = nil
                reactionTarget = nil
            }
        }

        if case .wallClimbing = activity,
           reduceMotion || isLureActive || bugs.nearestTrappedBug(to: position) != nil {
            activity = .perched
            idleTimer = 0
            quirkCooldown = 8.0
        }

        if case .fleeing = activity {
        } else if case .peeking = activity {
        } else if case .leaping = activity {
        } else if case .sleeping = activity {
        } else if case .pendulumSwing = activity {
        } else if case .rappelling = activity {
        } else if case .windowPatrol = activity {
        } else if case .menuBarPeeking = activity {
        } else if let currentId = preyId,
                  bugs.bugs.contains(where: { $0.id == currentId && $0.state != .consumed && $0.state != .dragged && !$0.isRejected }) {
        } else if isHeadingHome && !isLureActive {
            // Nothing distracts it until it is back.
        } else if reactionDelay <= 0, let trappedBug = bugs.nearestTrappedBug(to: position, excluding: claimedBugIds) {
            reactionDelay = reactionTime(species: settings.species)
            reactionBugId = trappedBug.id
            reactionTimer = 0
            reactionIsHunt = true
        } else if !isLureActive, let nearbyFlyingBug = bugs.bugs
            .filter({
                $0.state == .flying && !$0.isRejected && !claimedBugIds.contains($0.id)
                    && $0.position.distance(to: position) < 175.0 * max(0.85, settings.sizeScale)
            })
            .min(by: { $0.position.distanceSquared(to: position) < $1.position.distanceSquared(to: position) }) {
            activity = .hunting(bugId: nearbyFlyingBug.id, wrapProgress: 0)
            pounceBugId = nil
            pounceHitCount = 0
            wrappingFacingAngle = nil
        } else if !isLureActive, cursorSpeed < 180, let strongest = vibrations.max(by: { $0.intensity < $1.intensity }) {
            switch strongest.source {
            case .tear:
                reactionDelay = 0
                reactionBugId = nil
                reactionTarget = nil
                repairDelay = 2.6
                if profile.shynessBias > 0.5 && distToCursor < 140 {
                    activity = .fleeing(timer: 1.6)
                } else {
                    activity = .investigating(target: strongest.position, timer: 2.2)
                }
            case .cursor:
                if reactionDelay <= 0 && strongest.intensity > 0.16 {
                    if settings.species == .orbWeaver && shakeCooldown <= 0 {
                        web.shakeWebDefense(intensity: 3.4, reduceMotion: reduceMotion)
                        shakeCooldown = 2.4
                    }
                    if case .hunting = activity {
                    } else {
                        beginInvestigation(after: strongest.position, species: settings.species, timer: 2.0)
                    }
                }
            case .bug:
                if reactionDelay <= 0 {
                    beginInvestigation(after: strongest.position, species: settings.species, timer: 2.5)
                }
            }
        }

        var desiredSquint = 0.0
        var desiredHeadTilt = settings.species == .mossback && headTurnTimer > 0 ? headTurnStep : 0.0
        var limbPosture: LimbPosture = .normal
        var allowOutOfBounds = false
        var desiredPalps = 0.0
        var desiredFangs = 0.0
        var desiredPump = 0.0
        var abdomenSwing = 0.0

        switch activity {
        case .perched:
            if idleTimer == 0 {
                perchedTimingFactor = 0.75 + 0.50 * abs(sin(personalitySeed * 2.7 + breathPhase * 0.31))
            }
            idleTimer += dt
            draglineAnchor = nil
            webZipLineEnd = nil
            velocity = Vec2.lerp(velocity, .zero, t: min(1.0, dt * 10.0))

            // Territorial species drift back to their own perch (unless a colony-mate is resting there).
            if (settings.species == .orbWeaver || settings.species == .tarantula),
               position.distance(to: myPerch) > 48.0,
               !isSpotOccupied(myPerch, by: otherSpiders, radius: minSeparation * 0.9),
               idleTimer > 1.8 {
                activity = .roaming(target: myPerch)
                idleTimer = 0
                break
            }

            // Colony social moments: greet, signal, or yield when a neighbor is nearby.
            if !otherSpiders.isEmpty && !isLureActive,
               let nearestNeighbor = otherSpiders.min(by: { $0.distanceSquared(to: position) < $1.distanceSquared(to: position) }) {
                let neighborDist = position.distance(to: nearestNeighbor)
                if neighborDist < minSeparation * 1.65 && socialCooldown <= 0 && idleTimer > 0.5 {
                    socialCooldown = 11.0 + 6.0 * abs(sin(personalitySeed * 4.1 + breathPhase))
                    let toNeighbor = (nearestNeighbor - position).angle
                    turnToward(toNeighbor, maxRate: 10.0, dt: dt)
                    lookTarget = nearestNeighbor
                    switch settings.species {
                    case .jumpingSpider:
                        activity = .waving(timer: 1.05)
                        idleTimer = 0
                    case .suitSpider:
                        if suitVariant == .classic {
                            activity = .waving(timer: 0.95)
                            idleTimer = 0
                        } else {
                            desiredFangs = 0.85
                            if neighborDist < minSeparation * 1.15,
                               let freeSpot = pickFreeWaypoint(from: web.patrolWaypoints, preferredIndex: agentIndex, others: otherSpiders, clearance: minSeparation * 1.25, bounds: bounds, inset: legSafeMargin) {
                                activity = .roaming(target: freeSpot)
                                idleTimer = 0
                            }
                        }
                    case .orbWeaver:
                        if let nodeIdx = web.nodes.min(by: { $0.position.distanceSquared(to: position) < $1.position.distanceSquared(to: position) })?.id {
                            web.pluckNode(nodeIdx, impulse: Vec2(x: 0.9, y: -0.9))
                        }
                        desiredHeadTilt = 0.16
                    case .radioactiveOrigin:
                        bioPulse = max(bioPulse, 0.65)
                        desiredHeadTilt = -0.14
                    case .tarantula:
                        spawnHairPuff(reduceMotion: reduceMotion)
                    case .mossback:
                        desiredFangs = 0.75
                        if teleportsInsteadOfJumping && !reduceMotion && neighborDist < minSeparation * 1.15,
                           let freeSpot = pickFreeWaypoint(from: web.patrolWaypoints, preferredIndex: agentIndex + 2, others: otherSpiders, clearance: minSeparation * 1.3, bounds: bounds, inset: legSafeMargin),
                           position.distance(to: freeSpot) >= 24.0 {
                            launchLeap(to: freeSpot, reduceMotion: reduceMotion)
                            idleTimer = 0
                        }
                    }
                    if case .waving = activity { break }
                    if case .leaping = activity { break }
                    if case .roaming = activity { break }
                }
            }

            let awarenessRadius = max(web.webRadius * 1.5, 220)
            if distToCursor < awarenessRadius && bounds.contains(cursor) {
                lookTarget = cursor
                let cursorAngle = (cursor - position).angle
                if settings.species == .jumpingSpider {
                    // Jumping spiders hold still, then snap round once the target leaves their view.
                    if headingAim == nil && abs(Math2D.normalizeAngle(cursorAngle - heading)) > 0.42 {
                        aimHeading(at: cursorAngle)
                    }
                    desiredHeadTilt = sin(breathPhase * 1.3) * 0.20
                } else {
                    turnToward(cursorAngle, maxRate: 4.0, dt: dt)
                }
                // Jumping Spider and Suit Spider stalk; the tarantula stays calm.
                let stalkDelay = settings.species == .jumpingSpider ? 0.35 : 0.75
                if stalkCooldown <= 0 && settings.species != .tarantula && distToCursor < awarenessRadius * 0.85 && distToCursor > 44 && cursorSpeed < 220 && effectiveCuriosity > 0.45 && idleTimer > stalkDelay {
                    activity = .stalking(target: cursor, hopCooldown: 0.7)
                    idleTimer = 0
                }
            } else if let nearestNeighbor = otherSpiders.min(by: { $0.distanceSquared(to: position) < $1.distanceSquared(to: position) }),
                      position.distance(to: nearestNeighbor) < 260 {
                lookTarget = nearestNeighbor
                turnToward((nearestNeighbor - position).angle, maxRate: 2.2, dt: dt)
            } else {
                lookTarget = position + Vec2.fromAngle(heading, length: 50)
            }

            if repairDelay > 0 { repairDelay -= dt }

            // Orb Weaver and Radioactive Origin weave and repair first; Jumping and Suit would rather roam.
            let weavePriority = (settings.species == .orbWeaver || settings.species == .radioactiveOrigin)
            if weavePriority, let nextUnbuilt = web.nextStrandToBuild(excluding: claimedStrands), idleTimer > 0.3 * perchedTimingFactor {
                activity = .weaving(strandId: nextUnbuilt, isRepair: false, phase: .movingToStart)
                idleTimer = 0
            } else if repairDelay <= 0, let nextTorn = web.nextStrandToRepair(excluding: claimedStrands, avoiding: otherSpiders, clearance: minSeparation * 1.15), idleTimer > 0.7 * perchedTimingFactor {
                activity = .weaving(strandId: nextTorn, isRepair: true, phase: .movingToStart)
                idleTimer = 0
            } else if !weavePriority && quirkCooldown <= 0 && idleTimer > 1.6 * perchedTimingFactor {
                triggerIdleQuirk(bounds: bounds, cursor: cursor, myPerch: myPerch, otherSpiders: otherSpiders, minSeparation: minSeparation, settings: settings, web: web, reduceMotion: reduceMotion)
            } else if let nextUnbuilt = web.nextStrandToBuild(excluding: claimedStrands, avoiding: otherSpiders, clearance: minSeparation * 1.15), idleTimer > 0.8 * perchedTimingFactor {
                activity = .weaving(strandId: nextUnbuilt, isRepair: false, phase: .movingToStart)
                idleTimer = 0
            } else if quirkCooldown <= 0 && idleTimer > 2.4 * perchedTimingFactor {
                triggerIdleQuirk(bounds: bounds, cursor: cursor, myPerch: myPerch, otherSpiders: otherSpiders, minSeparation: minSeparation, settings: settings, web: web, reduceMotion: reduceMotion)
            }

        case .leaping(let start, let target, var progress, let duration, let arcHeight):
            if reduceMotion {
                draglineAnchor = nil
                webZipLineEnd = nil
                activity = .roaming(target: target)
                break
            }
            draglineAnchor = nil
            webZipLineEnd = nil
            desiredSquint = 0.35
            lookTarget = target
            let previousProgress = progress
            let effectiveDuration = teleportsInsteadOfJumping ? min(duration, 0.22) : duration
            progress = min(1.0, progress + dt / max(0.1, effectiveDuration))
            if progress < 0 {
                // Sink back over planted feet and line up before pushing off.
                limbPosture = .crouching
                let load = Math2D.smoothstep(1.0 + progress * effectiveDuration / Self.crouchTime)
                position = start - (target - start).normalized * (3.2 * settings.sizeScale * load)
                velocity = .zero
                turnToward((target - start).angle, maxRate: 16.0, dt: dt)
                activity = .leaping(start: start, target: target, progress: progress, duration: duration, arcHeight: arcHeight)
                break
            }

            if teleportsInsteadOfJumping {
                let clampedTarget = bounds.clamped(target, inset: legSafeMargin)
                if previousProgress < 0 {
                    if clampedTarget.distance(to: start) < 18.0 {
                        hopOffset = 0
                        velocity = .zero
                        activity = .perched
                        idleTimer = 0
                        quirkCooldown = 4.5
                        break
                    }
                    spawnEnderBurst(at: start, scale: settings.sizeScale)
                }
                hopOffset = 0
                velocity = .zero
                if progress >= 1.0 {
                    position = clampedTarget
                    heading = (clampedTarget - start).lengthSquared > 1 ? (clampedTarget - start).angle : heading
                    abdomenAngle = heading
                    ik.reset(bodyPosition: position, heading: heading, species: settings.species, sizeScale: settings.sizeScale, web: web)
                    displayPose = nil
                    spawnEnderBurst(at: clampedTarget, scale: settings.sizeScale)
                    warpArrivePulse = 1.0
                    activity = .perched
                    idleTimer = 0
                    quirkCooldown = 4.5
                } else {
                    activity = .leaping(start: start, target: clampedTarget, progress: progress, duration: duration, arcHeight: arcHeight)
                }
                break
            }

            limbPosture = .leaping
            ik.leapProgress = progress
            let prevPos = position
            position = Vec2.lerp(start, target, t: progress)
            velocity = (position - prevPos) / max(1e-5, dt)
            hopOffset = sin(progress * .pi) * arcHeight
            turnToward((target - start).angle, maxRate: 12.0, dt: dt)

            if progress >= 1.0 {
                hopOffset = 0
                velocity = .zero
                if let huntId = leapHuntBugId,
                   bugs.bugs.contains(where: { $0.id == huntId && $0.state != .consumed && $0.state != .dragged && !$0.isRejected }) {
                    leapHuntBugId = nil
                    activity = .hunting(bugId: huntId, wrapProgress: 0)
                } else {
                    leapHuntBugId = nil
                    activity = .perched
                }
                idleTimer = 0
                quirkCooldown = 4.5
            } else {
                activity = .leaping(start: start, target: target, progress: progress, duration: duration, arcHeight: arcHeight)
            }

        case .pouncing(let bugId, let start, var target, var progress, let duration, let arcHeight, let hitCount):
            draglineAnchor = nil
            webZipLineEnd = nil
            desiredSquint = 0.60
            guard let bug = bugs.bugs.first(where: { $0.id == bugId }), bug.state != .dragged, bug.state != .consumed else {
                hopOffset = 0
                activity = .perched
                pounceBugId = nil
                pounceHitCount = 0
                break
            }
            lookTarget = bug.position
            let previousProgress = progress
            if progress < 0 {
                target = bounds.clamped(bug.position, inset: legSafeMargin)
            }
            progress = min(1.0, progress + dt / max(0.1, duration))
            if progress < 0 {
                limbPosture = .crouching
                let crouchDuration = (teleportsInsteadOfJumping && !reduceMotion) ? 0.16 : Self.mossbackCrouchTime
                let load = Math2D.smoothstep(1.0 + progress * duration / crouchDuration)
                position = start - (target - start).normalized * (4.0 * settings.sizeScale * load)
                velocity = .zero
                turnToward((target - start).angle, maxRate: 16.0, dt: dt)
                activity = .pouncing(bugId: bugId, start: start, target: target, progress: progress, duration: duration, arcHeight: arcHeight, hitCount: hitCount)
                break
            }

            if teleportsInsteadOfJumping && !reduceMotion {
                let isShortStrike = start.distance(to: target) < 20.0
                if !isShortStrike && previousProgress < 0 {
                    spawnEnderBurst(at: start, scale: settings.sizeScale)
                }
                hopOffset = 0
                velocity = .zero
                if !isShortStrike && progress < 1.0 {
                    activity = .pouncing(bugId: bugId, start: start, target: target, progress: progress, duration: duration, arcHeight: arcHeight, hitCount: hitCount)
                    break
                }
                position = target
                if (target - start).lengthSquared > 1 {
                    heading = (target - start).angle
                    abdomenAngle = heading
                }
                ik.reset(bodyPosition: position, heading: heading, species: settings.species, sizeScale: settings.sizeScale, web: web)
                displayPose = nil
                if !isShortStrike {
                    spawnEnderBurst(at: target, scale: settings.sizeScale)
                    warpArrivePulse = 1.0
                }
            } else {
                limbPosture = reduceMotion ? .normal : .leaping
                ik.leapProgress = progress
                let previousPosition = position
                position = Vec2.lerp(start, target, t: progress)
                velocity = (position - previousPosition) / max(1e-5, dt)
                hopOffset = reduceMotion ? 0 : sin(progress * .pi) * arcHeight
                turnToward((target - start).angle, maxRate: 14.0, dt: dt)
                if progress < 1.0 {
                    activity = .pouncing(bugId: bugId, start: start, target: target, progress: progress, duration: duration, arcHeight: arcHeight, hitCount: hitCount)
                    break
                }
            }

            hopOffset = 0
            velocity = .zero
            let hitReach = max(36.0, Self.mouthReach(species: settings.species, scale: settings.sizeScale) + 14.0)
            let clampedBugPos = bounds.clamped(bug.position, inset: legSafeMargin)
            guard position.distance(to: bug.position) <= hitReach || position.distance(to: clampedBugPos) <= hitReach else {
                activity = .hunting(bugId: bugId, wrapProgress: 0)
                break
            }
            if hitCount == 0 && bug.kind == .glitchBug && !reduceMotion && bugs.blinkBug(id: bugId, within: bounds, usesSilk: false) {
                activity = .hunting(bugId: bugId, wrapProgress: 0)
                pounceHitCount = 0
                break
            }

            bugs.defendBug(id: bugId)
            if hitCount == 0 {
                let knockDistance = 12.0 + Double(bug.id % 3) * 4.0
                bugs.knockBackBug(id: bugId, from: position, distance: knockDistance, within: bounds)
                pounceHitCount = 1
                if let knocked = bugs.bugs.first(where: { $0.id == bugId }) {
                    let nextTarget = bounds.clamped(knocked.position, inset: legSafeMargin)
                    beginMossbackPounce(bugId: bugId, target: nextTarget, reduceMotion: reduceMotion)
                } else {
                    activity = .perched
                }
            } else {
                bugs.consumeBugWithCubes(id: bugId, within: bounds)
                stats.bugsCaught += 1
                if bug.kind == .goldenBeetle {
                    for _ in 0..<3 {
                        if let torn = web.nextStrandToRepair() {
                            web.repairStrand(torn)
                            stats.strandsRepaired += 1
                        }
                    }
                }
                pounceBugId = nil
                pounceHitCount = 0
                wrappingFacingAngle = nil
                idleTimer = 0
                strideClock = 0
                fullness = min(1.0, fullness + 0.30)
                activity = .chomping(timer: 0.48)
            }

        case .grooming(var timer):
            draglineAnchor = nil
            webZipLineEnd = nil
            velocity = .zero
            limbPosture = .grooming
            desiredPalps = 0.7
            desiredFangs = 0.35 + 0.25 * sin(palpPhase * 0.6)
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
            desiredPalps = 0.9
            desiredHeadTilt = sin(breathPhase * 3.0) * 0.24
            lookTarget = cursor
            turnToward((cursor - position).angle, maxRate: 6.5, dt: dt)
            timer -= dt
            if timer <= 0 {
                activity = .perched
                idleTimer = 0
            } else {
                activity = .waving(timer: timer)
            }

        case .menuBarPeeking(let edgePos, var timer, let emerging):
            allowOutOfBounds = true
            draglineAnchor = nil
            webZipLineEnd = nil
            limbPosture = .probing
            lookTarget = cursor
            if emerging {
                // Stop at the menu bar seam so only the eyes and front legs show.
                let dist = moveSmooth(to: edgePos, speed: profile.walkSpeed * 0.65, dt: dt, species: settings.species, reduceMotion: reduceMotion)
                if dist < 5.0 {
                    velocity = .zero
                    turnToward(-.pi * 0.5, maxRate: 6.0, dt: dt)
                    timer -= dt
                    if timer <= 0 {
                        activity = .menuBarPeeking(edgePos: myPerch, timer: 0, emerging: false)
                    } else {
                        activity = .menuBarPeeking(edgePos: edgePos, timer: timer, emerging: true)
                    }
                }
            } else {
                let dist = moveSmooth(to: myPerch, speed: profile.walkSpeed * 0.9, dt: dt, species: settings.species, reduceMotion: reduceMotion)
                if dist < 12.0 {
                    activity = .perched
                    idleTimer = 0
                    quirkCooldown = 7.5
                }
            }

        case .peeking(let edgePos, var timer, let phase):
            allowOutOfBounds = true
            draglineAnchor = nil
            webZipLineEnd = nil
            switch phase {
            case .dartingOut:
                desiredSquint = -0.35
                let dist = moveSmooth(to: edgePos, speed: profile.sprintSpeed * 1.1, dt: dt, species: settings.species, reduceMotion: reduceMotion)
                if dist < 6.0 {
                    velocity = .zero
                    activity = .peeking(edgePos: edgePos, timer: 1.8, phase: .hidden)
                }
            case .hidden:
                velocity = .zero
                timer -= dt
                if timer <= 0 {
                    let peekY = settings.homeCorner.isTop ? (bounds.maxY - 6) : (bounds.minY + 6)
                    activity = .peeking(edgePos: Vec2(x: edgePos.x, y: peekY), timer: 1.6, phase: .peekingBack)
                } else {
                    activity = .peeking(edgePos: edgePos, timer: timer, phase: .hidden)
                }
            case .peekingBack:
                limbPosture = .probing
                lookTarget = cursor
                let dist = moveSmooth(to: edgePos, speed: profile.walkSpeed * 0.55, dt: dt, species: settings.species, reduceMotion: reduceMotion)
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
            let safeTarget = bounds.clamped(target, inset: legSafeMargin)
            lookTarget = safeTarget
            let dist = moveSmooth(to: safeTarget, speed: profile.walkSpeed * strideBurst(dt: dt, species: settings.species), dt: dt, species: settings.species, reduceMotion: reduceMotion)
            let yieldedToNeighbor = dist < minSeparation * 1.4 && isSpotOccupied(safeTarget, by: otherSpiders, radius: minSeparation * 0.9)
            if dist < 10.0 || yieldedToNeighbor {
                velocity = .zero
                if yieldedToNeighbor && isHeadingHome && safeTarget.distance(to: bounds.clamped(myPerch, inset: legSafeMargin)) < minSeparation * 1.6 {
                    isHeadingHome = false
                }
                activity = (settings.species == .mossback || yieldedToNeighbor) ? .perched : .grooming(timer: 1.8)
                idleTimer = 0
                quirkCooldown = 5.5
            }

        case .silkPatrol(let target):
            draglineAnchor = nil
            webZipLineEnd = nil
            limbPosture = .probing
            let safeTarget = bounds.clamped(target, inset: legSafeMargin)
            lookTarget = safeTarget
            let dist = moveSmooth(to: safeTarget, speed: profile.walkSpeed * 0.85 * strideBurst(dt: dt, species: settings.species), dt: dt, species: settings.species, reduceMotion: reduceMotion)
            let yieldedToNeighbor = dist < minSeparation * 1.4 && isSpotOccupied(safeTarget, by: otherSpiders, radius: minSeparation * 0.9)
            if dist < 10.0 || yieldedToNeighbor {
                velocity = .zero
                activity = (settings.species == .mossback || yieldedToNeighbor) ? .perched : .grooming(timer: 1.6)
                idleTimer = 0
                quirkCooldown = 6.0
            }

        case .rappelling(let anchor, let targetY, let returning):
            draglineAnchor = nil
            webZipLineEnd = anchor
            desiredSquint = 0.22
            limbPosture = returning ? .threadClimbing : .threadDescending
            let safeTargetY = max(bounds.minY + legSafeMargin + 2.0, targetY)
            let safeAnchor = bounds.clamped(anchor, inset: legSafeMargin)
            let target = returning ? safeAnchor : Vec2(x: safeAnchor.x, y: safeTargetY)
            let speed = returning ? profile.sprintSpeed * 0.88 : profile.walkSpeed * 0.78
            lookTarget = target
            let dist = moveSmooth(to: target, speed: speed, dt: dt, species: settings.species, reduceMotion: reduceMotion)
            if dist < 8.0 {
                if returning {
                    webZipLineEnd = nil
                    activity = .perched
                    idleTimer = 0
                    quirkCooldown = 8.0
                } else {
                    activity = .rappelling(anchor: safeAnchor, targetY: safeTargetY, returning: true)
                }
            }

        case .windowPatrol(let phase):
            draglineAnchor = nil
            let returnAnchor: Vec2 = {
                if let wp = web.patrolWaypoints.min(by: { $0.distanceSquared(to: position) < $1.distanceSquared(to: position) }) {
                    return bounds.clamped(wp, inset: legSafeMargin)
                }
                return bounds.clamped(myPerch, inset: legSafeMargin)
            }()
            switch phase {
            case .descending(let anchor, let landing):
                guard let edge = windowTopEdge,
                      edge.maxX - edge.minX >= 100.0,
                      edge.y > bounds.minY + 32.0,
                      edge.y < bounds.maxY - 20.0 else {
                    activity = .windowPatrol(phase: .returning(anchor: bounds.clamped(anchor, inset: legSafeMargin)))
                    break
                }
                let safeAnchor = bounds.clamped(anchor, inset: legSafeMargin)
                let liveLanding = bounds.clamped(
                    Vec2(x: Math2D.clamp(landing.x, min: edge.minX + 32.0, max: edge.maxX - 32.0), y: edge.y),
                    inset: legSafeMargin
                )
                webZipLineEnd = safeAnchor
                desiredSquint = 0.18
                limbPosture = .threadDescending
                lookTarget = liveLanding
                let dist = moveSmooth(to: liveLanding, speed: profile.walkSpeed * 0.92, dt: dt, species: settings.species, reduceMotion: reduceMotion)
                if dist < 7.0 {
                    position = liveLanding
                    velocity = .zero
                    webZipLineEnd = nil
                    let patrolMinX = max(edge.minX + 34.0, liveLanding.x - 170.0)
                    let patrolMaxX = min(edge.maxX - 34.0, liveLanding.x + 170.0)
                    let targetX = abs(liveLanding.x - patrolMinX) > abs(liveLanding.x - patrolMaxX) ? patrolMinX : patrolMaxX
                    activity = .windowPatrol(phase: .walking(targetX: targetX, y: liveLanding.y, minX: patrolMinX, maxX: patrolMaxX, passesLeft: 1))
                }

            case .walking(let targetX, let y, let patrolMinX, let patrolMaxX, let passesLeft):
                guard let edge = windowTopEdge,
                      edge.maxX - edge.minX >= 100.0,
                      abs(edge.y - y) <= 28.0,
                      position.x >= edge.minX - 24.0,
                      position.x <= edge.maxX + 24.0 else {
                    activity = .windowPatrol(phase: .returning(anchor: returnAnchor))
                    break
                }
                webZipLineEnd = nil
                let liveMinX = max(edge.minX + 32.0, patrolMinX)
                let liveMaxX = min(edge.maxX - 32.0, patrolMaxX)
                let clampedTargetX = liveMinX <= liveMaxX ? Math2D.clamp(targetX, min: liveMinX, max: liveMaxX) : position.x
                let target = bounds.clamped(Vec2(x: clampedTargetX, y: edge.y), inset: legSafeMargin)
                lookTarget = target
                let dist = moveSmooth(to: target, speed: profile.walkSpeed * 0.94 * strideBurst(dt: dt, species: settings.species), dt: dt, species: settings.species, reduceMotion: reduceMotion)
                if dist < 8.0 {
                    velocity = .zero
                    if passesLeft > 0 {
                        let pauseDur = 0.9 + abs(sin(personalitySeed * 7.3 + breathPhase)) * 0.9
                        activity = .windowPatrol(phase: .pausing(timer: pauseDur, minX: liveMinX, maxX: liveMaxX, y: edge.y, passesLeft: passesLeft - 1))
                    } else {
                        activity = .windowPatrol(phase: .returning(anchor: returnAnchor))
                    }
                } else {
                    activity = .windowPatrol(phase: .walking(targetX: clampedTargetX, y: edge.y, minX: liveMinX, maxX: liveMaxX, passesLeft: passesLeft))
                }

            case .pausing(let timer, let patrolMinX, let patrolMaxX, let y, let passesLeft):
                guard let edge = windowTopEdge,
                      edge.maxX - edge.minX >= 100.0,
                      abs(edge.y - y) <= 28.0,
                      position.x >= edge.minX - 24.0,
                      position.x <= edge.maxX + 24.0 else {
                    activity = .windowPatrol(phase: .returning(anchor: returnAnchor))
                    break
                }
                webZipLineEnd = nil
                velocity = .zero
                limbPosture = timer > 0.45 ? .grooming : .normal
                lookTarget = cursor
                let remaining = timer - dt
                if remaining <= 0 {
                    let liveMinX = max(edge.minX + 32.0, patrolMinX)
                    let liveMaxX = min(edge.maxX - 32.0, patrolMaxX)
                    let nextX = abs(position.x - liveMinX) > abs(position.x - liveMaxX) ? liveMinX : liveMaxX
                    activity = .windowPatrol(phase: .walking(targetX: nextX, y: edge.y, minX: liveMinX, maxX: liveMaxX, passesLeft: passesLeft))
                } else {
                    activity = .windowPatrol(phase: .pausing(timer: remaining, minX: patrolMinX, maxX: patrolMaxX, y: edge.y, passesLeft: passesLeft))
                }

            case .returning(let anchor):
                let safeAnchor = bounds.clamped(anchor, inset: legSafeMargin)
                webZipLineEnd = safeAnchor
                desiredSquint = 0.22
                limbPosture = .threadClimbing
                lookTarget = safeAnchor
                let dist = moveSmooth(to: safeAnchor, speed: profile.sprintSpeed * 0.92, dt: dt, species: settings.species, reduceMotion: reduceMotion)
                if dist < 8.0 {
                    webZipLineEnd = nil
                    activity = .perched
                    idleTimer = 0
                    quirkCooldown = 10.0
                }
            }

        case .wallClimbing(let edge, let top, let returnPoint, var phase):
            draglineAnchor = nil
            webZipLineEnd = nil
            desiredSquint = 0.20
            var climbFinished = false
            switch phase {
            case .walking:
                lookTarget = edge
                let dist = moveSmooth(to: edge, speed: profile.walkSpeed * 1.05, dt: dt, species: settings.species, reduceMotion: reduceMotion)
                if dist < 4.0 {
                    position = edge
                    velocity = .zero
                    heading = .pi * 0.5
                    phase = .climbing
                }
            case .climbing:
                limbPosture = .threadClimbing
                lookTarget = top
                heading = .pi * 0.5
                let dist = moveSmooth(to: top, speed: 82.0, dt: dt, species: settings.species, reduceMotion: reduceMotion)
                heading = .pi * 0.5
                if dist < 3.0 {
                    position = top
                    velocity = .zero
                    phase = .pausing(0.65)
                }
            case .pausing(var timer):
                velocity = .zero
                heading = .pi * 0.5
                lookTarget = top + Vec2(x: 0, y: 30)
                timer -= dt
                if timer <= 0 {
                    phase = .falling
                } else {
                    phase = .pausing(timer)
                }
            case .falling:
                limbPosture = .leaping
                let landingY = max(bounds.minY + legSafeMargin, min(returnPoint.y, top.y - 60.0))
                lookTarget = Vec2(x: top.x, y: landingY)
                velocity.y -= 520.0 * dt
                let desiredX = Math2D.clamp((top.x - position.x) * 3.0, min: -160, max: 160)
                velocity.x = Math2D.lerp(velocity.x, desiredX, t: min(1.0, dt * 4.0))
                position += velocity * dt
                position.x = Math2D.clamp(position.x, min: bounds.minX + legSafeMargin, max: bounds.maxX - legSafeMargin)
                turnToward((lookTarget - position).angle, maxRate: 8.0, dt: dt)
                if position.y <= landingY && velocity.y < 0 {
                    position.y = landingY
                    velocity = .zero
                    hopOffset = 0
                    bugs.emitStonePuff(at: position)
                    phase = .landing(0.04)
                }
            case .landing(var timer):
                limbPosture = .crouching
                velocity = .zero
                timer -= dt
                if timer <= 0 {
                    if position.distance(to: returnPoint) <= 4.0 {
                        climbFinished = true
                    } else {
                        phase = .returning
                    }
                } else {
                    phase = .landing(timer)
                }
            case .returning:
                lookTarget = returnPoint
                let dist = moveSmooth(to: returnPoint, speed: profile.walkSpeed * 1.2, dt: dt, species: settings.species, reduceMotion: reduceMotion)
                let yielded = dist < minSeparation * 1.4 && isSpotOccupied(returnPoint, by: otherSpiders, radius: minSeparation * 0.9)
                if dist < 4.0 || yielded {
                    if !yielded { position = returnPoint }
                    velocity = .zero
                    climbFinished = true
                }
            }
            if climbFinished {
                activity = .perched
                idleTimer = 0
                quirkCooldown = 12.0
            } else {
                activity = .wallClimbing(edge: edge, top: top, returnPoint: returnPoint, phase: phase)
            }

        case .webZipping(let target):
            if reduceMotion {
                draglineAnchor = nil
                webZipLineEnd = nil
                activity = .roaming(target: target)
                break
            }
            draglineAnchor = nil
            let safeTarget = bounds.clamped(target, inset: legSafeMargin)
            webZipLineEnd = safeTarget
            desiredSquint = 0.45
            limbPosture = .threadClimbing
            lookTarget = safeTarget
            let dist = moveSmooth(to: safeTarget, speed: profile.sprintSpeed * 1.45, dt: dt, species: settings.species, reduceMotion: reduceMotion)
            let yielded = dist < minSeparation * 1.4 && isSpotOccupied(safeTarget, by: otherSpiders, radius: minSeparation * 0.9)
            if dist < 10.0 || yielded {
                webZipLineEnd = nil
                if yielded && isHeadingHome && safeTarget.distance(to: bounds.clamped(myPerch, inset: legSafeMargin)) < minSeparation * 1.6 {
                    isHeadingHome = false
                }
                activity = .perched
                idleTimer = 0
                quirkCooldown = 6.0
            }

        case .pendulumSwing(let anchor, let ropeLength, var timer):
            draglineAnchor = nil
            webZipLineEnd = anchor
            limbPosture = .threadHolding
            desiredSquint = 0.25
            timer -= dt

            velocity.y -= 520.0 * dt
            velocity = velocity * (1.0 - min(0.5, dt * 1.4))
            var nextPos = position + velocity * dt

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
            turnToward((anchor - position).angle, maxRate: 7.5, dt: dt)
            lookTarget = anchor

            if timer <= 0 || (velocity.length < 18 && timer < 1.2) {
                activity = .webZipping(target: bounds.clamped(anchor, inset: legSafeMargin))
            } else {
                activity = .pendulumSwing(anchor: anchor, ropeLength: ropeLength, timer: timer)
            }

        case .weaving(let strandId, let isRepair, let phase):
            guard strandId < web.strands.count else {
                weavingEndpoints = nil
                activity = .perched
                break
            }
            if weavingEndpoints?.strandId != strandId {
                let ep = web.preferredEndpoints(for: strandId, from: position)
                weavingEndpoints = (strandId: strandId, start: ep.start, end: ep.end)
            }
            let startNode = weavingEndpoints!.start
            let endNode = weavingEndpoints!.end
            let rawStart = web.nodes[startNode].position
            let rawEnd = web.nodes[endNode].position
            // Clamp walk targets inside bounds and clear of the camera notch; keep dragline anchored to real silk.
            func clampWeaveTarget(_ p: Vec2) -> Vec2 {
                var c = bounds.clamped(p, inset: legSafeMargin)
                if let notch = web.notchRect, notch.minY < bounds.maxY - 2.0 {
                    let clearY = max(bounds.minY + legSafeMargin, notch.minY - 16.0)
                    if c.x > notch.minX - 14.0 && c.x < notch.maxX + 14.0 && c.y > clearY && c.y <= notch.maxY {
                        c.y = clearY
                    }
                }
                return c
            }
            let posA = clampWeaveTarget(rawStart)
            let posB = clampWeaveTarget(rawEnd)
            let weaveSpeed = profile.walkSpeed * 0.88

            switch phase {
            case .movingToStart:
                draglineAnchor = nil
                webZipLineEnd = nil
                lookTarget = posA
                let startOccupied = isSpotOccupied(posA, by: otherSpiders, radius: minSeparation * 1.05)
                let startTol = (startOccupied && moveStallTimer > 0.45) ? (minSeparation * 1.15) : 11.0
                if moveSmooth(to: posA, speed: weaveSpeed * 1.15, dt: dt, species: settings.species, reduceMotion: reduceMotion) < startTol {
                    moveStallTimer = 0
                    lastMoveCheckPos = position
                    activity = .weaving(strandId: strandId, isRepair: isRepair, phase: .spinningToEnd)
                    draglineAnchor = rawStart
                }
            case .spinningToEnd:
                draglineAnchor = rawStart
                webZipLineEnd = nil
                lookTarget = posB
                limbPosture = .spinning
                let endOccupied = isSpotOccupied(posB, by: otherSpiders, radius: minSeparation * 1.05)
                let endTol = (endOccupied && moveStallTimer > 0.45) ? (minSeparation * 1.15) : 11.0
                if moveSmooth(to: posB, speed: weaveSpeed, dt: dt, species: settings.species, reduceMotion: reduceMotion) < endTol {
                    if isRepair {
                        web.repairStrand(strandId)
                        stats.strandsRepaired += 1
                    } else {
                        web.markStrandBuilt(strandId)
                        stats.strandsSpun += 1
                    }
                    draglineAnchor = nil
                    velocity = .zero
                    weavingEndpoints = nil
                    // Pause between strands.
                    activity = .weaving(strandId: strandId, isRepair: isRepair, phase: .pause(Self.attachTime))
                }
            case .pause(var t):
                draglineAnchor = nil
                velocity = .zero
                // Dab the spinnerets against the silk to glue the thread down.
                abdomenSwing = sin(Math2D.clamp(1.0 - t / Self.attachTime, min: 0, max: 1) * .pi) * (strandId % 2 == 0 ? 0.42 : -0.42)
                t -= dt
                if t <= 0 {
                    if !isRepair, let nextId = web.nextStrandToBuild(excluding: claimedStrands) {
                        activity = .weaving(strandId: nextId, isRepair: false, phase: .movingToStart)
                    } else if isRepair, let nextTorn = web.nextStrandToRepair(excluding: claimedStrands) {
                        activity = .weaving(strandId: nextTorn, isRepair: true, phase: .movingToStart)
                    } else {
                        activity = .perched
                        idleTimer = 0
                    }
                } else {
                    activity = .weaving(strandId: strandId, isRepair: isRepair, phase: .pause(t))
                }
            }

        case .investigating(let target, var timer):
            draglineAnchor = nil
            webZipLineEnd = nil
            limbPosture = .probing
            desiredSquint = 0.35
            let flankAngle = Double(agentIndex) * 2.094 + 0.4
            let spreadTarget = agentIndex == 0 ? target : bounds.clamped(target + Vec2.fromAngle(flankAngle, length: minSeparation * 0.85), inset: legSafeMargin)
            lookTarget = spreadTarget
            timer -= dt
            let dist = moveSmooth(to: spreadTarget, speed: profile.sprintSpeed * 0.85, dt: dt, species: settings.species, reduceMotion: reduceMotion)
            let yielded = dist < minSeparation * 1.4 && isSpotOccupied(spreadTarget, by: otherSpiders, radius: minSeparation * 0.9)
            if yielded {
                velocity = .zero
                activity = .perched
                idleTimer = 0
                quirkCooldown = 4.0
                break
            }
            if dist < 15.0 {
                velocity = .zero
                turnToward((cursor - position).angle, maxRate: 6.0, dt: dt)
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
                stalkStationaryTimer = 0
                activity = .perched
                idleTimer = 0
                break
            }

            if !isLureActive && cursorSpeed < 12.0 {
                stalkStationaryTimer += dt
                if stalkStationaryTimer > 3.5 {
                    stalkStationaryTimer = 0
                    stalkCooldown = 4.5
                    activity = .perched
                    idleTimer = 0
                    break
                }
            } else {
                stalkStationaryTimer = 0
            }

            // Pick a stable, well-separated flank slot around the cursor so spiders never orbit into each other.
            let stableBase = (myPerch - cursor).lengthSquared > 16 ? (myPerch - cursor).angle : (Double(agentIndex) * 2.094)
            let flankSpread = agentIndex == 0 ? 0.0 : (agentIndex % 2 == 1 ? 1.05 : -1.05)
            let standoff = max(36.0, minSeparation * 0.95) + Double(agentIndex) * 10.0
            let creepTarget = bounds.clamped(cursor + Vec2.fromAngle(stableBase + flankSpread, length: standoff), inset: legSafeMargin)
            let distToSlot = position.distance(to: creepTarget)
            let slotBlocked = distToSlot < minSeparation * 1.35 && isSpotOccupied(creepTarget, by: otherSpiders, radius: minSeparation * 0.9)

            if distToCursor < 32 || distToSlot < 12.0 || slotBlocked {
                velocity = .zero
                turnToward((cursor - position).angle, maxRate: 6.5, dt: dt)
                if settings.species == .jumpingSpider {
                    desiredHeadTilt = 0.24
                }
                if !isLureActive && cursorSpeed > 240 {
                    activity = .fleeing(timer: 1.4)
                } else {
                    activity = .stalking(target: creepTarget, hopCooldown: hopCooldown)
                }
            } else {
                let stalkSpeed = profile.walkSpeed * (profile.canHop ? 1.05 : 0.78)
                _ = moveSmooth(to: creepTarget, speed: stalkSpeed * strideBurst(dt: dt, species: settings.species), dt: dt, species: settings.species, reduceMotion: reduceMotion)

                hopCooldown -= dt
                if profile.canHop && hopCooldown <= 0 && distToCursor < 120 && distToCursor > 48 && distToSlot > 32 {
                    launchLeap(to: Vec2.lerp(position, creepTarget, t: 0.65), reduceMotion: reduceMotion)
                    break
                }
                activity = .stalking(target: creepTarget, hopCooldown: hopCooldown)
            }

        case .fleeing(var timer):
            desiredSquint = -0.35
            // Flee toward its own perch so startled spiders scatter cleanly without piling up.
            let rawRetreat = agentIndex == 0 ? web.retreatPosition : myPerch
            let retreat = bounds.clamped(rawRetreat, inset: legSafeMargin)
            draglineAnchor = nil
            webZipLineEnd = nil
            lookTarget = retreat
            timer -= dt
            let distToRetreat = position.distance(to: retreat)
            if distToRetreat < 12.0 || (distToRetreat < minSeparation * 1.35 && isSpotOccupied(retreat, by: otherSpiders, radius: minSeparation * 0.9)) {
                velocity = .zero
                turnToward((cursor - position).angle, maxRate: 6.0, dt: dt)
            } else {
                _ = moveSmooth(to: retreat, speed: profile.sprintSpeed, dt: dt, species: settings.species, reduceMotion: reduceMotion)
            }
            if timer <= 0 {
                activity = .perched
                idleTimer = 0
            } else {
                activity = .fleeing(timer: timer)
            }

        case .hunting(let bugId, var wrapProgress):
            desiredSquint = 0.60
            draglineAnchor = nil
            guard let bug = bugs.bugs.first(where: { $0.id == bugId }),
                  bug.state != .dragged, bug.state != .consumed, !bug.isRejected else {
                webZipLineEnd = nil
                wrappingFacingAngle = nil
                activity = .perched
                idleTimer = 0
                break
            }
            lookTarget = bug.position
            let realBugDist = position.distance(to: bounds.clamped(bug.position, inset: legSafeMargin))
            if case .flying = bug.state, wrapProgress <= 0, realBugDist > 260.0 * max(0.85, settings.sizeScale) {
                webZipLineEnd = nil
                wrappingFacingAngle = nil
                activity = .perched
                idleTimer = 0
                break
            }
            let reachableBugPos: Vec2
            switch bug.state {
            case .flying:
                let leadTime = min(0.5, realBugDist / max(1.0, profile.sprintSpeed))
                reachableBugPos = bounds.clamped(bug.position + bug.velocity * leadTime, inset: legSafeMargin)
            default:
                reachableBugPos = bounds.clamped(bug.position, inset: legSafeMargin)
            }
            let bugDist = position.distance(to: reachableBugPos)
            if settings.species == .mossback {
                if pounceBugId != bugId {
                    pounceBugId = bugId
                    pounceHitCount = 0
                }
                desiredFangs = 1.0
                if bugDist > 150 {
                    activity = .hunting(bugId: bugId, wrapProgress: 0)
                    moveSmooth(to: reachableBugPos, speed: profile.sprintSpeed, dt: dt, species: settings.species, reduceMotion: reduceMotion)
                } else {
                    beginMossbackPounce(bugId: bugId, target: reachableBugPos, reduceMotion: reduceMotion)
                }
                break
            }
            if settings.species == .suitSpider && suitVariant == .symbiote && !reduceMotion && bugDist > 48 && bugDist < 155 {
                // Symbiote lashes a dark tendril and lunges straight onto the bug.
                webZipLineEnd = reachableBugPos
                symbioteSurge = max(symbioteSurge, 0.85)
                desiredFangs = 1.0
                activity = .hunting(bugId: bugId, wrapProgress: 0)
                moveSmooth(to: reachableBugPos, speed: profile.sprintSpeed * 1.65, dt: dt, species: settings.species, reduceMotion: reduceMotion)
                break
            }
            if profile.canHop && !reduceMotion && bugDist > 42 && bugDist < 140 && !(settings.species == .suitSpider && suitVariant == .stealth) {
                launchLeap(to: reachableBugPos, reduceMotion: reduceMotion, huntBugId: bugId)
                break
            }
            if profile.canWebZip && bugDist > 140 && !(settings.species == .suitSpider && suitVariant == .stealth) {
                webZipLineEnd = reachableBugPos
            } else {
                webZipLineEnd = nil
            }
            let huntSpeed = profile.canWebZip ? profile.sprintSpeed * 1.2 : profile.sprintSpeed
            let ritual = PreyRitual.ritual(for: bug.kind, species: settings.species)
            let mouthDistance = Self.mouthReach(species: settings.species, scale: settings.sizeScale)
            if wrapProgress > 0 && realBugDist > 48.0 * max(1.0, settings.sizeScale) { wrapProgress = 0 }

            if wrapProgress <= 0 && realBugDist >= max(15.0, mouthDistance + 1.0) {
                activity = .hunting(bugId: bugId, wrapProgress: 0)
                wrappingFacingAngle = nil
                desiredFangs = ritual.silk > 0 ? 0.2 : 0.9
                // Creeps up on anything that can hurt it.
                let wary = ritual.isWary && realBugDist < 70 * max(1.0, settings.sizeScale)
                moveSmooth(to: reachableBugPos, speed: huntSpeed * (wary ? 0.35 : 1.0), dt: dt, species: settings.species, reduceMotion: reduceMotion)
            } else if case .eaten(let eaten) = bug.state {
                // Back to a meal it was scared away from.
                activity = .feeding(bugId: bugId, carry: 0, progress: eaten)
                wrappingFacingAngle = nil
            } else {
                if settings.species == .suitSpider && suitVariant == .stealth && wrapProgress <= 0 {
                    cloakAlpha = 1.0
                    venomStrikePulse = 1.0
                }
                velocity = .zero
                webZipLineEnd = nil
                // The body holds one line to the prey; only the legs work.
                if wrappingFacingAngle == nil {
                    let toBug = bug.position - position
                    wrappingFacingAngle = toBug.length > 3.0 ? toBug.angle : heading
                }
                if case .wrapped(let already) = bug.state { wrapProgress = max(wrapProgress, already) }
                let moment = ritual.moment(at: wrapProgress)
                let scale = settings.sizeScale
                // Prey is worked on at leg's length, then pulled to the mouth.
                let holdDistance = mouthDistance + 6.0 * scale
                let facing = wrappingFacingAngle!
                var standoff = holdDistance
                var facesAway = false
                var heldAt: Double? = nil

                switch moment {
                case .opening(let t):
                    switch ritual.opening {
                    case .grab, .none:
                        let pulled = Math2D.smoothstep(Math2D.clamp((t - 0.3) / 0.7, min: 0, max: 1))
                        let distance = Math2D.lerp(holdDistance, mouthDistance, t: pulled)
                        limbPosture = .gathering
                        ik.preyDistance = distance
                        if t > 0.3 { heldAt = distance }
                        desiredFangs = 0.8
                        desiredPalps = 0.8
                    case .bite:
                        // Fangs in and holding on while it beats its wings.
                        standoff = mouthDistance
                        limbPosture = .pinning
                        desiredFangs = t < 0.2 ? 1.0 : 0.15
                        desiredPalps = 0.6
                    case .tap:
                        let startled = t > 0.5 && t < 0.78
                        standoff = holdDistance + (startled ? 13.0 : 4.0) * scale
                        limbPosture = startled ? .crouching : .probing
                        desiredPalps = 1.0
                        if startled { bugs.defendBug(id: bugId) }
                    }
                case .wrapping(let t):
                    facesAway = ritual.throwsSilk
                    if facesAway { standoff = 25.0 * scale }
                    limbPosture = facesAway ? .throwingSilk : .wrapping
                    isCombingSilk = true
                    abdomenSwing = reduceMotion ? 0 : sin(ik.combPhase) * 0.10
                    desiredFangs = 0.1
                    desiredPalps = 0.5
                    bugs.setBugSilk(id: bugId, silk: t * ritual.silk, roll: t * 3.0)
                    if bug.kind == .glitchBug && t > 0.5 && !reduceMotion && bugs.blinkBug(id: bugId, within: bounds) {
                        wrappingFacingAngle = nil
                    }
                case .gathering(let t):
                    // Step up to the parcel, hook the front legs over it, pull it in.
                    let pulled = Math2D.smoothstep(Math2D.clamp((t - 0.5) / 0.5, min: 0, max: 1))
                    let distance = Math2D.lerp(holdDistance, mouthDistance, t: pulled)
                    limbPosture = .gathering
                    ik.preyDistance = distance
                    if t > 0.5 { heldAt = distance }
                    desiredFangs = 0.9
                    desiredPalps = 0.9
                case .biting(let t):
                    heldAt = mouthDistance
                    limbPosture = .pinning
                    desiredFangs = abs(cos(t * .pi * 2.0))
                    desiredPalps = 0.8
                }

                turnToward(facesAway ? facing + .pi : facing, maxRate: 9.0, dt: dt)
                if let heldAt {
                    // The prey comes to the spider, not the other way round.
                    let spot = position + Vec2.fromAngle(heading, length: heldAt)
                    bugs.holdBug(id: bugId, at: Vec2.lerp(bug.position, spot, t: min(1.0, dt * 18.0)))
                } else {
                    let station = bug.position - Vec2.fromAngle(facing, length: standoff)
                    position = Vec2.lerp(position, station, t: min(1.0, dt * 7.0))
                }

                wrapProgress += dt / ritual.total
                bugs.setBugWrapped(id: bugId, progress: min(0.999, wrapProgress))

                var storesIt = false
                if settings.species == .orbWeaver && ritual.carriesHome, case .gathering = moment {
                    // Leave this one hanging and see to the next while it is still struggling.
                    storesIt = bugs.nearestTrappedBug(to: position, excluding: claimedBugIds.union([bugId])) != nil
                }
                if wrapProgress >= 1.0 && ritual.isRejected {
                    bugs.rejectBug(id: bugId, away: heading)
                    wrappingFacingAngle = nil
                    idleTimer = 0
                    // Wipes the taste off.
                    activity = .grooming(timer: 3.2)
                } else if wrapProgress >= 1.0 || storesIt {
                    stats.bugsCaught += 1
                    if bug.kind == .goldenBeetle {
                        // The golden beetle repairs up to three strands.
                        for _ in 0..<3 {
                            if let torn = web.nextStrandToRepair() {
                                web.repairStrand(torn)
                                stats.strandsRepaired += 1
                            }
                        }
                    } else if bug.kind == .glitchBug && !reduceMotion {
                        hopVelocity = 135.0
                    }
                    wrappingFacingAngle = nil
                    idleTimer = 0
                    strideClock = 0
                    if storesIt {
                        bugs.setBugWrapped(id: bugId, progress: 1.0)
                        web.addCachedCocoon(at: bug.position)
                        activity = .perched
                    } else {
                        activity = .feeding(bugId: bugId, carry: ritual.carriesHome ? 3.5 : 0, progress: 0)
                    }
                } else {
                    activity = .hunting(bugId: bugId, wrapProgress: wrapProgress)
                }
            }

        case .feeding(let bugId, var carry, var progress):
            draglineAnchor = nil
            webZipLineEnd = nil
            guard let bug = bugs.bugs.first(where: { $0.id == bugId }), bug.state != .dragged, bug.state != .consumed else {
                activity = .perched
                idleTimer = 0
                break
            }
            desiredSquint = 0.30
            let ritual = PreyRitual.ritual(for: bug.kind, species: settings.species)
            var roll = bug.roll
            if carry > 0 {
                // Web spiders haul the parcel home and eat there.
                carry -= dt
                desiredFangs = 0.15
                // Held against the mouth on the way.
                limbPosture = .feeding
                ik.handling = 0
                let dest = bounds.clamped(myPerch, inset: legSafeMargin)
                lookTarget = dest
                if moveSmooth(to: dest, speed: profile.walkSpeed * 0.8, dt: dt, species: settings.species, reduceMotion: reduceMotion) < 16.0 {
                    carry = 0
                }
                if carry <= 0 { strideClock = 0 }
            } else {
                velocity = .zero
                lookTarget = bug.position
                limbPosture = settings.species == .jumpingSpider ? .pinning : .feeding
                strideClock += dt
                // Each round re-bites and turns the prey, then drinks in quick pulses.
                let round = strideClock.truncatingRemainder(dividingBy: ritual.round)
                if ritual.isMashed {
                    // Chewed and turned without a break until it is a pellet.
                    ik.handling = 0.6
                    desiredFangs = abs(sin(strideClock * 9.0))
                    desiredPalps = 1.0
                    roll += dt * 0.5
                } else if round < 0.8 {
                    let t = round / 0.8
                    ik.handling = sin(t * .pi)
                    desiredFangs = abs(sin(t * .pi * 2.0))
                    desiredPalps = 1.0
                    roll += dt * 0.42
                } else {
                    ik.handling = 0
                    desiredFangs = 0.12
                    desiredPalps = 0.3
                    let envelope = sin((round - 0.8) / (ritual.round - 0.8) * .pi)
                    desiredPump = sin(strideClock * 2.0 * .pi * Self.pumpRate) * envelope
                }
                progress += dt / ritual.meal
                fullness = min(1.0, fullness + dt * 0.10)
            }
            let mouth = position + Vec2.fromAngle(heading, length: Self.mouthReach(species: settings.species, scale: settings.sizeScale))
            bugs.setBugEaten(id: bugId, progress: progress, mouth: mouth, roll: roll, dt: dt)
            if progress >= 1.0 {
                // Clean up after eating.
                activity = .grooming(timer: 2.6)
                idleTimer = 0
                quirkCooldown = 5.0
            } else {
                activity = .feeding(bugId: bugId, carry: carry, progress: progress)
            }

        case .chomping(var timer):
            draglineAnchor = nil
            webZipLineEnd = nil
            velocity = .zero
            limbPosture = .feeding
            ik.handling = 0
            strideClock += dt
            desiredFangs = strideClock < 0.12 || (strideClock >= 0.24 && strideClock < 0.36) ? 1.0 : 0.05
            desiredPalps = 0.7
            timer -= dt
            if timer <= 0 {
                activity = .perched
                idleTimer = 0
                quirkCooldown = 5.0
            } else {
                activity = .chomping(timer: timer)
            }

        case .homing(var rest, let legs):
            draglineAnchor = nil
            webZipLineEnd = nil
            let reachablePerch = bounds.clamped(myPerch, inset: legSafeMargin)
            lookTarget = reachablePerch
            let homeward = reachablePerch - position
            let distance = homeward.length
            let homingArrival = max(80.0, minSeparation * 1.5)
            if distance < homingArrival {
                isHeadingHome = false
                if isSpotOccupied(reachablePerch, by: otherSpiders, radius: minSeparation * 0.9) {
                    activity = .perched
                } else {
                    activity = .roaming(target: reachablePerch)
                }
                break
            }
            // Carry on from the throw for a moment, then line up.
            position += velocity * dt
            velocity = velocity * max(0, 1.0 - dt * 9.0)
            turnToward(homeward.angle, maxRate: 9.0, dt: dt)
            rest -= dt
            if rest > 0 {
                activity = .homing(rest: rest, legs: legs)
                break
            }
            homingLegs = legs + 1
            velocity = .zero
            if reduceMotion {
                activity = .roaming(target: reachablePerch)
                break
            }
            // Pull itself along a thread, then jump, a little off the straight line each time.
            let pulling = legs % 2 == 0
            let reach = min(distance, pulling ? 330.0 : 190.0)
            let drift = reach < distance ? sin(personalitySeed * 5.0 + Double(legs) * 2.1) * 34.0 : 0
            let direction = homeward / distance
            let target = bounds.clamped(position + direction * reach + direction.perpendicular() * drift, inset: legSafeMargin)
            if position.distance(to: target) <= 18.0 {
                isHeadingHome = false
                activity = .roaming(target: reachablePerch)
                break
            }
            if pulling {
                activity = .webZipping(target: target)
            } else {
                launchLeap(to: target)
            }

        case .dangling, .sleeping:
            break
        }

        // Between legs of the trip home it stops only briefly.
        if isHeadingHome, case .perched = activity {
            activity = .homing(rest: 0.14, legs: homingLegs)
        }

        // Watchdog: if a traveling spider makes no net progress (stalled OR orbiting in a circle), settle cleanly.
        let travelTarget: Vec2?
        let isTravelActivity: Bool
        switch activity {
        case .roaming(let t), .silkPatrol(let t), .webZipping(let t), .investigating(let t, _):
            isTravelActivity = true
            travelTarget = t
        case .rappelling:
            isTravelActivity = true
            travelTarget = nil
        case .windowPatrol(let phase):
            if case .pausing = phase { isTravelActivity = false } else { isTravelActivity = true }
            travelTarget = nil
        case .hunting(_, let wp) where wp <= 0:
            isTravelActivity = true
            travelTarget = nil
        case .weaving(_, _, .movingToStart), .weaving(_, _, .spinningToEnd):
            isTravelActivity = true
            travelTarget = nil
        case .menuBarPeeking(_, _, let emerging):
            isTravelActivity = !emerging
            travelTarget = nil
        default:
            isTravelActivity = false
            travelTarget = nil
        }
        if isTravelActivity {
            moveStallTimer += dt
            let stallLimit = reduceMotion ? 2.2 : 1.4
            if position.distance(to: lastMoveCheckPos) >= 14.0 {
                moveStallTimer = 0
                lastMoveCheckPos = position
            }

            // Detect tight circling / ant-mill orbits: lots of distance walked, tiny net displacement.
            orbitPathLength += velocity.length * dt
            orbitWindowTimer += dt
            var isOrbiting = false
            if orbitWindowTimer >= 1.5 {
                let netDisp = position.distance(to: orbitWindowStartPos)
                if orbitPathLength >= 75.0 && netDisp < 42.0 {
                    isOrbiting = true
                }
                orbitPathLength = 0
                orbitWindowTimer = 0
                orbitWindowStartPos = position
            }

            if let t = travelTarget {
                let d = position.distance(to: t)
                if d < bestTargetDist - 12.0 {
                    bestTargetDist = d
                    travelOrbitTimer = 0
                } else {
                    travelOrbitTimer += dt
                    if travelOrbitTimer >= (reduceMotion ? 2.4 : 1.6) {
                        isOrbiting = true
                    }
                }
            } else {
                travelOrbitTimer = 0
                bestTargetDist = .greatestFiniteMagnitude
            }

            if moveStallTimer >= stallLimit || isOrbiting {
                // Truly stalled or orbiting in a death circle — break out cleanly with staggered cooldown.
                moveStallTimer = 0
                lastMoveCheckPos = position
                travelOrbitTimer = 0
                bestTargetDist = .greatestFiniteMagnitude
                orbitPathLength = 0
                orbitWindowTimer = 0
                orbitWindowStartPos = position
                webZipLineEnd = nil
                draglineAnchor = nil
                weavingEndpoints = nil
                velocity = .zero
                if isHeadingHome && position.distance(to: bounds.clamped(myPerch, inset: legSafeMargin)) < max(80.0, minSeparation * 2.2) {
                    isHeadingHome = false
                }
                activity = .perched
                idleTimer = 0
                quirkCooldown = 2.0 + Double(agentIndex) * 1.4
            }
        } else {
            moveStallTimer = 0
            lastMoveCheckPos = position
            travelOrbitTimer = 0
            bestTargetDist = .greatestFiniteMagnitude
            orbitPathLength = 0
            orbitWindowTimer = 0
            orbitWindowStartPos = position
        }

        // The abdomen trails the front of the body.
        abdomenAngle = Math2D.lerpAngle(abdomenAngle, heading + abdomenSwing, t: min(1.0, dt * (abdomenSwing == 0 ? 6.0 : 16.0)))
        fangSpread = Math2D.lerp(fangSpread, desiredFangs, t: min(1.0, dt * 14.0))
        if reduceMotion {
            palpActivity = 0
            pump = 0
        } else {
            palpActivity = Math2D.lerp(palpActivity, desiredPalps, t: min(1.0, dt * 8.0))
            palpPhase += dt * 15.0 * palpActivity
            pump = desiredPump
        }
        eyeSquint = Math2D.lerp(eyeSquint, desiredSquint, t: min(1.0, dt * 7.0))
        headTilt = Math2D.lerp(headTilt, desiredHeadTilt, t: min(1.0, dt * 6.0))

        // Keep the body and legs inside the window and clear of the notch.
        if !allowOutOfBounds {
            position = bounds.clamped(position, inset: legSafeMargin)
            if let notch = web.notchRect, notch.minY < bounds.maxY - 2.0 {
                let clearY = max(bounds.minY + legSafeMargin, notch.minY - 16.0)
                if position.x > notch.minX - 14.0 && position.x < notch.maxX + 14.0 && position.y > clearY && position.y <= notch.maxY {
                    position.y = clearY
                }
            }
        }

        // Only weigh the web down while moving, otherwise it never settles.
        if hopOffset == 0 && !allowOutOfBounds && velocity.lengthSquared > 1.0 {
            web.applyWeight(at: position, radius: 30 * settings.sizeScale, forceY: -100 * settings.sizeScale, dt: dt)
        }

        ik.update(
            bodyPosition: position,
            heading: heading,
            velocity: velocity,
            species: settings.species,
            sizeScale: settings.sizeScale,
            posture: limbPosture,
            web: web,
            dt: dt
        )
        updateDisplayPose(species: settings.species, reduceMotion: reduceMotion, dt: dt)
    }

    private mutating func updateDisplayPose(species: SpiderSpecies, reduceMotion: Bool, dt: Double) {
        guard species == .mossback, !reduceMotion, !isDangling else {
            displayPose = nil
            displayPoseClock = 0
            return
        }
        displayPoseClock += max(0, dt)
        guard displayPose == nil || displayPoseClock >= 0.1 else { return }
        displayPoseClock = displayPose == nil ? 0 : displayPoseClock.truncatingRemainder(dividingBy: 0.1)

        let snappedPosition = Vec2(x: (position.x / 2).rounded() * 2, y: (position.y / 2).rounded() * 2)
        let directionStep = 2.0 * Double.pi / 16.0
        let snappedHeading = Math2D.normalizeAngle((heading / directionStep).rounded() * directionStep)
        let turn = Math2D.normalizeAngle(snappedHeading - heading)
        func heldPoint(_ point: Vec2) -> Vec2 {
            (point - position).rotated(by: turn) + snappedPosition
        }
        var heldLegs = ik.legs
        for i in heldLegs.indices {
            heldLegs[i].worldHip = heldPoint(heldLegs[i].worldHip)
            heldLegs[i].worldKnee = heldPoint(heldLegs[i].worldKnee)
            heldLegs[i].worldAnkle = heldPoint(heldLegs[i].worldAnkle)
            heldLegs[i].worldFoot = heldPoint(heldLegs[i].worldFoot)
            heldLegs[i].stepStart = heldPoint(heldLegs[i].stepStart)
            heldLegs[i].stepTarget = heldPoint(heldLegs[i].stepTarget)
        }
        displayPose = SpiderDisplayPose(
            position: snappedPosition,
            heading: snappedHeading,
            abdomenAngle: snappedHeading,
            lookTarget: heldPoint(lookTarget),
            hopOffset: hopOffset,
            legs: heldLegs,
            headTilt: headTilt,
            eyeSquint: eyeSquint,
            fangSpread: fangSpread,
            palpActivity: palpActivity,
            palpPhase: palpPhase
        )
    }

    private func isSpotOccupied(_ spot: Vec2, by others: [Vec2], radius: Double) -> Bool {
        let rSq = radius * radius
        return others.contains { $0.distanceSquared(to: spot) < rSq }
    }

    private func pickFreeWaypoint(
        from waypoints: [Vec2],
        preferredIndex: Int,
        others: [Vec2],
        clearance: Double,
        bounds: Rect2,
        inset: Double
    ) -> Vec2? {
        guard !waypoints.isEmpty else { return nil }
        let count = waypoints.count
        for offset in 0..<count {
            let idx = (preferredIndex + offset) % count
            let cand = bounds.clamped(waypoints[idx], inset: inset)
            if !isSpotOccupied(cand, by: others, radius: clearance) {
                return cand
            }
        }
        return nil
    }

    public var isWindowPatrolling: Bool {
        if case .windowPatrol = activity { return true }
        return false
    }

    /// Rappels down to walk a stretch of the front window's top edge. False if it is busy or the window is out of reach.
    mutating func startWindowPatrol(along edge: (minX: Double, maxX: Double, y: Double), bounds: Rect2, sizeScale: Double) -> Bool {
        guard case .perched = activity,
              edge.maxX - edge.minX >= 120.0,
              edge.y > bounds.minY + 38.0,
              edge.y < bounds.maxY - 22.0 else { return false }
        let inset = min(min(bounds.width, bounds.height) * 0.22, 14.0 * max(0.5, sizeScale))
        let landingX = Math2D.clamp(position.x, min: edge.minX + 36.0, max: edge.maxX - 36.0)
        let landing = bounds.clamped(Vec2(x: landingX, y: edge.y), inset: inset)
        guard position.distance(to: landing) <= 260.0 else { return false }
        activity = .windowPatrol(phase: .descending(anchor: position, landing: landing))
        quirkCooldown = 14.0
        idleTimer = 0
        return true
    }

    private mutating func triggerIdleQuirk(
        bounds: Rect2,
        cursor: Vec2,
        myPerch: Vec2,
        otherSpiders: [Vec2],
        minSeparation: Double,
        settings: SpiderSettings,
        web: WebSystem,
        reduceMotion: Bool
    ) {
        // Mix in the index so spiders of one species choose differently.
        let roll = abs(sin(breathPhase * 7.31 + personalitySeed * 5.73 + Double(position.x) * 0.03 + Double(position.y) * 0.02))
        let safeInset = min(min(bounds.width, bounds.height) * 0.22, 14.0 * max(0.5, settings.sizeScale))

        // Curious colony-mates occasionally visit a distant neighbor at a polite flanking offset.
        if !otherSpiders.isEmpty && socialCooldown <= 0 && (settings.species == .jumpingSpider || settings.species == .suitSpider) && roll > 0.88 {
            if let friend = otherSpiders.max(by: { $0.distanceSquared(to: position) < $1.distanceSquared(to: position) }),
               position.distance(to: friend) > minSeparation * 2.4 {
                let approachAngle = (position - friend).angle + (agentIndex % 2 == 0 ? 0.55 : -0.55)
                let visitSpot = bounds.clamped(friend + Vec2.fromAngle(approachAngle, length: minSeparation * 1.35), inset: safeInset)
                if !isSpotOccupied(visitSpot, by: otherSpiders, radius: minSeparation * 0.95) {
                    activity = .roaming(target: visitSpot)
                    idleTimer = 0
                    socialCooldown = 14.0
                    quirkCooldown = 4.8 * perchedTimingFactor
                    return
                }
            }
        }

        switch settings.species {
        case .orbWeaver:
            // Stays near its zone, grooms, checks silk, peeks from the menu bar.
            if roll < 0.34 {
                activity = .grooming(timer: 2.0 + 1.2 * abs(sin(personalitySeed * 2.3)))
                quirkCooldown = 6.2 * perchedTimingFactor
            } else if settings.homeCorner.isTop && roll < 0.62 {
                let peekOffset = Double(agentIndex - 1) * 48.0
                let peekX = Math2D.clamp(myPerch.x + peekOffset, min: bounds.minX + 52, max: bounds.maxX - 52)
                activity = .menuBarPeeking(edgePos: Vec2(x: peekX, y: bounds.maxY - 6), timer: 2.2 + Double(agentIndex) * 0.4, emerging: true)
                quirkCooldown = 9.0 * perchedTimingFactor
            } else {
                let driftAngle = breathPhase * 1.9 + personalitySeed * 4.2
                let roamTarget = bounds.clamped(myPerch + Vec2.fromAngle(driftAngle, length: 56.0), inset: 48)
                activity = .silkPatrol(target: roamTarget)
                quirkCooldown = 5.5 * perchedTimingFactor
            }
            idleTimer = 0

        case .jumpingSpider:
            // Restless: leaps around its web and makes short excursions just outside, always returning well within a minute.
            if timeOutsideWeb >= 30.0 {
                let homeDest = pickFreeWaypoint(from: web.patrolWaypoints, preferredIndex: Int(roll * 100.0) + agentIndex * 2, others: otherSpiders, clearance: minSeparation * 1.1, bounds: bounds, inset: safeInset) ?? bounds.clamped(myPerch, inset: safeInset)
                if position.distance(to: homeDest) < 220 && !reduceMotion {
                    launchLeap(to: homeDest, reduceMotion: reduceMotion)
                } else {
                    headHome()
                }
            } else if roll < 0.74,
                      let wp = pickFreeWaypoint(from: web.patrolWaypoints, preferredIndex: Int(roll * 100.0) + agentIndex * 2, others: otherSpiders, clearance: minSeparation * 1.1, bounds: bounds, inset: safeInset) {
                if position.distance(to: wp) < 220 && roll > 0.18 {
                    launchLeap(to: wp, reduceMotion: reduceMotion)
                } else {
                    activity = .roaming(target: wp)
                }
            } else {
                // Short playful excursion just outside the web edge (never across the whole screen).
                let angle = breathPhase * 4.7 + personalitySeed * 3.9 + roll * 5.0
                let excursion = 52.0 + 68.0 * abs(cos(breathPhase * 3.1 + personalitySeed * 2.7))
                let dest = bounds.clamped(myPerch + Vec2.fromAngle(angle, length: excursion), inset: 44.0)
                if position.distance(to: dest) < 200 && roll > 0.25 {
                    launchLeap(to: dest, reduceMotion: reduceMotion)
                } else {
                    activity = .roaming(target: dest)
                }
            }
            idleTimer = 0
            quirkCooldown = 3.2 * perchedTimingFactor

        case .tarantula:
            // Long rests and slow walks.
            if roll < 0.48 {
                activity = .grooming(timer: 2.8 + Double(agentIndex) * 0.6)
                quirkCooldown = 8.2 * perchedTimingFactor
            } else if let wp = pickFreeWaypoint(from: web.patrolWaypoints, preferredIndex: Int(roll * 100.0) + agentIndex * 2, others: otherSpiders, clearance: minSeparation * 1.1, bounds: bounds, inset: safeInset) {
                activity = .silkPatrol(target: wp)
                quirkCooldown = 7.5 * perchedTimingFactor
            } else {
                let drift = bounds.clamped(myPerch + Vec2.fromAngle(personalitySeed * 5.1 + breathPhase, length: 64), inset: 48)
                activity = .silkPatrol(target: drift)
                quirkCooldown = 6.5 * perchedTimingFactor
            }
            idleTimer = 0

        case .radioactiveOrigin:
            // Drops from high perches and darts between zones.
            if settings.homeCorner.isTop && roll < 0.48 {
                let dropDist = min(145.0, bounds.height * (0.36 + 0.14 * abs(sin(personalitySeed * 3.7))))
                let targetY = max(bounds.minY + 46, position.y - dropDist)
                activity = .rappelling(anchor: position, targetY: targetY, returning: false)
                quirkCooldown = 6.8 * perchedTimingFactor
            } else if let wp = pickFreeWaypoint(from: web.patrolWaypoints, preferredIndex: Int(roll * 100.0) + agentIndex * 2, others: otherSpiders, clearance: minSeparation * 1.1, bounds: bounds, inset: safeInset) {
                launchLeap(to: wp, reduceMotion: reduceMotion)
                quirkCooldown = 5.0 * perchedTimingFactor
            } else {
                let ambush = bounds.clamped(myPerch + Vec2.fromAngle(personalitySeed * 6.3 + breathPhase, length: 72), inset: 48)
                launchLeap(to: ambush, reduceMotion: reduceMotion)
                quirkCooldown = 5.0 * perchedTimingFactor
            }
            idleTimer = 0

        case .mossback:
            // Ender Blocky occasionally vanishes and reappears across the web like an Enderman.
            if teleportsInsteadOfJumping && !reduceMotion && roll < 0.48 {
                let dest: Vec2
                if let wp = pickFreeWaypoint(from: web.patrolWaypoints, preferredIndex: Int(roll * 100.0) + agentIndex * 2, others: otherSpiders, clearance: minSeparation * 1.1, bounds: bounds, inset: safeInset) {
                    dest = wp
                } else {
                    let angle = breathPhase * 2.3 + personalitySeed * 4.7
                    dest = bounds.clamped(myPerch + Vec2.fromAngle(angle, length: 92.0), inset: safeInset)
                }
                if position.distance(to: dest) >= 24.0 {
                    launchLeap(to: dest, reduceMotion: reduceMotion)
                    quirkCooldown = 5.0 * perchedTimingFactor
                    idleTimer = 0
                    break
                }
            }
            // Still stone, with an occasional climb or head-turn step.
            if !reduceMotion && roll < 0.30 {
                startWallClimb(bounds: bounds, returnPoint: myPerch, sizeScale: settings.sizeScale)
            } else if !reduceMotion && roll < 0.68 {
                headTurnTimer = 0.12
                headTurnStep = roll < 0.34 ? -1 : 1
                activity = .perched
                quirkCooldown = 4.5 * perchedTimingFactor
            } else if !web.patrolWaypoints.isEmpty {
                let idx = (Int(roll * 100.0) + agentIndex * 2) % web.patrolWaypoints.count
                activity = .silkPatrol(target: web.patrolWaypoints[idx])
                quirkCooldown = 7.0 * perchedTimingFactor
            } else {
                activity = .roaming(target: myPerch)
                quirkCooldown = 7.0 * perchedTimingFactor
            }
            idleTimer = 0

        case .suitSpider:
            switch suitVariant {
            case .classic:
                // Classic Suit: occasional upside-down hang from the top edge, web-zips, short leaps.
                if settings.homeCorner.isTop && !reduceMotion && roll < 0.30 {
                    let dropDist = min(115.0, bounds.height * 0.28)
                    let targetY = max(bounds.minY + 56, position.y - dropDist)
                    activity = .rappelling(anchor: position, targetY: targetY, returning: false)
                    quirkCooldown = 6.2 * perchedTimingFactor
                } else if !web.patrolWaypoints.isEmpty {
                    let idx = (Int(roll * 100.0) + agentIndex * 2) % web.patrolWaypoints.count
                    let wp = web.patrolWaypoints[idx]
                    let dist = position.distance(to: wp)
                    if reduceMotion {
                        activity = .silkPatrol(target: wp)
                    } else if dist >= 190 {
                        activity = .webZipping(target: wp)
                    } else if dist > 45 {
                        launchLeap(to: wp, reduceMotion: reduceMotion)
                    } else {
                        activity = .silkPatrol(target: wp)
                    }
                    quirkCooldown = 4.2 * perchedTimingFactor
                } else {
                    let sideToggle = (agentIndex % 2 == 0) ? (abs(position.x - bounds.minX) > abs(position.x - bounds.maxX)) : (abs(position.x - bounds.minX) <= abs(position.x - bounds.maxX))
                    let farX = sideToggle ? bounds.minX + 64 : bounds.maxX - 64
                    let farY = bounds.maxY - 52 - Double(agentIndex) * 28.0
                    let farTarget = bounds.clamped(Vec2(x: farX, y: farY), inset: 48)
                    activity = reduceMotion ? .silkPatrol(target: farTarget) : .webZipping(target: farTarget)
                    quirkCooldown = 5.0 * perchedTimingFactor
                }

            case .symbiote:
                // Symbiote Black: aggressive tendril-zips & fast predatory prowling.
                if !web.patrolWaypoints.isEmpty {
                    let idx = (Int(roll * 100.0) + agentIndex * 2) % web.patrolWaypoints.count
                    let wp = web.patrolWaypoints[idx]
                    if !reduceMotion && position.distance(to: wp) >= 95 {
                        symbioteSurge = 0.85
                        activity = .webZipping(target: wp)
                    } else {
                        activity = .roaming(target: wp)
                    }
                    quirkCooldown = 3.6 * perchedTimingFactor
                } else {
                    let sideToggle = (agentIndex % 2 == 0) ? (abs(position.x - bounds.minX) > abs(position.x - bounds.maxX)) : (abs(position.x - bounds.minX) <= abs(position.x - bounds.maxX))
                    let farX = sideToggle ? bounds.minX + 64 : bounds.maxX - 64
                    let farY = bounds.maxY - 52 - Double(agentIndex) * 28.0
                    let farTarget = bounds.clamped(Vec2(x: farX, y: farY), inset: 48)
                    if !reduceMotion { symbioteSurge = 0.85 }
                    activity = reduceMotion ? .roaming(target: farTarget) : .webZipping(target: farTarget)
                    quirkCooldown = 4.2 * perchedTimingFactor
                }

            case .stealth:
                // Stealth Crimson: silent low-profile cloaked dashes along waypoints.
                if !web.patrolWaypoints.isEmpty {
                    let idx = (Int(roll * 100.0) + agentIndex * 2) % web.patrolWaypoints.count
                    let wp = web.patrolWaypoints[idx]
                    activity = roll < 0.55 ? .silkPatrol(target: wp) : .roaming(target: wp)
                    quirkCooldown = 4.8 * perchedTimingFactor
                } else {
                    let driftAngle = breathPhase * 2.1 + personalitySeed * 4.5
                    let dash = bounds.clamped(myPerch + Vec2.fromAngle(driftAngle, length: 84.0), inset: 48)
                    activity = .roaming(target: dash)
                    quirkCooldown = 4.8 * perchedTimingFactor
                }
            }
            idleTimer = 0
        }
    }

    private mutating func turnToward(_ targetAngle: Double, maxRate: Double, dt: Double) {
        let diff = Math2D.normalizeAngle(targetAngle - heading)
        let maxStep = maxRate * dt
        let step = Math2D.clamp(diff, min: -maxStep, max: maxStep)
        heading = Math2D.normalizeAngle(heading + step)
    }

    static let attachTime = 0.24
    /// Sucking pulses per second. Measured at 4.9 to 7.4 in feeding cobweb spiders (BAS Bulletin, 2006).
    static let pumpRate = 5.2

    /// Distance from the body center to the middle of prey held in the fangs.
    public static func mouthReach(species: SpiderSpecies, scale: Double) -> Double {
        (species == .jumpingSpider ? 9.5 : 7.8) * scale + 3.8
    }

    /// Spiders walk in short runs with brief stops. Returns the speed factor for this moment.
    private mutating func strideBurst(dt: Double, species: SpiderSpecies) -> Double {
        // Tarantulas walk slowly without stopping.
        guard species != .tarantula else { return 1.0 }
        strideClock += dt
        let period = species == .jumpingSpider ? 0.85 : 1.7
        let pause = species == .jumpingSpider ? 0.34 : 0.22
        let cycle = strideClock / period + personalitySeed
        // Vary the stop length so the rhythm does not repeat exactly.
        let stop = pause * (0.6 + 0.8 * abs(sin(cycle.rounded(.down) * 2.4)))
        return cycle - cycle.rounded(.down) < 1.0 - stop ? 1.12 : 0.0
    }

    private mutating func aimHeading(at angle: Double) {
        headingAim = Math2D.normalizeAngle(angle)
        headingAimTimer = 0.25
    }

    private func reactionTime(species: SpiderSpecies) -> Double {
        let base = 0.12 + 0.16 * abs(sin(personalitySeed * 4.1 + breathPhase * 0.7))
        return species == .jumpingSpider ? base * 0.65 : base
    }

    private mutating func beginInvestigation(after target: Vec2, species: SpiderSpecies, timer: Double) {
        reactionDelay = reactionTime(species: species)
        reactionTarget = target
        reactionTimer = timer
        reactionIsHunt = false
    }

    /// Turns toward the target and accelerates smoothly.
    @discardableResult
    private mutating func moveSmooth(
        to target: Vec2,
        speed: Double,
        dt: Double,
        species: SpiderSpecies,
        reduceMotion: Bool = false
    ) -> Double {
        let delta = target - position
        let dist = delta.length
        guard dist > 1e-4 else {
            velocity = Vec2.lerp(velocity, .zero, t: min(1.0, dt * 12.0))
            return 0
        }

        let effectiveSpeed = reduceMotion ? speed * 0.6 : speed
        let goalDir = delta / dist
        var dir = goalDir

        // Wall-aware smooth lateral steering around colony-mates so passing spiders never collide head-on or ram walls.
        if !currentOtherSpiders.isEmpty && dist > 10.0 {
            let avoidRange = currentAvoidRadius * 1.5
            var steer = Vec2.zero
            let rightSide = Vec2(x: goalDir.y, y: -goalDir.x)

            func isSideBlocked(_ side: Vec2) -> Bool {
                let probe = position + side * (currentAvoidRadius * 0.65)
                let margin = currentSafeMargin + 10.0
                if probe.x < currentBounds.minX + margin || probe.x > currentBounds.maxX - margin ||
                   probe.y < currentBounds.minY + margin || probe.y > currentBounds.maxY - margin {
                    return true
                }
                if let notch = currentNotchRect, notch.minY < currentBounds.maxY - 2.0 {
                    let clearY = max(currentBounds.minY + currentSafeMargin, notch.minY - 16.0)
                    if probe.x > notch.minX - 14.0 && probe.x < notch.maxX + 14.0 && probe.y > clearY && probe.y <= notch.maxY {
                        return true
                    }
                }
                return false
            }

            // If our right side is blocked by a wall/notch, hold the wall lane while the oncoming spider
            // (whose right side is open!) veers inward — prevents both spiders dodging into the same lane.
            let leftSide = Vec2(x: -rightSide.x, y: -rightSide.y)
            let rightBlocked = isSideBlocked(rightSide)
            let leftBlocked = isSideBlocked(leftSide)

            for other in currentOtherSpiders {
                let toOther = other - position
                let d = toOther.length
                guard d > 0.5 && d < avoidRange else { continue }
                let toOtherUnit = toOther / d
                let forwardDot = toOtherUnit.dot(goalDir)
                if forwardDot > -0.1 {
                    let ramp = Math2D.smoothstep((forwardDot + 0.1) / 0.85)
                    let proximity = (avoidRange - d) / avoidRange
                    let sideDot = toOtherUnit.dot(rightSide)
                    let dodgeSide: Vec2?
                    let dodgeWeight: Double
                    if abs(sideDot) > 0.28 {
                        // Neighbor is clearly to one side: gently steer away to break rotational orbit symmetry.
                        let away = sideDot > 0 ? leftSide : rightSide
                        let awayBlocked = sideDot > 0 ? leftBlocked : rightBlocked
                        dodgeSide = awayBlocked ? nil : away
                        dodgeWeight = 0.85
                    } else {
                        // Head-on: strong right-hand passing rule so wide 1.5x spiders pass cleanly along walls.
                        dodgeSide = rightBlocked ? nil : rightSide
                        dodgeWeight = 1.45
                    }
                    if let dodgeSide {
                        steer += dodgeSide * (proximity * ramp * dodgeWeight)
                    }
                }
            }
            let steerLen = steer.length
            if steerLen > 0.001 {
                let capped = steerLen > 1.20 ? (steer * (1.20 / steerLen)) : steer
                dir = (goalDir + capped).normalized
                headingAim = nil
            }
        }

        let targetAngle = dir.angle
        let angleError = abs(Math2D.normalizeAngle(targetAngle - heading))

        let maxTurnRate = species == .tarantula ? 7.0 : 9.0
        turnToward(targetAngle, maxRate: maxTurnRate, dt: dt)

        // Slow down for sharp turns and near the target.
        let alignFactor = Math2D.clamp(1.0 - (angleError / 1.65), min: 0.25, max: 1.0)
        let arrivalFactor = Math2D.clamp(dist / 22.0, min: 0.28, max: 1.0)
        let desiredVel = dir * (effectiveSpeed * speedFactor * alignFactor * arrivalFactor)
        velocity = Vec2.lerp(velocity, desiredVel, t: min(1.0, dt * 12.0))

        let stepVec = velocity * dt
        if angleError < 0.7 && stepVec.dot(goalDir) >= dist {
            position = target
            return 0
        }
        position += stepVec
        return position.distance(to: target)
    }

    /// A startled tarantula kicks a cloud of hairs off its abdomen.
    private mutating func spawnHairPuff(reduceMotion: Bool = false) {
        guard !reduceMotion, puffCooldown <= 0 else { return }
        puffCooldown = 0.55
        if hairPuffs.count < 6 {
            hairPuffs.append(HairPuff(position: position, radius: 5, maxRadius: 30, life: 1.0, maxLife: 1.0))
        }
    }

    private mutating func stepHairPuffs(dt: Double) {
        for i in (0..<hairPuffs.count).reversed() {
            hairPuffs[i].life -= dt
            if hairPuffs[i].life <= 0 {
                hairPuffs.remove(at: i)
            } else {
                let p = 1.0 - (hairPuffs[i].life / hairPuffs[i].maxLife)
                hairPuffs[i].radius = Math2D.lerp(5, hairPuffs[i].maxRadius, t: p)
            }
        }
    }

    private mutating func spawnEnderBurst(at center: Vec2, scale: Double) {
        let count = 20
        let s = max(0.65, scale)
        for i in 0..<count {
            let angle = (Double(i) / Double(count)) * 2.0 * .pi + sin(breathPhase * 3.1 + Double(i) * 1.7) * 0.22
            let radius = (4.0 + Double((i * 5) % 10)) * s
            let speed = (48.0 + Double((i * 11) % 48)) * s
            let maxLife = 0.56 + Double(i % 4) * 0.08
            let size = (3.2 + Double(i % 3) * 1.1) * s
            enderParticles.append(EnderParticle(
                position: center + Vec2.fromAngle(angle, length: radius),
                velocity: Vec2.fromAngle(angle, length: speed),
                size: size,
                shade: i % 3,
                life: maxLife,
                maxLife: maxLife
            ))
        }
        if enderParticles.count > 56 {
            enderParticles.removeFirst(enderParticles.count - 56)
        }
    }

    private mutating func stepEnderParticles(dt: Double) {
        for i in (0..<enderParticles.count).reversed() {
            enderParticles[i].life -= dt
            if enderParticles[i].life <= 0 {
                enderParticles.remove(at: i)
            } else {
                enderParticles[i].position += enderParticles[i].velocity * dt
                enderParticles[i].velocity = enderParticles[i].velocity * pow(0.90, dt * 60.0)
            }
        }
    }

    private mutating func updateSuitCloak(
        species: SpiderSpecies,
        cursor: Vec2,
        cursorSpeed: Double,
        bugs: BugSystem,
        dt: Double,
        reduceMotion: Bool
    ) {
        // Cyber Stealth Bot -> Stealth (variant 0): optical cloak while stalking or hunting at range.
        if species == .mossback && variantIndex == 0 {
            var shouldCloak = false
            switch activity {
            case .stalking, .fleeing:
                shouldCloak = true
            case .hunting(let bugId, let wrapProgress):
                if wrapProgress <= 0,
                   let bug = bugs.bugs.first(where: { $0.id == bugId }),
                   position.distance(to: bug.position) > 42.0 {
                    shouldCloak = true
                }
            case .pouncing(_, _, _, let progress, _, _, let hitCount):
                // Hidden through the crouch and most of the jump, then snaps into view on the bug.
                shouldCloak = progress < 0.7 && hitCount == 0
            default:
                shouldCloak = false
            }
            if cursorSpeed > 220 && cursor.distance(to: position) < 150 {
                shouldCloak = true
            }
            let target: Double = shouldCloak ? (reduceMotion ? 0.32 : 0.08) : 1.0
            let rate = 14.0
            cloakAlpha = Math2D.lerp(cloakAlpha, target, t: min(1.0, dt * rate))
            return
        }

        // Origami Spider -> Crane (variant 2 / .stealth): stealth shimmer while stalking & hunting.
        guard species == .suitSpider && suitVariant == .stealth else {
            cloakAlpha = 1.0
            return
        }
        var shouldCloak = false, isResting = false
        switch activity {
        case .perched, .roaming, .silkPatrol, .sleeping:
            shouldCloak = true
            isResting = true
        case .stalking, .fleeing:
            shouldCloak = true
        case .hunting(let bugId, let wrapProgress):
            if wrapProgress <= 0,
               let bug = bugs.bugs.first(where: { $0.id == bugId }),
               position.distance(to: bug.position) > 44.0 {
                shouldCloak = true
            }
        default:
            shouldCloak = false
        }
        if venomStrikePulse > 0.12 {
            shouldCloak = false
        }
        if cursorSpeed > 180 && cursor.distance(to: position) < 160 {
            shouldCloak = true
        }
        let target: Double = shouldCloak ? (isResting ? Self.restingCloak : reduceMotion ? 0.28 : 0.14) : 1.0
        let rate = shouldCloak ? 6.0 : 14.0
        cloakAlpha = Math2D.lerp(cloakAlpha, target, t: min(1.0, dt * rate))
    }

    private mutating func stepIsotopeMotes(dt: Double, species: SpiderSpecies, scale: Double, reduceMotion: Bool) {
        for i in (0..<isotopeMotes.count).reversed() {
            isotopeMotes[i].life -= dt
            if isotopeMotes[i].life <= 0 {
                isotopeMotes.remove(at: i)
            } else {
                isotopeMotes[i].position += isotopeMotes[i].velocity * dt
                isotopeMotes[i].velocity = isotopeMotes[i].velocity * pow(0.94, dt * 60.0)
            }
        }

        guard species == .radioactiveOrigin, !reduceMotion else { return }
        isotopeCooldown = max(0, isotopeCooldown - dt)
        let speedSq = velocity.lengthSquared
        let excited = bioPulse > 0.22
        guard (speedSq > 20.0 || excited), isotopeCooldown <= 0 else { return }

        let s = max(0.6, scale)
        let phase = breathPhase * 11.3 + personalitySeed * 7.1 + Double(isotopeMotes.count) * 1.9
        let spreadAngle = heading + .pi + sin(phase) * 1.15
        let offsetDist = (5.0 + 6.0 * abs(cos(phase * 0.7))) * s
        let driftAngle = spreadAngle + cos(phase * 1.3) * 0.7
        let driftSpeed = (excited ? 22.0 : 12.0) * s
        let maxLife = excited ? 0.85 : 0.72
        let radius = (1.15 + 0.75 * abs(sin(phase * 2.1))) * s

        isotopeMotes.append(IsotopeMote(
            position: position + Vec2.fromAngle(spreadAngle, length: offsetDist),
            velocity: Vec2.fromAngle(driftAngle, length: driftSpeed) + Vec2(x: 0, y: 6.0 * s),
            radius: radius,
            life: maxLife,
            maxLife: maxLife
        ))
        if isotopeMotes.count > 18 {
            isotopeMotes.removeFirst(isotopeMotes.count - 18)
        }
        isotopeCooldown = excited ? 0.09 : 0.14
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
                }
                if venomSplatters.count < 18 {
                    venomSplatters.append(VenomSplatter(position: p + Vec2(x: 6, y: -4), radius: 2.4, life: 1.8, maxLife: 1.8))
                }
                if venomSplatters.count < 18 {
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
