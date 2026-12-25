import XCTest
@testable import SpiderCore

final class MultiColonyTests: XCTestCase {

    // MARK: - Monitor Count & Span Gating

    func testSingleMonitorGatingRules() {
        XCTAssertTrue(ColonyRules.canAddSecondColony(primarySpan: .corner, monitorCount: 1))
        XCTAssertTrue(ColonyRules.canAddSecondColony(primarySpan: .halfTop, monitorCount: 1))
        XCTAssertFalse(ColonyRules.canAddSecondColony(primarySpan: .fullTop, monitorCount: 1))
        XCTAssertFalse(ColonyRules.canAddSecondColony(primarySpan: .allMonitors, monitorCount: 1))
    }

    func testMultiMonitorGatingRules() {
        XCTAssertTrue(ColonyRules.canAddSecondColony(primarySpan: .corner, monitorCount: 2))
        XCTAssertTrue(ColonyRules.canAddSecondColony(primarySpan: .halfTop, monitorCount: 2))
        XCTAssertTrue(ColonyRules.canAddSecondColony(primarySpan: .fullTop, monitorCount: 2))
        XCTAssertFalse(ColonyRules.canAddSecondColony(primarySpan: .allMonitors, monitorCount: 2))
        XCTAssertFalse(ColonyRules.canAddSecondColony(primarySpan: .allMonitors, monitorCount: 3))
    }

    func testZeroMonitorCountClampedSafelyToSingleMonitor() {
        XCTAssertTrue(ColonyRules.canAddSecondColony(primarySpan: .corner, monitorCount: 0))
        XCTAssertFalse(ColonyRules.canAddSecondColony(primarySpan: .fullTop, monitorCount: 0))
        XCTAssertFalse(ColonyRules.canAddSecondColony(primarySpan: .allMonitors, monitorCount: -1))
    }

    // MARK: - Allowed Spans & Conflict Detection

    func testSecondaryNeverAllowsAllMonitors() {
        for primarySpan in TerritorySpan.allCases {
            for monitorCount in [1, 2, 3] {
                for disp in 0..<monitorCount {
                    let allowed = ColonyRules.allowedSpansForSecondary(
                        primarySpan: primarySpan,
                        secondaryDisplayIndex: disp,
                        monitorCount: monitorCount
                    )
                    XCTAssertFalse(allowed.contains(.allMonitors))
                }
            }
        }
    }

    func testSecondaryOnDisplay0CannotTakeFullTop() {
        let allowed = ColonyRules.allowedSpansForSecondary(
            primarySpan: .corner,
            secondaryDisplayIndex: 0,
            monitorCount: 2
        )
        XCTAssertEqual(allowed, [.corner, .halfTop])
    }

    func testSecondaryOnDisplay1CanTakeFullTop() {
        let allowed = ColonyRules.allowedSpansForSecondary(
            primarySpan: .fullTop,
            secondaryDisplayIndex: 1,
            monitorCount: 2
        )
        XCTAssertEqual(allowed, [.corner, .halfTop, .fullTop])
    }

    func testTerritoryConflictMatrix() {
        // Same display, same corner -> conflict
        XCTAssertTrue(ColonyRules.territoriesConflict(
            primarySpan: .corner, primaryCorner: .topRight,
            secondarySpan: .corner, secondaryCorner: .topRight,
            secondaryDisplayIndex: 0, monitorCount: 1
        ))
        // Same display, different corners -> no conflict
        XCTAssertFalse(ColonyRules.territoriesConflict(
            primarySpan: .halfTop, primaryCorner: .topRight,
            secondarySpan: .halfTop, secondaryCorner: .topLeft,
            secondaryDisplayIndex: 0, monitorCount: 1
        ))
        // Different displays, even same corner and fullTop -> no conflict
        XCTAssertFalse(ColonyRules.territoriesConflict(
            primarySpan: .fullTop, primaryCorner: .topRight,
            secondarySpan: .fullTop, secondaryCorner: .topRight,
            secondaryDisplayIndex: 1, monitorCount: 2
        ))
        // All monitors always conflicts
        XCTAssertTrue(ColonyRules.territoriesConflict(
            primarySpan: .allMonitors, primaryCorner: .topRight,
            secondarySpan: .corner, secondaryCorner: .topLeft,
            secondaryDisplayIndex: 1, monitorCount: 2
        ))
    }

    // MARK: - Sanitization & Monitor Unplug Scenarios

    func testSanitizeCollapsesSecondaryWhenPrimarySwitchesToAllMonitors() {
        var settings = SpiderSettings(homeCorner: .topRight, territorySpan: .corner)
        settings.secondaryColony = ColonyRules.defaultSecondaryColony(for: settings, monitorCount: 2)
        XCTAssertNotNil(settings.secondaryColony)

        settings.territorySpan = .allMonitors
        ColonyRules.sanitize(&settings, monitorCount: 2)
        XCTAssertNil(settings.secondaryColony)
    }

    func testSanitizeCollapsesSecondaryWhenSecondMonitorUnpluggedDuringFullTop() {
        var settings = SpiderSettings(homeCorner: .topRight, territorySpan: .fullTop)
        settings.secondaryColony = ColonyRules.defaultSecondaryColony(for: settings, monitorCount: 2)
        XCTAssertEqual(settings.secondaryColony?.displayIndex, 1)

        // User unplugs external monitor -> now 1 monitor, primary is fullTop -> Colony 2 must collapse cleanly.
        ColonyRules.sanitize(&settings, monitorCount: 1)
        XCTAssertNil(settings.secondaryColony)
    }

    func testSanitizeMovesSecondaryToDisplay0AndNonConflictingCornerOnUnplug() {
        var settings = SpiderSettings(homeCorner: .topRight, territorySpan: .corner)
        settings.secondaryColony = SecondaryColonyConfig(
            activeRoster: [.builtIn(.tarantula)],
            homeCorner: .topRight, // same corner as primary, was on Display 1
            territorySpan: .fullTop,
            displayIndex: 1,
            silkTint: .dewdrop
        )

        // Unplug 2nd monitor -> Display 1 no longer exists!
        ColonyRules.sanitize(&settings, monitorCount: 1)
        XCTAssertNotNil(settings.secondaryColony)
        XCTAssertEqual(settings.secondaryColony?.displayIndex, 0)
        XCTAssertNotEqual(settings.secondaryColony?.homeCorner, .topRight)
        XCTAssertNotEqual(settings.secondaryColony?.territorySpan, .fullTop)
        XCTAssertNotEqual(settings.secondaryColony?.territorySpan, .allMonitors)
    }

