import XCTest
@testable import SpiderCore
@testable import SpiderMacApp

final class SavedSettingsTests: XCTestCase {
    private let multiColonyConfig = SpiderSettings(
        activeRoster: [.builtIn(.mossback), .builtIn(.orbWeaver)],
        territorySpan: .fullTop,
        curiosity: 0.9,
        silkTint: .dewdrop,
        stayWhereDropped: true,
        secondaryColony: SecondaryColonyConfig(
            activeRoster: [.builtIn(.tarantula)], homeCorner: .bottomRight, territorySpan: .fullTop, displayIndex: 1, silkTint: .cobweb
        )
    )

    func testUndockAndRedockRestoresSecondColony() {
        let docked = multiColonyConfig.effective(monitorCount: 2)
        let undocked = multiColonyConfig.effective(monitorCount: 1)
        XCTAssertNil(undocked.secondaryColony)

        var edited = undocked
        edited.sizeScale = 1.2
        let saved = multiColonyConfig.applyingEdits(from: undocked, to: edited)
        XCTAssertEqual(saved.effective(monitorCount: 2).secondaryColony, docked.secondaryColony)
        XCTAssertEqual(saved.sizeScale, 1.2)
    }

    func testEditingMovedSecondColonyKeepsItsHomeDisplay() {
        var config = multiColonyConfig
        config.territorySpan = .corner
        let undocked = config.effective(monitorCount: 1)
        XCTAssertEqual(undocked.secondaryColony?.displayIndex, 0)

        var edited = undocked
        edited.secondaryColony?.silkTint = .gossamer
        let sec = config.applyingEdits(from: undocked, to: edited).secondaryColony
        XCTAssertEqual(sec?.silkTint, .gossamer)
        XCTAssertEqual(sec?.displayIndex, 1)
        XCTAssertEqual(sec?.territorySpan, .fullTop)
    }

    func testRemovingSecondColonySticks() {
        let before = multiColonyConfig.effective(monitorCount: 2)
        var after = before
        after.secondaryColony = nil
        XCTAssertNil(multiColonyConfig.applyingEdits(from: before, to: after).secondaryColony)
    }

    func testGlobalShortcutsAreOptIn() throws {
        XCTAssertFalse(SpiderSettings().globalShortcutsEnabled)
        let old = try JSONDecoder().decode(SpiderSettings.self, from: Data("{}".utf8))
        XCTAssertFalse(old.globalShortcutsEnabled)
    }

    func testDropRecordOnlyMatchesTheLayoutItWasMadeIn() {
        let record = DropRecord(frame: Rect2(x: 10, y: 20, width: 400, height: 400), point: Vec2(x: 200, y: 200), colony: 0, settings: multiColonyConfig)
        XCTAssertEqual(record?.isValid(for: multiColonyConfig, colony: 0), true)
        XCTAssertEqual(record?.isValid(for: multiColonyConfig, colony: 1), false)

        var moved = multiColonyConfig
        moved.homeCorner = .bottomLeft
        XCTAssertEqual(record?.isValid(for: moved, colony: 0), false)

        var off = multiColonyConfig
        off.stayWhereDropped = false
        XCTAssertEqual(record?.isValid(for: off, colony: 0), false)

        var single = multiColonyConfig
        single.secondaryColony = nil
        XCTAssertNil(DropRecord(frame: Rect2(x: 0, y: 0, width: 400, height: 400), point: .zero, colony: 1, settings: single))
    }

    @MainActor func testTryingAllDisplaysKeepsTheSecondColony() {
        var settings = SpiderSettings()
        settings.secondaryColony = SecondaryColonyConfig(activeRoster: [.builtIn(.mossback), .builtIn(.tarantula)], homeCorner: .bottomLeft, silkTint: .gossamer)
        let viewModel = SpiderAppViewModel(settings: settings, stats: SpiderStats(), monitorCount: 2)
        viewModel.setActiveTerritorySpan(.allMonitors)
        XCTAssertNil(viewModel.settings.secondaryColony)
        viewModel.setActiveTerritorySpan(.corner)
        XCTAssertEqual(viewModel.settings.secondaryColony, settings.secondaryColony)
    }

    /// For example after going back to an older version that does not know a new marking.
    func testOneUnknownFieldKeepsTheCustomSpider() throws {
        let mine = CustomSpiderPreset(name: "Mine", behaviorSpecies: .mossback, marking: .koiScales)
        let data = try JSONEncoder().encode(SpiderSettings(customSpiders: [mine], activeRoster: [.custom(mine.id)]))
        let json = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "koiScales", with: "newMarking").replacingOccurrences(of: "koi_scales", with: "newMarking")
        XCTAssertTrue(json.contains("newMarking"))
        let back = try JSONDecoder().decode(SpiderSettings.self, from: Data(json.utf8))
        XCTAssertEqual(back.customSpiders.first?.name, "Mine")
        XCTAssertEqual(back.activeSpecies, [.mossback])
    }

    func testUnknownSpeciesDoesNotEmptyTheDesktop() throws {
        let unknown = Data(#"{"species":"jumping_spider","activeRoster":[{"builtIn":{"_0":"tarantula"}}]}"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode(SpiderSettings.self, from: unknown).activeRoster, [.builtIn(.jumpingSpider)])
        let empty = Data(#"{"activeRoster":[]}"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode(SpiderSettings.self, from: empty).activeRoster, [])
    }

    /// The user's own spiders have a row of their own in the picker.
    @MainActor func testCustomSpidersDoNotPushBuiltInColorsOut() {
        let mine = (1...3).map { CustomSpiderPreset(name: "Mine \($0)", behaviorSpecies: .orbWeaver) }
        let before = SpiderAppViewModel(settings: SpiderSettings(), stats: SpiderStats(), monitorCount: 1)
        let after = SpiderAppViewModel(
            settings: SpiderSettings(customSpiders: mine, activeRoster: [.custom(mine[0].id)]), stats: SpiderStats(), monitorCount: 1
        )
        XCTAssertEqual(after.paletteOptions(for: .orbWeaver).map(\.name), before.paletteOptions(for: .orbWeaver).map(\.name))
    }

    @MainActor func testNewStudioSpiderNameIsNotTaken() {
        let mine = [1, 3].map { CustomSpiderPreset(name: "Custom Spider \($0)", behaviorSpecies: .orbWeaver) }
        XCTAssertEqual(CustomSpiderPreset.unusedName(among: mine), "Custom Spider 2")
    }
}
