import Foundation

public struct SpiderLeg: Equatable, Sendable {
    public let index: Int
    /// -1 left, +1 right. The spider faces +X.
    public let side: Double
    /// 0 is the front pair, 3 the rear.
    public let pair: Int
    /// Which of the two alternating groups this leg steps with.
    public let gaitGroup: Int

    public var worldHip: Vec2
    public var worldKnee: Vec2
    public var worldAnkle: Vec2
    public var worldFoot: Vec2

    public var stepStart: Vec2
    public var stepTarget: Vec2
    public var stepProgress: Double
    public var liftAmount: Double

    public var isStepping: Bool {
        stepProgress < 1.0
    }
}

public enum LimbPosture: Equatable, Sendable {
    case normal
    case probing
    case grooming
    case waving
    case leaping
    case dangling
    case sleeping
    case crouching
    /// Holding prey and rolling it while the hind legs lay silk on it.
    case wrapping
    /// Facing away from prey and throwing silk back at it.
    case throwingSilk
    /// Holding prey down with the front legs.
    case pinning
    /// Front legs out to the prey, bending as they pull it in.
    case gathering
    case feeding
    /// Guiding the thread out with a hind leg.
    case spinning
    case threadDescending
    case threadClimbing
    case threadHolding
}

public struct SpiderIK: Sendable {
    public private(set) var legs: [SpiderLeg] = []
    private var postureTime: Double = 0
    private var prevHeading: Double = 0
    private var lastPosture: LimbPosture = .normal
    private var groomSlot = 0

    /// 0 at takeoff, 1 at landing.
    var leapProgress: Double = 0
    /// How much the legs are turning the prey, 0 to 1.
    var handling: Double = 0
    /// Distance from the body centre to prey being pulled in.
    var preyDistance: Double = 0
    /// Freezes looping leg motion for Reduce Motion.
    var holdsPoseStill = false
    var combPhase: Double { postureTime * 2.0 * .pi * Self.combRate }
    private static let combRate = 2.3
    private static let groomStroke = 1.3

    public init() {}

    private struct PairSpec {
        let hipX: Double
        let hipY: Double
        let footX: Double
        let footY: Double
        /// Positive bends the leg forward, negative back.
        let archForward: Double
        let archOutward: Double
        let maxReach: Double
    }

    private func pairSpec(pair: Int, species: SpiderSpecies, scale: Double) -> PairSpec {
        let safeScale = max(0.1, scale)
        let m = species.profile.legScale * safeScale
        let s: PairSpec
        if species == .mossback {
            switch pair {
            case 0:  s = PairSpec(hipX: 3.4,  hipY: 2.4, footX: 20.0, footY: 14.5, archForward: 1.0, archOutward: 1.4, maxReach: 29.0)
            case 1:  s = PairSpec(hipX: 1.8,  hipY: 3.2, footX: 7.0,  footY: 19.5, archForward: 0.6, archOutward: 1.5, maxReach: 26.0)
            case 2:  s = PairSpec(hipX: 0.0,  hipY: 3.0, footX: -7.0, footY: 19.0, archForward: -0.6, archOutward: 1.5, maxReach: 26.0)
            default: s = PairSpec(hipX: -1.4, hipY: 2.4, footX: -20.5, footY: 14.0, archForward: -1.0, archOutward: 1.4, maxReach: 30.0)
            }
        } else if species == .jumpingSpider {
            switch pair {
            case 0:  s = PairSpec(hipX: 4.2,  hipY: 3.6, footX: 18.0,  footY: 14.5, archForward:  4.5, archOutward: 6.5, maxReach: 27.0)
            case 1:  s = PairSpec(hipX: 2.0,  hipY: 4.4, footX: 6.0,   footY: 19.0, archForward:  2.0, archOutward: 7.0, maxReach: 24.0)
            case 2:  s = PairSpec(hipX: -0.2, hipY: 4.2, footX: -7.0,  footY: 18.5, archForward: -2.0, archOutward: 6.8, maxReach: 24.0)
            default: s = PairSpec(hipX: -2.2, hipY: 3.4, footX: -19.5, footY: 14.0, archForward: -4.5, archOutward: 6.5, maxReach: 28.0)
            }
        } else {
            switch pair {
            case 0:  s = PairSpec(hipX: 3.2,  hipY: 2.0, footX: 25.5,  footY: 16.5, archForward:  6.0, archOutward: 8.5, maxReach: 37.0)
            case 1:  s = PairSpec(hipX: 1.8,  hipY: 2.5, footX: 9.5,   footY: 24.5, archForward:  2.5, archOutward: 9.2, maxReach: 33.0)
            case 2:  s = PairSpec(hipX: 0.2,  hipY: 2.5, footX: -9.5,  footY: 24.0, archForward: -2.5, archOutward: 9.0, maxReach: 33.0)
            default: s = PairSpec(hipX: -1.1, hipY: 2.0, footX: -26.0, footY: 16.5, archForward: -6.0, archOutward: 8.5, maxReach: 38.0)
            }
        }
        return PairSpec(
            hipX: s.hipX * safeScale, hipY: s.hipY * safeScale,
            footX: s.footX * m, footY: s.footY * m,
            archForward: s.archForward * m, archOutward: s.archOutward * m,
            maxReach: s.maxReach * m
        )
    }

