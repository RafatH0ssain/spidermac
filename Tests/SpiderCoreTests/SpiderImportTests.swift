import XCTest
@testable import SpiderCore

final class SpiderImportTests: XCTestCase {
    func testUnrelatedJSONIsNotASpider() {
        XCTAssertThrowsError(try CustomSpiderPreset.importJSON("{}"))
        XCTAssertThrowsError(try CustomSpiderPreset.importJSON(#"{"name": "left-pad", "version": "1.3.0"}"#))
        XCTAssertThrowsError(try CustomSpiderPreset.importJSON(#"{"behaviorSpecies": null}"#))
    }

    func testExportedSpiderComesBack() throws {
        let original = CustomSpiderPreset.starterTemplate()
        let copy = try CustomSpiderPreset.importJSON(original.exportJSON())
        XCTAssertEqual(copy.name, original.name)
        XCTAssertEqual(copy.accentColor, original.accentColor)
        XCTAssertNotEqual(copy.id, original.id)
    }
}
