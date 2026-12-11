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

    func testCanopyWeavingDoesNotDeadlockOnTopEdgeAnchors() {
        var sim = WorldSimulation(
            bounds: Rect2(x: 0, y: 0, width: 900, height: 320),
            settings: SpiderSettings(species: .orbWeaver, homeCorner: .topRight, territorySpan: .fullTop, ambientBugsEnabled: false),
            prebuildWebFraction: 0.0
        )
        for _ in 0..<240 {
            sim.step(dt: 1.0 / 36.0)
        }
        XCTAssertGreaterThan(sim.stats.strandsSpun, 0, "Spider must weave canopy strands without deadlocking on edge anchors")
    }

    func testFleeingRecoversToPerched() {
        var sim = WorldSimulation(
            bounds: Rect2(x: 0, y: 0, width: 400, height: 400),
            settings: SpiderSettings(species: .orbWeaver, homeCorner: .topRight, ambientBugsEnabled: false),
            prebuildWebFraction: 1.0
        )
        sim.spider.activity = .fleeing(timer: 1.0)
        for _ in 0..<90 {
            sim.step(dt: 1.0 / 36.0)
        }
        if case .fleeing = sim.spider.activity {
            XCTFail("Spider deadlocked in .fleeing instead of recovering")
        }
    }

    func testShiftOriginTranslatesDanglingAnchorAndCursorWithoutSpike() {
        var sim = WorldSimulation(bounds: Rect2(x: 0, y: 0, width: 400, height: 400), prebuildWebFraction: 1.0)
        let oldAnchor = sim.web.hubPosition
        sim.updateCursor(to: oldAnchor, dt: 1.0 / 36.0)
        sim.beginSpiderDrag(at: oldAnchor)

        let delta = Vec2(x: 1000, y: 500)
        sim.shiftOrigin(by: delta, newBounds: Rect2(x: 0, y: 0, width: 1440, height: 900))
        sim.step(dt: 1.0 / 36.0)

        XCTAssertEqual(sim.spider.draglineAnchor!.x, oldAnchor.x + delta.x, accuracy: 0.01)
        XCTAssertEqual(sim.spider.draglineAnchor!.y, oldAnchor.y + delta.y, accuracy: 0.01)
        XCTAssertLessThan(sim.cursorSpeed, 10.0, "shiftOrigin must not create a fake cursor speed spike")
    }

    func testRappellingCompletesAtLargeSizeScale() {
        var sim = WorldSimulation(
            bounds: Rect2(x: 0, y: 0, width: 400, height: 380),
            settings: SpiderSettings(species: .radioactiveOrigin, homeCorner: .topRight, sizeScale: 1.4, ambientBugsEnabled: false),
            prebuildWebFraction: 1.0
        )
        let anchor = sim.spider.position
        sim.spider.activity = .rappelling(anchor: anchor, targetY: 20, returning: false)
        for _ in 0..<240 {
            sim.step(dt: 1.0 / 36.0)
        }
        if case .rappelling = sim.spider.activity {
            XCTFail("Rappelling deadlocked at sizeScale=1.4")
        }
    }

    func testCustomRosterSpawnsExactSpeciesAndSeparatesOverlappingSpiders() {
        var sim = WorldSimulation(
            bounds: Rect2(x: 0, y: 0, width: 1000, height: 340),
            settings: SpiderSettings(
                species: .orbWeaver,
                activeSpecies: [.orbWeaver, .jumpingSpider, .suitSpider],
                homeCorner: .topRight,
                territorySpan: .fullTop,
                ambientBugsEnabled: false
            ),
            prebuildWebFraction: 1.0
        )
        XCTAssertEqual(sim.companions.count, 2)
        XCTAssertEqual(sim.companions[0].species, .jumpingSpider)
        XCTAssertEqual(sim.companions[1].species, .suitSpider)

        // Force overlap and verify personal-space separation pushes them cleanly apart
        sim.companions[0].agent.position = sim.spider.position + Vec2(x: 4, y: 0)
        for _ in 0..<45 {
            sim.step(dt: 1.0 / 36.0)
        }
        let dist = sim.spider.position.distance(to: sim.companions[0].agent.position)
        XCTAssertGreaterThan(dist, 30.0, "Personal-space separation should prevent spiders from stacking on the same pixel")
    }

    func testOptionDragBugDropsAndSnagsIntoWeb() {
        var sim = WorldSimulation(bounds: Rect2(x: 0, y: 0, width: 400, height: 400), prebuildWebFraction: 1.0)
        let bug = sim.spawnBug(kind: .moth)
        XCTAssertTrue(sim.isCursorOverDraggable(bug.position))
        let isSpider = sim.beginInteractiveDrag(at: bug.position)
        XCTAssertFalse(isSpider)
        XCTAssertEqual(sim.draggedBugId, bug.id)

        // Drag bug directly onto an active spiral strand and drop it
        if let spiral = sim.web.strands.first(where: { $0.kind == .spiral && $0.isActive }) {
            let strandPt = sim.web.nodes[spiral.a].position
            sim.updateInteractiveDrag(to: strandPt)
            _ = sim.endInteractiveDrag()
            XCTAssertNil(sim.draggedBugId)
            let updatedBug = sim.bugs.bugs.first(where: { $0.id == bug.id })
            if case .trapped = updatedBug?.state {
                // Expected: bug snagged right into the web!
            } else {
                XCTFail("Expected dropped bug to snag into the web, got \(String(describing: updatedBug?.state))")
            }
        }
    }
}