    func testSanitizeMovesSecondaryToDisplay1WhenPrimarySwitchesToFullTopOn2Monitors() {
        var settings = SpiderSettings(homeCorner: .topRight, territorySpan: .corner)
        settings.secondaryColony = SecondaryColonyConfig(
            activeRoster: [.builtIn(.jumpingSpider)],
            homeCorner: .topLeft,
            territorySpan: .halfTop,
            displayIndex: 0
        )

        settings.territorySpan = .fullTop
        ColonyRules.sanitize(&settings, monitorCount: 2)
        XCTAssertNotNil(settings.secondaryColony)
        XCTAssertEqual(settings.secondaryColony?.displayIndex, 1)
    }

    func testSanitizePrunesDeletedCustomSpiderFromSecondaryRoster() {
        let ghostId = UUID()
        var settings = SpiderSettings(homeCorner: .topRight, territorySpan: .corner)
        settings.secondaryColony = SecondaryColonyConfig(
            activeRoster: [.custom(ghostId), .builtIn(.orbWeaver)],
            homeCorner: .topLeft,
            territorySpan: .corner,
            displayIndex: 0
        )

        ColonyRules.sanitize(&settings, monitorCount: 1)
        XCTAssertEqual(settings.secondaryColony?.activeRoster, [.builtIn(.orbWeaver)])
    }

    // MARK: - Persistence Round-Trip

    func testSettingsCodableRoundTripWithSecondaryColony() throws {
        var settings = SpiderSettings(
            activeRoster: [.builtIn(.orbWeaver), .builtIn(.radioactiveOrigin)],
            homeCorner: .topRight,
            territorySpan: .halfTop,
            silkTint: .gossamer
        )
        settings.secondaryColony = SecondaryColonyConfig(
            activeRoster: [.builtIn(.mossback)],
            homeCorner: .topLeft,
            territorySpan: .corner,
            displayIndex: 0,
            silkTint: .dewdrop
        )

        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(SpiderSettings.self, from: data)
        XCTAssertEqual(decoded, settings)
        XCTAssertEqual(decoded.secondaryColony?.silkTint, .dewdrop)
        XCTAssertEqual(decoded.secondaryColony?.homeCorner, .topLeft)
    }

    func testLegacySettingsWithoutSecondaryColonyDecodesNil() throws {
        let legacy = SpiderSettings(homeCorner: .topRight, territorySpan: .corner)
        let data = try JSONEncoder().encode(legacy)
        let decoded = try JSONDecoder().decode(SpiderSettings.self, from: data)
        XCTAssertNil(decoded.secondaryColony)
    }

    // MARK: - Dual Independent WorldSimulation Stress Test

    func testTwoIndependentColoniesRunConcurrentlyIncludingZeroSpiderMode() {
        var master = SpiderSettings(
            activeRoster: [.builtIn(.orbWeaver), .builtIn(.suitSpider)],
            homeCorner: .topRight,
            territorySpan: .halfTop,
            sizeScale: 1.0,
            ambientBugsEnabled: true
        )
        master.secondaryColony = SecondaryColonyConfig(
            activeRoster: [], // 0-spider web-only Colony 2!
            homeCorner: .topLeft,
            territorySpan: .corner,
            displayIndex: 0,
            silkTint: .cobweb
        )
        ColonyRules.sanitize(&master, monitorCount: 1)
        guard let secSettings = master.settingsForSecondaryColony() else {
            XCTFail("Expected secondary colony settings")
            return
        }

        var sim1 = WorldSimulation(
            bounds: Rect2(x: 0, y: 0, width: 680, height: 380),
            settings: master,
            prebuildWebFraction: 1.0
        )
        var sim2 = WorldSimulation(
            bounds: Rect2(x: 0, y: 0, width: 400, height: 400),
            settings: secSettings,
            prebuildWebFraction: 1.0
        )

        XCTAssertTrue(sim1.hasSpiders)
        XCTAssertFalse(sim2.hasSpiders)
        XCTAssertGreaterThan(sim1.web.builtStrandCount, 10)
        XCTAssertGreaterThan(sim2.web.builtStrandCount, 10)

        _ = sim1.spawnBug(kind: .moth)
        _ = sim2.spawnBug(kind: .firefly)

        for _ in 0..<240 {
            sim1.step(dt: 1.0 / 30.0)
            sim2.step(dt: 1.0 / 30.0)
        }

        // Neither simulation should produce NaNs or crash, and Colony 2 remains 0-spider.
        XCTAssertTrue(sim1.spider.position.x.isFinite && sim1.spider.position.y.isFinite)
        XCTAssertFalse(sim2.hasSpiders)
        XCTAssertGreaterThan(sim2.web.builtStrandCount, 10)
    }

    // MARK: - Unified Bioluminescent Web Profile Check

    func testAllSixSpeciesUseUnifiedBioluminescentWebProfile() {
        let bio = SpiderSpecies.radioactiveOrigin.profile
        for species in SpiderSpecies.allCases {
            let p = species.profile
            XCTAssertEqual(p.spokeCount, bio.spokeCount, "\(species) spokeCount mismatch")
            XCTAssertEqual(p.ringCount, bio.ringCount, "\(species) ringCount mismatch")
            XCTAssertEqual(p.webRadius, bio.webRadius, "\(species) webRadius mismatch")
            XCTAssertEqual(p.prefersHammock, false, "\(species) should not prefer hammock")
            XCTAssertEqual(p.hasStabilimentum, false, "\(species) should not have stabilimentum")
            XCTAssertEqual(p.catenarySag, bio.catenarySag, accuracy: 0.0001, "\(species) catenarySag mismatch")
        }
    }