    /// Places the knee and ankle between hip and foot.
    /// Mirrored across the spine so the legs do not twist into a pinwheel on turns.
    public static func solveThreeSegmentLeg(
        hip: Vec2,
        foot: Vec2,
        heading: Double,
        side: Double,
        archForward: Double,
        archOutward: Double,
        liftAmount: Double = 0.0
    ) -> (knee: Vec2, ankle: Vec2) {
        let delta = foot - hip
        let forwardDir = Vec2.fromAngle(heading)
        let sideDir = forwardDir.perpendicular() * side

        // Tuck the knee in mid-step.
        let fold = 1.0 - liftAmount * 0.22
        let kneeOffset = forwardDir * (archForward * 0.65) + sideDir * (archOutward * (0.55 + liftAmount * 0.16))
        let knee = hip + delta * (0.42 * fold) + kneeOffset

        let ankle = Vec2.lerp(knee, foot, t: 0.58) + sideDir * (archOutward * 0.14)
        return (knee, ankle)
    }

    public mutating func reset(
        bodyPosition: Vec2,
        heading: Double,
        species: SpiderSpecies,
        sizeScale: Double,
        web: WebSystem? = nil
    ) {
        legs.removeAll()
        prevHeading = heading
        for pair in 0..<4 {
            let spec = pairSpec(pair: pair, species: species, scale: sizeScale)
            for sideIndex in 0..<2 {
                let side: Double = sideIndex == 0 ? -1.0 : 1.0
                let idx = pair * 2 + sideIndex
                let gaitGroup = (pair + sideIndex) % 2

                let hipLocal = Vec2(x: spec.hipX, y: spec.hipY * side)
                let footLocal = Vec2(x: spec.footX, y: spec.footY * side)
                let worldHip = bodyPosition + hipLocal.rotated(by: heading)
                var worldFoot = bodyPosition + footLocal.rotated(by: heading)
                if let web, let grip = web.nearestPointOnActiveStrand(
                    to: worldFoot,
                    hip: worldHip,
                    maxReach: spec.maxReach * 0.96,
                    bodyPosition: bodyPosition,
                    heading: heading,
                    side: side,
                    searchRadius: 36.0 * sizeScale
                ) {
                    worldFoot = grip
                }
                let (knee, ankle) = Self.solveThreeSegmentLeg(
                    hip: worldHip,
                    foot: worldFoot,
                    heading: heading,
                    side: side,
                    archForward: spec.archForward,
                    archOutward: spec.archOutward
                )

                legs.append(SpiderLeg(
                    index: idx,
                    side: side,
                    pair: pair,
                    gaitGroup: gaitGroup,
                    worldHip: worldHip,
                    worldKnee: knee,
                    worldAnkle: ankle,
                    worldFoot: worldFoot,
                    stepStart: worldFoot,
                    stepTarget: worldFoot,
                    stepProgress: 1.0,
                    liftAmount: 0.0
                ))
            }
        }
    }

