import XCTest
@testable import SpiderCore

/// She builds the way a real orb weaver does: tight spokes, balanced from side to side, a frame, then the spiral.
final class WebBuildingTests: XCTestCase {
    private func webs() -> [(name: String, web: WebSystem)] {
        (0..<12).flatMap { _ -> [(name: String, web: WebSystem)] in
            var corner = WebSystem(), dropped = WebSystem()
            let bounds = Rect2(x: 0, y: 0, width: 1400, height: 900)
            corner.generateLayout(in: bounds, corner: .topRight, territorySpan: .corner, species: .jumpingSpider, sizeScale: 1, prebuildFraction: 0)
            dropped.generateFloatingWeb(in: bounds, center: Vec2(x: 700, y: 450), species: .jumpingSpider, sizeScale: 1, prebuildFraction: 0)
            return [("corner", corner), ("dropped", dropped)]
        }
    }

    /// The spokes in the order she lays them.
    private func spokeOrder(_ web: WebSystem) -> [Int] {
        var order: [Int] = []
        for id in web.buildQueue {
            let a = web.nodes[web.strands[id].a], b = web.nodes[web.strands[id].b]
            if a.ringIndex != b.ringIndex, max(a.ringIndex, b.ringIndex) == 1 { order.append(max(a.spokeIndex, b.spokeIndex)) }
        }
        return order
    }

    func testSpokesArePulledStraight() {
        for (name, web) in webs() {
            let hub = web.nodes[web.hubNodeIndex].position
            for spoke in Set(web.nodes.map(\.spokeIndex)) where spoke >= 0 {
                let nodes = web.nodes.filter { $0.spokeIndex == spoke }.sorted { $0.ringIndex < $1.ringIndex }
                let line = (nodes.last!.position - hub).normalized
                for node in nodes {
                    let off = node.position - hub, sideways = abs(off.x * line.y - off.y * line.x)
                    XCTAssertLessThan(sideways, 0.5, "\(name) web, spoke \(spoke) is crooked")
                }
            }
        }
    }

    func testSheBalancesTheSpokesInsteadOfSweepingAcross() {
        for (name, web) in webs() {
            let order = spokeOrder(web)
            XCTAssertEqual(Set(order).count, order.count, name)
            XCTAssertGreaterThan(abs(order[1] - order[0]), 1, "\(name) web: the second spoke is right beside the first")
            XCTAssertGreaterThan(abs(order[2] - order[1]), 1, "\(name) web: the third spoke is right beside the second")
        }
    }

    func testTheFrameIsClosedBeforeTheSpiral() {
        for (name, web) in webs() {
            let kinds = web.buildQueue.map { web.strands[$0] }
            let outer = web.nodes.filter { $0.spokeIndex >= 0 }.map(\.ringIndex).max()!
            let frame = kinds.indices.filter { web.nodes[kinds[$0].a].ringIndex == outer && web.nodes[kinds[$0].b].ringIndex == outer && kinds[$0].kind == .anchor }
            let spiral = kinds.indices.filter { kinds[$0].kind == .spiral }, spokes = kinds.indices.filter { web.nodes[kinds[$0].a].ringIndex != web.nodes[kinds[$0].b].ringIndex && kinds[$0].kind != .bridge }
            XCTAssertLessThan(frame.max()!, spiral.min()!, name)
            XCTAssertLessThan(frame.min()!, spokes.max()!, "\(name) web: the frame waits for every spoke")
        }
    }

    func testSheFinishesEveryThreadOfAWebFromNothing() {
        for (name, var web) in webs() {
            var left = web.buildQueue.count
            while let next = web.nextStrandToBuild(), left > 0 { web.markStrandBuilt(next); left -= 1 }
            XCTAssertEqual(left, 0, "\(name) web has threads she can never build")
        }
    }

    /// How far each spiral crossing sits from its neighbours' average, as a share of the gap between turns.
    func testNoTwoTurnsOfTheSpiralAreEven() {
        var all: [String: [Double]] = [:]
        for (name, web) in webs() {
            let hub = web.nodes[web.hubNodeIndex].position, spokes = Set(web.nodes.map(\.spokeIndex)).filter { $0 >= 0 }
            var shares: [[Double]] = []
            for spoke in spokes {
                let reach = web.nodes.filter { $0.spokeIndex == spoke }.sorted { $0.ringIndex < $1.ringIndex }.map { $0.position.distance(to: hub) }
                XCTAssertEqual(reach, reach.sorted(), "\(name) web, spoke \(spoke): turns cross over each other")
                shares.append(reach.map { $0 / reach.last! })
            }
            let turns = shares[0].count - 1
            let unevenness = (0..<turns).map { turn -> Double in
                let column = shares.map { $0[turn] }, mean = column.reduce(0, +) / Double(column.count)
                return column.map { abs($0 - mean) }.reduce(0, +) / Double(column.count) * Double(turns + 1)
            }.reduce(0, +) / Double(turns)
            all[name, default: []].append(unevenness)
        }
        // One web may come out tidy by chance; a dozen of them may not.
        for (name, values) in all {
            XCTAssertGreaterThan(values.reduce(0, +) / Double(values.count), 0.12, "\(name) webs are too regular")
        }
    }

    /// Swapped neighbours leave a hook where the frame doubles back.
    func testSpokesFanOutInOrder() {
        for corner in HomeCorner.allCases {
            for _ in 0..<60 {
                var web = WebSystem()
                web.generateLayout(in: Rect2(x: 0, y: 0, width: 400, height: 400), corner: corner, territorySpan: .corner, species: .jumpingSpider, sizeScale: 1, prebuildFraction: 1)
                let hub = web.nodes[web.hubNodeIndex].position, outer = web.nodes.map(\.ringIndex).max()!
                let ends = web.nodes.filter { $0.ringIndex == outer && $0.spokeIndex >= 0 }.sorted { $0.spokeIndex < $1.spokeIndex }
                for (a, b) in zip(ends, ends.dropFirst()) {
                    let turn = Math2D.normalizeAngle((b.position - hub).angle - (a.position - hub).angle)
                    XCTAssertGreaterThan(turn, 0.03, "\(corner): spokes \(a.spokeIndex) and \(b.spokeIndex)")
                }
            }
        }
    }
}