    // MARK: - Adversarial QA Stress Tests

    private struct DeterministicRNG {
        private var state: UInt64
        init(seed: UInt64) { self.state = seed }
        mutating func next() -> UInt64 {
            // SplitMix64
            state &+= 0x9E3779B97F4A7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            return z ^ (z >> 31)
        }
        mutating func int(in range: ClosedRange<Int>) -> Int {
            let span = UInt64(range.upperBound - range.lowerBound + 1)
            return range.lowerBound + Int(next() % span)
        }
        mutating func pick<T>(_ array: [T]) -> T {
            array[Int(next() % UInt64(array.count))]
        }
    }

    private func assertAllActiveStrandsSupported(
        _ web: WebSystem,
        context: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let supported = web.supportedNodeFlags()
        for strand in web.strands where strand.isActive {
            XCTAssertTrue(
                supported[strand.a] && supported[strand.b],
                "Floating/disconnected active strand \(strand.id) (\(strand.kind)) in \(context)",
                file: file, line: line
            )
        }
    }

    private func assertSimulationHealthy(
        _ sim: WorldSimulation,
        label: String,
        tick: Int,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let margin = 12.0
        let paddedBounds = Rect2(
            x: sim.bounds.x - margin,
            y: sim.bounds.y - margin,
            width: sim.bounds.width + margin * 2,
            height: sim.bounds.height + margin * 2
        )

        if sim.hasSpiders {
            var agents: [(String, SpiderAgent)] = [("primary", sim.spider)]
            for (idx, comp) in sim.companions.enumerated() {
                agents.append(("companion[\(idx)]", comp.agent))
            }
            for (name, agent) in agents {
                XCTAssertTrue(
                    agent.position.x.isFinite && agent.position.y.isFinite,
                    "\(label) tick \(tick): \(name) position is NaN/Inf: \(agent.position)",
                    file: file, line: line
                )
                XCTAssertTrue(
                    agent.velocity.x.isFinite && agent.velocity.y.isFinite,
                    "\(label) tick \(tick): \(name) velocity is NaN/Inf: \(agent.velocity)",
                    file: file, line: line
                )
                XCTAssertTrue(
                    agent.heading.isFinite && agent.abdomenAngle.isFinite,
                    "\(label) tick \(tick): \(name) angles are NaN/Inf",
                    file: file, line: line
                )
                XCTAssertTrue(
                    paddedBounds.contains(agent.position),
                    "\(label) tick \(tick): \(name) out of bounds \(sim.bounds): pos=\(agent.position), activity=\(agent.activity)",
                    file: file, line: line
                )
                for (legIdx, leg) in agent.ik.legs.enumerated() {
                    XCTAssertTrue(
                        leg.worldHip.x.isFinite && leg.worldHip.y.isFinite &&
                        leg.worldKnee.x.isFinite && leg.worldKnee.y.isFinite &&
                        leg.worldAnkle.x.isFinite && leg.worldAnkle.y.isFinite &&
                        leg.worldFoot.x.isFinite && leg.worldFoot.y.isFinite,
                        "\(label) tick \(tick): \(name) leg \(legIdx) has NaN/Inf",
                        file: file, line: line
                    )
                }
            }
        }

        for node in sim.web.nodes {
            XCTAssertTrue(
                node.position.x.isFinite && node.position.y.isFinite,
                "\(label) tick \(tick): web node \(node.id) position is NaN/Inf",
                file: file, line: line
            )
        }
        for bug in sim.bugs.bugs {
            XCTAssertTrue(
                bug.position.x.isFinite && bug.position.y.isFinite &&
                bug.velocity.x.isFinite && bug.velocity.y.isFinite,
                "\(label) tick \(tick): bug \(bug.id) has NaN/Inf",
                file: file, line: line
            )
        }

        assertAllActiveStrandsSupported(sim.web, context: "\(label) tick \(tick)", file: file, line: line)
    }

