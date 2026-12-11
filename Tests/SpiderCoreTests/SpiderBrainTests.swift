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

        switch sim.spider.activity {
        case .fleeing, .peeking:
            break // Expected startle response (flee or dart-off-edge & peek back)
        default:
            XCTFail("Expected spider to flee or dart off edge on fast nearby swipe, got \(sim.spider.activity)")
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

    func testDangleReleaseEntersPendulumSwing() {
        var sim = WorldSimulation(bounds: screen, prebuildWebFraction: 1.0)
        let pullPoint = sim.spider.position + Vec2(x: -50, y: -90)
        sim.beginSpiderDrag(at: pullPoint)
        XCTAssertTrue(sim.spider.isDangling)
        sim.updateSpiderDrag(to: pullPoint + Vec2(x: -20, y: 0), dt: 1.0 / 60.0)
        sim.endSpiderDrag()
        XCTAssertFalse(sim.spider.isDangling)
        if case .pendulumSwing = sim.spider.activity {
            // Expected Apple-style velocity handoff into silk pendulum swing
        } else {
            XCTFail("Expected pendulumSwing on release, got \(sim.spider.activity)")
        }
    }

    func testWebZipDrawsLineOnlyAheadNotBehind() {
        var sim = WorldSimulation(
            bounds: Rect2(x: 0, y: 0, width: 1200, height: 320),
            settings: SpiderSettings(species: .suitSpider, homeCorner: .topRight, territorySpan: .fullTop),
            prebuildWebFraction: 1.0
        )
        let target = Vec2(x: 120, y: 280)
        sim.spider.activity = .webZipping(target: target)
        sim.step(dt: 1.0 / 60.0)
        XCTAssertNil(sim.spider.draglineAnchor, "Web-zip must not leave a trailing silk line behind the spider")
        XCTAssertEqual(sim.spider.webZipLineEnd, target, "Web-zip silk must only exist ahead of the spider")
    }

    func testParabolicLeapTravelsWithoutDeployingSilkLine() {
        var sim = WorldSimulation(bounds: Rect2(x: 0, y: 0, width: 1200, height: 320), prebuildWebFraction: 0.5)
        let dest = sim.spider.position + Vec2(x: -140, y: -20)
        sim.spider.launchLeap(to: dest)
        sim.step(dt: 0.1)
        XCTAssertNil(sim.spider.draglineAnchor)
        XCTAssertNil(sim.spider.webZipLineEnd)
        XCTAssertGreaterThan(sim.spider.hopOffset, 0, "Spider should be airborne mid-leap")
    }
}
