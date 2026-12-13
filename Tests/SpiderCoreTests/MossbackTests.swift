import XCTest
@testable import SpiderCore

final class MossbackTests: XCTestCase {
    private let screen = Rect2(x: 0, y: 0, width: 500, height: 460)

    private func simWithTrappedBug(kind: BugKind) -> (WorldSimulation, Int, Vec2) {
        var sim = WorldSimulation(
            bounds: screen,
            settings: SpiderSettings(species: .mossback, homeCorner: .topRight, ambientBugsEnabled: false),
            prebuildWebFraction: 1.0
        )
        let bug = sim.spawnBug(kind: kind)
        let strand = sim.web.strands.first(where: { $0.kind == .spiral && $0.isActive })!
        let position = sim.web.nodes[strand.a].position
        sim.spider.position = position
        sim.spider.ik.reset(bodyPosition: position, heading: sim.spider.heading, species: .mossback, sizeScale: 1.0)
        sim.bugs.beginDrag(id: bug.id, at: position)
        _ = sim.bugs.endDrag(id: bug.id, web: &sim.web)
        sim.spider.activity = .hunting(bugId: bug.id, wrapProgress: 0)
        return (sim, bug.id, position)
    }

    func testMossbackSettingsRoundTrip() throws {
        let original = SpiderSettings(
            species: .mossback,
            activeSpecies: [.mossback, .orbWeaver],
            homeCorner: .topLeft,
            territorySpan: .fullTop
        )
        let data = try JSONEncoder().encode(original)
        XCTAssertTrue(String(decoding: data, as: UTF8.self).contains("mossback"))
        let decoded = try JSONDecoder().decode(SpiderSettings.self, from: data)
        XCTAssertEqual(decoded.species, .mossback)
        XCTAssertEqual(decoded.activeSpecies, [.mossback, .orbWeaver])
        XCTAssertEqual(decoded.activeRoster.first, .builtIn(.mossback))
    }

    func testEveryBugKindBurstsIntoCubesAndCountsOneCatch() {
        for kind in BugKind.allCases {
            var (sim, bugId, _) = simWithTrappedBug(kind: kind)
            var sawChomp = false
            var caught = false
            for _ in 0..<(60 * 20) {
                sim.step(dt: 1.0 / 60.0)
                if let bug = sim.bugs.bugs.first(where: { $0.id == bugId }) {
                    XCTAssertEqual(bug.silk, 0, "\(kind) used silk")
                    if case .wrapped = bug.state { XCTFail("\(kind) was wrapped") }
                }
                if case .feeding = sim.spider.activity { XCTFail("\(kind) was carried or fed on") }
                if case .chomping = sim.spider.activity { sawChomp = true }
                if sim.stats.bugsCaught == 1 {
                    caught = true
                    break
                }
            }
            XCTAssertTrue(caught, "\(kind) was not caught")
            XCTAssertTrue(sawChomp, "\(kind) skipped the two-chomp pose")
            let cubes = sim.bugs.debris.filter { $0.kind == .cube && $0.bug == kind }
            XCTAssertTrue((8...12).contains(cubes.count), "\(kind) made \(cubes.count) cubes")
            XCTAssertFalse(sim.bugs.debris.contains { $0.kind == .husk })
            XCTAssertTrue(sim.web.cachedCocoons.isEmpty)
            sim.step(dt: 1.0 / 60.0)
            XCTAssertFalse(sim.bugs.bugs.contains { $0.id == bugId }, "\(kind) survived the finishing hit")
            for _ in 0..<60 { sim.step(dt: 1.0 / 60.0) }
            XCTAssertEqual(sim.stats.bugsCaught, 1, "\(kind) was counted more than once")
        }
    }

    func testPounceCrouchesLeapsKnocksBackThenFinishes() {
        var (sim, bugId, bugPosition) = simWithTrappedBug(kind: .gnat)
        let spiderPosition = sim.bounds.clamped(bugPosition + Vec2(x: -90, y: 0), inset: 42)
        sim.spider.position = spiderPosition
        sim.spider.ik.reset(bodyPosition: spiderPosition, heading: 0, species: .mossback, sizeScale: 1.0)
        var crouchFrames = 0
        var sawArc = false
        var sawKnockback = false
        for _ in 0..<(60 * 12) {
            sim.step(dt: 1.0 / 60.0)
            if case .pouncing(_, _, _, let progress, _, _, let hitCount) = sim.spider.activity {
                if hitCount == 0 && progress < 0 { crouchFrames += 1 }
                if hitCount == 1 && !sawKnockback {
                    sawKnockback = true
                    XCTAssertEqual(sim.stats.bugsCaught, 0)
                    XCTAssertEqual(sim.bugs.bugs.first(where: { $0.id == bugId })?.state, .flying)
                }
            }
            if sim.spider.hopOffset > 0 { sawArc = true }
            if sim.stats.bugsCaught == 1 { break }
        }
        XCTAssertGreaterThanOrEqual(crouchFrames, 18)
        XCTAssertLessThanOrEqual(crouchFrames, 24)
        XCTAssertTrue(sawArc)
        XCTAssertTrue(sawKnockback)
        XCTAssertEqual(sim.stats.bugsCaught, 1)
    }

