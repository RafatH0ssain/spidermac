import XCTest
@testable import SpiderCore

final class SpiderIKTests: XCTestCase {
    func testThreeSegmentLegNeverProducesNaNAndBendsOutward() {
        let hip = Vec2(x: 100, y: 100)
        let foot = Vec2(x: 125, y: 120)
        let (knee, ankle) = SpiderIK.solveThreeSegmentLeg(
            hip: hip,
            foot: foot,
            heading: 0,
            side: 1,
            kneeBiasLocal: Vec2(x: 10, y: 12)
        )
        XCTAssertFalse(knee.x.isNaN || knee.y.isNaN)
        XCTAssertFalse(ankle.x.isNaN || ankle.y.isNaN)
        XCTAssertGreaterThan(knee.y, hip.y, "Right-side knee should arch outward (+Y)")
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