    // Scenario 1: Randomized fuzzing of 500 state transitions
    func testRandomizedFuzzing500StateTransitionsHoldsAllInvariants() {
        var rng = DeterministicRNG(seed: 0x5F1D34_C01041)
        let savedCustomA = CustomSpiderPreset(name: "Fuzz Widow A", behaviorSpecies: .orbWeaver)
        let savedCustomB = CustomSpiderPreset(name: "Fuzz Neon B", behaviorSpecies: .radioactiveOrigin)
        let deletedCustom1 = UUID()
        let deletedCustom2 = UUID()

        var settings = SpiderSettings(
            customSpiders: [savedCustomA, savedCustomB],
            activeRoster: [.builtIn(.orbWeaver)],
            homeCorner: .topRight,
            territorySpan: .corner
        )
        var monitorCount = 2

        let candidateSlots: [SpiderSlot] = [
            .builtIn(.orbWeaver),
            .builtIn(.jumpingSpider),
            .builtIn(.tarantula),
            .builtIn(.radioactiveOrigin),
            .builtIn(.suitSpider),
            .builtIn(.mossback),
            .custom(savedCustomA.id),
            .custom(savedCustomB.id),
            .custom(CustomSpiderPreset.phantomWarpBotID),
            .custom(CustomSpiderPreset.abyssalMintBioID),
            .custom(deletedCustom1),
            .custom(deletedCustom2)
        ]

        var sawActiveSecondary = 0
        var sawCollapsedSecondary = 0

        for step in 0..<500 {
            let op = rng.int(in: 0...9)
            switch op {
            case 0:
                monitorCount = rng.pick([1, 2, 3])
            case 1:
                settings.territorySpan = rng.pick(TerritorySpan.allCases)
            case 2:
                settings.homeCorner = rng.pick(HomeCorner.allCases)
                settings.displayIndex = rng.int(in: -1...4)
            case 3:
                // Add secondary colony via default helper or raw adversarial config
                if rng.int(in: 0...1) == 0 {
                    settings.secondaryColony = ColonyRules.defaultSecondaryColony(for: settings, monitorCount: monitorCount)
                } else {
                    var raw = SecondaryColonyConfig(
                        activeRoster: [.builtIn(rng.pick(SpiderSpecies.allCases))],
                        homeCorner: rng.pick(HomeCorner.allCases),
                        territorySpan: rng.pick(TerritorySpan.allCases),
                        displayIndex: rng.int(in: -2...4),
                        silkTint: rng.pick(SilkTint.allCases)
                    )
                    // Bypass init guard by mutating properties directly
                    raw.territorySpan = rng.pick(TerritorySpan.allCases)
                    raw.displayIndex = rng.int(in: -2...4)
                    settings.secondaryColony = raw
                }
            case 4:
                settings.secondaryColony = nil
            case 5:
                if settings.secondaryColony != nil {
                    settings.secondaryColony?.displayIndex = rng.int(in: -1...4)
                }
            case 6:
                if settings.secondaryColony != nil {
                    settings.secondaryColony?.territorySpan = rng.pick(TerritorySpan.allCases)
                }
            case 7:
                if settings.secondaryColony != nil {
                    settings.secondaryColony?.homeCorner = rng.pick(HomeCorner.allCases)
                }
            case 8:
                if settings.secondaryColony != nil {
                    let count = rng.int(in: 0...4)
                    var roster: [SpiderSlot] = []
                    for _ in 0..<count {
                        roster.append(rng.pick(candidateSlots))
                    }
                    settings.secondaryColony?.activeRoster = roster
                }
            case 9:
                // Toggle presence of savedCustomB in user customSpiders to simulate live deletion/re-creation
                if settings.customSpiders.contains(where: { $0.id == savedCustomB.id }) {
                    settings.customSpiders.removeAll { $0.id == savedCustomB.id }
                } else {
                    settings.customSpiders.append(savedCustomB)
                }
            default:
                break
            }

            ColonyRules.sanitize(&settings, monitorCount: monitorCount)

            // Assert ALL invariants after every single transition
            if let sec = settings.secondaryColony {
                sawActiveSecondary += 1
                XCTAssertTrue(
                    ColonyRules.canAddSecondColony(primarySpan: settings.territorySpan, monitorCount: monitorCount),
                    "Step \(step): secondaryColony non-nil when canAddSecondColony is false (primary=\(settings.territorySpan), monitors=\(monitorCount))"
                )
                XCTAssertFalse(
                    ColonyRules.territoriesConflict(
                        primarySpan: settings.territorySpan,
                        primaryCorner: settings.homeCorner,
                        primaryDisplayIndex: settings.displayIndex,
                        secondarySpan: sec.territorySpan,
                        secondaryCorner: sec.homeCorner,
                        secondaryDisplayIndex: sec.displayIndex,
                        monitorCount: monitorCount
                    ),
                    "Step \(step): territoriesConflict true after sanitize (primary=\(settings.territorySpan)/\(settings.homeCorner), sec=\(sec.territorySpan)/\(sec.homeCorner)/d\(sec.displayIndex), monitors=\(monitorCount))"
                )
                XCTAssertTrue(
                    (0..<monitorCount).contains(sec.displayIndex),
                    "Step \(step): secondary.displayIndex \(sec.displayIndex) out of 0..<\(monitorCount)"
                )
                XCTAssertLessThanOrEqual(
                    sec.activeRoster.count, 3,
                    "Step \(step): secondary.activeRoster exceeded 3 items (\(sec.activeRoster.count))"
                )
                XCTAssertNotEqual(
                    sec.territorySpan, .allMonitors,
                    "Step \(step): secondary.territorySpan must never be .allMonitors"
                )
                let allowedSpans = ColonyRules.allowedSpansForSecondary(
                    primarySpan: settings.territorySpan,
                    primaryDisplayIndex: settings.displayIndex,
                    secondaryDisplayIndex: sec.displayIndex,
                    monitorCount: monitorCount
                )
                XCTAssertTrue(
                    allowedSpans.contains(sec.territorySpan),
                    "Step \(step): secondary.territorySpan \(sec.territorySpan) not in allowedSpans \(allowedSpans)"
                )
                let allowedCorners = ColonyRules.allowedCornersForSecondary(
                    primaryCorner: settings.homeCorner,
                    primaryDisplayIndex: settings.displayIndex,
                    secondaryDisplayIndex: sec.displayIndex,
                    monitorCount: monitorCount
                )
                XCTAssertTrue(
                    allowedCorners.contains(sec.homeCorner),
                    "Step \(step): secondary.homeCorner \(sec.homeCorner) not in allowedCorners \(allowedCorners)"
                )
                for slot in sec.activeRoster {
                    if case .custom(let id) = slot {
                        XCTAssertNotNil(
                            CustomSpiderPreset.resolve(id: id, in: settings.customSpiders),
                            "Step \(step): unresolved custom ID \(id) remained in secondary.activeRoster"
                        )
                    }
                }
                // Verify idempotency
                let snapshot = settings
                ColonyRules.sanitize(&settings, monitorCount: monitorCount)
                XCTAssertEqual(settings, snapshot, "Step \(step): sanitize must be idempotent")
            } else {
                sawCollapsedSecondary += 1
            }
        }

        XCTAssertGreaterThan(sawActiveSecondary, 50, "Fuzz test should exercise active secondary colony states")
        XCTAssertGreaterThan(sawCollapsedSecondary, 50, "Fuzz test should exercise nil secondary colony states")
    }

