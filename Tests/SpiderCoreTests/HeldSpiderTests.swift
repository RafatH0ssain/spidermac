import XCTest
@testable import SpiderCore

final class HeldSpiderTests: XCTestCase {
    func testPendingWebReactionDoesNotPullAHeldSpiderOutOfTheHand() {
        let box = Rect2(x: 0, y: 0, width: 400, height: 400)
        let sim = WorldSimulation(bounds: box, prebuildWebFraction: 1.0)
        var (web, bugs, stats) = (sim.web, sim.bugs, sim.stats)
        var agent = SpiderAgent(position: web.hubPosition, heading: 0)
        let far = Vec2(x: -900, y: -900)

        func step(_ vibrations: [WebVibrationEvent]) {
            agent.step(
                dt: 1.0 / 36.0, bounds: box, cursor: far, cursorSpeed: 0, vibrations: vibrations,
                settings: sim.settings, web: &web, bugs: &bugs, stats: &stats
            )
        }

        // The spider feels the web move and is about to go and look.
        step([WebVibrationEvent(position: Vec2(x: 200, y: 300), intensity: 0.9, nodeIndex: 0, source: .bug)])
        agent.beginDangle(at: Vec2(x: 200, y: 200), anchor: web.hubPosition)
        for _ in 0..<72 { step([]) }
        XCTAssertTrue(agent.isDangling, "slipped into \(agent.activity)")
    }
}

final class AboutToGrabTests: XCTestCase {
    /// Holding the drag key near a spider means a click is coming, so it should not wander off or flee.
    func testSpiderHoldsStillWhileAboutToBeGrabbed() {
        for species in SpiderSpecies.allCases {
            var sim = WorldSimulation(
                bounds: Rect2(x: 0, y: 0, width: 400, height: 400),
                settings: SpiderSettings(activeRoster: [.builtIn(species)], ambientBugsEnabled: false), prebuildWebFraction: 1
            )
            for _ in 0..<72 { sim.advance(dt: 1.0 / 36.0) }
            sim.isAboutToGrab = true
            let start = sim.spider.position
            // A quick swoop onto the spider, then a pause before the click.
            for frame in 0..<108 {
                let left = max(0, 1 - Double(frame) / 14)
                sim.updateCursor(to: start + Vec2(x: -70 * left, y: -30 * left), dt: 1.0 / 36.0)
                sim.advance(dt: 1.0 / 36.0)
            }
            XCTAssertLessThan(sim.spider.position.distance(to: start), 1, "\(species)")
            XCTAssertTrue(sim.beginInteractiveDrag(at: start))
            sim.updateInteractiveDrag(to: Vec2(x: 100, y: 100))
            sim.advance(dt: 1.0 / 36.0)
            XCTAssertLessThan(sim.spider.position.distance(to: Vec2(x: 100, y: 100)), 30, "\(species) must follow the hand")
        }
    }

    /// ⌥ is also a typing key. Holding it for long must not freeze the colony.
    func testSpidersMoveAgainWhenNothingIsGrabbed() {
        var sim = WorldSimulation(
            bounds: Rect2(x: 0, y: 0, width: 400, height: 400),
            settings: SpiderSettings(activeRoster: [.builtIn(.jumpingSpider)], ambientBugsEnabled: false), prebuildWebFraction: 1
        )
        sim.isAboutToGrab = true
        let start = sim.spider.position
        sim.spider.activity = .roaming(target: Vec2(x: 150, y: 150))
        var moved = 0.0
        for _ in 0..<360 {
            sim.updateCursor(to: start, dt: 1.0 / 36.0)
            sim.advance(dt: 1.0 / 36.0)
            moved = max(moved, sim.spider.position.distance(to: start))
        }
        XCTAssertGreaterThan(moved, 20)
    }
}
