import XCTest
@testable import SpiderCore

final class SpiderBrainTests: XCTestCase {
    private let screen = Rect2(x: 0, y: 0, width: 1440, height: 900)

    func testSpiderWeavesUnbuiltStrandsOverTime() {
        var sim = WorldSimulation(
            bounds: screen,
            settings: SpiderSettings(species: .orbWeaver, homeCorner: .topRight, ambientBugsEnabled: false),
            prebuildWebFraction: 0.0
        )
        let initialBuilt = sim.web.builtStrandCount
        for _ in 0..<240 {
            sim.step(dt: 1.0 / 60.0)
        }
        XCTAssertGreaterThan(sim.web.builtStrandCount, initialBuilt, "Spider should spin new strands")
        XCTAssertGreaterThan(sim.stats.strandsSpun, 0)
    }

    func testFastCursorSwipeStartlesSpider() {
        var sim = WorldSimulation(
            bounds: screen,
            settings: SpiderSettings(species: .orbWeaver, homeCorner: .topRight, ambientBugsEnabled: false),
            prebuildWebFraction: 1.0
        )
        let spiderPos = sim.spider.position
        sim.updateCursor(to: spiderPos + Vec2(x: -40, y: 0), dt: 1.0 / 60.0)
        sim.updateCursor(to: spiderPos + Vec2(x: 40, y: 0), dt: 1.0 / 60.0)
        sim.step(dt: 1.0 / 60.0)

        if case .fleeing = sim.spider.activity {
            // Expected
        } else {
            XCTFail("Expected spider to flee on fast nearby swipe, got \(sim.spider.activity)")
        }
    }

    func testFiveSpeciesAvailableIncludingOriginAndSuit() {
        XCTAssertEqual(SpiderSpecies.allCases.count, 5)
        XCTAssertTrue(SpiderSpecies.allCases.contains(.radioactiveOrigin))
        XCTAssertTrue(SpiderSpecies.allCases.contains(.suitSpider))
    }

    func testDangleLifecycle() {
        var sim = WorldSimulation(bounds: screen, prebuildWebFraction: 1.0)
        let pullPoint = sim.spider.position + Vec2(x: -50, y: -90)
        sim.beginSpiderDrag(at: pullPoint)
        XCTAssertTrue(sim.spider.isDangling)
        sim.step(dt: 1.0 / 60.0)
        XCTAssertEqual(sim.spider.position, pullPoint)
        sim.endSpiderDrag()
        XCTAssertFalse(sim.spider.isDangling)
    }
}
