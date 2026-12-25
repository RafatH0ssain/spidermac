import XCTest
@testable import SpiderCore

/// The wave is what people download her for, so it has to be easy to get.
final class HelloTests: XCTestCase {
    private let fps = 36.0, far = Vec2(x: 20, y: 20)

    private func world(_ settings: SpiderSettings = .firstRun) -> WorldSimulation {
        WorldSimulation(bounds: Rect2(x: 0, y: 0, width: 400, height: 400), settings: settings)
    }
    private func isWaving(_ sim: WorldSimulation) -> Bool {
        if case .waving = sim.spider.activity { return true }
        return false
    }
    /// Counts separate waves.
    private func waves(_ sim: inout WorldSimulation, seconds: Double, pointer: (Double) -> Vec2) -> Int {
        var count = 0, was = isWaving(sim)
        for f in 0..<Int(seconds * fps) {
            sim.updateCursor(to: pointer(Double(f) / fps), dt: 1 / fps)
            if sim.needsActiveRendering { sim.advance(dt: 1 / fps) } else { sim.advanceIdleTime(dt: 1 / fps) }
            let now = isWaving(sim); if now && !was { count += 1 }; was = now
        }
        return count
    }

    func testSheWavesAtAPointerThatRestsNearHer() {
        var settings = SpiderSettings.firstRun; settings.ambientBugsEnabled = false
        for gap in [20.0, 45] {
            var greeted = 0
            for run in 0..<12 {
                var sim = world(settings); _ = waves(&sim, seconds: 4 + Double(run) * 1.7) { _ in far }
                let toward = far - sim.spider.position, goal = sim.spider.position + toward * (gap / toward.length)
                if waves(&sim, seconds: 6, pointer: { Vec2.lerp(self.far, goal, t: min(1, $0 / 1.2)) }) > 0 { greeted += 1 }
            }
            XCTAssertGreaterThanOrEqual(greeted, 11, "pointer \(gap) points away")
        }
    }

    func testAPointerLeftThereIsNotGreetedOverAndOver() {
        var settings = SpiderSettings.firstRun; settings.ambientBugsEnabled = false
        var sim = world(settings); _ = waves(&sim, seconds: 20) { _ in far }
        let spot = sim.spider.position + Vec2(x: -30, y: -15)
        XCTAssertLessThanOrEqual(waves(&sim, seconds: 60) { _ in spot }, 6)
    }

    func testJumpingSpidersWaveOnTheirOwnNowAndThen() {
        var settings = SpiderSettings.firstRun; settings.ambientBugsEnabled = false
        var sim = world(settings)
        let count = waves(&sim, seconds: 1800) { _ in far }
        XCTAssertGreaterThanOrEqual(count, 4); XCTAssertLessThanOrEqual(count, 12)
        var widow = world(SpiderSettings(activeRoster: [.builtIn(.orbWeaver)], ambientBugsEnabled: false))
        XCTAssertEqual(waves(&widow, seconds: 900) { _ in far }, 0)
    }

    func testReduceMotionStopsHerWavingOnHerOwn() {
        var settings = SpiderSettings.firstRun; settings.ambientBugsEnabled = false
        var sim = world(settings); sim.reduceMotion = true
        XCTAssertEqual(waves(&sim, seconds: 900) { _ in far }, 0)
    }

    func testTheFirstThingSheDoesIsWalkOutAndWave() {
        for _ in 0..<8 {
            var sim = world(); sim.makeEntrance()
            XCTAssertGreaterThan(sim.spider.position.distance(to: sim.web.hubPosition), 30, "she comes from the edge")
            XCTAssertEqual(waves(&sim, seconds: 1.5) { _ in far }, 0, "not before she has come out")
            XCTAssertGreaterThanOrEqual(waves(&sim, seconds: 6.5) { _ in far }, 1)
        }
    }

    func testANewSpiderStartsBigEnoughToNotice() {
        XCTAssertEqual(SpiderSettings.firstRun.sizeScale, 1.4)
        XCTAssertEqual(SpiderSettings().sizeScale, 1, "saved and other settings keep their size")
    }
}
