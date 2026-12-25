import XCTest
@testable import SpiderCore

/// Moves that people could not see at real size.
final class ReadableMovesTests: XCTestCase {
    private func world(_ slot: SpiderSlot) -> WorldSimulation {
        var sim = WorldSimulation(
            bounds: Rect2(x: 0, y: 0, width: 400, height: 400),
            settings: SpiderSettings(activeRoster: [slot], ambientBugsEnabled: false), prebuildWebFraction: 1
        )
        for _ in 0..<240 { sim.advance(dt: 1.0 / 60) }
        return sim
    }

    private func curated(_ name: String) throws -> SpiderSlot {
        .custom(try XCTUnwrap(CustomSpiderPreset.curatedPalettes.first { $0.name == name }).id)
    }

    func testTheRestingCraneStaysVisibleAndStillVanishesToHunt() throws {
        var sim = world(try curated("Gilded Crane"))
        var calmest = 1.0
        for _ in 0..<1200 { sim.advance(dt: 1.0 / 60); calmest = min(calmest, sim.spider.cloakAlpha) }
        XCTAssertTrue((0.30...0.45).contains(calmest), "\(calmest)")
        _ = sim.spawnBug(kind: .ladybug)
        var faintest = 1.0
        for _ in 0..<1500 { sim.advance(dt: 1.0 / 60); faintest = min(faintest, sim.spider.cloakAlpha) }
        XCTAssertLessThan(faintest, 0.18)
    }

    func testAWebShakeMovesTheSilkAndSettles() {
        var sim = world(.builtIn(.orbWeaver))
        let rest = sim.web.nodes.map(\.position)
        sim.triggerPlayfulReaction()
        var furthest = 0.0
        for _ in 0..<60 {
            sim.advance(dt: 1.0 / 60)
            furthest = max(furthest, zip(rest, sim.web.nodes).map { $0.distance(to: $1.position) }.max() ?? 0)
        }
        XCTAssertGreaterThan(furthest, 5, "too small to notice")
        XCTAssertLessThan(furthest, 24, "the web must not fly apart")
        // Only the silk from here on, since a walking spider tugs at it too.
        for _ in 0..<360 { sim.web.step(dt: 1.0 / 60) }
        XCTAssertLessThan(zip(rest, sim.web.nodes).map { $0.distance(to: $1.position) }.max() ?? 0, 2.5)
        XCTAssertEqual(sim.web.tornStrandCount, 0)
    }

    func testTheRobotCloaksDeeplyWhenItHunts() {
        var sim = world(.builtIn(.mossback))
        XCTAssertEqual(sim.spider.cloakAlpha, 1, accuracy: 0.01)
        _ = sim.spawnBug(kind: .ladybug)
        var hidden = 0
        for _ in 0..<1500 { sim.advance(dt: 1.0 / 60); if sim.spider.cloakAlpha < 0.15 { hidden += 1 } }
        XCTAssertGreaterThan(hidden, 24, "hidden for \(hidden) frames")
    }
}
