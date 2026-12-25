import XCTest
@testable import SpiderCore
@testable import SpiderMacApp

/// Holding ⌥ and sliding two fingers: up and down resizes, sideways turns.
final class SlideGestureTests: XCTestCase {
    private func slide(_ step: Vec2, times: Int) -> (size: Double, turn: Double) {
        var gesture = SlideGesture(), size = 0.0, turn = 0.0
        for _ in 0..<times {
            switch gesture.add(step) {
            case .resize(let amount): size += amount
            case .turn(let degrees): turn += degrees
            case nil: break
            }
        }
        return (size, turn)
    }

    func testUpGrowsAndDownShrinks() {
        XCTAssertEqual(slide(Vec2(x: 0, y: 5), times: 30).size, 0.5, accuracy: 0.08)
        XCTAssertEqual(slide(Vec2(x: 0, y: -5), times: 30).size, -0.5, accuracy: 0.08)
    }

    func testSidewaysTurnsAndRightIsClockwise() {
        XCTAssertLessThan(slide(Vec2(x: 5, y: 0), times: 30).turn, -90)
        XCTAssertGreaterThan(slide(Vec2(x: -5, y: 0), times: 30).turn, 90)
    }

    func testACrookedSlideDoesOnlyOneThing() {
        let up = slide(Vec2(x: 2, y: 5), times: 30), side = slide(Vec2(x: 5, y: -2), times: 30)
        XCTAssertGreaterThan(up.size, 0.3); XCTAssertEqual(up.turn, 0)
        XCTAssertNotEqual(side.turn, 0); XCTAssertEqual(side.size, 0)
    }

    func testRestingFingersChangeNothing() {
        let rest = slide(Vec2(x: 0.4, y: 0.4), times: 6)
        XCTAssertEqual(rest.size, 0); XCTAssertEqual(rest.turn, 0)
    }
}
