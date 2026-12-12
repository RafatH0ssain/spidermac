import XCTest
@testable import SpiderCore

final class SpiderIKTests: XCTestCase {
    func testBilateralLegSymmetryNeverTwistsIntoPinwheel() {
        let hipL = Vec2(x: 100, y: 95)
        let footL = Vec2(x: 125, y: 80)
        let (kneeL, _) = SpiderIK.solveThreeSegmentLeg(
            hip: hipL, foot: footL, heading: 0, side: -1,
            archForward: 6, archOutward: 8, liftAmount: 0.3
        )

        let hipR = Vec2(x: 100, y: 105)
        let footR = Vec2(x: 125, y: 120)
        let (kneeR, _) = SpiderIK.solveThreeSegmentLeg(
            hip: hipR, foot: footR, heading: 0, side: 1,
            archForward: 6, archOutward: 8, liftAmount: 0.3
        )

        // Exact bilateral symmetry: same forward X, mirrored Y around y=100!
        XCTAssertEqual(kneeL.x, kneeR.x, accuracy: 0.01)
        XCTAssertEqual(100 - kneeL.y, kneeR.y - 100, accuracy: 0.01)
    }

    func testEightLegsInitializeAndStepWhenMoving() {
        var ik = SpiderIK()
        var pos = Vec2(x: 200, y: 200)
        ik.reset(bodyPosition: pos, heading: 0, species: .suitSpider, sizeScale: 1.0)
        XCTAssertEqual(ik.legs.count, 8)

        var sawStep = false
        for _ in 0..<45 {
            pos += Vec2(x: 2.5, y: 0)
            ik.update(
                bodyPosition: pos,
                heading: 0,
                velocity: Vec2(x: 150, y: 0),
                species: .suitSpider,
                sizeScale: 1.0,
                posture: .normal,
                dt: 1.0 / 60.0
            )
            if ik.legs.contains(where: { $0.isStepping }) {
                sawStep = true
            }
        }
        XCTAssertTrue(sawStep, "Walking spider should trigger alternating leg steps")
    }

    func testStraightWalkFeetStayWithinSpeciesReachAtWalkAndSprintSpeeds() {
        let reachBases: [SpiderSpecies: [Double]] = [
            .orbWeaver: [37, 33, 33, 38], .jumpingSpider: [27, 24, 24, 28],
            .inkMinimal: [37, 33, 33, 38], .radioactiveOrigin: [37, 33, 33, 38],
            .suitSpider: [37, 33, 33, 38]
        ]
        for species in SpiderSpecies.allCases {
            for speed in [species.profile.walkSpeed, species.profile.sprintSpeed] {
                var ik = SpiderIK()
                var position = Vec2(x: 200, y: 200)
                ik.reset(bodyPosition: position, heading: 0, species: species, sizeScale: 1.0)
                var maxLag = 0.0
                for _ in 0..<180 {
                    position += Vec2(x: speed / 60.0, y: 0)
                    ik.update(bodyPosition: position, heading: 0, velocity: Vec2(x: speed, y: 0), species: species, sizeScale: 1.0, posture: .normal, dt: 1.0 / 60.0)
                    for leg in ik.legs {
                        let scale = species.profile.legScale
                        let footX = species == .jumpingSpider ? [18.0, 6.0, -7.0, -19.5][leg.pair] : [25.5, 9.5, -9.5, -26.0][leg.pair]
                        let footY = species == .jumpingSpider ? [14.5, 19.0, 18.5, 14.0][leg.pair] : [16.5, 24.5, 24.0, 16.5][leg.pair]
                        let ideal = position + Vec2(x: footX * scale, y: footY * scale * leg.side)
                        maxLag = max(maxLag, leg.worldFoot.distance(to: ideal))
                        XCTAssertLessThanOrEqual(leg.worldFoot.distance(to: leg.worldHip), reachBases[species]![leg.pair] * scale + 0.01)
                    }
                }
                XCTAssertLessThanOrEqual(maxLag, (reachBases[species]!.max() ?? 0) * species.profile.legScale + 0.01)
            }
        }
    }
}
