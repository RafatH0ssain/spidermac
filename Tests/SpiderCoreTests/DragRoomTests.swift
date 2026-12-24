import XCTest
@testable import SpiderCore

/// During a drag the simulation covers every display, until the spider is home again.
final class DragRoomTests: XCTestCase {
    private let home = Rect2(x: 0, y: 0, width: 400, height: 400)
    private let room = Rect2(x: 0, y: 0, width: 4000, height: 1700)
    private let offset = Vec2(x: 1100, y: 600)

    private func walkingHome(_ corner: HomeCorner, _ span: TerritorySpan = .corner) -> WorldSimulation {
        var settings = SpiderSettings(activeRoster: [.builtIn(.orbWeaver)], homeCorner: corner, territorySpan: span)
        settings.ambientBugsEnabled = false
        var sim = WorldSimulation(bounds: home, settings: settings, prebuildWebFraction: 1.0)
        sim.makeRoomForDrag(by: offset, newBounds: room)
        sim.beginInteractiveDrag(at: sim.spider.position)
        sim.updateInteractiveDrag(to: Vec2(x: 3000, y: 300))
        sim.endInteractiveDrag()
        return sim
    }

    private func assertWebIsHome(_ sim: WorldSimulation, _ what: String, line: UInt = #line) {
        let area = Rect2(x: offset.x - 3, y: offset.y - 3, width: home.width + 6, height: home.height + 6)
        XCTAssertTrue(area.contains(sim.web.hubPosition), "\(what): hub at \(sim.web.hubPosition)", line: line)
        let strays = sim.web.nodes.filter { !area.contains($0.position) }.count
        XCTAssertEqual(strays, 0, "\(what): web outside its corner", line: line)
    }

    func testFillWhileWalkingHomeKeepsTheWebInItsCorner() {
        for corner in HomeCorner.allCases {
            for span in [TerritorySpan.corner, .halfTop] {
                var sim = walkingHome(corner, span)
                sim.setWebFill(1.0)
                assertWebIsHome(sim, "fill \(corner) \(span)")
            }
        }
    }

    func testSizeWhileWalkingHomeKeepsTheWebInItsCorner() {
        for corner in HomeCorner.allCases {
            var sim = walkingHome(corner)
            var settings = sim.settings
            settings.sizeScale = 0.8
            sim.applySettings(settings)
            assertWebIsHome(sim, "size \(corner)")
        }
    }

    func testRoomIsGivenBackOnceHome() {
        var sim = walkingHome(.topRight)
        sim.giveBackDragRoom(by: Vec2(x: -offset.x, y: -offset.y), newBounds: home)
        XCTAssertNil(sim.homeBounds)
        sim.setWebFill(1.0)
        XCTAssertTrue(home.contains(sim.web.hubPosition))
    }
}
