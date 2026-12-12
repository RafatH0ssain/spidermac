import Foundation

public struct SpiderLeg: Equatable, Sendable {
    public let index: Int
    /// -1 for left side, +1 for right side (in spider local space where +X is forward).
    public let side: Double
    /// 0 = front pair, 1 = mid-front, 2 = mid-rear, 3 = rear pair
    public let pair: Int
    /// Tetrapod gait group (0 or 1)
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
}

public struct SpiderIK: Sendable {
    public private(set) var legs: [SpiderLeg] = []
    private var postureTime: Double = 0
    private var prevHeading: Double = 0

    public init() {}

    private struct PairSpec {
        let hipX: Double
        let hipY: Double
        let footX: Double
        let footY: Double
        /// Bilateral arch bias: positive archForward bends front pairs gently forward, negative bends rear pairs gently back.
        let archForward: Double
        let archOutward: Double
        let maxReach: Double
    }

    private func pairSpec(pair: Int, species: SpiderSpecies, scale: Double) -> PairSpec {
        let safeScale = max(0.1, scale)
        let m = species.profile.legScale * safeScale
        let s: PairSpec
        if species == .jumpingSpider {
            switch pair {
            case 0:  s = PairSpec(hipX: 5.2,  hipY: 5.0, footX: 18.0,  footY: 14.5, archForward:  4.5, archOutward: 6.5, maxReach: 27.0)
            case 1:  s = PairSpec(hipX: 1.8,  hipY: 5.8, footX: 6.0,   footY: 19.0, archForward:  2.0, archOutward: 7.0, maxReach: 24.0)
            case 2:  s = PairSpec(hipX: -1.8, hipY: 5.6, footX: -7.0,  footY: 18.5, archForward: -2.0, archOutward: 6.8, maxReach: 24.0)
            default: s = PairSpec(hipX: -5.2, hipY: 4.8, footX: -19.5, footY: 14.0, archForward: -4.5, archOutward: 6.5, maxReach: 28.0)
            }
        } else {
            switch pair {
            case 0:  s = PairSpec(hipX: 4.6,  hipY: 4.0, footX: 25.5,  footY: 16.5, archForward:  6.0, archOutward: 8.5, maxReach: 37.0)
            case 1:  s = PairSpec(hipX: 1.5,  hipY: 4.6, footX: 9.5,   footY: 24.5, archForward:  2.5, archOutward: 9.2, maxReach: 33.0)
            case 2:  s = PairSpec(hipX: -1.5, hipY: 4.6, footX: -9.5,  footY: 24.0, archForward: -2.5, archOutward: 9.0, maxReach: 33.0)
            default: s = PairSpec(hipX: -4.6, hipY: 4.0, footX: -26.0, footY: 16.5, archForward: -6.0, archOutward: 8.5, maxReach: 38.0)
            }
        }
        return PairSpec(
            hipX: s.hipX * safeScale, hipY: s.hipY * safeScale,
            footX: s.footX * m, footY: s.footY * m,
            archForward: s.archForward * m, archOutward: s.archOutward * m,
            maxReach: s.maxReach * m
        )
    }

    /// Pure bilateral 3-segment arachnid leg solver (hip -> knee -> ankle -> foot).
    /// Mirror-symmetric across the spine so legs do not twist into a pinwheel when turning.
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
        // sideDir points straight left for side = -1 and straight right for side = +1
        let sideDir = forwardDir.perpendicular() * side

        // Mid-step hydraulic fold tucks knee slightly closer to body before extending to plant
        let fold = 1.0 - liftAmount * 0.22
        let kneeOffset = forwardDir * (archForward * 0.65) + sideDir * (archOutward * (0.55 + liftAmount * 0.16))
        let knee = hip + delta * (0.42 * fold) + kneeOffset

        // Ankle continues smoothly along knee -> foot with subtle outward taper (strictly bilateral).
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

        postureTime += dt
        let headingDelta = abs(Math2D.normalizeAngle(heading - prevHeading))
        let angularSpeed = headingDelta / max(1.0 / 240.0, dt)
        prevHeading = heading

        let speed = velocity.length
        let safeScale = max(0.1, sizeScale)
        let baseThreshold = 7.8 * species.profile.legScale * sizeScale
        // During turns, step feet at a tighter threshold so they do not twist behind the body.
        let stepThreshold = angularSpeed > 1.2 ? baseThreshold * 0.50 : (speed < 3.0 ? baseThreshold * 0.65 : baseThreshold)
        let stepDuration = Math2D.clamp(
            0.16 * species.profile.legScale * safeScale - speed * 0.00050,
            min: 0.075,
            max: 0.20
        )

