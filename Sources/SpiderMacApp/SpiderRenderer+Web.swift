import AppKit
import CoreGraphics
import SpiderCore

extension SpiderRenderer {
    private struct MossbackCell: Hashable {
        let x: Int
        let y: Int
    }

    private struct MossbackPixelPath {
        static let cellSize: CGFloat = 2.0

        private(set) var cgPath = CGMutablePath()
        private var cells: Set<MossbackCell> = []

        var isEmpty: Bool { cells.isEmpty }

        private static func gridCoordinate(_ value: Double) -> Int {
            Int((value / Double(cellSize)).rounded())
        }

        mutating func addCell(x: Int, y: Int) {
            guard cells.insert(MossbackCell(x: x, y: y)).inserted else { return }
            let originX = CGFloat(x) * Self.cellSize - Self.cellSize * 0.5
            let originY = CGFloat(y) * Self.cellSize - Self.cellSize * 0.5
            cgPath.addRect(CGRect(x: originX, y: originY, width: Self.cellSize, height: Self.cellSize))
        }

        mutating func addCell(at point: Vec2) {
            addCell(x: Self.gridCoordinate(point.x), y: Self.gridCoordinate(point.y))
        }

        mutating func subtract(_ others: [MossbackPixelPath]) {
            for other in others { cells.subtract(other.cells) }
            let remaining = cells
            cells.removeAll()
            cgPath = CGMutablePath()
            for cell in remaining { addCell(x: cell.x, y: cell.y) }
        }

        mutating func addLine(from a: Vec2, to b: Vec2) {
            var x0 = Self.gridCoordinate(a.x)
            var y0 = Self.gridCoordinate(a.y)
            let x1 = Self.gridCoordinate(b.x)
            let y1 = Self.gridCoordinate(b.y)
            let dx = abs(x1 - x0)
            let sx = x0 < x1 ? 1 : -1
            let dy = -abs(y1 - y0)
            let sy = y0 < y1 ? 1 : -1
            var error = dx + dy

            while true {
                addCell(x: x0, y: y0)
                if x0 == x1 && y0 == y1 { break }
                let doubledError = error * 2
                if doubledError >= dy {
                    error += dy
                    x0 += sx
                }
                if doubledError <= dx {
                    error += dx
                    y0 += sy
                }
            }
        }

        mutating func addCurve(from a: Vec2, control: Vec2, to b: Vec2) {
            let curveLength = a.distance(to: b) + a.distance(to: control) + control.distance(to: b)
            let stepCount = max(1, Int(ceil(curveLength / Double(Self.cellSize))))
            var previous = a
            for step in 1...stepCount {
                let t = Double(step) / Double(stepCount)
                let oneMinusT = 1.0 - t
                let point = a * (oneMinusT * oneMinusT) + control * (2.0 * oneMinusT * t) + b * (t * t)
                addLine(from: previous, to: point)
                previous = point
            }
        }
    }

    @MainActor static func isMorningHour() -> Bool {
        let now = CFAbsoluteTimeGetCurrent()
        if now - cachedMorningCheckTime > 60.0 || cachedMorningCheckTime == 0 {
            cachedMorningCheckTime = now
            let hour = Calendar.current.component(.hour, from: Date())
            cachedIsMorning = hour >= 5 && hour <= 10
        }
        return cachedIsMorning
    }

    static func silkBaseColor(for sim: WorldSimulation, isDarkMode: Bool) -> (r: CGFloat, g: CGFloat, b: CGFloat) {
        switch sim.settings.silkTint {
        case .dewdrop:
            return isDarkMode ? (0.88, 0.95, 1.0) : (0.34, 0.44, 0.54)
        case .cobweb:
            return isDarkMode ? (0.78, 0.76, 0.72) : (0.44, 0.42, 0.39)
        case .gossamer:
            return isDarkMode ? (0.96, 0.85, 0.56) : (0.66, 0.50, 0.20)
        case .natural:
            switch sim.settings.species {
            case .inkMinimal:
                return isDarkMode ? (0.88, 0.88, 0.88) : (0.16, 0.16, 0.16)
            case .radioactiveOrigin:
                return isDarkMode ? (0.92, 0.92, 0.92) : (0.40, 0.40, 0.40)
            case .suitSpider:
                return isDarkMode ? (0.96, 0.96, 0.96) : (0.28, 0.28, 0.28)
            case .mossback:
                return isDarkMode ? (0.97, 0.97, 0.97) : (0.42, 0.42, 0.42)
            case .orbWeaver, .jumpingSpider:
                return isDarkMode ? (0.93, 0.93, 0.93) : (0.40, 0.40, 0.40)
            }
        }
    }

