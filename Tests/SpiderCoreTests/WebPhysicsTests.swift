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

    func testFullTopCanopyHasOrganicArchDropsAndStaysInsideBounds() {
        let bounds = Rect2(x: 0, y: 0, width: 1440, height: 320)
        var observedDrops: [Double] = []

        for _ in 0..<5 {
            var web = WebSystem()
            web.generateLayout(
                in: bounds,
                corner: .topRight,
                territorySpan: .fullTop,
                species: .orbWeaver,
                sizeScale: 1.0,
                prebuildFraction: 1.0
            )

            XCTAssertTrue(web.nodes.allSatisfy { bounds.contains($0.position) }, "Full-top canopy node escaped bounds")

            let archDrops = Dictionary(grouping: web.nodes.filter { $0.ringIndex > 0 }, by: { $0.spokeIndex })
                .values
                .compactMap { nodes in
                    nodes.map(\.position.y).min().map { bounds.maxY - $0 }
                }
            XCTAssertGreaterThan(archDrops.count, 1)
            observedDrops.append(contentsOf: archDrops)
        }

        let shallowest = observedDrops.min() ?? 0
        let deepest = observedDrops.max() ?? 0
        XCTAssertGreaterThan(deepest, shallowest * 1.10, "Arch drops should not all be within 10% of each other")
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
        // Compare the whole layout: the hub alone is often clamped to the same inset point on both builds.
        XCTAssertNotEqual(webA.nodes.map(\.position), webB.nodes.map(\.position), "Consecutive corner webs should vary organically")
    }

    func testCornerBuildQueueLaysSpokesAndOuterRingBeforeInnerSpiral() {
        var web = WebSystem()
        web.generateLayout(in: Rect2(x: 0, y: 0, width: 600, height: 600), corner: .topRight, species: .orbWeaver, sizeScale: 1.0, prebuildFraction: 0.0)
        let queued = web.buildQueue.map { web.strands[$0] }
        guard let firstSpiral = queued.firstIndex(where: { $0.kind == .spiral }) else {
            return XCTFail("Expected corner orb web spiral strands")
        }
        XCTAssertTrue(queued[..<firstSpiral].allSatisfy { $0.kind != .spiral })
        let ringIndices = queued.compactMap { strand -> Int? in
            guard strand.kind == .spiral else { return nil }
            return web.nodes[strand.a].ringIndex
        }
        XCTAssertEqual(ringIndices.max(), ringIndices.first)
        XCTAssertLessThanOrEqual(ringIndices.last ?? 0, ringIndices.first ?? 0)
    }

    func testClampedPointStaysInsideRectWhenInsetExceedsHalfSize() {
        let rect = Rect2(x: 10, y: 20, width: 40, height: 30)
        let point = rect.clamped(Vec2(x: 0, y: 0), inset: 100)

        XCTAssertTrue(rect.contains(point))
    }

    func testCollinearOverlappingSegmentsIntersect() {
        XCTAssertTrue(Math2D.segmentsIntersect(
            Vec2(x: 0, y: 0), Vec2(x: 10, y: 0),
            Vec2(x: 5, y: 0), Vec2(x: 15, y: 0)
        ))
    }

    func testDanglingThreadCapIsNotExceededByASecondThreadFromATear() {
        var web = WebSystem()
        var initialEdgeY: Double?
        // Layouts are random, so try a few fresh ones until one gives exactly one tether.
        for _ in 0..<10 where initialEdgeY == nil {
            for corner in HomeCorner.allCases where initialEdgeY == nil {
                for edgeY in stride(from: 0.0, through: screen.maxY, by: 10.0) {
                    web.generateLayout(
                        in: screen,
                        corner: corner,
                        territorySpan: .fullTop,
                        species: .orbWeaver,
                        sizeScale: 1.0,
                        prebuildFraction: 1.0
                    )
                    web.updateWindowEdgeTethers(windowTopEdge: (minX: screen.minX, maxX: screen.maxX, y: edgeY))
                    if web.windowTethers.count == 1 {
                        initialEdgeY = edgeY
                        break
                    }
                }
            }
        }
        guard initialEdgeY != nil else { return XCTFail("Expected one window tether") }
        web.updateWindowEdgeTethers(windowTopEdge: nil)
        XCTAssertEqual(web.danglingThreads.count, 1)

        var torn = 0
        for strand in web.strands where strand.kind == .spiral && strand.isActive {
            let a = web.nodes[strand.a].position
            let b = web.nodes[strand.b].position
            let mid = Vec2.lerp(a, b, t: 0.5)
            let perp = (b - a).normalized.perpendicular()
            _ = web.interactWithCursor(from: mid - perp * 20, to: mid + perp * 20, speed: 1500)
            torn += 1
            if torn == 9 { break }
        }
        XCTAssertLessThanOrEqual(web.danglingThreads.count, 20)

        guard let strand = web.strands.first(where: { $0.kind == .spiral && $0.isActive && !$0.isTorn }) else {
            return XCTFail("Expected another active spiral strand")
        }
        let a = web.nodes[strand.a].position
        let b = web.nodes[strand.b].position
        let mid = Vec2.lerp(a, b, t: 0.5)
        let perp = (b - a).normalized.perpendicular()
        _ = web.interactWithCursor(from: mid - perp * 20, to: mid + perp * 20, speed: 1500)
        XCTAssertLessThanOrEqual(web.danglingThreads.count, 20)
    }
}