    // Scenario 2: Concurrent 60-second dual-colony simulation (3 + 3 spiders, all 6 species)
    func testConcurrent60SecondDualColonySimulationWithAllSixSpecies() {
        var master = SpiderSettings(
            activeRoster: [
                .custom(CustomSpiderPreset.phantomWarpBotID), // Phantom Warp
                .builtIn(.radioactiveOrigin),                 // Bioluminescent
                .builtIn(.suitSpider)                         // Origami
            ],
            homeCorner: .topRight,
            territorySpan: .halfTop,
            sizeScale: 1.0,
            curiosity: 0.8,
            silkTint: .gossamer,
            ambientBugsEnabled: true,
            ambientBugInterval: 10.0,
            interactiveDragEnabled: true
        )
        master.secondaryColony = SecondaryColonyConfig(
            activeRoster: [
                .builtIn(.tarantula),    // Tarantula
                .builtIn(.jumpingSpider), // Jumping
                .builtIn(.orbWeaver)      // Orb Weaver
            ],
            homeCorner: .topLeft,
            territorySpan: .halfTop,
            displayIndex: 0,
            silkTint: .dewdrop
        )
        ColonyRules.sanitize(&master, monitorCount: 1)
        guard let secSettings = master.settingsForSecondaryColony() else {
            XCTFail("Expected valid secondary settings")
            return
        }

        var sim1 = WorldSimulation(
            bounds: Rect2(x: 0, y: 0, width: 720, height: 380),
            settings: master,
            prebuildWebFraction: 1.0
        )
        var sim2 = WorldSimulation(
            bounds: Rect2(x: 0, y: 0, width: 720, height: 380),
            settings: secSettings,
            prebuildWebFraction: 1.0
        )

        XCTAssertEqual(sim1.companions.count, 2)
        XCTAssertEqual(sim2.companions.count, 2)
        XCTAssertTrue(sim1.spider.teleportsInsteadOfJumping, "Colony 1 primary should be Phantom Warp")

        let dt = 1.0 / 30.0
        let totalTicks = 1800 // 60 seconds at 30 Hz
        let fillSchedule: [(tick: Int, fraction: Double)] = [
            (300, 0.0),
            (600, 0.25),
            (900, 0.50),
            (1200, 1.0),
            (1500, 0.25)
        ]

        var prevStats1 = sim1.stats
        var prevStats2 = sim2.stats

        for tick in 0..<totalTicks {
            // Spawn bugs periodically in both colonies
            if tick % 90 == 15 {
                let kind1 = BugKind.allCases[(tick / 90) % BugKind.allCases.count]
                let kind2 = BugKind.allCases[((tick / 90) + 2) % BugKind.allCases.count]
                _ = sim1.spawnBug(kind: kind1)
                _ = sim2.spawnBug(kind: kind2)
            }

            // Switch web fills (0%, 25%, 50%, 100%)
            for entry in fillSchedule where entry.tick == tick {
                sim1.setWebFill(entry.fraction)
                sim2.setWebFill(entry.fraction)
                assertAllActiveStrandsSupported(sim1.web, context: "Colony1 after setWebFill(\(entry.fraction)) at tick \(tick)")
                assertAllActiveStrandsSupported(sim2.web, context: "Colony2 after setWebFill(\(entry.fraction)) at tick \(tick)")
            }

            // Drag spiders in Colony 1 (ticks 180..210 primary, 780..810 companion 0)
            if tick == 180 {
                sim1.beginInteractiveDrag(at: sim1.spider.position)
            } else if tick > 180 && tick < 210 {
                let t = Double(tick - 180) / 30.0
                sim1.updateInteractiveDrag(to: Vec2(x: 200 + t * 280, y: 120 + sin(t * .pi) * 140), dt: dt)
            } else if tick == 210 {
                sim1.endInteractiveDrag()
            }

            if tick == 780, let compPos = sim1.companions.first?.agent.position {
                sim1.beginInteractiveDrag(at: compPos)
            } else if tick > 780 && tick < 810 {
                let t = Double(tick - 780) / 30.0
                sim1.updateInteractiveDrag(to: Vec2(x: 500 - t * 260, y: 200), dt: dt)
            } else if tick == 810 {
                sim1.endInteractiveDrag()
            }

            // Drag spiders in Colony 2 (ticks 420..450 primary, 1020..1050 companion 1)
            if tick == 420 {
                sim2.beginInteractiveDrag(at: sim2.spider.position)
            } else if tick > 420 && tick < 450 {
                let t = Double(tick - 420) / 30.0
                sim2.updateInteractiveDrag(to: Vec2(x: 160 + t * 320, y: 150), dt: dt)
            } else if tick == 450 {
                sim2.endInteractiveDrag()
            }

            if tick == 1020, sim2.companions.count > 1 {
                sim2.beginInteractiveDrag(at: sim2.companions[1].agent.position)
            } else if tick > 1020 && tick < 1050 {
                let t = Double(tick - 1020) / 30.0
                sim2.updateInteractiveDrag(to: Vec2(x: 420 - t * 220, y: 100 + t * 140), dt: dt)
            } else if tick == 1050 {
                sim2.endInteractiveDrag()
            }

            // Sweep cursor periodically across both colonies
            if tick % 15 == 0 {
                let angle = Double(tick) * 0.05
                sim1.updateCursor(to: Vec2(x: 360 + cos(angle) * 240, y: 190 + sin(angle) * 120), dt: dt)
                sim2.updateCursor(to: Vec2(x: 360 + sin(angle) * 240, y: 190 + cos(angle) * 120), dt: dt)
            }

            sim1.step(dt: dt)
            sim2.step(dt: dt)

            // Assert monotonic stats progression
            XCTAssertGreaterThanOrEqual(sim1.stats.bugsCaught, prevStats1.bugsCaught)
            XCTAssertGreaterThanOrEqual(sim1.stats.strandsSpun, prevStats1.strandsSpun)
            XCTAssertGreaterThanOrEqual(sim1.stats.strandsRepaired, prevStats1.strandsRepaired)
            XCTAssertGreaterThanOrEqual(sim1.stats.molts, prevStats1.molts)

            XCTAssertGreaterThanOrEqual(sim2.stats.bugsCaught, prevStats2.bugsCaught)
            XCTAssertGreaterThanOrEqual(sim2.stats.strandsSpun, prevStats2.strandsSpun)
            XCTAssertGreaterThanOrEqual(sim2.stats.strandsRepaired, prevStats2.strandsRepaired)
            XCTAssertGreaterThanOrEqual(sim2.stats.molts, prevStats2.molts)

            prevStats1 = sim1.stats
            prevStats2 = sim2.stats

            // Check full health every 10 ticks (and immediately after drag/fill events)
            if tick % 10 == 0 || tick == totalTicks - 1 {
                assertSimulationHealthy(sim1, label: "Colony1", tick: tick)
                assertSimulationHealthy(sim2, label: "Colony2", tick: tick)
            }
        }

        XCTAssertEqual(sim1.elapsedTime, 60.0, accuracy: 0.25)
        XCTAssertEqual(sim2.elapsedTime, 60.0, accuracy: 0.25)
        XCTAssertGreaterThan(sim1.stats.strandsSpun + sim1.stats.bugsCaught, 0, "Colony 1 should show activity over 60s")
        XCTAssertGreaterThan(sim2.stats.strandsSpun + sim2.stats.bugsCaught, 0, "Colony 2 should show activity over 60s")
    }

