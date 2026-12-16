import XCTest
@testable import SpiderCore

final class ProEntitlementsTests: XCTestCase {
    func testFreeVsProSpeciesClassification() {
        XCTAssertFalse(ProEntitlements.isProSpecies(.orbWeaver))
        XCTAssertFalse(ProEntitlements.isProSpecies(.jumpingSpider))
        XCTAssertTrue(ProEntitlements.isProSpecies(.inkMinimal))
        XCTAssertTrue(ProEntitlements.isProSpecies(.radioactiveOrigin))
        XCTAssertTrue(ProEntitlements.isProSpecies(.suitSpider))
        XCTAssertTrue(ProEntitlements.isProSpecies(.mossback))
    }

    func testFreeVsProSlotClassification() {
        // Built-in Free & curated Free variants are unlocked
        XCTAssertFalse(ProEntitlements.isProSlot(.builtIn(.orbWeaver)))
        XCTAssertFalse(ProEntitlements.isProSlot(.builtIn(.jumpingSpider)))
        XCTAssertFalse(ProEntitlements.isProSlot(.custom(CustomSpiderPreset.crimsonGardenOrbID)))
        XCTAssertFalse(ProEntitlements.isProSlot(.custom(CustomSpiderPreset.silverFrostOrbID)))
        XCTAssertFalse(ProEntitlements.isProSlot(.custom(CustomSpiderPreset.regalPeachJumpID)))
        XCTAssertFalse(ProEntitlements.isProSlot(.custom(CustomSpiderPreset.zebraJumpID)))

        // Built-in Pro, curated Pro variants, and user-created custom spiders require Pro
        XCTAssertTrue(ProEntitlements.isProSlot(.builtIn(.inkMinimal)))
        XCTAssertTrue(ProEntitlements.isProSlot(.builtIn(.radioactiveOrigin)))
        XCTAssertTrue(ProEntitlements.isProSlot(.builtIn(.suitSpider)))
        XCTAssertTrue(ProEntitlements.isProSlot(.builtIn(.mossback)))
        XCTAssertTrue(ProEntitlements.isProSlot(.custom(CustomSpiderPreset.venomCyberBotID)))
        XCTAssertTrue(ProEntitlements.isProSlot(.custom(CustomSpiderPreset.phantomWarpBotID)))

        // Verify EVERY curated palette matches its species' Free vs. Pro classification
        for preset in CustomSpiderPreset.curatedPalettes {
            XCTAssertEqual(
                ProEntitlements.isProSlot(.custom(preset.id)),
                ProEntitlements.isProSpecies(preset.behaviorSpecies),
                "Curated preset \(preset.name) mismatch"
            )
        }

        // Unknown / dangling custom UUID fails closed to Pro
        XCTAssertTrue(ProEntitlements.isProSlot(.custom(UUID())))

        let userCustom = CustomSpiderPreset(name: "My Custom Widow", behaviorSpecies: .orbWeaver)
        XCTAssertTrue(ProEntitlements.isProSlot(.custom(userCustom.id), customSpiders: [userCustom]))
    }

    func testTerritoryAndSilkGating() {
        XCTAssertFalse(ProEntitlements.isProTerritory(.corner))
        XCTAssertFalse(ProEntitlements.isProTerritory(.halfTop))
        XCTAssertTrue(ProEntitlements.isProTerritory(.fullTop))
        XCTAssertTrue(ProEntitlements.isProTerritory(.allMonitors))

        XCTAssertFalse(ProEntitlements.isProSilk(.natural))
        XCTAssertTrue(ProEntitlements.isProSilk(.dewdrop))
        XCTAssertTrue(ProEntitlements.isProSilk(.cobweb))
        XCTAssertTrue(ProEntitlements.isProSilk(.gossamer))
    }

    func testEnforceFreeTierStripsProAndPreservesFreeFeatures() {
        let userCustom = CustomSpiderPreset(name: "My Studio Spider", behaviorSpecies: .orbWeaver)
        var settings = SpiderSettings(
            species: .mossback,
            customSpiders: [userCustom],
            activeRoster: [.builtIn(.mossback), .custom(userCustom.id), .custom(CustomSpiderPreset.regalPeachJumpID)],
            homeCorner: .topRight,
            territorySpan: .allMonitors,
            sizeScale: 1.2,
            webOpacity: 0.85,
            curiosity: 0.95,
            silkTint: .dewdrop,
            ambientBugsEnabled: true,
            ambientBugInterval: 12.0,
            interactiveDragEnabled: true,
            trackpadGesturesEnabled: true,
            stayWhereDropped: true,
            lowResMode: true,
            secondaryColony: SecondaryColonyConfig(activeRoster: [.builtIn(.jumpingSpider)], homeCorner: .topLeft)
        )

        ProEntitlements.enforceFreeTier(&settings)

        // Pro features stripped
        XCTAssertEqual(settings.activeRoster, [.custom(CustomSpiderPreset.regalPeachJumpID)])
        XCTAssertEqual(settings.species, .jumpingSpider)
        XCTAssertNil(settings.secondaryColony)
        XCTAssertEqual(settings.territorySpan, .halfTop)
        XCTAssertEqual(settings.silkTint, .natural)
        XCTAssertEqual(settings.curiosity, 0.65, accuracy: 0.001)
        XCTAssertFalse(settings.stayWhereDropped)

        // Free features preserved untouched
        XCTAssertTrue(settings.lowResMode)
        XCTAssertEqual(settings.ambientBugInterval, 12.0, accuracy: 0.001)
        XCTAssertTrue(settings.interactiveDragEnabled)
        XCTAssertTrue(settings.trackpadGesturesEnabled)
        XCTAssertEqual(settings.customSpiders.count, 1) // Studio creations are kept for previewing!
    }

    func testEnforceFreeTierPreservesZeroSpiderWebOnlyModeAndSanitizesProSpecies() {
        var settings = SpiderSettings(species: .mossback, activeRoster: [])
        ProEntitlements.enforceFreeTier(&settings)
        XCTAssertTrue(settings.activeRoster.isEmpty)
        XCTAssertEqual(settings.spiderCount, 0)
        XCTAssertEqual(settings.species, .orbWeaver)
    }

    func testEnforceFreeTierIdempotenceCornerPreservationAndSlotCap() {
        var settings = SpiderSettings(
            species: .orbWeaver,
            activeRoster: [
                .builtIn(.orbWeaver),
                .builtIn(.jumpingSpider),
                .custom(CustomSpiderPreset.crimsonGardenOrbID),
                .custom(UUID()) // dangling unknown UUID stripped
            ],
            homeCorner: .bottomLeft,
            territorySpan: .corner,
            silkTint: .natural
        )
        ProEntitlements.enforceFreeTier(&settings)
        XCTAssertEqual(settings.activeRoster.count, 3)
        XCTAssertEqual(settings.spiderCount, 3)
        XCTAssertEqual(settings.territorySpan, .corner)
        XCTAssertEqual(settings.activeSpecies, [.orbWeaver, .jumpingSpider, .orbWeaver])

        let afterFirst = settings
        ProEntitlements.enforceFreeTier(&settings)
        XCTAssertEqual(settings, afterFirst)
    }

    func testEnforceFreeTierFallsBackToBlackWidowWhenAllSlotsWerePro() {
        var settings = SpiderSettings(species: .mossback, activeRoster: [.builtIn(.mossback), .builtIn(.inkMinimal)])
        ProEntitlements.enforceFreeTier(&settings)
        XCTAssertEqual(settings.activeRoster, [.builtIn(.orbWeaver)])
        XCTAssertEqual(settings.species, .orbWeaver)
    }
}