    /// Where a leg goes when the pose, not the gait, controls it. Facing +X, nil to leave it planted.
    private func posedFoot(leg: SpiderLeg, spec: PairSpec, posture: LimbPosture, scale: Double, species: SpiderSpecies) -> (foot: Vec2, lift: Double)? {
        let side = leg.side
        let t = postureTime
        func at(_ x: Double, _ y: Double) -> Vec2 { Vec2(x: x * scale, y: y * scale * side) }
        let alternate = side > 0 ? 0.0 : Double.pi

        switch posture {
        case .grooming:
            // One leg at a time is pulled through the fangs; the hind pair rub together.
            let slot = (groomSlot + Int(t / Self.groomStroke)) % 5
            if slot == 3 {
                guard leg.pair == 3 else { return nil }
                let rub = sin(t * 13.0 + alternate)
                return (at(-21.0 + rub * 3.0, 2.6), 0.35)
            }
            let turn: (pair: Int, side: Double) = [(0, -1.0), (0, 1.0), (1, -1.0), (0, 1.0), (1, 1.0)][slot]
            guard leg.pair == turn.pair && side == turn.side else { return nil }
            let u = t.truncatingRemainder(dividingBy: Self.groomStroke) / Self.groomStroke
            let pull = Math2D.smoothstep(Math2D.clamp((u - 0.2) / 0.65, min: 0, max: 1))
            let nibble = sin(t * 30.0) * 0.35
            return (at(Math2D.lerp(17.0, 8.0, t: pull) + nibble, Math2D.lerp(-1.5, 1.2, t: pull)), 0.6)

        case .waving:
            guard leg.pair == 0 else { return nil }
            // Semaphore: raise, hold, swap.
            let raised = 0.5 + 0.5 * Math2D.clamp(sin(t * 5.2 + alternate) * 1.8, min: -1, max: 1)
            return (Vec2(x: spec.footX * (0.82 + 0.30 * raised), y: spec.footY * (1.15 - 0.45 * raised) * side), 0.35 + 0.65 * raised)

        case .probing:
            guard leg.pair == 0 else { return nil }
            let probe = max(0, sin(t * 6.0 + (side > 0 ? .pi : 0)))
            return (Vec2(x: spec.footX + probe * 3.0 * scale, y: spec.footY * side), probe * 0.4)

        case .crouching:
            if species == .mossback {
                return (Vec2(x: spec.footX * 0.72, y: spec.footY * 0.72 * side), 0.12)
            }
            guard leg.pair == 0 else { return nil }
            return (Vec2(x: spec.footX * 1.04, y: spec.footY * 0.86 * side), 0.75)

        case .wrapping:
            let comb = combPhase + alternate
            switch leg.pair {
            case 1, 2:
                // The middle legs roll the prey.
                let turn = comb * 0.5 + (leg.pair == 2 ? .pi * 0.5 : 0)
                let reach = leg.pair == 1 ? 18.0 : 13.0
                return (at(reach + cos(turn) * 1.5, 5.2 + sin(turn) * 1.2), 0.15)
            case 3:
                // Out from the spinnerets, round the body, onto the prey.
                let sweep = 0.5 - 0.5 * cos(comb)
                return (at(Math2D.lerp(-18.0, 13.0, t: sweep), 3.0 + 12.0 * sin(sweep * .pi) + 2.5 * sweep), 0.25 + 0.35 * sin(sweep * .pi))
            default:
                return nil
            }

        case .throwingSilk:
            guard leg.pair == 3 else { return nil }
            let sweep = 0.5 - 0.5 * cos(combPhase + alternate)
            return (at(Math2D.lerp(-16.5, -30.0, t: sweep), Math2D.lerp(2.5, 6.0, t: sweep)), 0.2 + 0.5 * sin(sweep * .pi))

        case .pinning:
            guard leg.pair == 0 else { return nil }
            let shift = sin(t * 7.0 + alternate) * 0.9 * handling
            return (at(13.5 + shift, 6.0), 0.1)

        case .gathering:
            guard leg.pair <= 1 else { return nil }
            // Hooked over the far side of the prey.
            let x = preyDistance + (leg.pair == 0 ? 2.5 : -1.0) * scale
            return (Vec2(x: x, y: (leg.pair == 0 ? 3.2 : 5.4) * scale * side), 0.15)

        case .feeding:
            guard leg.pair == 1 else { return nil }
            // Legs II steady the prey at the mouth and turn it between drinks.
            let turn = t * 8.0 + alternate
            return (at(12.0 + cos(turn) * 1.7 * handling, 4.6 + sin(turn) * 1.2 * handling), 0.12)

        case .spinning:
            guard leg.pair == 3 && side > 0 else { return nil }
            let pull = sin(t * 11.0)
            return (at(-20.0 - pull * 4.0, 4.0 + pull * 1.4), 0.3)

        default:
            return nil
        }
    }

