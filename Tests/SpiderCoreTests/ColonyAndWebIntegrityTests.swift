import XCTest
@testable import SpiderCore

final class ColonyAndWebIntegrityTests: XCTestCase {
    private struct StuckWalkingMonitor {
        private var windowPositions: [[Vec2]]
        private var consecutiveMovingTicks: [Int]
        private let windowTicks: Int

        init(spiderCount: Int, windowTicks: Int = 108) {
            self.windowPositions = Array(repeating: [], count: spiderCount)
            self.consecutiveMovingTicks = Array(repeating: 0, count: spiderCount)
            self.windowTicks = windowTicks
        }

        private func isGroundLocomoting(_ agent: SpiderAgent) -> Bool {
            guard agent.velocity.length >= 12.0 else { return false }
            switch agent.activity {
            case .roaming, .silkPatrol, .investigating, .stalking, .fleeing, .webZipping,
                 .weaving(_, _, .movingToStart), .weaving(_, _, .spinningToEnd):
                return true
            case .hunting(_, let wrapProgress):
                return wrapProgress == 0
            case .feeding(_, let carry, _):
                return carry > 0
            case .wallClimbing(_, _, _, .walking), .wallClimbing(_, _, _, .returning):
                return true
            default:
                return false
            }
        }

        mutating func record(_ sim: WorldSimulation, file: StaticString = #filePath, line: UInt = #line) {
            var agents: [SpiderAgent] = [sim.spider]
            agents.append(contentsOf: sim.companions.map { $0.agent })
            for (idx, agent) in agents.enumerated() where idx < windowPositions.count {
                if isGroundLocomoting(agent) {
                    consecutiveMovingTicks[idx] += 1
                    windowPositions[idx].append(agent.position)
                    if windowPositions[idx].count > windowTicks {
                        windowPositions[idx].removeFirst()
                    }
                    if consecutiveMovingTicks[idx] >= windowTicks {
                        var minX = Double.infinity, maxX = -Double.infinity
                        var minY = Double.infinity, maxY = -Double.infinity
                        for p in windowPositions[idx] {
                            if p.x < minX { minX = p.x }
                            if p.x > maxX { maxX = p.x }
                            if p.y < minY { minY = p.y }
                            if p.y > maxY { maxY = p.y }
                        }
                        let span = hypot(maxX - minX, maxY - minY)
                        XCTAssertGreaterThanOrEqual(
                            span, 14.0,
                            "Spider \(idx) stuck walking in \(agent.activity) at \(agent.position) (vel=\(agent.velocity.length), windowSpan=\(span))",
                            file: file, line: line
                        )
                    }
                } else {
                    consecutiveMovingTicks[idx] = 0
                    windowPositions[idx].removeAll(keepingCapacity: true)
                }
            }
        }
    }

    private func assertAllActiveStrandsSupported(_ web: WebSystem, context: String, file: StaticString = #filePath, line: UInt = #line) {
        let supported = web.supportedNodeFlags()
        for strand in web.strands where strand.isActive {
            XCTAssertTrue(
                supported[strand.a] && supported[strand.b],
                "Floating/unsupported active strand \(strand.id) (\(strand.kind)) in \(context)",
                file: file, line: line
            )
        }
    }

    func testHeadOnPassingAlongAllFourEdgesAndNotch() {
        let cases: [(name: String, bounds: Rect2, notch: Rect2?, startA: Vec2, startB: Vec2, checkHorizontal: Bool)] = [
            ("top edge", Rect2(x: 0, y: 0, width: 900, height: 320), nil, Vec2(x: 200, y: 306), Vec2(x: 700, y: 306), true),
            ("top edge with notch", Rect2(x: 0, y: 0, width: 900, height: 320), Rect2(x: 380, y: 288, width: 140, height: 32), Vec2(x: 200, y: 268), Vec2(x: 700, y: 268), true),
            ("bottom edge", Rect2(x: 0, y: 0, width: 900, height: 320), nil, Vec2(x: 200, y: 14), Vec2(x: 700, y: 14), true),
            ("left edge", Rect2(x: 0, y: 0, width: 400, height: 600), nil, Vec2(x: 14, y: 120), Vec2(x: 14, y: 480), false),
            ("right edge", Rect2(x: 0, y: 0, width: 400, height: 600), nil, Vec2(x: 386, y: 120), Vec2(x: 386, y: 480), false),
        ]

        for c in cases {
            var settings = SpiderSettings(species: .orbWeaver, homeCorner: .topRight, territorySpan: .fullTop, ambientBugsEnabled: false)
            settings.activeRoster = [.builtIn(.orbWeaver), .builtIn(.jumpingSpider)]
            var sim = WorldSimulation(bounds: c.bounds, settings: settings, prebuildWebFraction: 1.0, notchRect: c.notch)
            sim.spider.position = c.startA
            sim.companions[0].agent.position = c.startB
            sim.spider.activity = .roaming(target: c.startB)
            sim.companions[0].agent.activity = .roaming(target: c.startA)

            var monitor = StuckWalkingMonitor(spiderCount: 2)
            for _ in 0..<300 {
                sim.step(dt: 1.0 / 60.0)
                monitor.record(sim)
            }

            if c.checkHorizontal {
                XCTAssertGreaterThan(sim.spider.position.x, 480, "Spider A should pass Spider B along \(c.name)")
                XCTAssertLessThan(sim.companions[0].agent.position.x, 420, "Spider B should pass Spider A along \(c.name)")
            } else {
                XCTAssertGreaterThan(sim.spider.position.y, 320, "Spider A should pass Spider B along \(c.name)")
                XCTAssertLessThan(sim.companions[0].agent.position.y, 280, "Spider B should pass Spider A along \(c.name)")
            }
        }
    }