    // Scenario 3: 0-spider Colony 1 + 0-spider Colony 2 web-only mode, plus 0 -> 3 -> 0 in Colony 2
    func testDualZeroSpiderWebOnlyModeAndColony2RosterTransitions() {
        var master = SpiderSettings(
            activeRoster: [],
            homeCorner: .topRight,
            territorySpan: .corner,
            silkTint: .natural,
            ambientBugsEnabled: true
        )
        master.secondaryColony = SecondaryColonyConfig(
            activeRoster: [],
            homeCorner: .topLeft,
            territorySpan: .corner,
            displayIndex: 0,
            silkTint: .cobweb
        )
        ColonyRules.sanitize(&master, monitorCount: 1)
        guard let sec0 = master.settingsForSecondaryColony() else {
            XCTFail("Expected secondary settings for 0-spider Colony 2")
            return
        }

        var sim1 = WorldSimulation(
            bounds: Rect2(x: 0, y: 0, width: 420, height: 420),
            settings: master,
            prebuildWebFraction: 1.0
        )
        var sim2 = WorldSimulation(
            bounds: Rect2(x: 0, y: 0, width: 420, height: 420),
            settings: sec0,
            prebuildWebFraction: 1.0
        )

        XCTAssertFalse(sim1.hasSpiders)
        XCTAssertFalse(sim2.hasSpiders)
        XCTAssertTrue(sim1.companions.isEmpty)
        XCTAssertTrue(sim2.companions.isEmpty)
        XCTAssertGreaterThan(sim1.web.builtStrandCount, 10)
        XCTAssertGreaterThan(sim2.web.builtStrandCount, 10)

        _ = sim1.spawnBug(kind: .moth)
        _ = sim2.spawnBug(kind: .firefly)

        // Phase A: Both colonies in 0-spider web-only mode
        for tick in 0..<120 {
            sim1.step(dt: 1.0 / 30.0)
            sim2.step(dt: 1.0 / 30.0)
            if tick % 20 == 0 {
                assertSimulationHealthy(sim1, label: "ZeroOnly-C1", tick: tick)
                assertSimulationHealthy(sim2, label: "ZeroOnly-C2", tick: tick)
            }
        }
        XCTAssertEqual(sim1.stats.bugsCaught, 0)
        XCTAssertEqual(sim2.stats.bugsCaught, 0)

        // Phase B: Transition Colony 2 from 0 -> 3 spiders (first spider matches fallback .jumpingSpider to test non-rebuild path!)
        master.secondaryColony?.activeRoster = [
            .builtIn(.jumpingSpider),
            .custom(CustomSpiderPreset.phantomWarpBotID),
            .builtIn(.radioactiveOrigin)
        ]
        ColonyRules.sanitize(&master, monitorCount: 1)
        guard let sec3 = master.settingsForSecondaryColony() else {
            XCTFail("Expected secondary settings for 3-spider Colony 2")
            return
        }
        sim2.applySettings(sec3)

        XCTAssertFalse(sim1.hasSpiders, "Colony 1 must remain 0-spider")
        XCTAssertTrue(sim2.hasSpiders, "Colony 2 must now have spiders")
        XCTAssertEqual(sim2.companions.count, 2, "Colony 2 should have 1 primary + 2 companions")
        XCTAssertTrue(sim2.companions[0].agent.teleportsInsteadOfJumping)

        _ = sim2.spawnBug(kind: .gnat)
        for tick in 0..<180 {
            sim1.step(dt: 1.0 / 30.0)
            sim2.step(dt: 1.0 / 30.0)
            if tick % 20 == 0 {
                assertSimulationHealthy(sim1, label: "Trans3-C1", tick: tick)
                assertSimulationHealthy(sim2, label: "Trans3-C2", tick: tick)
            }
        }

        // Phase C: Transition Colony 2 back from 3 -> 0 spiders
        master.secondaryColony?.activeRoster = []
        ColonyRules.sanitize(&master, monitorCount: 1)
        guard let secBackTo0 = master.settingsForSecondaryColony() else {
            XCTFail("Expected secondary settings for returning to 0-spider Colony 2")
            return
        }
        sim2.applySettings(secBackTo0)

        XCTAssertFalse(sim2.hasSpiders, "Colony 2 must be back in 0-spider mode")
        XCTAssertTrue(sim2.companions.isEmpty, "Colony 2 companions must be cleared")
        XCTAssertNil(sim2.primaryCustomId)
        XCTAssertNil(sim2.draggedCompanionIndex)
        XCTAssertGreaterThan(sim2.web.builtStrandCount, 10, "Web should remain intact after returning to 0-spider mode")

        for tick in 0..<120 {
            sim1.step(dt: 1.0 / 30.0)
            sim2.step(dt: 1.0 / 30.0)
            if tick % 20 == 0 {
                assertSimulationHealthy(sim1, label: "BackTo0-C1", tick: tick)
                assertSimulationHealthy(sim2, label: "BackTo0-C2", tick: tick)
            }
        }
    }