    func testKnockbackStaysInBoundsEvenAtEdges() {
        let starts = [
            Vec2(x: 200, y: 200),
            Vec2(x: 12, y: 12),
            Vec2(x: 488, y: 12),
            Vec2(x: 488, y: 448),
            Vec2(x: 12, y: 448)
        ]
        for start in starts {
            var bugs = BugSystem(seed: 7)
            let bug = bugs.spawnBug(in: screen, corner: .topRight, webHub: screen.center, kind: .ladybug)
            bugs.beginDrag(id: bug.id, at: start)
            let spider = start + Vec2(x: start.x > screen.center.x ? -4 : 4, y: 0)
            bugs.knockBackBug(id: bug.id, from: spider, distance: 20, within: screen)
            let knocked = bugs.bugs.first(where: { $0.id == bug.id })!
            XCTAssertTrue(screen.contains(knocked.position), "escaped at \(start)")
            XCTAssertGreaterThan(knocked.position.distance(to: start), 0.01, "no knockback at \(start)")
            XCTAssertLessThanOrEqual(knocked.position.distance(to: start), 20.01)
            XCTAssertGreaterThan(knocked.position.distance(to: spider), start.distance(to: spider))
            XCTAssertEqual(knocked.state, .flying)
            XCTAssertGreaterThan(knocked.velocity.length, 0)
        }
    }

    func testWallClimbReachesEdgeDropsHomeAndStaysInBounds() {
        let configs: [(HomeCorner, TerritorySpan, Rect2)] = [
            (.topLeft, .corner, Rect2(x: 0, y: 0, width: 500, height: 420)),
            (.topRight, .corner, Rect2(x: 0, y: 0, width: 500, height: 420)),
            (.topRight, .fullTop, Rect2(x: 0, y: 0, width: 500, height: 420))
        ]
        for (corner, span, bounds) in configs {
            var sim = WorldSimulation(
                bounds: bounds,
                settings: SpiderSettings(species: .mossback, homeCorner: corner, territorySpan: span, ambientBugsEnabled: false),
                prebuildWebFraction: 1.0
            )
            let home = sim.spider.position
            sim.spider.startWallClimb(bounds: bounds, returnPoint: home)
            // The return point is kept clear of the screen edge.
            guard case .wallClimbing(_, _, let perch, _) = sim.spider.activity else { return XCTFail("no climb") }
            XCTAssertLessThan(perch.distance(to: home), 45.0)
            var sawEdge = false
            var sawTop = false
            var sawFall = false
            var sawLanding = false
            var returned = false
            var previousPosition = home
            var climbHeight = 0.0
            var topY = 0.0
            var lowestY = Double.infinity
            for _ in 0..<(60 * 35) {
                sim.step(dt: 1.0 / 60.0)
                XCTAssertLessThanOrEqual(sim.spider.position.distance(to: previousPosition), 30.0, "\(corner)/\(span) teleported")
                previousPosition = sim.spider.position
                XCTAssertTrue(bounds.contains(sim.spider.position), "\(corner)/\(span) left bounds")
                if case .wallClimbing(let edge, let top, _, let phase) = sim.spider.activity {
                    switch phase {
                    case .climbing:
                        sawEdge = true
                        XCTAssertEqual(sim.spider.heading, .pi * 0.5, accuracy: 0.001)
                    case .pausing:
                        sawTop = true
                        topY = top.y
                        climbHeight = max(climbHeight, top.y - edge.y)
                        lowestY = top.y
                        XCTAssertEqual(sim.spider.position.y, top.y, accuracy: 0.01)
                    case .falling:
                        sawFall = true
                        lowestY = min(lowestY, sim.spider.position.y)
                    case .landing:
                        sawLanding = true
                        lowestY = min(lowestY, sim.spider.position.y)
                        XCTAssertGreaterThanOrEqual(sim.bugs.debris.filter { $0.kind == .stonePuff }.count, 4)
                    case .walking, .returning:
                        break
                    }
                } else if sawLanding {
                    returned = true
                    break
                }
            }
            XCTAssertTrue(sawEdge, "\(corner)/\(span) never reached an edge")
            XCTAssertTrue(sawTop, "\(corner)/\(span) never reached the top")
            XCTAssertTrue(sawFall, "\(corner)/\(span) never dropped")
            XCTAssertGreaterThanOrEqual(climbHeight, 80.0, "\(corner)/\(span) climb was too short")
            XCTAssertGreaterThanOrEqual(topY - lowestY, 60.0, "\(corner)/\(span) drop was too short")
            XCTAssertTrue(sawLanding, "\(corner)/\(span) never landed")
            XCTAssertTrue(returned, "\(corner)/\(span) never returned to its web")
            XCTAssertEqual(sim.spider.position.distance(to: perch), 0, accuracy: 0.01)
        }
    }

