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
        let kneeBiasX: Double
        let kneeBiasY: Double
        let maxReach: Double
    }

    private func pairSpec(pair: Int, species: SpiderSpecies, scale: Double) -> PairSpec {
        let m = species.profile.legScale * scale
        if species == .jumpingSpider {
            let specs: [PairSpec] = [
                PairSpec(hipX: 5.5, hipY: 5.5, footX: 19.0, footY: 16.5, kneeBiasX: 8.5,  kneeBiasY: 9.5,  maxReach: 28.0),
                PairSpec(hipX: 2.0, hipY: 6.2, footX: 6.5,  footY: 20.5, kneeBiasX: 4.5,  kneeBiasY: 10.5, maxReach: 24.0),
                PairSpec(hipX: -2.0, hipY: 5.8, footX: -7.5, footY: 20.0, kneeBiasX: -4.5, kneeBiasY: 10.0, maxReach: 24.0),
                PairSpec(hipX: -5.5, hipY: 5.0, footX: -20.5, footY: 16.0, kneeBiasX: -9.0, kneeBiasY: 9.0,  maxReach: 29.0)
            ]
            let s = specs[pair]
            return PairSpec(
                hipX: s.hipX * scale, hipY: s.hipY * scale,
                footX: s.footX * m, footY: s.footY * m,
                kneeBiasX: s.kneeBiasX * m, kneeBiasY: s.kneeBiasY * m,
                maxReach: s.maxReach * m
            )
        } else {
            let specs: [PairSpec] = [
                PairSpec(hipX: 4.8, hipY: 4.2, footX: 27.5, footY: 18.0, kneeBiasX: 11.5, kneeBiasY: 12.5, maxReach: 38.0),
                PairSpec(hipX: 1.6, hipY: 4.8, footX: 10.5, footY: 26.5, kneeBiasX: 5.5,  kneeBiasY: 13.5, maxReach: 34.0),
                PairSpec(hipX: -1.6, hipY: 4.8, footX: -10.0, footY: 25.5, kneeBiasX: -5.5, kneeBiasY: 13.0, maxReach: 33.0),
                PairSpec(hipX: -4.8, hipY: 4.2, footX: -28.0, footY: 18.5, kneeBiasX: -12.0, kneeBiasY: 12.0, maxReach: 39.0)
            ]
            let s = specs[pair]
            return PairSpec(
                hipX: s.hipX * scale, hipY: s.hipY * scale,
                footX: s.footX * m, footY: s.footY * m,
                kneeBiasX: s.kneeBiasX * m, kneeBiasY: s.kneeBiasY * m,
                maxReach: s.maxReach * m
            )
        }
    }

    /// Computes clean, non-crossing 3-segment joints with hydraulic mid-step fold (knee tucks up & slightly inward while lifting).
    public static func solveThreeSegmentLeg(
        hip: Vec2,
        foot: Vec2,
        heading: Double,
        side: Double,
        kneeBiasLocal: Vec2,
        liftAmount: Double = 0.0
    ) -> (knee: Vec2, ankle: Vec2) {
        let delta = foot - hip
        let dist = max(1.0, delta.length)
        let dir = delta / dist

        // Mid-step fold: when lifted, femur pulls slightly tighter toward the body before extending to plant!
        let foldFactor = 1.0 - liftAmount * 0.24
        let worldBias = Vec2(x: kneeBiasLocal.x, y: kneeBiasLocal.y * side).rotated(by: heading)
        let knee = hip + delta * (0.40 * foldFactor) + worldBias * (0.42 + liftAmount * 0.14)
        let ankle = Vec2.lerp(knee, foot, t: 0.62) + dir.perpendicular() * (side * min(2.4, dist * 0.065))
        return (knee, ankle)
    }

    public mutating func reset(
        bodyPosition: Vec2,
        heading: Double,
        species: SpiderSpecies,
        sizeScale: Double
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
                let worldFoot = bodyPosition + footLocal.rotated(by: heading)
                let (knee, ankle) = Self.solveThreeSegmentLeg(
                    hip: worldHip,
                    foot: worldFoot,
                    heading: heading,
                    side: side,
                    kneeBiasLocal: Vec2(x: spec.kneeBiasX, y: spec.kneeBiasY)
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
        // Tighter step threshold while turning in place -> realistic pivot-stepping instead of sliding!
        let baseThreshold = 8.2 * species.profile.legScale * sizeScale
        let stepThreshold = angularSpeed > 1.4 ? baseThreshold * 0.55 : (speed < 4.0 ? baseThreshold * 0.65 : baseThreshold)
        let stepDuration = Math2D.clamp(0.095 - speed * 0.00014, min: 0.048, max: 0.115)

        if posture == .dangling {
            for i in legs.indices {
                let leg = legs[i]
                let spec = pairSpec(pair: leg.pair, species: species, scale: sizeScale)
                let hipLocal = Vec2(x: spec.hipX, y: spec.hipY * leg.side)
                let wave = sin(postureTime * 11.5 + Double(i) * 1.1) * 5.2 * sizeScale
                let curl = cos(postureTime * 9.5 + Double(i) * 0.7) * 3.8 * sizeScale
                let flailLocal = Vec2(x: spec.footX * 0.78 + wave, y: (spec.footY * 0.76 + curl) * leg.side)

                let worldHip = bodyPosition + hipLocal.rotated(by: heading)
                let targetFoot = bodyPosition + flailLocal.rotated(by: heading)
                legs[i].worldHip = worldHip
                legs[i].worldFoot = Vec2.lerp(legs[i].worldFoot, targetFoot, t: min(1.0, dt * 14.0))
                legs[i].stepProgress = 1.0
                legs[i].liftAmount = 0.0

                let (knee, ankle) = Self.solveThreeSegmentLeg(
                    hip: worldHip,
                    foot: legs[i].worldFoot,
                    heading: heading,
                    side: leg.side,
                    kneeBiasLocal: Vec2(x: spec.kneeBiasX, y: spec.kneeBiasY)
                )
                legs[i].worldKnee = knee
                legs[i].worldAnkle = ankle
            }
            return
        }

        var groupStepping = [0, 0]
        for leg in legs where leg.isStepping {
            groupStepping[leg.gaitGroup] += 1
        }

        for i in legs.indices {
            let leg = legs[i]
            let spec = pairSpec(pair: leg.pair, species: species, scale: sizeScale)
            let hipLocal = Vec2(x: spec.hipX, y: spec.hipY * leg.side)
            let tuck = posture == .sleeping ? 0.58 : 1.0
            var idealLocal = Vec2(x: spec.footX * tuck, y: spec.footY * tuck * leg.side)

            // Expressive front-leg postures (grooming, waving greeting, probing)
            var forcedLift: Double? = nil
            if leg.pair == 0 {
                switch posture {
                case .grooming:
                    // Brush left front leg across pedipalps rhythmically
                    if leg.side < 0 {
                        let brush = sin(postureTime * 9.0) * 3.2 * sizeScale
                        idealLocal = Vec2(x: 11.5 * sizeScale + brush, y: -3.2 * sizeScale)
                        forcedLift = 0.65
                    }
                case .waving:
                    // Cute Jumping Spider front-leg wave greeting!
                    let wave = sin(postureTime * 11.0 + (leg.side > 0 ? 0.8 : 0)) * 5.0 * sizeScale
                    idealLocal = Vec2(x: spec.footX * 1.15, y: (spec.footY * 0.72 + wave) * leg.side)
                    forcedLift = 0.85
                case .probing:
                    // Front pair gently feels ahead
                    let probe = sin(postureTime * 6.5 + (leg.side > 0 ? .pi : 0)) * 3.5 * sizeScale
                    idealLocal = Vec2(x: spec.footX + max(0, probe), y: spec.footY * leg.side)
                    forcedLift = max(0, probe / (3.5 * sizeScale)) * 0.45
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
                let drift = legs[i].worldFoot.distance(to: idealWorld)
                let otherGroup = 1 - leg.gaitGroup
                let canStep = (groupStepping[otherGroup] == 0) || (drift > stepThreshold * 1.55)
                if drift > stepThreshold && canStep {
                    legs[i].stepStart = legs[i].worldFoot
                    legs[i].stepTarget = idealWorld
                    legs[i].stepProgress = 0.0
                    legs[i].liftAmount = 0.0
                    groupStepping[leg.gaitGroup] += 1
                } else {
                    legs[i].liftAmount = 0.0
                }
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
                kneeBiasLocal: Vec2(x: spec.kneeBiasX, y: spec.kneeBiasY),
                liftAmount: legs[i].liftAmount
            )
            legs[i].worldKnee = knee
            legs[i].worldAnkle = ankle
        }
    }
}
