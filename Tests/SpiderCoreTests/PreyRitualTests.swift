import XCTest
@testable import SpiderCore

final class PreyRitualTests: XCTestCase {
    private let screen = Rect2(x: 0, y: 0, width: 360, height: 360)

    private func simWithTrappedBug(kind: BugKind, species: SpiderSpecies) -> (WorldSimulation, Int) {
        var sim = WorldSimulation(
            bounds: screen,
            settings: SpiderSettings(species: species, homeCorner: .topRight, ambientBugsEnabled: false),
            prebuildWebFraction: 1.0
        )
        let bug = sim.spawnBug(kind: kind)
        let position = sim.web.nodes[sim.web.strands.first(where: { $0.kind == .spiral && $0.isActive })!.a].position
        sim.spider.position = position
        sim.bugs.beginDrag(id: bug.id, at: position)
        _ = sim.bugs.endDrag(id: bug.id, web: &sim.web)
        sim.spider.activity = .hunting(bugId: bug.id, wrapProgress: 0)
        return (sim, bug.id)
    }

    func testPreyIsAtTheMouthWhenFeedingStartsAndLeavesAHusk() {
        for species in [SpiderSpecies.orbWeaver, .suitSpider] {
            for kind in BugKind.allCases {
                var (sim, bugId) = simWithTrappedBug(kind: kind, species: species)
                let reach = SpiderAgent.mouthReach(species: species, scale: 1.0) + 4
                var wasFeeding = false
                var sawFeeding = false
                var finished = false
                for _ in 0..<(36 * 45) {
                    sim.step(dt: 1.0 / 36.0)
                    var feeding = false
                    if case .feeding = sim.spider.activity { feeding = true }
                    if feeding && !wasFeeding {
                        sawFeeding = true
                        guard let bug = sim.bugs.bugs.first(where: { $0.id == bugId }) else {
                            XCTFail("\(species)/\(kind): bug was gone when feeding began")
                            break
                        }
                        XCTAssertLessThan(
                            sim.spider.position.distance(to: bug.position), reach,
                            "\(species)/\(kind): prey too far when feeding began"
                        )
                    }
                    wasFeeding = feeding
                    if sawFeeding && !feeding && !sim.bugs.bugs.contains(where: { $0.id == bugId }) {
                        XCTAssertTrue(sim.bugs.debris.contains { $0.kind == .husk }, "\(species)/\(kind): no husk when prey vanished")
                        finished = true
                        break
                    }
                }
                XCTAssertTrue(sawFeeding, "\(species)/\(kind): never began feeding")
                XCTAssertTrue(finished, "\(species)/\(kind): meal never finished")
            }
        }
    }

    func testBugNeverVanishesWhileHunting() {
        for kind in BugKind.allCases {
            var (sim, bugId) = simWithTrappedBug(kind: kind, species: .orbWeaver)
            for _ in 0..<(36 * 45) {
                if case .hunting = sim.spider.activity {
                    XCTAssertTrue(sim.bugs.bugs.contains { $0.id == bugId }, "\(kind): bug vanished while hunting")
                }
                sim.step(dt: 1.0 / 36.0)
                if !sim.bugs.bugs.contains(where: { $0.id == bugId }) { break }
            }
        }
    }

    func testJumpingSpiderRejectsFireflyAndDoesNotHuntItAgain() {
        var (sim, bugId) = simWithTrappedBug(kind: .firefly, species: .jumpingSpider)
        var rejected = false
        for _ in 0..<(36 * 20) {
            sim.step(dt: 1.0 / 36.0)
            XCTAssertEqual(sim.stats.bugsCaught, 0, "rejected firefly counted as caught")
            if let bug = sim.bugs.bugs.first(where: { $0.id == bugId }), bug.isRejected {
                rejected = true
                break
            }
        }
        XCTAssertTrue(rejected, "firefly was never rejected")
        for _ in 0..<(36 * 5) {
            sim.step(dt: 1.0 / 36.0)
            XCTAssertEqual(sim.stats.bugsCaught, 0)
            if case .hunting(let id, _) = sim.spider.activity {
                XCTAssertNotEqual(id, bugId, "spider hunted the rejected firefly again")
            }
        }
    }

    func testJumpingSpiderNeverUsesSilk() {
        for kind in BugKind.allCases {
            var (sim, bugId) = simWithTrappedBug(kind: kind, species: .jumpingSpider)
            var engaged = false
            for _ in 0..<(36 * 45) {
                sim.step(dt: 1.0 / 36.0)
                if let bug = sim.bugs.bugs.first(where: { $0.id == bugId }) {
                    XCTAssertEqual(bug.silk, 0, "\(kind): jumping spider used silk")
                    if bug.isRejected { engaged = true }
                }
                if case .feeding = sim.spider.activity { engaged = true }
                if !sim.bugs.bugs.contains(where: { $0.id == bugId }) { break }
            }
            XCTAssertTrue(engaged, "\(kind): prey was never handled")
        }
    }

    func testOrbWeaverCachesCocoonNearTheStoredBumblebee() {
        var sim = WorldSimulation(
            bounds: screen,
            settings: SpiderSettings(species: .orbWeaver, homeCorner: .topRight, ambientBugsEnabled: false),
            prebuildWebFraction: 1.0
        )
        let spiralNodes = Array(Set(sim.web.strands.filter { $0.kind == .spiral && $0.isActive }.flatMap { [$0.a, $0.b] }))
        let firstPos = sim.web.nodes[spiralNodes[0]].position
        let farNode = spiralNodes.max {
            sim.web.nodes[$0].position.distanceSquared(to: firstPos) < sim.web.nodes[$1].position.distanceSquared(to: firstPos)
        }!
        let farPos = sim.web.nodes[farNode].position

        let first = sim.spawnBug(kind: .bumblebee)
        sim.spider.position = firstPos
        sim.bugs.beginDrag(id: first.id, at: firstPos)
        _ = sim.bugs.endDrag(id: first.id, web: &sim.web)

        let second = sim.spawnBug(kind: .bumblebee)
        sim.bugs.beginDrag(id: second.id, at: farPos)
        _ = sim.bugs.endDrag(id: second.id, web: &sim.web)

        sim.spider.activity = .hunting(bugId: first.id, wrapProgress: 0)

        var cached = false
        var lastPosition: Vec2?
        for _ in 0..<(36 * 45) {
            if let bug = sim.bugs.bugs.first(where: { $0.id == first.id }) { lastPosition = bug.position }
            sim.step(dt: 1.0 / 36.0)
            if let cocoon = sim.web.cachedCocoons.first {
                cached = true
                let atCaching = sim.bugs.bugs.first(where: { $0.id == first.id })?.position ?? lastPosition
                XCTAssertNotNil(atCaching, "stored bug missing when cocoon was cached")
                if let position = atCaching {
                    XCTAssertLessThan(cocoon.position.distance(to: position), 8, "cocoon was not near the wrapped bug")
                }
                break
            }
        }
        XCTAssertTrue(cached, "no cocoon was cached")
    }

    func testRitualMomentsAdvanceInOrder() {
        let ritual = PreyRitual.ritual(for: .goldenBeetle, species: .orbWeaver)
        var phases: [String] = []
        for i in 0...1000 {
            let moment = ritual.moment(at: Double(i) / 1000.0)
            let name: String
            switch moment {
            case .opening: name = "opening"
            case .wrapping: name = "wrapping"
            case .gathering: name = "gathering"
            case .biting: name = "biting"
            }
            if phases.last != name { phases.append(name) }
        }
        XCTAssertEqual(phases, ["opening", "wrapping", "gathering", "biting"])
    }
}
