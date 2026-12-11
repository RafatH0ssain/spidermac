import XCTest
@testable import SpiderCore

final class SpiderBrainTests: XCTestCase {
    private let screen = Rect2(x: 0, y: 0, width: 360, height: 360)

    func testSpiderWeavesUnbuiltStrandsOverTime() {
        var sim = WorldSimulation(
            bounds: screen,
            settings: SpiderSettings(species: .orbWeaver, homeCorner: .topRight, ambientBugsEnabled: false),
            prebuildWebFraction: 0.0
        )
        let initialBuilt = sim.web.builtStrandCount
        for _ in 0..<260 {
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

    func testRadioactiveOriginShootsVenomWhenWebThreatened() {
        var sim = WorldSimulation(
            bounds: screen,
            settings: SpiderSettings(species: .radioactiveOrigin, homeCorner: .topRight, ambientBugsEnabled: false),
            prebuildWebFraction: 1.0
        )
        let hub = sim.web.hubPosition
        sim.updateCursor(to: hub + Vec2(x: -20, y: -10), dt: 1.0 / 60.0)
        sim.updateCursor(to: hub + Vec2(x: 15, y: 10), dt: 1.0 / 60.0)
        sim.step(dt: 1.0 / 60.0)

        XCTAssertGreaterThan(sim.stats.venomShots, 0, "Radioactive Origin should shoot venom when web is threatened")
        XCTAssertFalse(sim.spider.venomProjectiles.isEmpty)
    }

    func testFiveSpeciesAndFourTerritorySpansAvailable() {
        XCTAssertEqual(SpiderSpecies.allCases.count, 5)
        XCTAssertEqual(TerritorySpan.allCases.count, 4)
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