    func testWebStructuralIntegrityAcrossAllSpeciesCornersLayoutsAndFillFractions() {
        let fractions: [Double] = [0.0, 0.25, 0.50, 0.75, 1.0]
        let cornerBounds = Rect2(x: 0, y: 0, width: 400, height: 400)
        let canopyBounds = Rect2(x: 0, y: 0, width: 1200, height: 340)

        for species in SpiderSpecies.allCases {
            for corner in HomeCorner.allCases {
                for span in [TerritorySpan.corner, TerritorySpan.fullTop] {
                    let bounds = span == .corner ? cornerBounds : canopyBounds
                    let notch = (span == .fullTop && corner.isTop) ? Rect2(x: 500, y: 308, width: 200, height: 32) : nil
                    var web = WebSystem()
                    web.generateLayout(in: bounds, corner: corner, territorySpan: span, species: species, sizeScale: 1.0, prebuildFraction: 1.0, notchRect: notch)

                    // Bottom-corner canopy must not collapse onto a single horizontal line.
                    if span == .fullTop {
                        let minY = web.nodes.map(\.position.y).min() ?? 0
                        let maxY = web.nodes.map(\.position.y).max() ?? 0
                        XCTAssertGreaterThan(maxY - minY, 40.0, "Canopy web collapsed vertically for \(species) / \(corner)")
                    }

                    for frac in fractions {
                        web.setBuiltFraction(frac)
                        assertAllActiveStrandsSupported(web, context: "\(species) \(corner) \(span) frac=\(frac)")
                    }
                    XCTAssertEqual(web.builtFraction, 1.0, accuracy: 0.001, "setBuiltFraction(1.0) must reach 100% for \(species) \(corner) \(span)")
                    XCTAssertNil(web.nextStrandToBuild(), "No unbuilt strands should remain at 100% for \(species) \(corner) \(span)")
                }
            }
        }

        // Also test floating dropped webs at all fill fractions.
        for species in SpiderSpecies.allCases {
            var web = WebSystem()
            web.generateFloatingWeb(in: cornerBounds, center: Vec2(x: 200, y: 200), species: species, sizeScale: 1.0, prebuildFraction: 1.0)
            for frac in fractions {
                web.setBuiltFraction(frac)
                assertAllActiveStrandsSupported(web, context: "floating \(species) frac=\(frac)")
            }
        }
    }

    func testThreeSpidersWeaveCornerAndCanopyWebsLogicallyWithZeroFloatingStrands() {
        let rosters: [[SpiderSlot]] = [
            [.builtIn(.orbWeaver), .builtIn(.orbWeaver), .builtIn(.orbWeaver)],
            [.builtIn(.orbWeaver), .builtIn(.jumpingSpider), .builtIn(.suitSpider)],
            [.builtIn(.radioactiveOrigin), .builtIn(.inkMinimal), .builtIn(.mossback)],
        ]

        for (rIdx, roster) in rosters.enumerated() {
            for span in [TerritorySpan.corner, TerritorySpan.fullTop] {
                let bounds = span == .corner ? Rect2(x: 0, y: 0, width: 400, height: 400) : Rect2(x: 0, y: 0, width: 900, height: 320)
                var settings = SpiderSettings(species: .orbWeaver, homeCorner: .topRight, territorySpan: span, ambientBugsEnabled: false)
                settings.activeRoster = roster
                var sim = WorldSimulation(bounds: bounds, settings: settings, prebuildWebFraction: 0.0)
                var monitor = StuckWalkingMonitor(spiderCount: 3)

                for tick in 0..<900 {
                    sim.step(dt: 1.0 / 60.0)
                    monitor.record(sim)
                    if tick % 15 == 0 {
                        assertAllActiveStrandsSupported(sim.web, context: "roster=\(rIdx) span=\(span) tick=\(tick)")
                    }
                    if sim.web.nextStrandToBuild() == nil { break }
                }

                XCTAssertGreaterThan(sim.stats.strandsSpun, 8, "3-spider colony should actively spin strands (roster=\(rIdx), span=\(span))")
                assertAllActiveStrandsSupported(sim.web, context: "final roster=\(rIdx) span=\(span)")
            }
        }
    }

