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

    func testMacBookNotchCanopyCradlesUnderNotchWithZeroNodesBehindHardware() {
        let bounds = Rect2(x: 0, y: 0, width: 1440, height: 320)
        let notch = Rect2(x: 610, y: 286, width: 220, height: 34)
        var web = WebSystem()
        web.generateLayout(
            in: bounds,
            corner: .topRight,
            territorySpan: .fullTop,
            species: .orbWeaver,
            sizeScale: 1.0,
            prebuildFraction: 1.0,
            notchRect: notch
        )

        // No web node should sit inside the black camera housing interior
        for node in web.nodes {
            let insideNotchInterior = node.position.x > notch.minX + 2.0 &&
                node.position.x < notch.maxX - 2.0 &&
                node.position.y > notch.minY + 1.0
            XCTAssertFalse(insideNotchInterior, "Web node \(node.id) was placed behind MacBook notch at \(node.position)")
        }

        // Pinned anchors should sit directly on the notch's bottom corners
        let hasLeftNotchCorner = web.nodes.contains { $0.isPinned && abs($0.position.x - notch.minX) < 1.0 && abs($0.position.y - notch.minY) < 1.0 }
        let hasRightNotchCorner = web.nodes.contains { $0.isPinned && abs($0.position.x - notch.maxX) < 1.0 && abs($0.position.y - notch.minY) < 1.0 }
        XCTAssertTrue(hasLeftNotchCorner, "Canopy should anchor to MacBook notch bottom-left corner")
        XCTAssertTrue(hasRightNotchCorner, "Canopy should anchor to MacBook notch bottom-right corner")
        XCTAssertTrue(web.strands.contains { $0.kind == .bridge }, "Canopy should include inter-arch bridge strands for complexity")
    }

    func testConsecutiveWebBuildsHaveOrganicVariationAndBridgeStrands() {
        var webA = WebSystem()
        var webB = WebSystem()
        webA.generateLayout(in: Rect2(x: 0, y: 0, width: 400, height: 400), corner: .topRight, territorySpan: .corner, species: .orbWeaver, sizeScale: 1.0, prebuildFraction: 1.0)
        webB.generateLayout(in: Rect2(x: 0, y: 0, width: 400, height: 400), corner: .topRight, territorySpan: .corner, species: .orbWeaver, sizeScale: 1.0, prebuildFraction: 1.0)

        XCTAssertTrue(webA.strands.contains { $0.kind == .bridge }, "Corner web should include secondary guy-wire / diagonal bridge strands")
        XCTAssertNotEqual(webA.hubPosition, webB.hubPosition, "Consecutive corner webs should vary organically")
    }
}