    static func drawWeb(sim: WorldSimulation, in ctx: CGContext, isDarkMode: Bool) {
        let web = sim.web
        let opacity = sim.settings.webOpacity
        guard opacity > 0.01 else { return }

        if sim.settings.species == .mossback {
            drawMossbackWeb(sim: sim, in: ctx, isDarkMode: isDarkMode)
            return
        }

        let baseColor = silkBaseColor(for: sim, isDarkMode: isDarkMode)
        let silkType = sim.settings.silkTint

        // Batch still strands by kind; one path each is much faster than one per strand.
        let anchorAlpha = CGFloat(Math2D.clamp(opacity * 0.68, min: 0.08, max: 0.92))
        let spokeAlpha = CGFloat(Math2D.clamp(opacity * 0.58, min: 0.08, max: 0.90))
        let spiralAlpha = CGFloat(Math2D.clamp(opacity * 0.44, min: 0.08, max: 0.85))
        let widthMult: CGFloat = (silkType == .cobweb ? 1.28 : (silkType == .gossamer ? 0.86 : 1.0)) * CGFloat(sim.settings.sizeScale)
        let spokeWidth: CGFloat = 0.85 * widthMult
        let spiralWidth = spokeWidth * 0.70

        let anchorPath = CGMutablePath()
        let spokePath = CGMutablePath()
        let spiralPath = CGMutablePath()
        let spiralBeadPath = CGMutablePath()
        let bridgePath = CGMutablePath()
        let cobwebWispPath = CGMutablePath()
        let cobwebDustPath = CGMutablePath()
        let dewBodyPath = CGMutablePath()
        let dewGlintPath = CGMutablePath()
        let gossamerGlintPath = CGMutablePath()

        for i in web.strands.indices {
            let strand = web.strands[i]
            guard strand.isActive else { continue }
            if strand.glow > 0.05 || abs(strand.vibrationAmp) > 0.25 {
                continue
            }
            let a = web.nodes[strand.a].position
            let b = web.nodes[strand.b].position
            let ctrl = web.controlPoint(for: strand)
            if strand.kind == .spiral {
                let chord = a.distance(to: b)
                let curveLength = chord + a.distance(to: ctrl) + ctrl.distance(to: b)
                let beadCount = max(1, Int(ceil(curveLength / 13.0)))
                for beadIndex in 0...beadCount {
                    let t = Double(beadIndex) / Double(beadCount)
                    let oneMinusT = 1.0 - t
                    let point = a * (oneMinusT * oneMinusT) + ctrl * (2.0 * oneMinusT * t) + b * (t * t)
                    let r = 0.55
                    spiralBeadPath.addEllipse(in: CGRect(x: point.x - r, y: point.y - r, width: r * 2, height: r * 2))
                }
            }

            switch silkType {
            case .dewdrop:
                if strand.kind == .spiral || strand.kind == .spoke {
                    let chord = a.distance(to: b)
                    let dropCount = max(1, Int(chord / 22.0))
                    for d in 0..<dropCount {
                        let hash = sin(Double(i) * 12.9898 + Double(d) * 78.233) * 43758.5453
                        let frac = hash - floor(hash)
                        if frac < 0.32 { continue }
                        let t = (Double(d) + 0.25 + frac * 0.5) / Double(dropCount)
                        let omt = 1.0 - t
                        let pt = a * (omt * omt) + ctrl * (2.0 * omt * t) + b * (t * t)
                        let r = 1.15 + frac * 1.15
                        dewBodyPath.addEllipse(in: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2))
                        let gr = max(0.45, r * 0.36)
                        dewGlintPath.addEllipse(in: CGRect(x: pt.x - r * 0.32 - gr, y: pt.y + r * 0.28 - gr, width: gr * 2, height: gr * 2))
                    }
                }
            case .cobweb:
                // Faint frayed double-fiber + caught dust motes.
                let sagCtrl = Vec2(x: ctrl.x + sin(Double(i) * 2.7) * 2.2, y: ctrl.y - 2.6 - abs(cos(Double(i) * 1.9)) * 2.4)
                cobwebWispPath.move(to: CGPoint(x: a.x, y: a.y))
                cobwebWispPath.addQuadCurve(to: CGPoint(x: b.x, y: b.y), control: CGPoint(x: sagCtrl.x, y: sagCtrl.y))
                if i % 3 == 0 {
                    let t = 0.35 + 0.3 * abs(sin(Double(i) * 4.3))
                    let omt = 1.0 - t
                    let pt = a * (omt * omt) + sagCtrl * (2.0 * omt * t) + b * (t * t)
                    let r = 1.0 + 0.9 * abs(cos(Double(i) * 3.1))
                    cobwebDustPath.addEllipse(in: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2.2, height: r * 1.6))
                }
            case .gossamer:
                if strand.kind == .spiral || strand.kind == .anchor {
                    let hash = sin(Double(i) * 19.13) * 43758.5453
                    let frac = hash - floor(hash)
                    if frac > 0.58 {
                        let t = 0.2 + frac * 0.6
                        let omt = 1.0 - t
                        let pt = a * (omt * omt) + ctrl * (2.0 * omt * t) + b * (t * t)
                        let r = 1.1 + frac * 0.8
                        gossamerGlintPath.move(to: CGPoint(x: pt.x - r, y: pt.y))
                        gossamerGlintPath.addLine(to: CGPoint(x: pt.x + r, y: pt.y))
                        gossamerGlintPath.move(to: CGPoint(x: pt.x, y: pt.y - r))
                        gossamerGlintPath.addLine(to: CGPoint(x: pt.x, y: pt.y + r))
                    }
                }
            case .natural:
                break
            }