    // Scenario 4: settingsForSecondaryColony() fidelity
    func testSettingsForSecondaryColonyFidelityAndIsolation() {
        let customA = CustomSpiderPreset(name: "Shadow Weaver", behaviorSpecies: .orbWeaver)
        let customB = CustomSpiderPreset(name: "Solar Jumper", behaviorSpecies: .jumpingSpider)

        var master = SpiderSettings(
            customSpiders: [customA, customB],
            activeRoster: [.builtIn(.orbWeaver), .custom(customA.id)],
            homeCorner: .topRight,
            territorySpan: .halfTop,
            sizeScale: 1.35,
            webOpacity: 0.42,
            curiosity: 0.91,
            autoHideFullscreen: false,
            autoHideScreenShare: false,
            windowEdgeWebbing: false,
            hapticsEnabled: true,
            soundEnabled: true,
            silkTint: .gossamer,
            spiderCount: 2,
            ambientBugsEnabled: false,
            ambientBugInterval: 123.5,
            bugFrequency: 2.5,
            interactiveDragEnabled: false,
            trackpadGesturesEnabled: false,
            stayWhereDropped: true,
            isHidden: true,
            secondaryColony: nil
        )

        // When nil, settingsForSecondaryColony() must return nil
        XCTAssertNil(master.settingsForSecondaryColony())

        // Attach distinct secondary colony
        master.secondaryColony = SecondaryColonyConfig(
            activeRoster: [.custom(customB.id), .builtIn(.tarantula), .builtIn(.mossback)],
            homeCorner: .bottomLeft,
            territorySpan: .corner,
            displayIndex: 0,
            silkTint: .dewdrop
        )

        guard let sec = master.settingsForSecondaryColony() else {
            XCTFail("Expected non-nil secondary settings")
            return
        }

        // Global settings MUST propagate accurately
        XCTAssertEqual(sec.sizeScale, master.sizeScale, accuracy: 1e-9)
        XCTAssertEqual(sec.webOpacity, master.webOpacity, accuracy: 1e-9)
        XCTAssertEqual(sec.curiosity, master.curiosity, accuracy: 1e-9)
        XCTAssertEqual(sec.autoHideFullscreen, master.autoHideFullscreen)
        XCTAssertEqual(sec.autoHideScreenShare, master.autoHideScreenShare)
        XCTAssertEqual(sec.windowEdgeWebbing, master.windowEdgeWebbing)
        XCTAssertEqual(sec.hapticsEnabled, master.hapticsEnabled)
        XCTAssertEqual(sec.soundEnabled, master.soundEnabled)
        XCTAssertEqual(sec.ambientBugsEnabled, master.ambientBugsEnabled)
        XCTAssertEqual(sec.ambientBugInterval, master.ambientBugInterval, accuracy: 1e-9)
        XCTAssertEqual(sec.bugFrequency, master.bugFrequency, accuracy: 1e-9)
        XCTAssertEqual(sec.interactiveDragEnabled, master.interactiveDragEnabled)
        XCTAssertEqual(sec.trackpadGesturesEnabled, master.trackpadGesturesEnabled)
        XCTAssertEqual(sec.stayWhereDropped, master.stayWhereDropped)
        XCTAssertEqual(sec.isHidden, master.isHidden)
        XCTAssertEqual(sec.customSpiders, master.customSpiders)

        // Per-colony settings MUST match Colony 2 and remain isolated from Colony 1
        XCTAssertEqual(sec.activeRoster, [.custom(customB.id), .builtIn(.tarantula), .builtIn(.mossback)])
        XCTAssertEqual(sec.activeSpecies, [.jumpingSpider, .tarantula, .mossback])
        XCTAssertEqual(sec.species, .jumpingSpider)
        XCTAssertEqual(sec.spiderCount, 3)
        XCTAssertEqual(sec.homeCorner, .bottomLeft)
        XCTAssertEqual(sec.territorySpan, .corner)
        XCTAssertEqual(sec.silkTint, .dewdrop)
        XCTAssertNil(sec.secondaryColony, "Secondary snapshot must not recursively carry secondaryColony")

        // Mutating secondary snapshot must not affect primary
        XCTAssertEqual(master.activeRoster, [.builtIn(.orbWeaver), .custom(customA.id)])
        XCTAssertEqual(master.homeCorner, .topRight)
        XCTAssertEqual(master.territorySpan, .halfTop)
        XCTAssertEqual(master.silkTint, .gossamer)

        // Adversarial: forcibly set secondary territorySpan to .allMonitors -> must clamp to .corner
        master.secondaryColony?.territorySpan = .allMonitors
        XCTAssertEqual(master.settingsForSecondaryColony()?.territorySpan, .corner)
    }

    // Bonus adversarial test: corrupted JSON decoding for SecondaryColonyConfig
    func testCorruptedSecondaryColonyJSONSanitizesCleanly() throws {
        let json = """
        {
          "species": "orb_weaver",
          "homeCorner": "top_right",
          "territorySpan": "corner",
          "secondaryColony": {
            "activeRoster": [
              {"builtIn": {"_0": "orb_weaver"}},
              {"builtIn": {"_0": "jumping_spider"}},
              {"builtIn": {"_0": "ink_minimal"}},
              {"builtIn": {"_0": "mossback"}}
            ],
            "homeCorner": "top_right",
            "territorySpan": "all_monitors",
            "displayIndex": -5,
            "silkTint": "dewdrop"
          }
        }
        """
        let data = try XCTUnwrap(json.data(using: .utf8))
        var decoded = try JSONDecoder().decode(SpiderSettings.self, from: data)
        ColonyRules.sanitize(&decoded, monitorCount: 1)

        let sec = try XCTUnwrap(decoded.secondaryColony)
        XCTAssertEqual(sec.displayIndex, 0)
        XCTAssertNotEqual(sec.homeCorner, .topRight)
        XCTAssertNotEqual(sec.territorySpan, .allMonitors)
        XCTAssertNotEqual(sec.territorySpan, .fullTop)
        XCTAssertLessThanOrEqual(sec.activeRoster.count, 3)
    }

    // MARK: - Round 1 Audit Regression Tests

    func testZeroSpiderColonyDoesNotHitTestOrDragGhostSpider() {
        let settings = SpiderSettings(activeRoster: [], homeCorner: .topRight, territorySpan: .corner)
        var sim = WorldSimulation(
            bounds: Rect2(x: 0, y: 0, width: 400, height: 400),
            settings: settings,
            prebuildWebFraction: 1.0
        )
        XCTAssertFalse(sim.hasSpiders)
        XCTAssertFalse(sim.isCursorOverSpider(sim.web.hubPosition))
        XCTAssertFalse(sim.isCursorOverDraggable(sim.web.hubPosition))
        XCTAssertFalse(sim.beginInteractiveDrag(at: sim.web.hubPosition))
    }

