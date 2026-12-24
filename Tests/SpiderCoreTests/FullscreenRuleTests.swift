import XCTest
@testable import SpiderCore

/// Sizes measured on a 1470x956 MacBook with a 32pt notch.
final class FullscreenRuleTests: XCTestCase {
    private func check(_ width: Double, _ height: Double, screen: (Double, Double) = (1470, 956), notch: Double = 32, desktop: Bool, onTop: Bool = true, maximized: Bool = false) -> Bool {
        FullscreenRule.isFullscreen(
            windowWidth: width, windowHeight: height,
            screenWidth: screen.0, screenHeight: screen.1,
            notchInset: notch, desktopVisible: desktop, isOnTop: onTop, mayBeMaximized: maximized
        )
    }

    func testNativeFullscreenBelowNotch() {
        XCTAssertTrue(check(1470, 923, desktop: false))
    }

    func testMaximizedWindowOnNotchedScreenIsNotFullscreen() {
        XCTAssertFalse(check(1470, 924, desktop: true))
    }

    func testWindowCoveringTheWholeScreenIsFullscreenEvenOverTheDesktop() {
        XCTAssertTrue(check(1470, 956, desktop: true))
        XCTAssertTrue(check(1920, 1080, screen: (1920, 1080), notch: 0, desktop: true))
    }

    func testMaximizedWindowOnPlainDisplayIsNotFullscreen() {
        XCTAssertFalse(check(1920, 1050, screen: (1920, 1080), notch: 0, desktop: true))
        XCTAssertFalse(check(1920, 1050, screen: (1920, 1080), notch: 0, desktop: false))
    }

    func testFullscreenVideoStaysFullscreenWhileAnotherAppIsInFront() {
        XCTAssertTrue(check(1920, 1080, screen: (1920, 1080), notch: 0, desktop: false, onTop: false))
        XCTAssertTrue(check(1470, 923, desktop: false, onTop: false))
    }

    func testCoveredWindowOverTheDesktopIsNotFullscreen() {
        XCTAssertFalse(check(1470, 956, desktop: true, onTop: false))
    }

    /// With the menu bar and Dock hidden, maximizing a window makes it exactly as big as the display.
    func testMaximizedWindowFillingTheDisplayIsNotFullscreen() {
        XCTAssertFalse(check(1050, 1680, screen: (1050, 1680), notch: 0, desktop: true, maximized: true))
        XCTAssertTrue(check(2560, 1440, screen: (2560, 1440), notch: 0, desktop: true, maximized: false))
        XCTAssertTrue(check(1050, 1680, screen: (1050, 1680), notch: 0, desktop: false, maximized: true))
    }

    func testSplitViewIsNotFullscreen() {
        XCTAssertFalse(check(735, 923, desktop: false))
    }
}
