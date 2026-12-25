import XCTest
@testable import SpiderCore

final class WindowPatrolTests: XCTestCase {
    /// Runs the way the app does: full frames while something moves, slow ticks at rest.
    private func patrols(bugs: Bool, enabled: Bool = true, species: SpiderSpecies = .orbWeaver, minutes: Double) -> (count: Int, restsAfter: Bool) {
        var settings = SpiderSettings(activeRoster: [.builtIn(species)], territorySpan: .fullTop, ambientBugsEnabled: bugs)
        settings.windowEdgeWebbing = enabled
        var sim = WorldSimulation(bounds: Rect2(x: 0, y: 0, width: 1470, height: 380), settings: settings, prebuildWebFraction: 1)
        sim.activeWindowTopEdge = (minX: 600, maxX: 1440, y: 180)
        var count = 0, wasPatrolling = false, elapsed = 0.0, resting = 0.0
        while elapsed < minutes * 60 {
            let dt = sim.needsActiveRendering ? 1.0 / 36.0 : 0.2
            if sim.needsActiveRendering { sim.advance(dt: dt) } else { sim.advanceIdleTime(dt: dt); resting += dt }
            elapsed += dt
            let isPatrolling = sim.spider.isWindowPatrolling
            if isPatrolling && !wasPatrolling { count += 1 }
            wasPatrolling = isPatrolling
        }
        return (count, resting > minutes * 60 * 0.4)
    }

    func testRestingColonyPatrolsTheWindowNowAndThen() {
        let result = patrols(bugs: false, minutes: 10)
        XCTAssertTrue((4...16).contains(result.count), "\(result.count) patrols in 10 minutes")
        XCTAssertTrue(result.restsAfter, "the colony should go back to sleep between patrols")
    }

    func testPatrolsHappenWithBugsAroundToo() {
        for species in [SpiderSpecies.orbWeaver, .jumpingSpider] {
            XCTAssertGreaterThanOrEqual(patrols(bugs: true, species: species, minutes: 10).count, 2, "\(species)")
        }
    }

    func testNoPatrolsWhenTurnedOff() {
        XCTAssertEqual(patrols(bugs: false, enabled: false, minutes: 10).count, 0)
    }
}