    func testEnteringZeroSpiderModeOnColony2PreservesSpeciesWithoutRebuildingWeb() {
        var master = SpiderSettings(homeCorner: .topRight, territorySpan: .corner)
        master.secondaryColony = SecondaryColonyConfig(
            activeRoster: [.builtIn(.orbWeaver)],
            homeCorner: .topLeft,
            territorySpan: .corner,
            displayIndex: 0
        )
        ColonyRules.sanitize(&master, monitorCount: 1)
        let secBefore = master.settingsForSecondaryColony()!
        var sim = WorldSimulation(
            bounds: Rect2(x: 0, y: 0, width: 400, height: 400),
            settings: secBefore,
            prebuildWebFraction: 1.0
        )
        let builtBefore = sim.web.builtStrandCount

        // Remove the last spider from Colony 2 -> species must stay .orbWeaver, web must not wipe to 75%!
        master.secondaryColony?.activeRoster = []
        ColonyRules.sanitize(&master, monitorCount: 1)
        let secAfter = master.settingsForSecondaryColony()!
        XCTAssertEqual(secAfter.species, .orbWeaver)
        sim.applySettings(secAfter)
        XCTAssertFalse(sim.hasSpiders)
        XCTAssertEqual(sim.web.builtStrandCount, builtBefore)
    }

    func testFutureOrCorruptedSecondaryColonyJSONDoesNotWipePrimarySettings() throws {
        let json = """
        {
          "species": "suit_spider",
          "homeCorner": "bottom_left",
          "territorySpan": "half_top",
          "sizeScale": 1.25,
          "secondaryColony": {
            "activeRoster": [
              {"builtIn": {"_0": "future_alien_spider_v9"}},
              {"builtIn": {"_0": "ink_minimal"}}
            ],
            "homeCorner": "invalid_corner",
            "territorySpan": "invalid_span",
            "silkTint": "future_silk"
          }
        }
        """
        let data = try XCTUnwrap(json.data(using: .utf8))
        let decoded = try JSONDecoder().decode(SpiderSettings.self, from: data)
        XCTAssertEqual(decoded.species, .suitSpider)
        XCTAssertEqual(decoded.homeCorner, .bottomLeft)
        XCTAssertEqual(decoded.sizeScale, 1.25, accuracy: 0.001)
        XCTAssertEqual(decoded.secondaryColony?.activeRoster, [.builtIn(.tarantula)])
    }

    func testSanitizeFiltersDeletedCustomIDsBeforeCappingRosterToThree() {
        let ghost = UUID()
        var settings = SpiderSettings(homeCorner: .topRight, territorySpan: .corner)
        var sec = SecondaryColonyConfig(homeCorner: .topLeft, territorySpan: .corner, displayIndex: 0)
        sec.activeRoster = [.custom(ghost), .builtIn(.orbWeaver), .builtIn(.jumpingSpider), .builtIn(.tarantula)]
        settings.secondaryColony = sec
        ColonyRules.sanitize(&settings, monitorCount: 1)
        XCTAssertEqual(
            settings.secondaryColony?.activeRoster,
            [.builtIn(.orbWeaver), .builtIn(.jumpingSpider), .builtIn(.tarantula)]
        )
    }

    // MARK: - Web Regeneration Rules

    func testClickingFillButtonsTwiceRegeneratesFreshWebEachTime() {
        let settings = SpiderSettings(activeRoster: [.builtIn(.orbWeaver)], homeCorner: .topRight, territorySpan: .corner)
        var sim = WorldSimulation(
            bounds: Rect2(x: 0, y: 0, width: 400, height: 400),
            settings: settings,
            prebuildWebFraction: 1.0
        )

        sim.setWebFill(1.0)
        let firstPositions = sim.web.nodes.map(\.restPosition)
        XCTAssertEqual(sim.web.builtStrandCount, sim.web.strands.count)

        sim.setWebFill(1.0)
        let secondPositions = sim.web.nodes.map(\.restPosition)
        XCTAssertEqual(sim.web.builtStrandCount, sim.web.strands.count)
        XCTAssertNotEqual(firstPositions, secondPositions, "Clicking 100% a second time should generate a fresh web variation")

        sim.setWebFill(0.5)
        let thirdPositions = sim.web.nodes.map(\.restPosition)
        XCTAssertNotEqual(secondPositions, thirdPositions, "Clicking 50% should generate a fresh web variation at 50% fill")
        XCTAssertGreaterThan(sim.web.builtStrandCount, 0)
        XCTAssertLessThan(sim.web.builtStrandCount, sim.web.strands.count)
    }

    func testAddingSpiderToBlankColonyOrSwappingSpeciesNeverRegeneratesWeb() {
        var settings = SpiderSettings(activeRoster: [], homeCorner: .topRight, territorySpan: .corner)
        var sim = WorldSimulation(
            bounds: Rect2(x: 0, y: 0, width: 400, height: 400),
            settings: settings,
            prebuildWebFraction: 1.0
        )
        let originalNodes = sim.web.nodes.map(\.restPosition)
        let originalBuilt = sim.web.builtStrandCount

        // Add first spider to blank 0-spider colony -> web MUST remain untouched
        settings.activeRoster = [.builtIn(.radioactiveOrigin)]
        settings.species = .radioactiveOrigin
        sim.applySettings(settings)
        XCTAssertTrue(sim.hasSpiders)
        XCTAssertEqual(sim.web.nodes.map(\.restPosition), originalNodes)
        XCTAssertEqual(sim.web.builtStrandCount, originalBuilt)

        // Swap to another species & add companions -> web MUST still remain untouched
        settings.activeRoster = [.builtIn(.mossback), .builtIn(.suitSpider), .builtIn(.tarantula)]
        settings.species = .mossback
        sim.applySettings(settings)
        XCTAssertEqual(sim.web.nodes.map(\.restPosition), originalNodes)
        XCTAssertEqual(sim.web.builtStrandCount, originalBuilt)
    }
}
