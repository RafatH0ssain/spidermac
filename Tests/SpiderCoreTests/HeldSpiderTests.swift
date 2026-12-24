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
