import XCTest
@testable import SpiderCore

final class DropAndTimingTests: XCTestCase {
    private let box = Rect2(x: 0, y: 0, width: 400, height: 400)

    private func settledSimulation() -> WorldSimulation {
        var sim = WorldSimulation(bounds: box, prebuildWebFraction: 1.0)
        sim.settleWebAtDropPoint(Vec2(x: 200, y: 200), newBounds: box)
        return sim
    }

    func testResizeToSameBoundsStillReturnsDroppedWebToItsCorner() {
        // Every web is laid out a little differently, so compare the hub to the drop point and the corner.
        var sim = settledSimulation()
        sim.resize(bounds: box)
        XCTAssertNil(sim.floatingWebCenter)
        let hub = sim.web.hubPosition
        XCTAssertLessThan(hub.distance(to: Vec2(x: 400, y: 400)), hub.distance(to: Vec2(x: 200, y: 200)))
    }

    func testResizingDroppedWebKeepsItsCenterAndShape() {
        var sim = settledSimulation()
        let original = sim.web.nodes.map(\.restPosition)
        var settings = sim.settings
        settings.sizeScale = 1.5
        sim.applySettings(settings)
        XCTAssertLessThan(sim.web.hubPosition.distance(to: Vec2(x: 200, y: 200)), 0.5)
        settings.sizeScale = 1.0
        sim.applySettings(settings)
        for (a, b) in zip(original, sim.web.nodes.map(\.restPosition)) {
            XCTAssertLessThan(a.distance(to: b), 0.5)
        }
    }

    func testAdvanceRunsAtRealSpeedAtFifteenFramesPerSecond() {
        var sim = WorldSimulation(bounds: box)
        let start = sim.elapsedTime
        for _ in 0..<150 { sim.advance(dt: 1.0 / 15.0) }
        XCTAssertEqual(sim.elapsedTime - start, 10.0, accuracy: 0.01)
    }

    func testAdvanceCapsLongHitches() {
        var sim = WorldSimulation(bounds: box)
        let start = sim.elapsedTime
        sim.advance(dt: 5.0)
        XCTAssertEqual(sim.elapsedTime - start, 0.1, accuracy: 0.001)
    }

    func testFeedbackEventsMergeKeepsEveryEvent() {
        typealias Events = WorldSimulation.FrameFeedbackEvents
        let merged = Events(webPlucked: true, bugCaught: true).merged(with: Events(webTorn: true))
        XCTAssertEqual(merged, Events(webPlucked: true, webTorn: true, bugCaught: true))
    }

    func testBugHeldPastItsLifetimeSurvivesRelease() {
        var sim = WorldSimulation(bounds: box, settings: SpiderSettings(activeRoster: [], homeCorner: .topRight, ambientBugsEnabled: false))
        let bug = sim.spawnBug()
        sim.beginInteractiveDrag(at: sim.bugs.bugs[0].position)
        sim.updateInteractiveDrag(to: Vec2(x: 60, y: 60))
        for _ in 0..<(36 * 40) { sim.step(dt: 1.0 / 36.0) }
        sim.endInteractiveDrag()
        for _ in 0..<36 { sim.step(dt: 1.0 / 36.0) }
        XCTAssertTrue(sim.bugs.bugs.contains { $0.id == bug.id })
    }
}
