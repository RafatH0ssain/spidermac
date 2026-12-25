import XCTest
@testable import SpiderMacApp

/// The note sits beside the spider and never off her display.
@MainActor
final class NotePlacementTests: XCTestCase {
    private let size = NSSize(width: 236, height: 100)

    func testTheNoteStaysOnTheDisplayInEveryCorner() {
        for area in [NSRect(x: 0, y: 0, width: 1470, height: 924), NSRect(x: -3610, y: -130, width: 1050, height: 1680)] {
            for x in [area.minX + 20, area.midX, area.maxX - 20] {
                for y in [area.minY + 20, area.midY, area.maxY + 20] {
                    let frame = NSRect(origin: SpiderNote.origin(for: size, beside: NSPoint(x: x, y: y), clearOf: 64, in: area), size: size)
                    XCTAssertTrue(area.contains(frame), "\(x), \(y)")
                    XCTAssertFalse(frame.insetBy(dx: -30, dy: 0).contains(NSPoint(x: x, y: min(y, area.maxY - 60))), "covers her at \(x), \(y)")
                }
            }
        }
    }
}
