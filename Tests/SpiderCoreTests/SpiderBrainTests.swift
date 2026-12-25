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
            break
        default:
            XCTFail("Expected spider to flee or dart off edge on fast nearby swipe, got \(sim.spider.activity)")
        }
    }

    func testCaveBlockyShootsVenomAndRadioactiveDoesNot() {
        var caveSettings = SpiderSettings(species: .mossback, homeCorner: .topRight, ambientBugsEnabled: false)
        caveSettings.activeRoster = [.custom(CustomSpiderPreset.caveBlockyID)]
        var caveSim = WorldSimulation(bounds: screen, settings: caveSettings, prebuildWebFraction: 1.0)
        let caveHub = caveSim.web.hubPosition
        caveSim.updateCursor(to: caveHub + Vec2(x: -20, y: -10), dt: 1.0 / 60.0)
        caveSim.updateCursor(to: caveHub + Vec2(x: 15, y: 10), dt: 1.0 / 60.0)
        caveSim.step(dt: 1.0 / 60.0)

        XCTAssertGreaterThan(caveSim.stats.venomShots, 0, "Cave Blocky should shoot venom when web is threatened")
        XCTAssertFalse(caveSim.spider.venomProjectiles.isEmpty)

        var radSim = WorldSimulation(
            bounds: screen,
            settings: SpiderSettings(species: .radioactiveOrigin, homeCorner: .topRight, ambientBugsEnabled: false),
            prebuildWebFraction: 1.0
        )
        let radHub = radSim.web.hubPosition
        radSim.updateCursor(to: radHub + Vec2(x: -20, y: -10), dt: 1.0 / 60.0)
        radSim.updateCursor(to: radHub + Vec2(x: 15, y: 10), dt: 1.0 / 60.0)
        radSim.step(dt: 1.0 / 60.0)

        XCTAssertEqual(radSim.stats.venomShots, 0, "Radioactive Origin should not shoot venom")
        XCTAssertTrue(radSim.spider.venomProjectiles.isEmpty)
    }

    func testSixSpeciesAndFourTerritorySpansAvailable() {
        XCTAssertEqual(SpiderSpecies.allCases.count, 6)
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
        let target = Vec2(x: 120, y: 260)
        sim.spider.activity = .webZipping(target: target)
        sim.step(dt: 1.0 / 60.0)
        XCTAssertNil(sim.spider.draglineAnchor, "Web-zip must not leave a trailing silk line behind the spider")
        XCTAssertEqual(sim.spider.webZipLineEnd, target, "Web-zip silk must only exist ahead of the spider")
    }

    func testParabolicLeapTravelsWithoutDeployingSilkLine() {
        var sim = WorldSimulation(bounds: Rect2(x: 0, y: 0, width: 1200, height: 320), prebuildWebFraction: 0.5)
        let dest = sim.spider.position + Vec2(x: -140, y: -20)
        sim.spider.launchLeap(to: dest)
        // Crouches first, then takes off.
        sim.step(dt: 1.0 / 36.0)
        XCTAssertEqual(sim.spider.hopOffset, 0)
        for _ in 0..<9 { sim.step(dt: 1.0 / 36.0) }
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

        if let spiral = sim.web.strands.first(where: { $0.kind == .spiral && $0.isActive }) {
            let strandPt = sim.web.nodes[spiral.a].position
            sim.updateInteractiveDrag(to: strandPt)
            _ = sim.endInteractiveDrag()
            XCTAssertNil(sim.draggedBugId)
            let updatedBug = sim.bugs.bugs.first(where: { $0.id == bug.id })
            if case .trapped = updatedBug?.state {
            } else {
                XCTFail("Expected dropped bug to snag into the web, got \(String(describing: updatedBug?.state))")
            }
        }
    }

    func testThreeIdenticalSpidersNeverMergeAndActIndependently() {
        let configs: [(TerritorySpan, Rect2)] = [
            (.corner, Rect2(x: 0, y: 0, width: 400, height: 400)),
            (.fullTop, Rect2(x: 0, y: 0, width: 1000, height: 320))
        ]

        for species in SpiderSpecies.allCases {
            for (span, bounds) in configs {
                var sim = WorldSimulation(
                    bounds: bounds,
                    settings: SpiderSettings(
                        species: species,
                        activeSpecies: [species, species, species],
                        homeCorner: .topRight,
                        territorySpan: span,
                        ambientBugsEnabled: false
                    ),
                    prebuildWebFraction: 1.0
                )
                XCTAssertEqual(sim.companions.count, 2)
                XCTAssertNotEqual(sim.spider.personalitySeed, sim.companions[0].agent.personalitySeed)
                XCTAssertNotEqual(sim.companions[0].agent.personalitySeed, sim.companions[1].agent.personalitySeed)

                var sawDifferentActivities = false
                var minObservedDist = Double.infinity

                for _ in 0..<300 {
                    sim.step(dt: 1.0 / 36.0)
                    let agents = [sim.spider, sim.companions[0].agent, sim.companions[1].agent]

                    for a in 0..<3 {
                        for b in (a + 1)..<3 {
                            let exemptA: Bool = {
                                if case .peeking = agents[a].activity { return true }
                                if case .menuBarPeeking = agents[a].activity { return true }
                                if case .leaping = agents[a].activity { return true }
                                if case .pouncing = agents[a].activity { return true }
                                if case .wallClimbing = agents[a].activity { return true }
                                return false
                            }()
                            let exemptB: Bool = {
                                if case .peeking = agents[b].activity { return true }
                                if case .menuBarPeeking = agents[b].activity { return true }
                                if case .leaping = agents[b].activity { return true }
                                if case .pouncing = agents[b].activity { return true }
                                if case .wallClimbing = agents[b].activity { return true }
                                return false
                            }()
                            if !exemptA && !exemptB {
                                let d = agents[a].position.distance(to: agents[b].position)
                                minObservedDist = min(minObservedDist, d)
                            }
                        }
                    }

                    if agents[0].activity != agents[1].activity || agents[1].activity != agents[2].activity {
                        sawDifferentActivities = true
                    }
                }

                XCTAssertGreaterThanOrEqual(
                    minObservedDist, 36.0,
                    "3x \(species.rawValue) in \(span.rawValue) merged too close (minDist=\(minObservedDist))"
                )
                XCTAssertTrue(
                    sawDifferentActivities,
                    "3x \(species.rawValue) in \(span.rawValue) moved in lockstep instead of acting independently"
                )
            }
        }
    }

    func testVenomSplattersStayWithinCapWhenThreeAreCreated() {
        var agent = SpiderAgent(position: .zero)
        agent.venomSplatters = Array(repeating: VenomSplatter(position: .zero, radius: 1, life: 1, maxLife: 1), count: 17)
        agent.venomProjectiles = [VenomProjectile(position: .zero, velocity: .zero, target: .zero, life: 1)]
        var web = WebSystem()
        var bugs = BugSystem()
        var stats = SpiderStats()

        agent.step(
            dt: 0,
            bounds: Rect2(x: -100, y: -100, width: 200, height: 200),
            cursor: Vec2(x: -9999, y: -9999),
            cursorSpeed: 0,
            vibrations: [],
            settings: SpiderSettings(),
            web: &web,
            bugs: &bugs,
            stats: &stats
        )

        XCTAssertLessThanOrEqual(agent.venomSplatters.count, 18)
    }

    private func isAirborne(_ activity: SpiderActivity) -> Bool {
        switch activity {
        case .leaping, .dangling: return true
        default: return false
        }
    }

    func testThreeIdenticalSpidersFlankFireflyLureWithoutStacking() {
        var sim = WorldSimulation(
            bounds: Rect2(x: 0, y: 0, width: 600, height: 400),
            settings: SpiderSettings(
                species: .jumpingSpider,
                activeSpecies: [.jumpingSpider, .jumpingSpider, .jumpingSpider],
                homeCorner: .topRight,
                territorySpan: .halfTop,
                ambientBugsEnabled: false
            ),
            prebuildWebFraction: 1.0
        )
        sim.isLureActive = true
        sim.updateCursor(to: Vec2(x: 300, y: 200), dt: 1.0 / 36.0)

        var minDist = Double.infinity
        for _ in 0..<180 {
            sim.step(dt: 1.0 / 36.0)
            let agents = [sim.spider, sim.companions[0].agent, sim.companions[1].agent]
            for a in 0..<3 {
                for b in (a + 1)..<3 {
                    // A leaping or dangling spider may pass over another by design (the collision solver exempts it).
                    if isAirborne(agents[a].activity) || isAirborne(agents[b].activity) { continue }
                    minDist = min(minDist, agents[a].position.distance(to: agents[b].position))
                }
            }
        }
        XCTAssertGreaterThanOrEqual(minDist, 36.0, "3x identical spiders stacked on top of each other during Firefly Lure")
    }

    func testTwoSpidersClaimDifferentTrappedBugs() {
        var sim = WorldSimulation(
            bounds: Rect2(x: 0, y: 0, width: 900, height: 320),
            settings: SpiderSettings(
                species: .orbWeaver,
                activeSpecies: [.orbWeaver, .orbWeaver],
                homeCorner: .topRight,
                territorySpan: .fullTop,
                ambientBugsEnabled: false
            ),
            prebuildWebFraction: 1.0
        )
        let activeSpirals = sim.web.strands.filter { $0.kind == .spiral && $0.isActive }
        guard activeSpirals.count >= 2 else {
            XCTFail("Expected at least 2 active spiral strands")
            return
        }
        let pos1 = sim.web.nodes[activeSpirals.first!.a].position
        let pos2 = sim.web.nodes[activeSpirals.last!.a].position

        let bug1 = sim.spawnBug(kind: .gnat)
        sim.bugs.beginDrag(id: bug1.id, at: pos1)
        _ = sim.bugs.endDrag(id: bug1.id, web: &sim.web)

        let bug2 = sim.spawnBug(kind: .moth)
        sim.bugs.beginDrag(id: bug2.id, at: pos2)
        _ = sim.bugs.endDrag(id: bug2.id, web: &sim.web)

        for _ in 0..<16 {
            sim.step(dt: 1.0 / 36.0)
        }

        if case .hunting(let idA, _) = sim.spider.activity,
           case .hunting(let idB, _) = sim.companions[0].agent.activity {
            XCTAssertNotEqual(idA, idB, "Two spiders should claim different trapped bugs instead of piling on one")
        } else {
            XCTFail("Expected both spiders to hunt separate trapped bugs, got \(sim.spider.activity) and \(sim.companions[0].agent.activity)")
        }
    }

    func testAllTenBugSpeciesSpawnAndGoldenBeetleRepairsTornStrands() {
        XCTAssertEqual(BugKind.allCases.count, 10)
        var sim = WorldSimulation(
            bounds: Rect2(x: 0, y: 0, width: 500, height: 400),
            settings: SpiderSettings(species: .orbWeaver, homeCorner: .topRight, ambientBugsEnabled: false),
            prebuildWebFraction: 1.0
        )
        for kind in BugKind.allCases {
            let bug = sim.spawnBug(kind: kind)
            XCTAssertEqual(bug.kind, kind)
        }
        XCTAssertEqual(sim.bugs.bugs.count, 10)
        for _ in 0..<40 {
            sim.step(dt: 1.0 / 36.0)
        }

        if let spiralToTear = sim.web.strands.first(where: { $0.kind == .spiral && $0.isActive }) {
            let a = sim.web.nodes[spiralToTear.a].position
            let b = sim.web.nodes[spiralToTear.b].position
            let mid = Vec2.lerp(a, b, t: 0.5)
            let perp = (b - a).perpendicular().normalized * 25.0
            _ = sim.web.interactWithCursor(from: mid - perp, to: mid + perp, speed: 2600.0)
        }
        XCTAssertNotNil(sim.web.nextStrandToRepair(), "Fast swipe should tear a spiral strand before Golden Beetle test")

        let repairedBefore = sim.stats.strandsRepaired
        let beetle = sim.spawnBug(kind: .goldenBeetle)
        let activeSpirals = sim.web.strands.filter { $0.kind == .spiral && $0.isActive }
        var trapPosition: Vec2?
        for spiral in activeSpirals {
            let point = sim.web.nodes[spiral.a].position
            if sim.web.findSnagNode(near: point) != nil {
                trapPosition = point
                break
            }
        }
        if let p = trapPosition {
            sim.spider.position = p
            sim.bugs.beginDrag(id: beetle.id, at: p)
            _ = sim.bugs.endDrag(id: beetle.id, web: &sim.web)
            guard case .trapped = sim.bugs.bugs.first(where: { $0.id == beetle.id })?.state else {
                return XCTFail("Expected Golden Beetle to be trapped on an active spiral")
            }
            sim.spider.activity = .hunting(bugId: beetle.id, wrapProgress: 0.9)
            for _ in 0..<40 {
                sim.step(dt: 1.0 / 36.0)
            }
            XCTAssertGreaterThan(sim.stats.strandsRepaired, repairedBefore, "Catching a Golden Beetle should repair torn web strands")
        }
    }

    func testSettingsCodablePreservesThreeIdenticalSpeciesRoster() throws {
        let original = SpiderSettings(
            species: .suitSpider,
            activeSpecies: [.suitSpider, .suitSpider, .suitSpider],
            homeCorner: .topLeft,
            territorySpan: .fullTop,
            trackpadGesturesEnabled: true
        )
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(SpiderSettings.self, from: data)
        XCTAssertEqual(decoded.activeSpecies, [.suitSpider, .suitSpider, .suitSpider])
        XCTAssertEqual(decoded.species, .suitSpider)
        XCTAssertTrue(decoded.trackpadGesturesEnabled)
    }

    func testSettingsDecodeSkipsInvalidCustomSpiders() throws {
        let json = """
        {
          "customSpiders": [
            {"name": "Keep Me", "marking": "hourglass"},
            "not a spider"
          ]
        }
        """
        let decoded = try JSONDecoder().decode(SpiderSettings.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.customSpiders.count, 1)
        XCTAssertEqual(decoded.customSpiders.first?.name, "Keep Me")
    }

    func testSettingsDecodeSkipsInvalidRosterEntries() throws {
        let json = """
        {
          "activeRoster": [
            {"builtIn": {"_0": "orb_weaver"}},
            {"builtIn": {"_0": "unknown_species"}},
            {"custom": {"_0": "not-a-uuid"}}
          ]
        }
        """
        let decoded = try JSONDecoder().decode(SpiderSettings.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.activeRoster, [.builtIn(.orbWeaver)])
    }

    func testSettingsDecodeClampsOutOfRangeSizeScale() throws {
        let high = try JSONDecoder().decode(SpiderSettings.self, from: Data(#"{"sizeScale": 9.0}"#.utf8))
        XCTAssertEqual(high.sizeScale, 1.5)
        let low = try JSONDecoder().decode(SpiderSettings.self, from: Data(#"{"sizeScale": -2.0}"#.utf8))
        XCTAssertEqual(low.sizeScale, 0.5)
    }

    func testDecodingLegacyIsPausedKeyIsIgnored() throws {
        let decoded = try JSONDecoder().decode(SpiderSettings.self, from: Data(#"{"isPaused": true}"#.utf8))
        XCTAssertEqual(decoded, SpiderSettings())
    }

    func testCustomSpiderPresetExportImportAndRosterSpawning() throws {
        let pngStub = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        let custom = CustomSpiderPreset(
            name: "Neon Widow",
            behaviorSpecies: .radioactiveOrigin,
            bodyColor: RGBColor(r: 0.08, g: 0.09, b: 0.14),
            abdomenColor: RGBColor(r: 0.05, g: 0.06, b: 0.10),
            legColor: RGBColor(r: 0.12, g: 0.14, b: 0.22),
            accentColor: RGBColor(r: 0.20, g: 0.98, b: 0.52),
            eyeColor: RGBColor(r: 0.35, g: 1.0, b: 0.65),
            marking: .hourglass,
            legSilhouette: .slender,
            spritePNGData: pngStub,
            spriteDrawsProceduralLegs: true
        )

        let json = try custom.exportJSON()
        let imported = try CustomSpiderPreset.importJSON(json)
        XCTAssertNotEqual(imported.id, custom.id, "Imported preset should receive a fresh UUID")
        XCTAssertEqual(imported.name, "Neon Widow")
        XCTAssertEqual(imported.behaviorSpecies, .radioactiveOrigin)
        XCTAssertEqual(imported.marking, .hourglass)
        XCTAssertEqual(imported.spritePNGData, pngStub)

        for sp in SpiderSpecies.allCases {
            XCTAssertEqual(CustomSpiderPreset.curatedAlternates(for: sp).count, 2)
        }

        let curatedAlt = CustomSpiderPreset.curatedAlternates(for: .suitSpider).first!
        let settings = SpiderSettings(
            customSpiders: [custom],
            activeRoster: [.custom(custom.id), .custom(curatedAlt.id), .builtIn(.jumpingSpider)],
            homeCorner: .topRight,
            territorySpan: .fullTop,
            ambientBugsEnabled: false
        )
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(SpiderSettings.self, from: data)
        XCTAssertEqual(decoded.activeRoster.count, 3)
        XCTAssertEqual(decoded.customSpiders.count, 1)

        var sim = WorldSimulation(bounds: Rect2(x: 0, y: 0, width: 900, height: 320), settings: decoded, prebuildWebFraction: 1.0)
        XCTAssertEqual(sim.primaryCustomId, custom.id)
        XCTAssertEqual(sim.companions.count, 2)
        XCTAssertEqual(sim.companions[0].customId, curatedAlt.id)
        XCTAssertEqual(sim.companions[0].species, .suitSpider)
        XCTAssertNil(sim.companions[1].customId)
        XCTAssertEqual(sim.companions[1].species, .jumpingSpider)

        for _ in 0..<60 {
            sim.step(dt: 1.0 / 36.0)
        }
        XCTAssertGreaterThanOrEqual(sim.spider.position.distance(to: sim.companions[0].agent.position), 36.0)
    }

    func testEdgeRoamingAndWebZippingNeverDeadlockAtMaxSizeScale() {
        var sim = WorldSimulation(
            bounds: Rect2(x: 0, y: 0, width: 400, height: 400),
            settings: SpiderSettings(species: .suitSpider, homeCorner: .topRight, sizeScale: 1.5, ambientBugsEnabled: false),
            prebuildWebFraction: 1.0
        )

        sim.spider.activity = .roaming(target: Vec2(x: 2, y: 2))
        for _ in 0..<220 { sim.step(dt: 1.0 / 36.0) }
        if case .roaming = sim.spider.activity {
            XCTFail("Spider deadlocked in .roaming for edge target at sizeScale=1.5")
        }

        sim.spider.activity = .silkPatrol(target: Vec2(x: 398, y: 398))
        for _ in 0..<220 { sim.step(dt: 1.0 / 36.0) }
        if case .silkPatrol = sim.spider.activity {
            XCTFail("Spider deadlocked in .silkPatrol for edge target at sizeScale=1.5")
        }

        sim.spider.activity = .webZipping(target: Vec2(x: 2, y: 398))
        for _ in 0..<220 { sim.step(dt: 1.0 / 36.0) }
        if case .webZipping = sim.spider.activity {
            XCTFail("Spider deadlocked in .webZipping for edge target at sizeScale=1.5")
        }
    }

    func testCompanionSpiderCanBeHitTestedDraggedAndTurned() {
        var sim = WorldSimulation(
            bounds: Rect2(x: 0, y: 0, width: 900, height: 320),
            settings: SpiderSettings(
                species: .orbWeaver,
                activeSpecies: [.orbWeaver, .jumpingSpider],
                homeCorner: .topRight,
                territorySpan: .fullTop,
                ambientBugsEnabled: false
            ),
            prebuildWebFraction: 1.0
        )
        let primaryStart = sim.spider.position
        let compStart = sim.companions[0].agent.position

        XCTAssertTrue(sim.isCursorOverSpider(compStart))
        let draggedSpider = sim.beginInteractiveDrag(at: compStart)
        XCTAssertTrue(draggedSpider)
        XCTAssertEqual(sim.draggedCompanionIndex, 0)

        let newPos = compStart + Vec2(x: -50, y: -40)
        sim.updateInteractiveDrag(to: newPos)
        XCTAssertEqual(sim.companions[0].agent.position.x, newPos.x, accuracy: 0.01)
        XCTAssertEqual(sim.spider.position.x, primaryStart.x, accuracy: 0.01, "Dragging companion must not teleport primary spider")

        _ = sim.endInteractiveDrag()
        XCTAssertNil(sim.draggedCompanionIndex)
        if case .pendulumSwing = sim.companions[0].agent.activity {
        } else {
            XCTFail("Expected companion to enter pendulumSwing, got \(sim.companions[0].agent.activity)")
        }

        let headingBefore = sim.companions[0].agent.heading
        sim.rotateSpider(by: 0.5, near: sim.companions[0].agent.position)
        XCTAssertNotEqual(sim.companions[0].agent.heading, headingBefore)
    }

    func testWebPhysicsSettlesToSleepWhenSpiderPerchedAndWakesOnShakeDefense() {
        var sim = WorldSimulation(
            bounds: Rect2(x: 0, y: 0, width: 400, height: 400),
            settings: SpiderSettings(species: .orbWeaver, homeCorner: .topRight, ambientBugsEnabled: false),
            prebuildWebFraction: 1.0
        )
        sim.spider.activity = .perched
        sim.spider.velocity = .zero
        for _ in 0..<240 {
            sim.web.step(dt: 1.0 / 36.0)
        }
        XCTAssertLessThan(sim.web.kineticEnergy, 0.01, "Settled web with perched spider should reach sleep energy")

        sim.web.shakeWebDefense(intensity: 3.5)
        sim.web.step(dt: 1.0 / 36.0)
        let maxVib = sim.web.strands.map { abs($0.vibrationAmp) }.max() ?? 0
        XCTAssertGreaterThan(maxVib, 0.01, "shakeWebDefense must wake settled web physics")
    }

    func testSizeScaleChangeRescalesInPlaceWithoutWipingWeb() {
        var sim = WorldSimulation(
            bounds: Rect2(x: 0, y: 0, width: 500, height: 400),
            settings: SpiderSettings(species: .orbWeaver, homeCorner: .topRight, ambientBugsEnabled: false),
            prebuildWebFraction: 1.0
        )
        let builtBefore = sim.web.builtStrandCount
        var next = sim.settings
        next.sizeScale = 1.35
        sim.applySettings(next)
        XCTAssertEqual(sim.web.builtStrandCount, builtBefore, "Changing sizeScale (e.g. sliding to resize) must not wipe the web")
    }

    func testRightCornerCanopyPlacesPrimaryInHomeCorner() {
        let sim = WorldSimulation(
            bounds: Rect2(x: 0, y: 0, width: 1000, height: 320),
            settings: SpiderSettings(
                species: .orbWeaver,
                activeSpecies: [.orbWeaver, .jumpingSpider, .suitSpider],
                homeCorner: .topRight,
                territorySpan: .fullTop,
                ambientBugsEnabled: false
            ),
            prebuildWebFraction: 1.0
        )
        XCTAssertGreaterThan(sim.spider.position.x, 650, "Primary spider on .topRight canopy should start near right corner")
        XCTAssertLessThan(sim.companions[1].agent.position.x, sim.spider.position.x, "Companions should spread leftward across canopy")
    }

    func testLongMultiSpiderStressFuzzHasZeroNaNsAndBoundedState() {
        let custom = CustomSpiderPreset.starterTemplate()
        let alt = CustomSpiderPreset.curatedAlternates(for: .suitSpider).first!
        var sim = WorldSimulation(
            bounds: Rect2(x: 0, y: 0, width: 900, height: 340),
            settings: SpiderSettings(
                customSpiders: [custom],
                activeRoster: [.custom(custom.id), .custom(alt.id), .builtIn(.jumpingSpider)],
                homeCorner: .topRight,
                territorySpan: .fullTop,
                ambientBugsEnabled: true
            ),
            prebuildWebFraction: 0.4
        )
        _ = sim.spawnBug(kind: .firefly)
        _ = sim.spawnBug(kind: .glitchBug)

        for tick in 0..<500 {
            let cx = 450.0 + cos(Double(tick) * 0.09) * 320.0
            let cy = 170.0 + sin(Double(tick) * 0.07) * 110.0
            sim.updateCursor(to: Vec2(x: cx, y: cy), dt: 1.0 / 36.0)
            sim.isLureActive = (tick % 180) < 40
            if tick == 200 {
                var s = sim.settings
                s.sizeScale = 1.25
                sim.applySettings(s)
            }
            sim.step(dt: 1.0 / 36.0)

            XCTAssertTrue(sim.spider.position.x.isFinite && sim.spider.position.y.isFinite)
            for leg in sim.spider.ik.legs {
                XCTAssertTrue(leg.worldFoot.x.isFinite && leg.worldFoot.y.isFinite)
            }
            for comp in sim.companions {
                XCTAssertTrue(comp.agent.position.x.isFinite && comp.agent.position.y.isFinite)
            }
        }
        XCTAssertLessThanOrEqual(sim.web.shedMolts.count, 3)
        XCTAssertLessThanOrEqual(sim.web.cachedCocoons.count, 4)
        XCTAssertLessThanOrEqual(sim.spider.venomSplatters.count, 18)
    }

    func testReduceMotionSuppressesVenomAndPlayfulBursts() {
        var sim = WorldSimulation(
            bounds: screen,
            settings: SpiderSettings(species: .radioactiveOrigin, homeCorner: .topRight, ambientBugsEnabled: false),
            prebuildWebFraction: 1.0
        )
        sim.reduceMotion = true
        let hub = sim.web.hubPosition
        sim.updateCursor(to: hub + Vec2(x: -20, y: -10), dt: 1.0 / 60.0)
        sim.updateCursor(to: hub + Vec2(x: 15, y: 10), dt: 1.0 / 60.0)
        sim.step(dt: 1.0 / 60.0)

        XCTAssertEqual(sim.stats.venomShots, 0, "Reduce Motion must not fire venom")
        XCTAssertTrue(sim.spider.venomProjectiles.isEmpty)
        XCTAssertTrue(sim.spider.venomSplatters.isEmpty)

        sim.triggerPlayfulReaction()
        for _ in 0..<30 {
            sim.step(dt: 1.0 / 60.0)
        }
        XCTAssertEqual(sim.stats.venomShots, 0, "Playful reaction must not fire venom under Reduce Motion")
        XCTAssertTrue(sim.spider.venomProjectiles.isEmpty)
        XCTAssertTrue(sim.spider.venomSplatters.isEmpty)
    }

    func testAStartledTarantulaKicksHairsThatSettle() {
        var sim = WorldSimulation(
            bounds: screen,
            settings: SpiderSettings(species: .tarantula, homeCorner: .topRight, ambientBugsEnabled: false),
            prebuildWebFraction: 1.0
        )
        for _ in 0..<60 { sim.step(dt: 1.0 / 60.0) }
        XCTAssertTrue(sim.spider.hairPuffs.isEmpty, "calm spiders keep their hairs")
        let start = sim.spider.position
        for x in stride(from: -60.0, through: 60, by: 40) {
            sim.updateCursor(to: start + Vec2(x: x, y: -20), dt: 1.0 / 60.0)
            sim.step(dt: 1.0 / 60.0)
        }
        XCTAssertFalse(sim.spider.hairPuffs.isEmpty)
        sim.updateCursor(to: Vec2(x: -500, y: -500), dt: 10)
        for _ in 0..<180 { sim.step(dt: 1.0 / 60.0) }
        XCTAssertTrue(sim.spider.hairPuffs.isEmpty)
    }

    func testReduceMotionSuppressesHairPuffs() {
        var sim = WorldSimulation(
            bounds: screen,
            settings: SpiderSettings(species: .tarantula, homeCorner: .topRight, ambientBugsEnabled: false),
            prebuildWebFraction: 1.0
        )
        sim.reduceMotion = true
        let pos = sim.spider.position
        sim.updateCursor(to: pos + Vec2(x: -40, y: 0), dt: 1.0 / 60.0)
        sim.updateCursor(to: pos + Vec2(x: 40, y: 0), dt: 1.0 / 60.0)
        sim.step(dt: 1.0 / 60.0)
        sim.triggerPlayfulReaction()
        for _ in 0..<60 {
            sim.step(dt: 1.0 / 60.0)
        }
        XCTAssertTrue(sim.spider.hairPuffs.isEmpty, "Reduce Motion must not kick hairs")
    }

    func testReduceMotionCapsSpiderSpeedAtSixtyPercent() {
        func maxStepSpeed(reduceMotion: Bool) -> Double {
            var sim = WorldSimulation(
                bounds: Rect2(x: 0, y: 0, width: 1200, height: 800),
                settings: SpiderSettings(species: .orbWeaver, homeCorner: .topRight, territorySpan: .fullTop, ambientBugsEnabled: false),
                prebuildWebFraction: 1.0
            )
            sim.reduceMotion = reduceMotion
            let target = Vec2(x: 40, y: 40)
            let dt = 1.0 / 60.0
            var maxSpeed = 0.0
            // The first step can snap a freshly spawned spider inside the safe margin; that's placement, not walking.
            sim.spider.activity = .roaming(target: target)
            sim.step(dt: dt)
            var prev = sim.spider.position
            for _ in 0..<300 {
                sim.spider.activity = .roaming(target: target)
                sim.spider.idleTimer = 0
                sim.step(dt: dt)
                maxSpeed = max(maxSpeed, sim.spider.position.distance(to: prev) / dt)
                prev = sim.spider.position
            }
            return maxSpeed
        }

        let normalMax = maxStepSpeed(reduceMotion: false)
        let reducedMax = maxStepSpeed(reduceMotion: true)
        XCTAssertGreaterThan(normalMax, 1.0)
        XCTAssertLessThanOrEqual(
            reducedMax,
            normalMax * 0.6 + 0.5,
            "Reduce Motion spider speed \(reducedMax) exceeded 0.6x normal max \(normalMax)"
        )
    }

    func testTrappedBugReactionDelaysHuntingThenStartsWithinFourTenths() {
        for reduceMotion in [false, true] { checkTrappedBugReaction(reduceMotion: reduceMotion) }
    }

    private func checkTrappedBugReaction(reduceMotion: Bool) {
        var sim = WorldSimulation(
            bounds: screen,
            settings: SpiderSettings(species: .orbWeaver, homeCorner: .topRight, ambientBugsEnabled: false),
            prebuildWebFraction: 1.0
        )
        sim.reduceMotion = reduceMotion
        let bug = sim.spawnBug(kind: .moth)
        let position = sim.web.nodes[sim.web.strands.first(where: { $0.kind == .spiral && $0.isActive })!.a].position
        sim.spider.position = position
        sim.bugs.beginDrag(id: bug.id, at: position)
        _ = sim.bugs.endDrag(id: bug.id, web: &sim.web)
        sim.spider.activity = .perched
        sim.step(dt: 1.0 / 60.0)
        if case .hunting = sim.spider.activity {
            XCTFail("Trapped prey should have a reaction delay")
        }
        for _ in 0..<24 { sim.step(dt: 1.0 / 60.0) }
        if case .hunting = sim.spider.activity {
            return
        }
        XCTFail("Trapped prey should start hunting within 0.4 seconds")
    }

    func testWrappingHeadingDoesNotSnapOrAccumulateRotation() {
        var sim = WorldSimulation(
            bounds: screen,
            settings: SpiderSettings(species: .orbWeaver, homeCorner: .topRight, ambientBugsEnabled: false),
            prebuildWebFraction: 1.0
        )
        let bug = sim.spawnBug(kind: .moth)
        let position = sim.web.nodes[sim.web.strands.first(where: { $0.kind == .spiral && $0.isActive })!.a].position
        sim.spider.position = position
        sim.bugs.beginDrag(id: bug.id, at: position)
        _ = sim.bugs.endDrag(id: bug.id, web: &sim.web)
        sim.spider.activity = .hunting(bugId: bug.id, wrapProgress: 0)
        let initialHeading = sim.spider.heading
        var previous = initialHeading
        var maximumChange = 0.0
        var netRotation = 0.0
        for _ in 0..<45 {
            sim.step(dt: 1.0 / 60.0)
            let change = Math2D.normalizeAngle(sim.spider.heading - previous)
            maximumChange = max(maximumChange, abs(change))
            netRotation += change
            previous = sim.spider.heading
        }
        XCTAssertLessThan(maximumChange, 0.30)
        XCTAssertLessThan(abs(netRotation), 2.0 * .pi)
    }

    /// Traps a moth right beside the spider and starts the hunt.
    private func simWithTrappedMoth(species: SpiderSpecies) -> (WorldSimulation, Int) {
        var sim = WorldSimulation(
            bounds: screen,
            settings: SpiderSettings(species: species, homeCorner: .topRight, ambientBugsEnabled: false),
            prebuildWebFraction: 1.0
        )
        let bug = sim.spawnBug(kind: .moth)
        let position = sim.web.nodes[sim.web.strands.first(where: { $0.kind == .spiral && $0.isActive })!.a].position
        sim.spider.position = position
        sim.bugs.beginDrag(id: bug.id, at: position)
        _ = sim.bugs.endDrag(id: bug.id, web: &sim.web)
        sim.spider.activity = .hunting(bugId: bug.id, wrapProgress: 0)
        return (sim, bug.id)
    }

    func testOtherSpeciesEatPreyWithAStillBodyAndPlantedLegs() {
        for species in SpiderSpecies.allCases where species != .mossback {
            var (sim, bugId) = simWithTrappedMoth(species: species)
            var eatingFrames = 0
            var finished = false
            var settled = 0
            var previous = sim.spider
            for _ in 0..<(36 * 30) {
                sim.step(dt: 1.0 / 36.0)
                if case .feeding(_, let carry, _) = sim.spider.activity, carry <= 0 {
                    eatingFrames += 1
                    settled += 1
                    if settled > 36 {
                        XCTAssertLessThan(abs(Math2D.normalizeAngle(sim.spider.heading - previous.heading)), 0.001, "\(species) body turned while eating")
                        XCTAssertLessThan(sim.spider.position.distance(to: previous.position), 0.05, "\(species) body slid while eating")
                        for leg in sim.spider.ik.legs where leg.pair >= 2 {
                            XCTAssertFalse(leg.isStepping, "\(species) stepped while eating")
                        }
                    }
                } else if eatingFrames > 0 {
                    finished = true
                    break
                }
                previous = sim.spider
            }
            XCTAssertGreaterThan(eatingFrames, 36 * 5, "\(species) should take its time over a meal")
            XCTAssertTrue(finished, "\(species) never finished eating")
            XCTAssertGreaterThan(sim.spider.fullness, 0.2)
            sim.step(dt: 1.0 / 36.0)
            XCTAssertFalse(sim.bugs.bugs.contains { $0.id == bugId }, "\(species) left the bug behind")
        }
    }

    func testJumpingSpiderAndMossbackSkipSilk() {
        for species in SpiderSpecies.allCases {
            var (sim, bugId) = simWithTrappedMoth(species: species)
            for _ in 0..<(36 * 12) {
                sim.step(dt: 1.0 / 36.0)
                if case .feeding = sim.spider.activity { break }
                if species == .mossback && sim.stats.bugsCaught == 1 { break }
            }
            let silk = sim.bugs.bugs.first(where: { $0.id == bugId })?.silk ?? -1
            if species == .jumpingSpider {
                XCTAssertEqual(silk, 0)
            } else if species == .mossback {
                XCTAssertEqual(sim.stats.bugsCaught, 1)
                XCTAssertTrue(silk == -1 || silk == 0)
            } else {
                XCTAssertEqual(silk, 1, accuracy: 0.01, "\(species)")
            }
        }
    }

    func testSpiderReturnsToAnInterruptedMeal() {
        var (sim, bugId) = simWithTrappedMoth(species: .orbWeaver)
        sim.bugs.setBugEaten(id: bugId, progress: 0.4, mouth: sim.spider.position, roll: 0, dt: 1.0 / 36.0)
        sim.spider.activity = .fleeing(timer: 0.5)
        for _ in 0..<(36 * 6) {
            sim.step(dt: 1.0 / 36.0)
            if case .feeding(let id, _, let progress) = sim.spider.activity {
                XCTAssertEqual(id, bugId)
                XCTAssertGreaterThanOrEqual(progress, 0.4)
                return
            }
        }
        XCTFail("Spider should come back to its half-eaten prey")
    }

    func testSpiderDroppedFarAwayJumpsAndWebsItsWayHomeWithoutTeleporting() {
        for species in SpiderSpecies.allCases {
            var sim = WorldSimulation(
                bounds: Rect2(x: 0, y: 0, width: 420, height: 420),
                settings: SpiderSettings(species: species, homeCorner: .topRight, ambientBugsEnabled: false),
                prebuildWebFraction: 1.0
            )
            // The overlay grows to the whole screen for a drag.
            sim.shiftOrigin(by: Vec2(x: 1280, y: 660), newBounds: Rect2(x: 0, y: 0, width: 1700, height: 1080))
            let territory = Rect2(x: 1280, y: 660, width: 420, height: 420)
            sim.beginInteractiveDrag(at: sim.spider.position)
            sim.updateInteractiveDrag(to: Vec2(x: 120, y: 120))
            _ = sim.endInteractiveDrag()
            var previous = sim.spider.position
            var jumps = 0, pulls = 0, home = false
            var wasJumping = false, wasPulling = false
            for _ in 0..<(36 * 20) {
                sim.step(dt: 1.0 / 36.0)
                XCTAssertLessThan(sim.spider.position.distance(to: previous), 24, "\(species) teleported")
                previous = sim.spider.position
                var jumping = false, pulling = false
                if case .leaping = sim.spider.activity { jumping = true }
                if case .webZipping = sim.spider.activity { pulling = true }
                if jumping && !wasJumping { jumps += 1 }
                if pulling && !wasPulling { pulls += 1 }
                wasJumping = jumping
                wasPulling = pulling
                if sim.allSpidersHome(in: territory) { home = true; break }
            }
            XCTAssertTrue(home, "\(species) never got home, at \(sim.spider.position)")
            XCTAssertGreaterThanOrEqual(jumps, 2, "\(species)")
            XCTAssertGreaterThanOrEqual(pulls, 2, "\(species)")
        }
    }

    func testSpiderRestingOutsideItsTerritoryIsSentHome() {
        var sim = WorldSimulation(
            bounds: Rect2(x: 0, y: 0, width: 1700, height: 1080),
            settings: SpiderSettings(species: .jumpingSpider, homeCorner: .topRight, ambientBugsEnabled: false),
            prebuildWebFraction: 1.0
        )
        sim.spider.position = Vec2(x: 200, y: 200)
        sim.spider.activity = .perched
        XCTAssertFalse(sim.allSpidersHome(in: Rect2(x: 1280, y: 660, width: 420, height: 420)))
        XCTAssertTrue(sim.spider.isHeadingHome)
    }

    func testMossbackHeldPoseChangesAboutTenTimesASecond() {
        var sim = WorldSimulation(
            bounds: Rect2(x: 0, y: 0, width: 1200, height: 800),
            settings: SpiderSettings(species: .mossback, homeCorner: .topRight, territorySpan: .fullTop, ambientBugsEnabled: false),
            prebuildWebFraction: 1.0
        )
        let target = Vec2(x: 40, y: 40)
        var previous = sim.spider.displayPose
        var changes = 0
        for _ in 0..<60 {
            sim.spider.activity = .roaming(target: target)
            sim.step(dt: 1.0 / 60.0)
            guard let pose = sim.spider.displayPose else {
                XCTFail("Mossback should have a held display pose")
                return
            }
            XCTAssertEqual(pose.position.x / 2, (pose.position.x / 2).rounded(), accuracy: 0.0001)
            XCTAssertEqual(pose.position.y / 2, (pose.position.y / 2).rounded(), accuracy: 0.0001)
            let direction = 2.0 * Double.pi / 16.0
            XCTAssertEqual(pose.heading / direction, (pose.heading / direction).rounded(), accuracy: 0.0001)
            if pose != previous { changes += 1 }
            previous = pose
        }
        XCTAssertGreaterThanOrEqual(changes, 8)
        XCTAssertLessThanOrEqual(changes, 11)
    }

    func testOnlyMossbackGetsHeldPoseAndDraggingReleasesIt() {
        for species in SpiderSpecies.allCases where species != .mossback {
            var sim = WorldSimulation(
                bounds: screen,
                settings: SpiderSettings(species: species, homeCorner: .topRight, ambientBugsEnabled: false),
                prebuildWebFraction: 1.0
            )
            sim.step(dt: 1.0 / 60.0)
            XCTAssertNil(sim.spider.displayPose, "\(species) should render continuously")
        }

        var sim = WorldSimulation(
            bounds: screen,
            settings: SpiderSettings(species: .mossback, homeCorner: .topRight, ambientBugsEnabled: false),
            prebuildWebFraction: 1.0
        )
        sim.step(dt: 1.0 / 60.0)
        XCTAssertNotNil(sim.spider.displayPose)
        let cursor = sim.spider.position + Vec2(x: 70, y: 25)
        sim.beginSpiderDrag(at: cursor)
        sim.updateSpiderDrag(to: cursor, dt: 1.0 / 60.0)
        XCTAssertNil(sim.spider.displayPose)
        XCTAssertEqual(sim.spider.position, cursor)
    }

    func testAmbientBugIntervalControlsSpawnFrequencyAndPersists() throws {
        let fastSettings = SpiderSettings(
            species: .orbWeaver,
            homeCorner: .topRight,
            ambientBugsEnabled: true,
            ambientBugInterval: 3.0
        )
        let data = try JSONEncoder().encode(fastSettings)
        let decoded = try JSONDecoder().decode(SpiderSettings.self, from: data)
        XCTAssertEqual(decoded.ambientBugInterval, 3.0, accuracy: 0.001)

        var fastSim = WorldSimulation(
            bounds: Rect2(x: 0, y: 0, width: 400, height: 400),
            settings: fastSettings,
            prebuildWebFraction: 1.0
        )
        for _ in 0..<210 {
            fastSim.step(dt: 1.0 / 60.0)
        }
        XCTAssertFalse(fastSim.bugs.bugs.isEmpty, "Bug should spawn within 3.5s when ambientBugInterval is 3s")

        var slowSim = WorldSimulation(
            bounds: Rect2(x: 0, y: 0, width: 400, height: 400),
            settings: SpiderSettings(
                species: .orbWeaver,
                homeCorner: .topRight,
                ambientBugsEnabled: true,
                ambientBugInterval: 60.0
            ),
            prebuildWebFraction: 1.0
        )
        for _ in 0..<210 {
            slowSim.step(dt: 1.0 / 60.0)
        }
        XCTAssertTrue(slowSim.bugs.bugs.isEmpty, "No bug should spawn in 3.5s when ambientBugInterval is 60s")
    }

    func testTwoSpidersHeadingToSameSpotYieldWithoutDeadlock() {
        var settings = SpiderSettings(
            species: .orbWeaver,
            homeCorner: .topRight,
            ambientBugsEnabled: false
        )
        settings.activeRoster = [.builtIn(.orbWeaver), .builtIn(.jumpingSpider)]
        var sim = WorldSimulation(
            bounds: Rect2(x: 0, y: 0, width: 400, height: 400),
            settings: settings,
            prebuildWebFraction: 1.0
        )
        let contestedSpot = Vec2(x: 200, y: 200)
        sim.spider.position = Vec2(x: 130, y: 200)
        sim.companions[0].agent.position = Vec2(x: 270, y: 200)
        sim.spider.activity = .roaming(target: contestedSpot)
        sim.companions[0].agent.activity = .roaming(target: contestedSpot)

        for _ in 0..<240 {
            sim.step(dt: 1.0 / 60.0)
        }

        let primaryStillRoaming: Bool
        if case .roaming(let t) = sim.spider.activity, t == contestedSpot { primaryStillRoaming = true } else { primaryStillRoaming = false }
        let companionStillRoaming: Bool
        if case .roaming(let t) = sim.companions[0].agent.activity, t == contestedSpot { companionStillRoaming = true } else { companionStillRoaming = false }

        XCTAssertFalse(primaryStillRoaming && companionStillRoaming, "Both spiders should not remain deadlocked roaming toward the exact same spot")
        XCTAssertGreaterThan(sim.spider.position.distance(to: sim.companions[0].agent.position), 20.0)
    }

    func testTwoSpidersWalkingHeadOnPassEachOtherCleanly() {
        var settings = SpiderSettings(
            species: .orbWeaver,
            homeCorner: .topRight,
            ambientBugsEnabled: false
        )
        settings.activeRoster = [.builtIn(.orbWeaver), .builtIn(.jumpingSpider)]
        var sim = WorldSimulation(
            bounds: Rect2(x: 0, y: 0, width: 400, height: 400),
            settings: settings,
            prebuildWebFraction: 1.0
        )
        let leftPos = Vec2(x: 110, y: 200)
        let rightPos = Vec2(x: 290, y: 200)
        sim.spider.position = leftPos
        sim.companions[0].agent.position = rightPos
        sim.spider.activity = .roaming(target: rightPos)
        sim.companions[0].agent.activity = .roaming(target: leftPos)

        for _ in 0..<240 {
            sim.step(dt: 1.0 / 60.0)
        }

        XCTAssertGreaterThan(sim.spider.position.x, 220, "Left spider should pass right spider and reach the right side")
        XCTAssertLessThan(sim.companions[0].agent.position.x, 180, "Right spider should pass left spider and reach the left side")
    }
}
