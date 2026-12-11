import XCTest
@testable import SpiderCore

final class WebPhysicsTests: XCTestCase {
    private let screen = Rect2(x: 0, y: 0, width: 1440, height: 900)

    func testLayoutGeneratesForAllCornersAndSpecies() {
        for corner in HomeCorner.allCases {
            for species in SpiderSpecies.allCases {
                var web = WebSystem()
                web.generateLayout(in: screen, corner: corner, species: species, sizeScale: 1.0, prebuildFraction: 1.0)
                XCTAssertGreaterThan(web.nodes.count, 10)
                XCTAssertGreaterThan(web.strands.count, 10)
                XCTAssertTrue(screen.contains(web.hubPosition), "Hub out of bounds for \(corner) \(species)")
                XCTAssertGreaterThan(web.builtStrandCount, 0)
            }
        }
    }

    func testGentleCursorPluckVibratesWithoutTearing() {
        var web = WebSystem()
        web.generateLayout(in: screen, corner: .topRight, species: .orbWeaver, sizeScale: 1.0, prebuildFraction: 1.0)

        guard let spiral = web.strands.first(where: { $0.kind == .spiral && $0.isActive }) else {
            return XCTFail("Expected at least one built spiral strand")
        }

        let a = web.nodes[spiral.a].position
        let b = web.nodes[spiral.b].position
        let mid = Vec2.lerp(a, b, t: 0.5)
        let perp = (b - a).normalized.perpendicular()

        let events = web.interactWithCursor(from: mid - perp * 12, to: mid + perp * 12, speed: 280)
        web.step(dt: 1.0 / 60.0)

        XCTAssertFalse(events.isEmpty, "Gentle pluck should produce a vibration event")
        XCTAssertEqual(web.tornStrandCount, 0, "Gentle pluck should not tear strands")
        XCTAssertGreaterThan(web.kineticEnergy, 0.01, "Plucked web should have kinetic energy")
    }

    func testFastCursorSwipeTearsSpiralStrand() {
        var web = WebSystem()
        web.generateLayout(in: screen, corner: .topRight, species: .orbWeaver, sizeScale: 1.0, prebuildFraction: 1.0)

        guard let spiral = web.strands.first(where: { $0.kind == .spiral && $0.isActive }) else {
            return XCTFail("Expected at least one built spiral strand")
        }

        let a = web.nodes[spiral.a].position
        let b = web.nodes[spiral.b].position
        let mid = Vec2.lerp(a, b, t: 0.5)
        let perp = (b - a).normalized.perpendicular()

        let events = web.interactWithCursor(from: mid - perp * 20, to: mid + perp * 20, speed: 1500)
        XCTAssertGreaterThan(web.tornStrandCount, 0, "Fast swipe across spiral should tear strand")
        XCTAssertTrue(events.contains(where: { $0.source == .tear }))
        XCTAssertFalse(web.danglingThreads.isEmpty, "Tearing should leave dangling silk ends")
    }

    func testFullTopTerritoryGeneratesUniformCanopyAndInstantFillWorks() {
        var web = WebSystem()
        web.generateLayout(
            in: Rect2(x: 0, y: 0, width: 1440, height: 320),
            corner: .topRight,
            territorySpan: .fullTop,
            species: .orbWeaver,
            sizeScale: 1.0,
            prebuildFraction: 0.25
        )
        XCTAssertTrue(web.isUniformCanopy)
        XCTAssertFalse(web.patrolWaypoints.isEmpty)
        let builtAt25 = web.builtStrandCount

        web.setBuiltFraction(1.0)
        XCTAssertGreaterThan(web.builtStrandCount, builtAt25)
        XCTAssertEqual(web.builtFraction, 1.0, accuracy: 0.01)

        web.setBuiltFraction(0.0)
        XCTAssertEqual(web.builtFraction, 0.0, accuracy: 0.01)
    }
}
