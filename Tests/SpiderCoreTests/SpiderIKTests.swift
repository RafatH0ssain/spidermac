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
}