        // Airborne leaping or dangling postures follow body smoothly without ground-stepping
        if posture == .dangling || posture == .leaping {
            for i in legs.indices {
                let leg = legs[i]
                let spec = pairSpec(pair: leg.pair, species: species, scale: sizeScale)
                let hipLocal = Vec2(x: spec.hipX, y: spec.hipY * leg.side)
                let targetLocal: Vec2
                if posture == .leaping {
                    // Sleek airborne tuck: front legs reach slightly forward, rear legs trail slightly back
                    let reachX = leg.pair < 2 ? spec.footX * 1.08 : spec.footX * 0.92
                    let tuckY = spec.footY * 0.72
                    targetLocal = Vec2(x: reachX, y: tuckY * leg.side)
                } else {
                    let wave = sin(postureTime * 10.5 + Double(i) * 1.1) * 4.2 * sizeScale
                    let curl = cos(postureTime * 8.5 + Double(i) * 0.7) * 3.0 * sizeScale
                    targetLocal = Vec2(x: spec.footX * 0.76 + wave, y: (spec.footY * 0.74 + curl) * leg.side)
                }

                let worldHip = bodyPosition + hipLocal.rotated(by: heading)
                let targetFoot = bodyPosition + targetLocal.rotated(by: heading)
                legs[i].worldHip = worldHip
                legs[i].worldFoot = Vec2.lerp(legs[i].worldFoot, targetFoot, t: min(1.0, dt * 16.0))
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
        }

        var group0Stepping = 0
        var group1Stepping = 0
        for leg in legs where leg.isStepping {
            if leg.gaitGroup == 0 { group0Stepping += 1 } else { group1Stepping += 1 }
        }
        let webHasMotion = (web?.kineticEnergy ?? 0) > 0.01 || speed > 2.0 || angularSpeed > 0.05

        for i in legs.indices {
            let leg = legs[i]
            let spec = pairSpec(pair: leg.pair, species: species, scale: sizeScale)
            let hipLocal = Vec2(x: spec.hipX, y: spec.hipY * leg.side)
            let tuck = posture == .sleeping ? 0.58 : 1.0
            var idealLocal = Vec2(x: spec.footX * tuck, y: spec.footY * tuck * leg.side)

            var forcedLift: Double? = nil
            if leg.pair == 0 {
                switch posture {
                case .grooming:
                    if leg.side < 0 {
                        let brush = sin(postureTime * 8.5) * 2.8 * sizeScale
                        idealLocal = Vec2(x: 11.0 * sizeScale + brush, y: -3.0 * sizeScale)
                        forcedLift = 0.6
                    }
                case .waving:
                    let wave = sin(postureTime * 10.5 + (leg.side > 0 ? 0.8 : 0)) * 4.5 * sizeScale
                    idealLocal = Vec2(x: spec.footX * 1.12, y: (spec.footY * 0.72 + wave) * leg.side)
                    forcedLift = 0.8
                case .probing:
                    let probe = sin(postureTime * 6.0 + (leg.side > 0 ? .pi : 0)) * 3.0 * safeScale
                    idealLocal = Vec2(x: spec.footX + max(0, probe), y: spec.footY * leg.side)
                    forcedLift = max(0, probe / (3.0 * safeScale)) * 0.4
                default:
                    break
                }
            }

            let worldHip = bodyPosition + hipLocal.rotated(by: heading)
            let lead = velocity * 0.055
            let idealWorld = bodyPosition + idealLocal.rotated(by: heading) + lead

            if let lift = forcedLift {
                legs[i].worldFoot = Vec2.lerp(legs[i].worldFoot, idealWorld, t: min(1.0, dt * 12.0))
                legs[i].stepProgress = 1.0
                legs[i].liftAmount = lift
            } else if legs[i].isStepping {
                legs[i].stepProgress = min(1.0, legs[i].stepProgress + dt / stepDuration)
                let p = Math2D.smoothstep(legs[i].stepProgress)
                legs[i].worldFoot = Vec2.lerp(legs[i].stepStart, legs[i].stepTarget, t: p)
                legs[i].liftAmount = sin(legs[i].stepProgress * .pi)
            } else {
                // Fast-path skip: if the web and spider are calm and the planted foot is already close to idealWorld, skip Bézier strand scans.
                let rawDriftSq = legs[i].worldFoot.distanceSquared(to: idealWorld)
                if webHasMotion || rawDriftSq > stepThreshold * stepThreshold {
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

                    // Snap target onto curved Bézier silk strand only when preparing to step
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
                    ) {
                        landing = silkGrip
                    }

                    let drift = legs[i].worldFoot.distance(to: landing - travel)
                    let otherGroupStepping = leg.gaitGroup == 0 ? group1Stepping : group0Stepping
                    let canStep = (otherGroupStepping == 0) || (drift > stepThreshold * 1.45)
                    if drift > stepThreshold && canStep {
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

            // Keep each foot on its proper bilateral side and within reach to prevent crossing during sharp turns.
            let footLocal = (legs[i].worldFoot - bodyPosition).rotated(by: -heading)
            if footLocal.y * leg.side < 3.0 * sizeScale {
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

    /// Shifts all cached world-space leg coordinates in O(8) without re-running web strand queries.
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
