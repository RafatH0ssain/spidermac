import XCTest
@testable import SpiderCore

final class WebUpkeepTests: XCTestCase {
    private let box = Rect2(x: 0, y: 0, width: 400, height: 400)

    func testPokeWakesARestingBlackWidow() {
        var sim = WorldSimulation(bounds: box, settings: SpiderSettings(ambientBugsEnabled: false), prebuildWebFraction: 1)
        for _ in 0..<720 where sim.needsActiveRendering { sim.advance(dt: 1.0 / 36.0) }
        XCTAssertFalse(sim.needsActiveRendering)
        sim.triggerPlayfulReaction(near: sim.spider.position)
        XCTAssertTrue(sim.needsActiveRendering)
    }

    func testSlowPinchResizesTheWebToo() {
        var sim = WorldSimulation(bounds: box)
        let radius = sim.web.webRadius
        for _ in 0..<100 {
            var settings = sim.settings
            settings.sizeScale -= 0.004
            sim.applySettings(settings)
        }
        XCTAssertLessThan(sim.web.webRadius, radius * 0.7)
    }

    /// A web that never settles keeps the app drawing, and the battery draining, forever.
    func testWebComesToRestAfterResizing() {
        var restless = 0
        for i in 0..<200 {
            var settings = SpiderSettings(activeRoster: [], ambientBugsEnabled: false)
            var sim = WorldSimulation(bounds: box, settings: settings, prebuildWebFraction: 1)
            for scale in [0.5, 1.4, 0.55 + Double(i % 5) * 0.05] {
                settings.sizeScale = scale
                sim.applySettings(settings)
            }
            sim.web.pluckNode(sim.web.hubNodeIndex, impulse: Vec2(x: 2, y: -2))
            for _ in 0..<900 { sim.advance(dt: 1.0 / 15.0) }
            if sim.needsActiveRendering { restless += 1 }
        }
        XCTAssertEqual(restless, 0)
    }

    func testBugTheSpiderSpatOutDoesNotStickToTheWeb() {
        var sim = WorldSimulation(
            bounds: box, settings: SpiderSettings(activeRoster: [.builtIn(.jumpingSpider)], ambientBugsEnabled: false), prebuildWebFraction: 1
        )
        let id = sim.spawnBug(kind: .firefly).id
        sim.bugs.rejectBug(id: id, away: 0)
        let silk = sim.web.strands.first { $0.kind == .spiral }!
        sim.beginInteractiveDrag(at: sim.bugs.bugs[0].position)
        sim.updateInteractiveDrag(to: sim.web.nodes[silk.a].position)
        sim.endInteractiveDrag()
        XCTAssertEqual(sim.bugs.bugs[0].state, .flying)
    }
}
