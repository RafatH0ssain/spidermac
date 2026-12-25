import XCTest
@testable import SpiderCore

/// Questions come once, at a good moment, or not at all.
final class AskingTests: XCTestCase {
    func testKeepingHerIsAskedAfterTheThirdCatch() {
        XCTAssertFalse(Asking.toKeepHer(caught: 2, answered: false, opensAtLogin: false))
        XCTAssertTrue(Asking.toKeepHer(caught: 3, answered: false, opensAtLogin: false))
        XCTAssertFalse(Asking.toKeepHer(caught: 30, answered: true, opensAtLogin: false))
        XCTAssertFalse(Asking.toKeepHer(caught: 30, answered: false, opensAtLogin: true))
    }

    func testARatingIsAskedForOnceAfterThreeDaysAndTenCatches() {
        let start = Date(timeIntervalSince1970: 0), day = 86_400.0
        XCTAssertFalse(Asking.forRating(caught: 9, since: start, now: start + 9 * day, asked: false))
        XCTAssertFalse(Asking.forRating(caught: 50, since: start, now: start + 2.9 * day, asked: false))
        XCTAssertTrue(Asking.forRating(caught: 10, since: start, now: start + 3 * day, asked: false))
        XCTAssertFalse(Asking.forRating(caught: 50, since: start, now: start + 30 * day, asked: true))
        XCTAssertFalse(Asking.forRating(caught: 50, since: nil, now: start + 30 * day, asked: false))
    }
}
