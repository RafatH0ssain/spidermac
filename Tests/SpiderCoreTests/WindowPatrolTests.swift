import XCTest
@testable import SpiderCore
@testable import SpiderMacApp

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

    /// The default web on a MacBook, with the window sizes where a resting spider never patrolled again.
    func testACornerWebKeepsPatrolling() {
        let edges: [(String, (minX: Double, maxX: Double, y: Double))] = [
            ("title bar level with the resting spider", (12, 388, 367)),
            ("window that ends left of the spider", (12, 200, 200))
        ]
        for (name, edge) in edges {
            var settings = SpiderSettings(activeRoster: [.builtIn(.orbWeaver)], ambientBugsEnabled: false)
            settings.windowEdgeWebbing = true
            var sim = WorldSimulation(bounds: Rect2(x: 0, y: 0, width: 400, height: 400), settings: settings, prebuildWebFraction: 1)
            sim.activeWindowTopEdge = edge
            var starts: [Double] = [], wasPatrolling = false, elapsed = 0.0
            while elapsed < 600 {
                let dt = sim.needsActiveRendering ? 1.0 / 36.0 : 0.2
                if sim.needsActiveRendering { sim.advance(dt: dt) } else { sim.advanceIdleTime(dt: dt) }
                elapsed += dt
                if sim.spider.isWindowPatrolling && !wasPatrolling { starts.append(elapsed) }
                wasPatrolling = sim.spider.isWindowPatrolling
                XCTAssertTrue(sim.bounds.contains(sim.spider.position), name)
            }
            XCTAssertTrue((4...16).contains(starts.count), "\(name): patrols at \(starts.map { Int($0) })")
        }
    }
}

@MainActor
final class FrontWindowEdgeTests: XCTestCase {
    private let screen = NSRect(x: 0, y: 0, width: 1470, height: 956)

    private func window(_ pid: Int32, _ x: Double, _ top: Double, _ w: Double, _ h: Double, layer: Int = 0) -> [String: Any] {
        [kCGWindowOwnerPID as String: pid, kCGWindowLayer as String: layer,
         kCGWindowBounds as String: ["X": CGFloat(x), "Y": CGFloat(top), "Width": CGFloat(w), "Height": CGFloat(h)]]
    }

    private func edge(_ windows: [[String: Any]]) -> (minX: Double, maxX: Double, y: Double)? {
        MacOSSystemBridge.topEdge(ofApp: 7, in: windows, primaryHeight: 956, windowFrame: screen)
    }

    func testUsesTheFrontWindowOfTheFrontApp() {
        let found = edge([window(3, 0, 100, 900, 600), window(7, 300, 40, 100, 80), window(7, 200, 200, 800, 500)])
        XCTAssertEqual(found?.y, 756)
        XCTAssertEqual(found?.minX, 200)
        XCTAssertEqual(found?.maxX, 1000)
    }

    func testIgnoresAWindowHiddenBehindAMaximizedOne() {
        XCTAssertNil(edge([window(7, 0, 0, 1470, 956), window(7, 200, 200, 800, 500)]))
    }
}
