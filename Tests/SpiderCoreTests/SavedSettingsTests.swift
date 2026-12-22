import XCTest
@testable import SpiderCore

final class SavedSettingsTests: XCTestCase {
    private let proConfig = SpiderSettings(
        activeRoster: [.builtIn(.mossback), .builtIn(.orbWeaver)],
        territorySpan: .fullTop,
        curiosity: 0.9,
        silkTint: .dewdrop,
        stayWhereDropped: true,
        secondaryColony: SecondaryColonyConfig(
            activeRoster: [.builtIn(.inkMinimal)], homeCorner: .bottomRight, territorySpan: .fullTop, displayIndex: 1, silkTint: .cobweb
        )
    )

    func testEditMadeWhileFreeKeepsProConfig() {
        let before = proConfig.effective(isPro: false, monitorCount: 2)
        var after = before
        after.isHidden = true
        let saved = proConfig.applyingEdits(from: before, to: after)

        XCTAssertTrue(saved.isHidden)
        var expected = proConfig
        expected.isHidden = true
        XCTAssertEqual(saved.effective(isPro: true, monitorCount: 2), expected.effective(isPro: true, monitorCount: 2))
    }

    func testUndockAndRedockRestoresSecondColony() {
        let docked = proConfig.effective(isPro: true, monitorCount: 2)
        let undocked = proConfig.effective(isPro: true, monitorCount: 1)
        XCTAssertNil(undocked.secondaryColony)

        var edited = undocked
        edited.sizeScale = 1.2
        let saved = proConfig.applyingEdits(from: undocked, to: edited)
        XCTAssertEqual(saved.effective(isPro: true, monitorCount: 2).secondaryColony, docked.secondaryColony)
        XCTAssertEqual(saved.sizeScale, 1.2)
    }

    func testEditingMovedSecondColonyKeepsItsHomeDisplay() {
        var config = proConfig
        config.territorySpan = .corner
        let undocked = config.effective(isPro: true, monitorCount: 1)
        XCTAssertEqual(undocked.secondaryColony?.displayIndex, 0)

        var edited = undocked
        edited.secondaryColony?.silkTint = .gossamer
        let sec = config.applyingEdits(from: undocked, to: edited).secondaryColony
        XCTAssertEqual(sec?.silkTint, .gossamer)
        XCTAssertEqual(sec?.displayIndex, 1)
        XCTAssertEqual(sec?.territorySpan, .fullTop)
    }

    func testRemovingSecondColonySticks() {
        let before = proConfig.effective(isPro: true, monitorCount: 2)
        var after = before
        after.secondaryColony = nil
        XCTAssertNil(proConfig.applyingEdits(from: before, to: after).secondaryColony)
    }

    func testGlobalShortcutsAreOptIn() throws {
        XCTAssertFalse(SpiderSettings().globalShortcutsEnabled)
        let old = try JSONDecoder().decode(SpiderSettings.self, from: Data("{}".utf8))
        XCTAssertFalse(old.globalShortcutsEnabled)
    }

    func testDropRecordOnlyMatchesTheLayoutItWasMadeIn() {
        let record = DropRecord(frame: Rect2(x: 10, y: 20, width: 400, height: 400), point: Vec2(x: 200, y: 200), colony: 0, settings: proConfig)
        XCTAssertEqual(record?.isValid(for: proConfig, colony: 0), true)
        XCTAssertEqual(record?.isValid(for: proConfig, colony: 1), false)

        var moved = proConfig
        moved.homeCorner = .bottomLeft
        XCTAssertEqual(record?.isValid(for: moved, colony: 0), false)

        var off = proConfig
        off.stayWhereDropped = false
        XCTAssertEqual(record?.isValid(for: off, colony: 0), false)

        var single = proConfig
        single.secondaryColony = nil
        XCTAssertNil(DropRecord(frame: Rect2(x: 0, y: 0, width: 400, height: 400), point: .zero, colony: 1, settings: single))
    }
}