    func testThreeSpidersStalkingCornerCursorAndFleeingDoNotStuckWalk() {
        var settings = SpiderSettings(species: .jumpingSpider, homeCorner: .topRight, territorySpan: .corner, sizeScale: 1.2, ambientBugsEnabled: false)
        settings.activeRoster = [.builtIn(.jumpingSpider), .builtIn(.suitSpider), .builtIn(.orbWeaver)]
        var sim = WorldSimulation(bounds: Rect2(x: 0, y: 0, width: 420, height: 420), settings: settings, prebuildWebFraction: 1.0)
        var monitor = StuckWalkingMonitor(spiderCount: 3)

        // Phase 1: Lure all 3 spiders right into the top-right corner for 6s.
        sim.isLureActive = true
        for _ in 0..<360 {
            sim.updateCursor(to: Vec2(x: 410, y: 410), dt: 1.0 / 60.0)
            sim.step(dt: 1.0 / 60.0)
            monitor.record(sim)
        }

        // Phase 2: Fast cursor swipe to startle all 3 into fleeing toward home corner.
        sim.isLureActive = false
        sim.updateCursor(to: Vec2(x: 150, y: 150), dt: 1.0 / 60.0)
        sim.updateCursor(to: Vec2(x: 380, y: 380), dt: 1.0 / 60.0)
        for _ in 0..<240 {
            sim.step(dt: 1.0 / 60.0)
            monitor.record(sim)
        }
    }

    func testSixtySecondMultiSpiderStressSimulationHasZeroStuckWalkingOrFloatingStrands() {
        var settings = SpiderSettings(species: .orbWeaver, homeCorner: .topRight, territorySpan: .fullTop, ambientBugsEnabled: true, ambientBugInterval: 8.0)
        settings.activeRoster = [.builtIn(.suitSpider), .builtIn(.radioactiveOrigin), .custom(CustomSpiderPreset.enderBlockyID)]
        let bounds = Rect2(x: 0, y: 0, width: 1100, height: 340)
        let notch = Rect2(x: 460, y: 308, width: 180, height: 32)
        var sim = WorldSimulation(bounds: bounds, settings: settings, prebuildWebFraction: 0.75, notchRect: notch)
        var monitor = StuckWalkingMonitor(spiderCount: 3, windowTicks: 65)

        for tick in 0..<2160 { // 60 seconds at 36 Hz
            let t = Double(tick) / 36.0
            let cx = 550.0 + 420.0 * sin(t * 0.45)
            let cy = 180.0 + 110.0 * cos(t * 0.7)
            sim.isLureActive = (t > 20.0 && t < 28.0)
            sim.updateCursor(to: Vec2(x: cx, y: cy), dt: 1.0 / 36.0)
            sim.step(dt: 1.0 / 36.0)
            monitor.record(sim)
            if tick % 72 == 0 {
                assertAllActiveStrandsSupported(sim.web, context: "60s stress t=\(t)")
                XCTAssertFalse(sim.spider.position.x.isNaN || sim.spider.position.y.isNaN)
                for c in sim.companions {
                    XCTAssertFalse(c.agent.position.x.isNaN || c.agent.position.y.isNaN)
                }
            }
        }
    }

    func testSameSpeciesHeadOnAlongTopEdgePassesWithoutLockstepCollision() {
        for scale in [1.0, 1.5] {
            var settings = SpiderSettings(species: .inkMinimal, homeCorner: .topRight, territorySpan: .fullTop, sizeScale: scale, ambientBugsEnabled: false)
            settings.activeRoster = [.builtIn(.inkMinimal), .builtIn(.inkMinimal)]
            let bounds = Rect2(x: 0, y: 0, width: 900, height: 320)
            let margin = 14.0 * scale
            var sim = WorldSimulation(bounds: bounds, settings: settings, prebuildWebFraction: 1.0)
            let y = bounds.maxY - margin
            sim.spider.position = Vec2(x: 200, y: y)
            sim.companions[0].agent.position = Vec2(x: 700, y: y)
            sim.spider.activity = .roaming(target: Vec2(x: 700, y: y))
            sim.companions[0].agent.activity = .roaming(target: Vec2(x: 200, y: y))

            var monitor = StuckWalkingMonitor(spiderCount: 2)
            for _ in 0..<360 {
                sim.step(dt: 1.0 / 60.0)
                monitor.record(sim)
            }
            XCTAssertGreaterThan(sim.spider.position.x, 480, "Spider A should pass Spider B along top edge at scale \(scale)")
            XCTAssertLessThan(sim.companions[0].agent.position.x, 420, "Spider B should pass Spider A along top edge at scale \(scale)")
        }
    }