    func testWallClimbAbortsOnGrabLureAndCaughtBug() {
        var grabbed = WorldSimulation(
            bounds: screen,
            settings: SpiderSettings(species: .mossback, homeCorner: .topRight, ambientBugsEnabled: false),
            prebuildWebFraction: 1.0
        )
        grabbed.spider.startWallClimb(bounds: screen)
        grabbed.beginSpiderDrag(at: grabbed.spider.position + Vec2(x: 20, y: 0))
        XCTAssertTrue(grabbed.spider.isDangling)
        XCTAssertNil(grabbed.spider.displayPose)

        var lured = WorldSimulation(
            bounds: screen,
            settings: SpiderSettings(species: .mossback, homeCorner: .topRight, ambientBugsEnabled: false),
            prebuildWebFraction: 1.0
        )
        lured.spider.startWallClimb(bounds: screen)
        lured.isLureActive = true
        lured.updateCursor(to: screen.center, dt: 1.0 / 36.0)
        lured.step(dt: 1.0 / 36.0)
        if case .wallClimbing = lured.spider.activity { XCTFail("Lure did not abort the climb") }

        var (hunting, _, _) = simWithTrappedBug(kind: .moth)
        hunting.spider.startWallClimb(bounds: screen)
        hunting.step(dt: 1.0 / 36.0)
        if case .wallClimbing = hunting.spider.activity { XCTFail("Caught bug did not abort the climb") }
    }

    func testEnderBlockyVanishesAndReappearsInsteadOfJumping() {
        var settings = SpiderSettings(
            species: .mossback,
            homeCorner: .topRight,
            ambientBugsEnabled: false
        )
        settings.activeRoster = [.custom(CustomSpiderPreset.enderBlockyID)]
        var sim = WorldSimulation(bounds: screen, settings: settings, prebuildWebFraction: 1.0)
        XCTAssertTrue(sim.spider.teleportsInsteadOfJumping)

        let start = Vec2(x: 340, y: 340)
        let target = Vec2(x: 180, y: 260)
        sim.spider.position = start
        sim.spider.launchLeap(to: target)

        var sawVanished = false
        var sawParticles = false
        var maxHop = 0.0
        for _ in 0..<60 {
            sim.step(dt: 1.0 / 60.0)
            maxHop = max(maxHop, sim.spider.hopOffset)
            if sim.spider.isVanished { sawVanished = true }
            if !sim.spider.enderParticles.isEmpty { sawParticles = true }
            if case .perched = sim.spider.activity, sawVanished { break }
        }

        XCTAssertTrue(sawVanished, "Ender Blocky should vanish mid-teleport")
        XCTAssertTrue(sawParticles, "Ender Blocky should emit purple ender particles")
        XCTAssertEqual(maxHop, 0.0, accuracy: 0.001, "Ender Blocky should teleport instead of arcing through the air")
        XCTAssertEqual(sim.spider.position.distance(to: target), 0, accuracy: 0.5)
        XCTAssertFalse(sim.spider.isVanished)
    }

    func testEnderBlockyAndOrbWeaverCatchCornerPreyWithoutStalling() {
        var enderSettings = SpiderSettings(
            species: .mossback,
            homeCorner: .topRight,
            sizeScale: 1.5,
            ambientBugsEnabled: false
        )
        enderSettings.activeRoster = [.custom(CustomSpiderPreset.enderBlockyID)]
        var enderSim = WorldSimulation(bounds: screen, settings: enderSettings, prebuildWebFraction: 1.0)
        let cornerBug = enderSim.spawnBug(kind: .moth)
        enderSim.bugs.beginDrag(id: cornerBug.id, at: Vec2(x: 396, y: 396))
        _ = enderSim.bugs.endDrag(id: cornerBug.id, web: &enderSim.web)
        for _ in 0..<240 {
            enderSim.step(dt: 1.0 / 60.0)
            if enderSim.stats.bugsCaught > 0 { break }
        }
        XCTAssertEqual(enderSim.stats.bugsCaught, 1, "Ender Blocky should catch corner prey instead of teleport-looping")

        var orbSim = WorldSimulation(
            bounds: screen,
            settings: SpiderSettings(species: .orbWeaver, homeCorner: .topRight, sizeScale: 1.4, ambientBugsEnabled: false),
            prebuildWebFraction: 1.0
        )
        let orbBug = orbSim.spawnBug(kind: .gnat)
        orbSim.bugs.beginDrag(id: orbBug.id, at: Vec2(x: 396, y: 396))
        _ = orbSim.bugs.endDrag(id: orbBug.id, web: &orbSim.web)
        for _ in 0..<600 {
            orbSim.step(dt: 1.0 / 60.0)
            if orbSim.stats.bugsCaught > 0 { break }
        }
        XCTAssertEqual(orbSim.stats.bugsCaught, 1, "Orb Weaver should catch prey trapped in the screen corner")
    }
}
