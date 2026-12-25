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

    func testDropOnADisplayAboveTheNotchDoesNotTeleport() {
        var sim = WorldSimulation(
            bounds: Rect2(x: 0, y: 0, width: 816, height: 380),
            settings: SpiderSettings(territorySpan: .halfTop, ambientBugsEnabled: false),
            prebuildWebFraction: 1, notchRect: Rect2(x: -33, y: 348, width: 185, height: 32)
        )
        let start = sim.spider.position, delta = Vec2(x: 696, y: 570), drop = Vec2(x: 750, y: 1900)
        sim.makeRoomForDrag(by: delta, newBounds: Rect2(x: 0, y: 0, width: 1512, height: 2390))
        sim.beginInteractiveDrag(at: start + delta)
        sim.updateInteractiveDrag(to: drop)
        sim.step(dt: 1.0 / 36.0)
        sim.endInteractiveDrag()
        sim.step(dt: 1.0 / 36.0)
        XCTAssertLessThan(sim.spider.position.distance(to: drop), 50)
    }

    /// Three spiders crowd the perch, and one can end up just past the edge of the window.
    func testEverySpiderIsInsideTheWindowOnceHome() {
        let toHome = Vec2(x: 1920, y: 550)
        let area = Rect2(x: toHome.x, y: toHome.y, width: home.width, height: home.height)
        for run in 0..<40 {
            var settings = SpiderSettings(activeRoster: Array(repeating: .builtIn(.orbWeaver), count: 3), homeCorner: .topLeft)
            settings.ambientBugsEnabled = false
            var sim = WorldSimulation(bounds: home, settings: settings, prebuildWebFraction: 1)
            let start = sim.spider.position
            sim.makeRoomForDrag(by: toHome, newBounds: Rect2(x: 0, y: 0, width: 3432, height: 1080))
            sim.beginInteractiveDrag(at: start + toHome)
            for _ in 0..<20 {
                sim.updateInteractiveDrag(to: Vec2(x: 300 + Double(run) * 30, y: 500))
                sim.advance(dt: 1.0 / 36.0)
            }
            sim.endInteractiveDrag()
            var frames = 0
            while !sim.allSpidersHome(in: area), frames < 36 * 60 {
                sim.advance(dt: 1.0 / 36.0)
                frames += 1
            }
            XCTAssertLessThan(frames, 36 * 60, "run \(run): not home after a minute")
            sim.giveBackDragRoom(by: Vec2(x: -toHome.x, y: -toHome.y), newBounds: home)
            for position in [sim.spider.position] + sim.companions.map(\.agent.position) {
                XCTAssertTrue(home.contains(position), "run \(run): resting at \(position)")
            }
        }
    }

    /// With a taller display alongside, the drag area reaches above the web's own display.
    func testSpidersLeftAtHomeStayOnTheirDisplay() {
        let toHome = Vec2(x: 3610, y: 130)
        let area = Rect2(x: toHome.x, y: toHome.y + 576, width: 1470, height: 380)
        for species in [SpiderSpecies.orbWeaver, .mossback, .jumpingSpider, .suitSpider] {
            var settings = SpiderSettings(activeRoster: Array(repeating: .builtIn(species), count: 3), homeCorner: .topRight, territorySpan: .fullTop)
            settings.ambientBugsEnabled = false
            var sim = WorldSimulation(bounds: Rect2(x: 0, y: 0, width: 1470, height: 380), settings: settings, prebuildWebFraction: 1)
            let start = sim.spider.position
            sim.makeRoomForDrag(by: Vec2(x: area.x, y: area.y), newBounds: Rect2(x: 0, y: 0, width: 5080, height: 1700))
            sim.beginInteractiveDrag(at: start + Vec2(x: area.x, y: area.y))
            var highest = 0.0
            for _ in 0..<(36 * 120) {
                sim.updateInteractiveDrag(to: Vec2(x: 500, y: 900))
                sim.advance(dt: 1.0 / 36.0)
                highest = max(highest, sim.companions.map(\.agent.position.y).max() ?? 0)
            }
            XCTAssertLessThanOrEqual(highest, area.maxY + 1, "\(species) climbed off the top of its display")
        }
    }
}