    public mutating func update(
        bodyPosition: Vec2,
        heading: Double,
        velocity: Vec2,
        species: SpiderSpecies,
        sizeScale: Double,
        posture: LimbPosture,
        web: WebSystem? = nil,
        dt: Double
    ) {
        if legs.count != 8 {
            reset(bodyPosition: bodyPosition, heading: heading, species: species, sizeScale: sizeScale)
        }

        if posture != lastPosture {
            if posture == .grooming { groomSlot = (groomSlot + 2) % 5 }
            lastPosture = posture
            postureTime = 0
        }
        if posture != .feeding && posture != .pinning { handling = 0 }
        if !holdsPoseStill { postureTime += dt }
        let headingDelta = abs(Math2D.normalizeAngle(heading - prevHeading))
        let angularSpeed = headingDelta / max(1.0 / 240.0, dt)
        prevHeading = heading

        let speed = velocity.length
        let safeScale = max(0.1, sizeScale)
        let baseThreshold = 7.8 * species.profile.legScale * sizeScale
        // Step sooner while turning so feet do not end up behind the body.
        let stepThreshold = angularSpeed > 1.2 ? baseThreshold * 0.50 : (speed < 3.0 ? baseThreshold * 0.65 : baseThreshold)
        let stepDuration = Math2D.clamp(
            0.16 * species.profile.legScale * safeScale - speed * 0.00050,
            min: 0.075,
            max: 0.20
        )

        // In the air the legs follow the body without stepping.
        switch posture {
        case .dangling, .leaping, .threadDescending, .threadClimbing, .threadHolding:
            for i in legs.indices {
                let leg = legs[i]
                let spec = pairSpec(pair: leg.pair, species: species, scale: sizeScale)
                let hipLocal = Vec2(x: spec.hipX, y: spec.hipY * leg.side)
                let targetLocal: Vec2
                let alternate = leg.gaitGroup == 0 ? 0.0 : Double.pi
                switch posture {
                case .leaping:
                    // Hind legs push off and trail, then everything reaches forward to land.
                    let landing = Math2D.smoothstep(leapProgress)
                    let reachX = leg.pair < 2 ? Math2D.lerp(0.86, 1.14, t: landing) : Math2D.lerp(1.20, 0.72, t: landing)
                    let tuckY = leg.pair < 2 ? 0.74 : Math2D.lerp(0.50, 0.86, t: landing)
                    targetLocal = Vec2(x: spec.footX * reachX, y: spec.footY * tuckY * leg.side)
                case .threadDescending:
                    // Head down, hind legs braking the thread behind, front legs open.
                    switch leg.pair {
                    case 3:
                        let pay = sin(postureTime * 6.0 + alternate) * 3.0
                        targetLocal = Vec2(x: (-24.0 + pay) * sizeScale, y: 1.6 * sizeScale * leg.side)
                    case 2:
                        targetLocal = Vec2(x: spec.footX * 0.9, y: spec.footY * 0.52 * leg.side)
                    default:
                        targetLocal = Vec2(x: spec.footX * 0.84, y: spec.footY * 0.82 * leg.side)
                    }
                case .threadClimbing:
                    // Hand over hand up the thread ahead.
                    let reach = sin(postureTime * 15.0 + alternate)
                    switch leg.pair {
                    case 0: targetLocal = Vec2(x: (20.0 + reach * 6.0) * sizeScale, y: 1.8 * sizeScale * leg.side)
                    case 1: targetLocal = Vec2(x: (13.0 + reach * 4.5) * sizeScale, y: 3.6 * sizeScale * leg.side)
                    case 2: targetLocal = Vec2(x: spec.footX * 0.8, y: spec.footY * 0.5 * leg.side)
                    default: targetLocal = Vec2(x: spec.footX * 0.95, y: spec.footY * 0.45 * leg.side)
                    }
                case .threadHolding:
                    if leg.pair == 0 {
                        targetLocal = Vec2(x: (leg.side > 0 ? 23.0 : 17.0) * sizeScale, y: 1.6 * sizeScale * leg.side)
                    } else {
                        let drift = sin(postureTime * 2.6 + Double(i) * 1.1) * 1.6 * sizeScale
                        targetLocal = Vec2(x: spec.footX * 0.80 + drift, y: spec.footY * 0.62 * leg.side)
                    }
                default:
                    // Held by the thread, the legs feel about slowly for something to grip.
                    let search = sin(postureTime * 3.4 + Double(i) * 1.7) * 3.4 * sizeScale
                    let curl = cos(postureTime * 2.6 + Double(i) * 1.3) * 2.4 * sizeScale
                    targetLocal = Vec2(x: spec.footX * 0.74 + search, y: (spec.footY * 0.70 + curl) * leg.side)
                }

                let worldHip = bodyPosition + hipLocal.rotated(by: heading)
                let targetFoot = bodyPosition + targetLocal.rotated(by: heading)
                legs[i].worldHip = worldHip
                // Keep feet rigidly anchored to the body's frame (no rubbery/jelly stretch when dragged).
                if posture == .dangling {
                    legs[i].worldFoot = Vec2.lerp(legs[i].worldFoot, targetFoot, t: min(1.0, dt * 28.0))
                } else {
                    legs[i].worldFoot += velocity * dt
                    legs[i].worldFoot = Vec2.lerp(legs[i].worldFoot, targetFoot, t: min(1.0, dt * 16.0))
                }
                let hipToFoot = legs[i].worldFoot - worldHip
                let maxLegLen = spec.maxReach * 0.92
                if hipToFoot.length > maxLegLen {
                    legs[i].worldFoot = worldHip + hipToFoot.normalized * maxLegLen
                }
                legs[i].stepProgress = 1.0
                legs[i].liftAmount = posture == .leaping ? 0.45 : 0.0

                let (knee, ankle) = Self.solveThreeSegmentLeg(
                    hip: worldHip,
                    foot: legs[i].worldFoot,
                    heading: heading,
                    side: leg.side,
                    archForward: spec.archForward,
                    archOutward: spec.archOutward,
                    liftAmount: legs[i].liftAmount
                )
                legs[i].worldKnee = knee
                legs[i].worldAnkle = ankle
            }
            return
        default:
            break
        }

        /// How close a foot may come to the body's centre line.
        let sideMargin = 3.0 * sizeScale
        var group0Stepping = 0
        var group1Stepping = 0
        for leg in legs where leg.isStepping {
            if leg.gaitGroup == 0 { group0Stepping += 1 } else { group1Stepping += 1 }
        }
        let webHasMotion = speed > 2.0 || angularSpeed > 0.05 || (species != .mossback && (web?.kineticEnergy ?? 0) > 0.01)

        for i in legs.indices {
            let leg = legs[i]
            let spec = pairSpec(pair: leg.pair, species: species, scale: sizeScale)
            let hipLocal = Vec2(x: spec.hipX, y: spec.hipY * leg.side)
            let tuck = posture == .sleeping ? 0.58 : 1.0
            let posed = posedFoot(leg: leg, spec: spec, posture: posture, scale: safeScale, species: species)
            let idealLocal = posed?.foot ?? Vec2(x: spec.footX * tuck, y: spec.footY * tuck * leg.side)
            // Hind legs lead each wave of steps.
            let legThreshold = stepThreshold * (1.0 + Double(3 - leg.pair) * 0.05)

            let worldHip = bodyPosition + hipLocal.rotated(by: heading)
            let lead = velocity * 0.055
            let idealWorld = bodyPosition + idealLocal.rotated(by: heading) + lead

            if let posed {
                let follow = posture == .wrapping || posture == .throwingSilk ? 26.0 : 14.0
                legs[i].worldFoot = Vec2.lerp(legs[i].worldFoot, idealWorld, t: min(1.0, dt * follow))
                legs[i].stepProgress = 1.0
                legs[i].liftAmount = Math2D.lerp(legs[i].liftAmount, posed.lift, t: min(1.0, dt * follow))
            } else if legs[i].isStepping {
                legs[i].stepProgress = min(1.0, legs[i].stepProgress + dt / stepDuration)
                let p = Math2D.smoothstep(legs[i].stepProgress)
                // The foot swings out slightly rather than sliding straight.
                let swing = sin(legs[i].stepProgress * .pi)
                let outward = Vec2.fromAngle(heading).perpendicular() * (leg.side * swing * 1.4 * safeScale)
                legs[i].worldFoot = Vec2.lerp(legs[i].stepStart, legs[i].stepTarget, t: p) + outward
                legs[i].liftAmount = swing
            } else {
                // When everything is calm and the foot is already in place, skip searching the strands.
                let rawDriftSq = legs[i].worldFoot.distanceSquared(to: idealWorld)
                if webHasMotion || rawDriftSq > legThreshold * legThreshold {
                    if webHasMotion, let web, let grip = web.nearestPointOnActiveStrand(
                        to: legs[i].worldFoot,
                        hip: worldHip,
                        maxReach: spec.maxReach * 0.98,
                        bodyPosition: bodyPosition,
                        heading: heading,
                        side: leg.side,
                        searchRadius: 24.0 * safeScale
                    ) {
                        legs[i].worldFoot = Vec2.lerp(legs[i].worldFoot, grip, t: min(1.0, dt * 18.0))
                    }

                    // Only look for silk to stand on when about to step.
                    // Aim where the body will be when the foot lands, so slower steps do not leave feet trailing.
                    let travel = velocity * stepDuration
                    var landing = idealWorld + travel
                    if let web, let silkGrip = web.nearestPointOnActiveStrand(
                        to: landing,
                        hip: worldHip + travel,
                        maxReach: spec.maxReach * 0.96,
                        bodyPosition: bodyPosition + travel,
                        heading: heading,
                        side: leg.side,
                        searchRadius: 38.0 * sizeScale
                    ), (silkGrip - bodyPosition - travel).rotated(by: -heading).y * leg.side >= sideMargin {
                        // Silk closer to the middle than that would be pulled back below, and stepped to forever.
                        landing = silkGrip
                    }

                    let drift = legs[i].worldFoot.distance(to: landing - travel)
                    let otherGroupStepping = leg.gaitGroup == 0 ? group1Stepping : group0Stepping
                    let canStep = (otherGroupStepping == 0) || (drift > legThreshold * 1.45)
                    if drift > legThreshold && canStep {
                        legs[i].stepStart = legs[i].worldFoot
                        legs[i].stepTarget = landing
                        legs[i].stepProgress = 0.0
                        legs[i].liftAmount = 0.0
                        if leg.gaitGroup == 0 { group0Stepping += 1 } else { group1Stepping += 1 }
                    } else {
                        legs[i].liftAmount = 0.0
                    }
                } else {
                    legs[i].liftAmount = 0.0
                }
            }

            // Keep each foot on its own side and within reach.
            let footLocal = (legs[i].worldFoot - bodyPosition).rotated(by: -heading)
            if posed == nil && footLocal.y * leg.side < sideMargin {
                legs[i].worldFoot = Vec2.lerp(legs[i].worldFoot, idealWorld, t: 0.65)
            }
            let hipToFoot = legs[i].worldFoot - worldHip
            if hipToFoot.length > spec.maxReach {
                legs[i].worldFoot = worldHip + hipToFoot.normalized * (spec.maxReach * 0.94)
            }

            legs[i].worldHip = worldHip
            let (knee, ankle) = Self.solveThreeSegmentLeg(
                hip: worldHip,
                foot: legs[i].worldFoot,
                heading: heading,
                side: leg.side,
                archForward: spec.archForward,
                archOutward: spec.archOutward,
                liftAmount: legs[i].liftAmount
            )
            legs[i].worldKnee = knee
            legs[i].worldAnkle = ankle
        }
    }

    /// Moves the cached leg positions without searching the web again.
    public mutating func shiftAllPositions(by delta: Vec2) {
        for i in legs.indices {
            legs[i].worldHip += delta
            legs[i].worldKnee += delta
            legs[i].worldAnkle += delta
            legs[i].worldFoot += delta
            legs[i].stepStart += delta
            legs[i].stepTarget += delta
        }
    }
}
