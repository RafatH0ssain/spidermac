import Foundation

public struct SpiderLeg: Equatable, Sendable {
    public let index: Int
    /// -1 for left side, +1 for right side (in spider local space where +X is forward).
    public let side: Double
    /// 0 = front pair, 1 = mid-front, 2 = mid-rear, 3 = rear pair
    public let pair: Int
    /// Tetrapod gait group (0 or 1)
    public let gaitGroup: Int

    public var worldFoot: Vec2
    public var stepStart: Vec2
    public var stepTarget: Vec2
    public var stepProgress: Double
    public var liftAmount: Double

    public var worldHip: Vec2
    public var worldKnee: Vec2

    public var isStepping: Bool {
        stepProgress < 1.0
    }
}

public struct SpiderIK: Sendable {
    public private(set) var legs: [SpiderLeg] = []
    private var flailTime: Double = 0

    public init() {}

    public mutating func reset(
        bodyPosition: Vec2,
        heading: Double,
        species: SpiderSpecies,
        sizeScale: Double
    ) {
        legs.removeAll()
        let profile = species.profile
        let scale = sizeScale

        for pair in 0..<4 {
            for sideIndex in 0..<2 {
                let side: Double = sideIndex == 0 ? -1.0 : 1.0
                let idx = pair * 2 + sideIndex
                let gaitGroup = (pair + sideIndex) % 2
                let idealLocal = idealFootOffset(pair: pair, side: side, profile: profile, scale: scale)
                let hipLocal = hipOffset(pair: pair, side: side, profile: profile, scale: scale)

                let worldFoot = bodyPosition + idealLocal.rotated(by: heading)
                let worldHip = bodyPosition + hipLocal.rotated(by: heading)
                let (femur, tibia) = legSegmentLengths(pair: pair, profile: profile, scale: scale)
                let knee = Self.solveKnee(
                    hip: worldHip,
                    foot: worldFoot,
                    femur: femur,
                    tibia: tibia,
                    bendSign: side * (pair < 2 ? 1.0 : -1.0)
                )

                legs.append(SpiderLeg(
                    index: idx,
                    side: side,
                    pair: pair,
                    gaitGroup: gaitGroup,
                    worldFoot: worldFoot,
                    stepStart: worldFoot,
                    stepTarget: worldFoot,
                    stepProgress: 1.0,
                    liftAmount: 0.0,
                    worldHip: worldHip,
                    worldKnee: knee
                ))
            }
        }
    }

    public func hipOffset(pair: Int, side: Double, profile: SpeciesProfile, scale: Double) -> Vec2 {
        let r = profile.bodyRadius * scale
        let xPositions: [Double] = [0.55, 0.20, -0.15, -0.50]
        let ySpread: [Double] = [0.65, 0.85, 0.85, 0.65]
        return Vec2(x: xPositions[pair] * r, y: side * ySpread[pair] * r)
    }

    public func idealFootOffset(pair: Int, side: Double, profile: SpeciesProfile, scale: Double) -> Vec2 {
        let m = profile.legLengthMultiplier * scale
        // Local coordinates: +X forward, +Y right/left per side
        let baseCoords: [(Double, Double)] = [
            (22.0, 17.5),   // Front pair reaches forward and out
            (7.5, 24.0),    // Mid-front reaches wide
            (-8.5, 23.0),   // Mid-rear reaches wide-back
            (-23.0, 17.0)   // Rear pair braces back and out
        ]
        let (bx, by) = baseCoords[pair]
        return Vec2(x: bx * m, y: side * by * m)
    }

    public func legSegmentLengths(pair: Int, profile: SpeciesProfile, scale: Double) -> (femur: Double, tibia: Double) {
        let m = profile.legLengthMultiplier * scale
        let pairMul: [Double] = [1.08, 1.02, 0.98, 1.10]
        let base = 15.5 * m * pairMul[pair]
        return (femur: base * 0.92, tibia: base * 1.08)
    }

    /// Analytical 2-bone IK solver in 2D. Never produces NaN even if target exceeds reach.
    public static func solveKnee(
        hip: Vec2,
        foot: Vec2,
        femur: Double,
        tibia: Double,
        bendSign: Double
    ) -> Vec2 {
        let toFoot = foot - hip
        let rawDist = toFoot.length
        let minReach = max(0.5, abs(femur - tibia) + 0.25)
        let maxReach = max(minReach + 0.5, (femur + tibia) * 0.992)
        let dist = Math2D.clamp(rawDist, min: minReach, max: maxReach)

        let dir = rawDist > 1e-6 ? toFoot / rawDist : Vec2(x: 1, y: 0)
        // Law of cosines for angle at hip
        let cosAngle = Math2D.clamp(
            (femur * femur + dist * dist - tibia * tibia) / (2.0 * femur * dist),
            min: -1.0,
            max: 1.0
        )
        let angle = acos(cosAngle) * (bendSign >= 0 ? 1.0 : -1.0)
        return hip + dir.rotated(by: angle) * femur
    }

