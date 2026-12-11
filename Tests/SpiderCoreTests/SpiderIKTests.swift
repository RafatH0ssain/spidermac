import XCTest
@testable import SpiderCore

final class SpiderIKTests: XCTestCase {
    func testSolveKneeNeverProducesNaN() {
        let hip = Vec2(x: 100, y: 100)
        let targets: [Vec2] = [
            hip,
            hip + Vec2(x: 1, y: 0),
            hip + Vec2(x: 20, y: 15),
            hip + Vec2(x: 500, y: 500)
        ]

        for target in targets {
            let knee = SpiderIK.solveKnee(hip: hip, foot: target, femur: 16, tibia: 18, bendSign: 1)
            XCTAssertFalse(knee.x.isNaN)
            XCTAssertFalse(knee.y.isNaN)
            XCTAssertEqual(hip.distance(to: knee), 16, accuracy: 0.05)
        }
    }

    func testEightLegsInitializeAndStepWhenMoving() {
        var ik = SpiderIK()
        var pos = Vec2(x: 500, y: 500)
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
                isDangling: false,
                isSleeping: false,
                dt: 1.0 / 60.0
            )
            if ik.legs.contains(where: { $0.isStepping }) {
                sawStep = true
            }
        }
        XCTAssertTrue(sawStep, "Walking spider should trigger alternating leg steps")
    }
}