            let p: CGMutablePath
            switch strand.kind {
            case .anchor: p = anchorPath
            case .spoke: p = spokePath
            case .spiral: p = spiralPath
            case .bridge: p = bridgePath
            }
            p.move(to: CGPoint(x: a.x, y: a.y))
            p.addQuadCurve(to: CGPoint(x: b.x, y: b.y), control: CGPoint(x: ctrl.x, y: ctrl.y))
        }

        if silkType == .gossamer {
            // Soft warm champagne sheen behind the fine golden silk.
            ctx.saveGState()
            ctx.setStrokeColor(CGColor(srgbRed: 1.0, green: 0.86, blue: 0.46, alpha: CGFloat(opacity * 0.16)))
            ctx.setLineWidth(spokeWidth + 1.8)
            ctx.addPath(anchorPath)
            ctx.addPath(spokePath)
            ctx.addPath(spiralPath)
            ctx.strokePath()
            ctx.restoreGState()
        }

        if silkType == .cobweb && !cobwebWispPath.isEmpty {
            ctx.saveGState()
            ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: CGFloat(opacity * 0.24)))
            ctx.setLineWidth(spokeWidth * 1.35)
            ctx.addPath(cobwebWispPath)
            ctx.strokePath()
            ctx.restoreGState()
        }

        let scale = CGFloat(sim.settings.sizeScale)
        if !anchorPath.isEmpty {
            ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: anchorAlpha))
            ctx.setLineWidth(1.1 * scale)
            ctx.saveGState()
            ctx.setStrokeColor(silkHaloColor)
            ctx.setAlpha(anchorAlpha * 0.26)
            ctx.setLineWidth(2.2 * scale)
            ctx.addPath(anchorPath)
            ctx.strokePath()
            ctx.restoreGState()
            ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: anchorAlpha))
            ctx.setLineWidth(1.1 * scale)
            ctx.addPath(anchorPath)
            ctx.strokePath()
        }
        if !spokePath.isEmpty {
            ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: spokeAlpha))
            ctx.setLineWidth(spokeWidth)
            ctx.saveGState()
            ctx.setStrokeColor(silkHaloColor)
            ctx.setAlpha(spokeAlpha * 0.26)
            ctx.setLineWidth(spokeWidth + 0.55)
            ctx.addPath(spokePath)
            ctx.strokePath()
            ctx.restoreGState()
            ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: spokeAlpha))
            ctx.setLineWidth(spokeWidth)
            ctx.addPath(spokePath)
            ctx.strokePath()
        }
        if !spiralPath.isEmpty {
            ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: spiralAlpha))
            ctx.setLineWidth(spiralWidth)
            ctx.saveGState()
            ctx.setStrokeColor(silkHaloColor)
            ctx.setAlpha(spiralAlpha * 0.26)
            ctx.setLineWidth(spiralWidth + 0.55)
            ctx.addPath(spiralPath)
            ctx.strokePath()
            ctx.restoreGState()
            ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: spiralAlpha))
            ctx.setLineWidth(spiralWidth)
            ctx.addPath(spiralPath)
            ctx.strokePath()
            if !spiralBeadPath.isEmpty {
                ctx.setFillColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: CGFloat(0.5 * opacity)))
                ctx.addPath(spiralBeadPath)
                ctx.fillPath()
            }
        }
        if !bridgePath.isEmpty {
            ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: spokeAlpha * 0.9))
            ctx.setLineWidth(0.95 * scale)
            ctx.saveGState()
            ctx.setStrokeColor(silkHaloColor)
            ctx.setAlpha(spokeAlpha * 0.9 * 0.26)
            ctx.setLineWidth(2.05 * scale)
            ctx.addPath(bridgePath)
            ctx.strokePath()
            ctx.restoreGState()
            ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: spokeAlpha * 0.9))
            ctx.setLineWidth(0.95 * scale)
            ctx.addPath(bridgePath)
            ctx.strokePath()
        }

        if silkType == .dewdrop && !dewBodyPath.isEmpty {
            ctx.setFillColor(CGColor(srgbRed: 0.78, green: 0.94, blue: 1.0, alpha: CGFloat(opacity * 0.62)))
            ctx.addPath(dewBodyPath)
            ctx.fillPath()
            ctx.setStrokeColor(CGColor(srgbRed: 0.52, green: 0.76, blue: 0.92, alpha: CGFloat(opacity * 0.42)))
            ctx.setLineWidth(0.55)
            ctx.addPath(dewBodyPath)
            ctx.strokePath()
            ctx.setFillColor(CGColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: CGFloat(min(0.95, opacity * 0.95))))
            ctx.addPath(dewGlintPath)
            ctx.fillPath()
        }

        if silkType == .cobweb && !cobwebDustPath.isEmpty {
            ctx.setFillColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: CGFloat(opacity * 0.38)))
            ctx.addPath(cobwebDustPath)
            ctx.fillPath()
        }

        if silkType == .gossamer && !gossamerGlintPath.isEmpty {
            ctx.setStrokeColor(CGColor(srgbRed: 1.0, green: 0.96, blue: 0.78, alpha: CGFloat(min(0.9, opacity * 0.85))))
            ctx.setLineWidth(0.75)
            ctx.addPath(gossamerGlintPath)
            ctx.strokePath()
        }

        // The Orb Weaver's zig-zag through the hub.
        if web.hasStabilimentum && web.builtStrandCount > 18 {
            let hub = web.hubPosition
            let diag = sim.settings.homeCorner.inwardDiagonal
            let perp = diag.perpendicular()
            ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: CGFloat(opacity * 0.58)))
            ctx.setLineWidth(1.35 * scale)
            ctx.beginPath()
            for i in -5...5 {
                let along = Double(i) * 4.2 * sim.settings.sizeScale
                let zig = (i % 2 == 0 ? -3.0 : 3.0) * sim.settings.sizeScale
                let pt = hub + diag * along + perp * zig
                if i == -5 {
                    ctx.move(to: CGPoint(x: pt.x, y: pt.y))
                } else {
                    ctx.addLine(to: CGPoint(x: pt.x, y: pt.y))
                }
            }
            ctx.strokePath()
        }

        // A few dew glints on built silk intersections, more between 5 and 10 in the morning.
        if opacity > 0.35 && sim.settings.species != .inkMinimal {
            var activeNodes = Array(repeating: false, count: web.nodes.count)
            for strand in web.strands where strand.isActive {
                if strand.a < activeNodes.count { activeNodes[strand.a] = true }
                if strand.b < activeNodes.count { activeNodes[strand.b] = true }
            }
            let isMorning = MainActor.assumeIsolated { isMorningHour() }
            let dewPath = CGMutablePath()
            let strideStep = isMorning ? 4 : 7
            let r: CGFloat = (isMorning ? 1.55 : 1.25) * scale
            for node in web.nodes where !node.isPinned && !node.isHub && node.id < activeNodes.count && activeNodes[node.id] && (node.id % strideStep == 0) {
                dewPath.addEllipse(in: CGRect(x: node.position.x - r, y: node.position.y - r, width: r * 2, height: r * 2))
            }
            if !dewPath.isEmpty {
                let dewColor: CGColor = silkType == .dewdrop
                    ? CGColor(srgbRed: 0.90, green: 0.97, blue: 1.0, alpha: CGFloat(opacity * (isMorning ? 0.48 : 0.32)))
                    : CGColor(srgbRed: 0.96, green: 0.96, blue: 0.96, alpha: CGFloat(opacity * (isMorning ? 0.40 : 0.24)))
                ctx.setFillColor(dewColor)
                ctx.addPath(dewPath)
                ctx.fillPath()
            }
        }

        for molt in web.shedMolts {
            let alpha = Math2D.clamp(molt.life / molt.maxLife, min: 0, max: 1) * 0.38
            ctx.saveGState()
            ctx.translateBy(x: molt.position.x, y: molt.position.y)
            ctx.rotate(by: CGFloat(molt.heading))
            ctx.scaleBy(x: scale, y: scale)
            ctx.setStrokeColor(CGColor(srgbRed: 0.86, green: 0.88, blue: 0.92, alpha: CGFloat(alpha)))
            ctx.setLineWidth(0.9)
            ctx.strokeEllipse(in: CGRect(x: -11, y: -4.5, width: 10, height: 9))
            ctx.strokeEllipse(in: CGRect(x: -2, y: -3.5, width: 7, height: 7))
            ctx.restoreGState()
        }

        for cocoon in web.cachedCocoons {
            let fade = Math2D.clamp(cocoon.life / 30.0, min: 0.2, max: 1.0)
            ctx.setFillColor(CGColor(srgbRed: 0.92, green: 0.94, blue: 0.96, alpha: CGFloat(0.85 * fade * opacity)))
            let r = CGFloat(cocoon.radius) * scale
            let cocoonRect = CGRect(x: cocoon.position.x - r, y: cocoon.position.y - r * 0.72, width: r * 2, height: r * 1.44)
            ctx.fillEllipse(in: cocoonRect)
            ctx.setStrokeColor(CGColor(srgbRed: 0.30, green: 0.33, blue: 0.38, alpha: CGFloat(0.45 * fade * opacity)))
            ctx.setLineWidth(0.6)
            ctx.strokeEllipse(in: cocoonRect)
            ctx.saveGState()
            ctx.addEllipse(in: cocoonRect)
            ctx.clip()
            ctx.setStrokeColor(CGColor(srgbRed: 0.36, green: 0.40, blue: 0.46, alpha: CGFloat(0.6 * fade * opacity)))
            ctx.setLineWidth(0.55)
            for offset in [-0.38, 0.0, 0.38] as [CGFloat] {
                ctx.beginPath()
                ctx.move(to: CGPoint(x: cocoon.position.x - r, y: cocoon.position.y + offset * r - r * 0.72))
                ctx.addLine(to: CGPoint(x: cocoon.position.x + r, y: cocoon.position.y + offset * r + r * 0.72))
                ctx.strokePath()
            }
            ctx.restoreGState()

            if let nearest = web.nodes.min(by: { $0.position.distanceSquared(to: cocoon.position) < $1.position.distanceSquared(to: cocoon.position) }) {
                let threadAlpha = CGFloat(opacity * 0.55 * fade)
                let top = Vec2(x: cocoon.position.x, y: cocoon.position.y + r * 0.72)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: top.x, y: top.y))
                ctx.addLine(to: CGPoint(x: nearest.position.x, y: nearest.position.y))
                ctx.saveGState()
                ctx.setStrokeColor(silkHaloColor)
                ctx.setAlpha(threadAlpha * 0.26)
                ctx.setLineWidth(1.8)
                ctx.strokePath()
                ctx.restoreGState()
                ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: threadAlpha))
                ctx.setLineWidth(0.7)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: top.x, y: top.y))
                ctx.addLine(to: CGPoint(x: nearest.position.x, y: nearest.position.y))
                ctx.strokePath()
            }
        }

        if !web.windowTethers.isEmpty {
            let tetherPath = CGMutablePath()
            for tether in web.windowTethers where tether.webNodeIndex < web.nodes.count {
                let a = web.nodes[tether.webNodeIndex].position
                let b = tether.windowPoint
                tetherPath.move(to: CGPoint(x: a.x, y: a.y))
                tetherPath.addLine(to: CGPoint(x: b.x, y: b.y))
            }
            if !tetherPath.isEmpty {
                ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: CGFloat(opacity * 0.56)))
                ctx.setLineWidth(0.8)
                ctx.saveGState()
                ctx.setStrokeColor(silkHaloColor)
                ctx.setAlpha(CGFloat(opacity * 0.56 * 0.45))
                ctx.setLineWidth(1.9)
                ctx.addPath(tetherPath)
                ctx.strokePath()
                ctx.restoreGState()
                ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: CGFloat(opacity * 0.56)))
                ctx.setLineWidth(0.8)
                ctx.addPath(tetherPath)
                ctx.strokePath()
            }
        }

    }

    static func drawLiveWeb(sim: WorldSimulation, in ctx: CGContext, isDarkMode: Bool) {
        let web = sim.web
        let opacity = sim.settings.webOpacity
        guard opacity > 0.01 else { return }

        if sim.settings.species == .mossback {
            drawMossbackLiveWeb(sim: sim, in: ctx, isDarkMode: isDarkMode)
            drawIrradiatedWebStrands(sim: sim, in: ctx)
            return
        }

        let baseColor = silkBaseColor(for: sim, isDarkMode: isDarkMode)
        let spokeWidth: CGFloat = 0.85 * CGFloat(sim.settings.sizeScale)
        let spiralWidth = spokeWidth * 0.70

        for strand in web.strands where strand.isActive && (strand.glow > 0.05 || abs(strand.vibrationAmp) > 0.25) {
            let a = web.nodes[strand.a].position
            let b = web.nodes[strand.b].position
            let ctrl = web.controlPoint(for: strand)
            let vibBoost = min(0.42, abs(strand.vibrationAmp) * 0.16)
            let glowBoost = strand.glow * 0.42 + vibBoost
            let alpha = CGFloat(Math2D.clamp(
                opacity * (strand.kind == .spiral ? 0.44 : 0.65) + glowBoost,
                min: 0.08,
                max: 0.96
            ))
            let width = strand.kind == .anchor ? 1.1 : (strand.kind == .spoke ? spokeWidth : spiralWidth)
            let strandPath = CGMutablePath()
            strandPath.move(to: CGPoint(x: a.x, y: a.y))
            strandPath.addQuadCurve(to: CGPoint(x: b.x, y: b.y), control: CGPoint(x: ctrl.x, y: ctrl.y))
            ctx.saveGState()
            ctx.setStrokeColor(silkHaloColor)
            ctx.setAlpha(alpha * 0.26)
            ctx.setLineWidth(width + 0.55)
            ctx.addPath(strandPath)
            ctx.strokePath()
            ctx.restoreGState()
            ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: alpha))
            ctx.setLineWidth(width)
            ctx.addPath(strandPath)
            ctx.strokePath()
        }

        drawIrradiatedWebStrands(sim: sim, in: ctx)

        for thread in web.danglingThreads {
            guard thread.anchorNode < web.nodes.count else { continue }
            let anchor = web.nodes[thread.anchorNode].position
            let fade = Math2D.clamp(thread.life / 7.0, min: 0, max: 1)
            let threadPath = CGMutablePath()
            threadPath.move(to: CGPoint(x: anchor.x, y: anchor.y))
            threadPath.addLine(to: CGPoint(x: thread.tip.x, y: thread.tip.y))
            ctx.saveGState()
            ctx.setStrokeColor(silkHaloColor)
            ctx.setAlpha(CGFloat(opacity * 0.55 * fade * 0.45))
            ctx.setLineWidth(1.8)
            ctx.addPath(threadPath)
            ctx.strokePath()
            ctx.restoreGState()
            ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: CGFloat(opacity * 0.55 * fade)))
            ctx.setLineWidth(0.7)
            ctx.addPath(threadPath)
            ctx.strokePath()
        }
    }

    /// Softly lights up web strands right underneath any active Radioactive Origin spider.
    private static func drawIrradiatedWebStrands(sim: WorldSimulation, in ctx: CGContext) {
        var sources: [(pos: Vec2, radius: Double, rgb: (r: CGFloat, g: CGFloat, b: CGFloat))] = []
        if sim.settings.species == .radioactiveOrigin {
            let custom = sim.primaryCustomId.flatMap { CustomSpiderPreset.resolve(id: $0, in: sim.settings.customSpiders) }
            let r = (40.0 + sim.spider.bioPulse * 14.0) * max(0.75, sim.settings.sizeScale)
            sources.append((sim.spider.position, r, radioactiveGlowRGB(custom: custom)))
        }
        for comp in sim.companions where comp.species == .radioactiveOrigin {
            let custom = comp.customId.flatMap { CustomSpiderPreset.resolve(id: $0, in: sim.settings.customSpiders) }
            let r = (40.0 + comp.agent.bioPulse * 14.0) * max(0.75, sim.settings.sizeScale * comp.agent.scaleMultiplier)
            sources.append((comp.agent.position, r, radioactiveGlowRGB(custom: custom)))
        }
        guard !sources.isEmpty else { return }

        let web = sim.web
        ctx.saveGState()
        for strand in web.strands where strand.isActive {
            let a = web.nodes[strand.a].position
            let b = web.nodes[strand.b].position
            let mid = Vec2(x: (a.x + b.x) * 0.5, y: (a.y + b.y) * 0.5)

            var bestGlow = 0.0
            var bestRGB: (r: CGFloat, g: CGFloat, b: CGFloat) = (0.16, 0.88, 1.0)
            for src in sources {
                let d = min(mid.distance(to: src.pos), min(a.distance(to: src.pos), b.distance(to: src.pos)))
                if d < src.radius {
                    let g = pow(1.0 - d / src.radius, 1.75)
                    if g > bestGlow {
                        bestGlow = g
                        bestRGB = src.rgb
                    }
                }
            }
            guard bestGlow > 0.06 else { continue }

            let ctrl = web.controlPoint(for: strand)
            let path = CGMutablePath()
            path.move(to: CGPoint(x: a.x, y: a.y))
            path.addQuadCurve(to: CGPoint(x: b.x, y: b.y), control: CGPoint(x: ctrl.x, y: ctrl.y))

            let g = CGFloat(bestGlow)
            ctx.setStrokeColor(CGColor(srgbRed: bestRGB.r, green: bestRGB.g, blue: bestRGB.b, alpha: g * 0.12))
            ctx.setLineWidth(2.2)
            ctx.addPath(path)
            ctx.strokePath()

            ctx.setStrokeColor(CGColor(
                srgbRed: min(1.0, bestRGB.r + (1.0 - bestRGB.r) * 0.45),
                green: min(1.0, bestRGB.g + (1.0 - bestRGB.g) * 0.45),
                blue: min(1.0, bestRGB.b + (1.0 - bestRGB.b) * 0.45),
                alpha: g * 0.38
            ))
            ctx.setLineWidth(0.85)
            ctx.addPath(path)
            ctx.strokePath()
        }
        ctx.restoreGState()
    }

    static func drawSilkLine(from a: Vec2, to b: Vec2, sim: WorldSimulation, isDarkMode: Bool, in ctx: CGContext) {
        if sim.settings.species == .mossback {
            drawMossbackSilkLine(from: a, to: b, sim: sim, isDarkMode: isDarkMode, in: ctx)
            return
        }

        let baseColor = silkBaseColor(for: sim, isDarkMode: isDarkMode)
        let alpha = CGFloat(Math2D.clamp(sim.settings.webOpacity * 0.62, min: 0.16, max: 0.88))
        ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: alpha))
        ctx.setLineWidth(0.85)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: a.x, y: a.y))
        ctx.addLine(to: CGPoint(x: b.x, y: b.y))
        ctx.saveGState()
        ctx.setStrokeColor(silkHaloColor)
        ctx.setAlpha(alpha * 0.26)
        ctx.setLineWidth(1.95)
        ctx.strokePath()
        ctx.restoreGState()
        ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: alpha))
        ctx.setLineWidth(0.85)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: a.x, y: a.y))
        ctx.addLine(to: CGPoint(x: b.x, y: b.y))
        ctx.strokePath()
    }

    private static func mossbackSilkColor(
        _ baseColor: (r: CGFloat, g: CGFloat, b: CGFloat),
        alpha: CGFloat
    ) -> CGColor {
        CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: alpha)
    }

    private static func fillMossbackPixels(_ pixels: MossbackPixelPath, color: CGColor, in ctx: CGContext) {
        guard !pixels.isEmpty else { return }
        ctx.setFillColor(color)
        ctx.addPath(pixels.cgPath)
        ctx.fillPath()
    }

    private static func fillMossbackSilk(
        _ pixels: MossbackPixelPath,
        baseColor: (r: CGFloat, g: CGFloat, b: CGFloat),
        alpha: CGFloat,
        in ctx: CGContext
    ) {
        fillMossbackPixels(pixels, color: mossbackSilkColor(baseColor, alpha: alpha), in: ctx)
    }


    private static func appendMossbackCocoon(
        at center: Vec2,
        radiusX: Double,
        radiusY: Double,
        body: inout MossbackPixelPath,
        outline: inout MossbackPixelPath
    ) {
        guard radiusX > 0, radiusY > 0 else { return }
        let cellSize = Double(MossbackPixelPath.cellSize)
        let minX = Int(floor((center.x - radiusX) / cellSize))
        let maxX = Int(ceil((center.x + radiusX) / cellSize))
        let minY = Int(floor((center.y - radiusY) / cellSize))
        let maxY = Int(ceil((center.y + radiusY) / cellSize))

        func ellipseDistanceSquared(x: Int, y: Int) -> Double {
            let nx = (Double(x) * cellSize - center.x) / radiusX
            let ny = (Double(y) * cellSize - center.y) / radiusY
            return nx * nx + ny * ny
        }

        for x in minX...maxX {
            for y in minY...maxY where ellipseDistanceSquared(x: x, y: y) <= 1.0 {
                body.addCell(x: x, y: y)
                if ellipseDistanceSquared(x: x - 1, y: y) > 1.0
                    || ellipseDistanceSquared(x: x + 1, y: y) > 1.0
                    || ellipseDistanceSquared(x: x, y: y - 1) > 1.0
                    || ellipseDistanceSquared(x: x, y: y + 1) > 1.0 {
                    outline.addCell(x: x, y: y)
                }
            }
        }
    }

    private static func drawMossbackWeb(sim: WorldSimulation, in ctx: CGContext, isDarkMode: Bool) {
        let web = sim.web
        let opacity = sim.settings.webOpacity
        let baseColor = silkBaseColor(for: sim, isDarkMode: isDarkMode)
        let anchorAlpha = CGFloat(Math2D.clamp(opacity * 0.68, min: 0.08, max: 0.92))
        let spokeAlpha = CGFloat(Math2D.clamp(opacity * 0.58, min: 0.08, max: 0.90))
        let spiralAlpha = CGFloat(Math2D.clamp(opacity * 0.26, min: 0.05, max: 0.60))

        var anchorPath = MossbackPixelPath()
        var spokePath = MossbackPixelPath()
        var spiralPath = MossbackPixelPath()
        var spiralBeadPath = MossbackPixelPath()
        var bridgePath = MossbackPixelPath()

        ctx.saveGState()
        ctx.setShouldAntialias(false)
        defer { ctx.restoreGState() }

        for strand in web.strands {
            guard strand.isActive else { continue }
            if strand.glow > 0.05 || abs(strand.vibrationAmp) > 0.25 { continue }
            let a = web.nodes[strand.a].position
            let b = web.nodes[strand.b].position
            let control = web.controlPoint(for: strand)

            if strand.kind == .spiral {
                let chord = a.distance(to: b)
                let curveLength = chord + a.distance(to: control) + control.distance(to: b)
                let beadCount = max(1, Int(ceil(curveLength / 13.0)))
                for beadIndex in 0...beadCount {
                    let t = Double(beadIndex) / Double(beadCount)
                    let oneMinusT = 1.0 - t
                    let point = a * (oneMinusT * oneMinusT) + control * (2.0 * oneMinusT * t) + b * (t * t)
                    spiralBeadPath.addCell(at: point)
                }
            }

            switch strand.kind {
            case .anchor:
                anchorPath.addCurve(from: a, control: control, to: b)
            case .spoke:
                spokePath.addCurve(from: a, control: control, to: b)
            case .spiral:
                spiralPath.addCurve(from: a, control: control, to: b)
            case .bridge:
                bridgePath.addCurve(from: a, control: control, to: b)
            }
        }

        spokePath.subtract([anchorPath])
        bridgePath.subtract([anchorPath, spokePath])
        spiralPath.subtract([anchorPath, spokePath, bridgePath])
        spiralBeadPath.subtract([anchorPath, spokePath, bridgePath, spiralPath])

        fillMossbackSilk(anchorPath, baseColor: baseColor, alpha: anchorAlpha, in: ctx)
        fillMossbackSilk(spokePath, baseColor: baseColor, alpha: spokeAlpha, in: ctx)
        if !spiralPath.isEmpty {
            fillMossbackSilk(spiralPath, baseColor: baseColor, alpha: spiralAlpha, in: ctx)
            fillMossbackPixels(
                spiralBeadPath,
                color: mossbackSilkColor(baseColor, alpha: CGFloat(0.24 * opacity)),
                in: ctx
            )
        }
        fillMossbackSilk(bridgePath, baseColor: baseColor, alpha: spokeAlpha * 0.9, in: ctx)

        if web.hasStabilimentum && web.builtStrandCount > 18 {
            let hub = web.hubPosition
            let diagonal = sim.settings.homeCorner.inwardDiagonal
            let perpendicular = diagonal.perpendicular()
            var stabilimentumPath = MossbackPixelPath()
            var previousPoint: Vec2?
            for i in -5...5 {
                let along = Double(i) * 4.2
                let zig = i % 2 == 0 ? -3.0 : 3.0
                let point = hub + diagonal * along + perpendicular * zig
                if let previous = previousPoint {
                    stabilimentumPath.addLine(from: previous, to: point)
                }
                previousPoint = point
            }
            fillMossbackPixels(
                stabilimentumPath,
                color: mossbackSilkColor(baseColor, alpha: CGFloat(opacity * 0.58)),
                in: ctx
            )
        }

        if opacity > 0.35 {
            var activeNodes = Array(repeating: false, count: web.nodes.count)
            for strand in web.strands where strand.isActive {
                if strand.a < activeNodes.count { activeNodes[strand.a] = true }
                if strand.b < activeNodes.count { activeNodes[strand.b] = true }
            }
            let isMorning = MainActor.assumeIsolated { isMorningHour() }
            let strideStep = isMorning ? 4 : 7
            var dewPath = MossbackPixelPath()
            for node in web.nodes where !node.isPinned && !node.isHub && node.id < activeNodes.count && activeNodes[node.id] && node.id % strideStep == 0 {
                dewPath.addCell(at: node.position)
            }
            fillMossbackPixels(
                dewPath,
                color: CGColor(
                    srgbRed: 0.94,
                    green: 0.98,
                    blue: 1.0,
                    alpha: CGFloat(opacity * (isMorning ? 0.44 : 0.28))
                ),
                in: ctx
            )
        }

        // Molts are bodies rather than silk, so retain their smooth rendering.
        let scale = CGFloat(sim.settings.sizeScale)
        ctx.saveGState()
        ctx.setShouldAntialias(true)
        for molt in web.shedMolts {
            let alpha = Math2D.clamp(molt.life / molt.maxLife, min: 0, max: 1) * 0.38
            ctx.saveGState()
            ctx.translateBy(x: molt.position.x, y: molt.position.y)
            ctx.rotate(by: CGFloat(molt.heading))
            ctx.scaleBy(x: scale, y: scale)
            ctx.setStrokeColor(CGColor(srgbRed: 0.86, green: 0.88, blue: 0.92, alpha: CGFloat(alpha)))
            ctx.setLineWidth(0.9)
            ctx.strokeEllipse(in: CGRect(x: -11, y: -4.5, width: 10, height: 9))
            ctx.strokeEllipse(in: CGRect(x: -2, y: -3.5, width: 7, height: 7))
            ctx.restoreGState()
        }
        ctx.restoreGState()

        for cocoon in web.cachedCocoons {
            let fade = Math2D.clamp(cocoon.life / 30.0, min: 0.2, max: 1.0)
            let radius = cocoon.radius * sim.settings.sizeScale
            var bodyPath = MossbackPixelPath()
            var outlinePath = MossbackPixelPath()
            appendMossbackCocoon(
                at: cocoon.position,
                radiusX: radius,
                radiusY: radius * 0.72,
                body: &bodyPath,
                outline: &outlinePath
            )
            fillMossbackPixels(
                bodyPath,
                color: CGColor(srgbRed: 0.92, green: 0.94, blue: 0.96, alpha: CGFloat(0.85 * fade * opacity)),
                in: ctx
            )
            fillMossbackPixels(
                outlinePath,
                color: CGColor(srgbRed: 0.30, green: 0.33, blue: 0.38, alpha: CGFloat(0.45 * fade * opacity)),
                in: ctx
            )

            if !bodyPath.isEmpty {
                var windingPath = MossbackPixelPath()
                for offset in [-0.38, 0.0, 0.38] as [Double] {
                    windingPath.addLine(
                        from: Vec2(x: cocoon.position.x - radius, y: cocoon.position.y + offset * radius - radius * 0.72),
                        to: Vec2(x: cocoon.position.x + radius, y: cocoon.position.y + offset * radius + radius * 0.72)
                    )
                }
                ctx.saveGState()
                ctx.addPath(bodyPath.cgPath)
                ctx.clip()
                fillMossbackPixels(
                    windingPath,
                    color: CGColor(srgbRed: 0.36, green: 0.40, blue: 0.46, alpha: CGFloat(0.6 * fade * opacity)),
                    in: ctx
                )
                ctx.restoreGState()
            }

            if let nearest = web.nodes.min(by: { $0.position.distanceSquared(to: cocoon.position) < $1.position.distanceSquared(to: cocoon.position) }) {
                let threadAlpha = CGFloat(opacity * 0.55 * fade)
                let top = Vec2(x: cocoon.position.x, y: cocoon.position.y + radius * 0.72)
                var threadPath = MossbackPixelPath()
                threadPath.addLine(from: top, to: nearest.position)
                fillMossbackSilk(threadPath, baseColor: baseColor, alpha: threadAlpha, in: ctx)
            }
        }

        if !web.windowTethers.isEmpty {
            var tetherPath = MossbackPixelPath()
            for tether in web.windowTethers where tether.webNodeIndex < web.nodes.count {
                tetherPath.addLine(from: web.nodes[tether.webNodeIndex].position, to: tether.windowPoint)
            }
            fillMossbackSilk(
                tetherPath,
                baseColor: baseColor,
                alpha: CGFloat(opacity * 0.56),
                in: ctx
            )
        }
    }

    private static func drawMossbackLiveWeb(sim: WorldSimulation, in ctx: CGContext, isDarkMode: Bool) {
        let web = sim.web
        let opacity = sim.settings.webOpacity
        let baseColor = silkBaseColor(for: sim, isDarkMode: isDarkMode)
        let spiralWeight = 0.26

        ctx.saveGState()
        ctx.setShouldAntialias(false)
        defer { ctx.restoreGState() }

        for strand in web.strands where strand.isActive && (strand.glow > 0.05 || abs(strand.vibrationAmp) > 0.25) {
            let a = web.nodes[strand.a].position
            let b = web.nodes[strand.b].position
            let control = web.controlPoint(for: strand)
            let vibrationBoost = min(0.42, abs(strand.vibrationAmp) * 0.16)
            let glowBoost = strand.glow * 0.42 + vibrationBoost
            let alpha = CGFloat(Math2D.clamp(
                opacity * (strand.kind == .spiral ? spiralWeight : 0.65) + glowBoost,
                min: 0.08,
                max: 0.96
            ))
            var strandPath = MossbackPixelPath()
            strandPath.addCurve(from: a, control: control, to: b)
            fillMossbackSilk(strandPath, baseColor: baseColor, alpha: alpha, in: ctx)
        }

        for thread in web.danglingThreads {
            guard thread.anchorNode < web.nodes.count else { continue }
            let anchor = web.nodes[thread.anchorNode].position
            let fade = Math2D.clamp(thread.life / 7.0, min: 0, max: 1)
            var threadPath = MossbackPixelPath()
            threadPath.addLine(from: anchor, to: thread.tip)
            fillMossbackSilk(
                threadPath,
                baseColor: baseColor,
                alpha: CGFloat(opacity * 0.55 * fade),
                in: ctx
            )
        }
    }

    private static func drawMossbackSilkLine(
        from a: Vec2,
        to b: Vec2,
        sim: WorldSimulation,
        isDarkMode: Bool,
        in ctx: CGContext
    ) {
        let baseColor = silkBaseColor(for: sim, isDarkMode: isDarkMode)
        let alpha = CGFloat(Math2D.clamp(sim.settings.webOpacity * 0.62, min: 0.16, max: 0.88))
        var linePath = MossbackPixelPath()
        linePath.addLine(from: a, to: b)

        ctx.saveGState()
        ctx.setShouldAntialias(false)
        fillMossbackSilk(linePath, baseColor: baseColor, alpha: alpha, in: ctx)
        ctx.restoreGState()
    }
}