    public mutating func update(
        bodyPosition: Vec2,
        heading: Double,
        velocity: Vec2,
        species: SpiderSpecies,
        sizeScale: Double,
        isDangling: Bool,
        isSleeping: Bool,
        dt: Double
    ) {
        if legs.count != 8 {
            reset(bodyPosition: bodyPosition, heading: heading, species: species, sizeScale: sizeScale)
        }

        let profile = species.profile
        let speed = velocity.length
        let stepThreshold = 11.5 * profile.legLengthMultiplier * sizeScale
        let stepDuration = Math2D.clamp(0.11 - speed * 0.00018, min: 0.055, max: 0.13)

        if isDangling {
            flailTime += dt * 11.0
            for i in legs.indices {
                let leg = legs[i]
                let hipLocal = hipOffset(pair: leg.pair, side: leg.side, profile: profile, scale: sizeScale)
                let idealLocal = idealFootOffset(pair: leg.pair, side: leg.side, profile: profile, scale: sizeScale)
                let wave = sin(flailTime + Double(i) * 1.15) * 6.5 * sizeScale
                let curl = cos(flailTime * 0.8 + Double(i) * 0.7) * 4.5 * sizeScale
                let flailLocal = Vec2(x: idealLocal.x * 0.75 + wave, y: idealLocal.y * 0.72 + leg.side * curl)

                let worldHip = bodyPosition + hipLocal.rotated(by: heading)
                let targetFoot = bodyPosition + flailLocal.rotated(by: heading)
                legs[i].worldHip = worldHip
                legs[i].worldFoot = Vec2.lerp(legs[i].worldFoot, targetFoot, t: min(1.0, dt * 14.0))
                legs[i].stepProgress = 1.0
                legs[i].liftAmount = 0.0

                let (femur, tibia) = legSegmentLengths(pair: leg.pair, profile: profile, scale: sizeScale)
                legs[i].worldKnee = Self.solveKnee(
                    hip: worldHip,
                    foot: legs[i].worldFoot,
                    femur: femur,
                    tibia: tibia,
                    bendSign: leg.side * (leg.pair < 2 ? 1.0 : -1.0)
                )
            }
            return
        }

        // Count active stepping legs per gait group so opposite groups alternate cleanly
        var groupStepping = [0, 0]
        for leg in legs where leg.isStepping {
            groupStepping[leg.gaitGroup] += 1
        }

        for i in legs.indices {
            let leg = legs[i]
            let hipLocal = hipOffset(pair: leg.pair, side: leg.side, profile: profile, scale: sizeScale)
            var idealLocal = idealFootOffset(pair: leg.pair, side: leg.side, profile: profile, scale: sizeScale)
            if isSleeping {
                idealLocal = idealLocal * 0.56
            }

            let worldHip = bodyPosition + hipLocal.rotated(by: heading)
            // Lead target slightly in velocity direction for natural stride
            let lead = velocity * 0.065
            let idealWorld = bodyPosition + idealLocal.rotated(by: heading) + lead

            if legs[i].isStepping {
                legs[i].stepProgress = min(1.0, legs[i].stepProgress + dt / stepDuration)
                let p = Math2D.smoothstep(legs[i].stepProgress)
                legs[i].worldFoot = Vec2.lerp(legs[i].stepStart, legs[i].stepTarget, t: p)
                legs[i].liftAmount = sin(legs[i].stepProgress * .pi)
            } else {
                let drift = legs[i].worldFoot.distance(to: idealWorld)
                let otherGroup = 1 - leg.gaitGroup
                let canStep = (groupStepping[otherGroup] == 0) || (drift > stepThreshold * 1.65)
                if drift > stepThreshold && canStep {
                    legs[i].stepStart = legs[i].worldFoot
                    legs[i].stepTarget = idealWorld
                    legs[i].stepProgress = 0.0
                    legs[i].liftAmount = 0.0
                    groupStepping[leg.gaitGroup] += 1
                }
            }

            // Clamp extreme stretch if spider teleported or resized
            let (femur, tibia) = legSegmentLengths(pair: leg.pair, profile: profile, scale: sizeScale)
            let maxReach = (femur + tibia) * 1.05
            let hipToFoot = legs[i].worldFoot - worldHip
            if hipToFoot.length > maxReach {
                legs[i].worldFoot = worldHip + hipToFoot.normalized * (maxReach * 0.95)
            }

            legs[i].worldHip = worldHip
            legs[i].worldKnee = Self.solveKnee(
                hip: worldHip,
                foot: legs[i].worldFoot,
                femur: femur,
                tibia: tibia,
                bendSign: leg.side * (leg.pair < 2 ? 1.0 : -1.0)
            )
        }
    }
}
