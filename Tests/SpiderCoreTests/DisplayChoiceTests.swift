import XCTest
@testable import SpiderCore

final class DisplayChoiceTests: XCTestCase {
    private func saved(_ display: Int, span: TerritorySpan = .corner, second: SecondaryColonyConfig? = nil) -> SpiderSettings {
        SpiderSettings(homeCorner: .topRight, territorySpan: span, displayIndex: display, secondaryColony: second)
    }

    func testChoosingADisplayIsFreeAndSurvivesSaving() throws {
        let data = try JSONEncoder().encode(saved(2))
        let loaded = try JSONDecoder().decode(SpiderSettings.self, from: data)
        XCTAssertEqual(loaded.effective(isPro: false, monitorCount: 3).displayIndex, 2)
    }

    func testOldSettingsStayOnTheMainDisplay() throws {
        XCTAssertEqual(try JSONDecoder().decode(SpiderSettings.self, from: Data("{}".utf8)).displayIndex, 0)
        XCTAssertEqual(try JSONDecoder().decode(SpiderSettings.self, from: Data(#"{"displayIndex": -3}"#.utf8)).displayIndex, 0)
    }

    /// Unplugging a display moves the web, plugging it back in returns it.
    func testComesBackWhenTheDisplayDoes() {
        let settings = saved(1)
        let alone = settings.effective(isPro: true, monitorCount: 1)
        XCTAssertEqual(alone.displayIndex, 0)
        var edited = alone
        edited.sizeScale = 1.3
        let kept = settings.applyingEdits(from: alone, to: edited)
        XCTAssertEqual(kept.effective(isPro: true, monitorCount: 2).displayIndex, 1)
        XCTAssertEqual(kept.sizeScale, 1.3)
    }

    func testColoniesOnTheSameDisplayGetDifferentCorners() {
        let result = saved(1, second: SecondaryColonyConfig(homeCorner: .topRight, territorySpan: .corner, displayIndex: 1)).effective(isPro: true, monitorCount: 2)
        XCTAssertEqual(result.displayIndex, 1)
        XCTAssertEqual(result.secondaryColony?.displayIndex, 1)
        XCTAssertEqual(result.secondaryColony?.homeCorner, .topLeft)
    }

    func testColoniesOnDifferentDisplaysMayShareACorner() {
        let result = saved(1, second: SecondaryColonyConfig(homeCorner: .topRight, territorySpan: .fullTop, displayIndex: 0)).effective(isPro: true, monitorCount: 2)
        XCTAssertEqual(result.secondaryColony?.homeCorner, .topRight)
        XCTAssertEqual(result.secondaryColony?.territorySpan, .fullTop)
    }

    func testAFullWebPushesTheSecondColonyToAnotherDisplay() {
        let result = saved(1, span: .fullTop, second: SecondaryColonyConfig(homeCorner: .topLeft, territorySpan: .corner, displayIndex: 1)).effective(isPro: true, monitorCount: 3)
        XCTAssertEqual(result.displayIndex, 1)
        XCTAssertEqual(result.secondaryColony?.displayIndex, 0)
        XCTAssertEqual(ColonyRules.defaultSecondaryColony(for: saved(1, span: .fullTop), monitorCount: 2)?.displayIndex, 0)
        XCTAssertEqual(ColonyRules.defaultSecondaryColony(for: saved(2), monitorCount: 3)?.displayIndex, 2)
    }

    func testADropIsForgottenWhenTheDisplayChanges() throws {
        var settings = saved(0)
        settings.stayWhereDropped = true
        let record = try XCTUnwrap(DropRecord(frame: Rect2(x: 0, y: 0, width: 9, height: 9), point: Vec2(x: 1, y: 1), colony: 0, settings: settings))
        XCTAssertTrue(record.isValid(for: settings, colony: 0))
        settings.displayIndex = 1
        XCTAssertFalse(record.isValid(for: settings, colony: 0))
    }
}