    func testHomingToOccupiedPerchAtMaxScaleWithReduceMotionDoesNotLivelock() {
        var settings = SpiderSettings(species: .orbWeaver, homeCorner: .topRight, territorySpan: .corner, sizeScale: 1.5, ambientBugsEnabled: false)
        settings.activeRoster = [.builtIn(.orbWeaver), .builtIn(.orbWeaver)]
        var sim = WorldSimulation(bounds: Rect2(x: 0, y: 0, width: 420, height: 420), settings: settings, prebuildWebFraction: 1.0)
        sim.reduceMotion = true
        let perch = sim.web.hubPosition
        sim.companions[0].agent.position = perch
        sim.companions[0].agent.activity = .perched
        sim.spider.position = Vec2(x: 50, y: 50)
        sim.spider.headHome()

        var monitor = StuckWalkingMonitor(spiderCount: 2)
        for _ in 0..<720 {
            sim.step(dt: 1.0 / 60.0)
            monitor.record(sim)
        }
        XCTAssertFalse(sim.spider.isHeadingHome, "Spider homing to an occupied perch at 1.5x + reduceMotion should settle instead of livelocking")
    }

    func testInterruptingWeaveWithDropDoesNotCrashOnNewSmallerWeb() {
        let canopyBounds = Rect2(x: 0, y: 0, width: 1200, height: 340)
        var sim = WorldSimulation(
            bounds: canopyBounds,
            settings: SpiderSettings(species: .orbWeaver, homeCorner: .topRight, territorySpan: .fullTop, ambientBugsEnabled: false),
            prebuildWebFraction: 0.0
        )
        // Let spider start weaving on the large canopy web.
        for _ in 0..<90 {
            sim.step(dt: 1.0 / 60.0)
        }
        // Interrupt via Stay Where Dropped on a much smaller floating web and step weaving again.
        sim.settleWebAtDropPoint(Vec2(x: 200, y: 200), newBounds: Rect2(x: 0, y: 0, width: 400, height: 400))
        XCTAssertNotNil(sim.floatingWebCenter)
        sim.setWebFill(0.0)
        XCTAssertNotNil(sim.floatingWebCenter, "Changing web fill % after Stay Where Dropped must keep the circular floating web")
        for _ in 0..<180 {
            sim.step(dt: 1.0 / 60.0)
        }
        XCTAssertGreaterThan(sim.web.builtStrandCount, 0)
    }

    func testThreeJumpingSpidersNeverLockIntoAntMillDeathCircle() {
        let bounds = Rect2(x: 0, y: 0, width: 420, height: 420)
        var settings = SpiderSettings(
            species: .jumpingSpider,
            homeCorner: .topRight,
            territorySpan: .corner,
            ambientBugsEnabled: false
        )
        settings.activeRoster = [.builtIn(.jumpingSpider), .builtIn(.jumpingSpider), .builtIn(.jumpingSpider)]
        var sim = WorldSimulation(bounds: bounds, settings: settings, prebuildWebFraction: 1.0)

        // Force all 3 jumping spiders into a tight triangle near the hub to provoke circling.
        let hub = sim.web.hubPosition
        sim.spider.position = bounds.clamped(hub + Vec2(x: -24, y: -12), inset: 20)
        sim.companions[0].agent.position = bounds.clamped(hub + Vec2(x: 24, y: -12), inset: 20)
        sim.companions[1].agent.position = bounds.clamped(hub + Vec2(x: 0, y: 24), inset: 20)

        var pathLen = [0.0, 0.0, 0.0]
        var winStart = [sim.spider.position, sim.companions[0].agent.position, sim.companions[1].agent.position]
        var prevPos = winStart
        var consecutiveOrbitWindows = [0, 0, 0]

        for frame in 1...(60 * 45) {
            sim.step(dt: 1.0 / 60.0)
            let cur = [sim.spider.position, sim.companions[0].agent.position, sim.companions[1].agent.position]
            for i in 0..<3 {
                pathLen[i] += cur[i].distance(to: prevPos[i])
                prevPos[i] = cur[i]
            }
            if frame % 120 == 0 {
                for i in 0..<3 {
                    let net = cur[i].distance(to: winStart[i])
                    if pathLen[i] > 95.0 && net < 38.0 {
                        consecutiveOrbitWindows[i] += 1
                    } else {
                        consecutiveOrbitWindows[i] = 0
                    }
                    XCTAssertLessThan(
                        consecutiveOrbitWindows[i], 2,
                        "Jumping spider \(i) locked into a sustained ant-mill orbit (path=\(pathLen[i]), net=\(net))"
                    )
                    pathLen[i] = 0
                    winStart[i] = cur[i]
                }
            }
        }
    }
}
