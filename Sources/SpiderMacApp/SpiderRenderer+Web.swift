import AppKit
import CoreGraphics
import SpiderCore

extension SpiderRenderer {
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
        case .golden:
            return isDarkMode ? (0.98, 0.84, 0.42) : (0.68, 0.48, 0.14)
        case .cyan:
            return isDarkMode ? (0.45, 0.90, 1.0) : (0.14, 0.50, 0.68)
        case .crimson:
            return isDarkMode ? (1.0, 0.48, 0.54) : (0.68, 0.16, 0.22)
        case .natural:
            switch sim.settings.species {
            case .inkMinimal:
                return isDarkMode ? (0.86, 0.88, 0.92) : (0.14, 0.16, 0.20)
            case .radioactiveOrigin:
                return isDarkMode ? (0.76, 0.92, 1.0) : (0.34, 0.46, 0.62)
            case .suitSpider:
                return isDarkMode ? (0.95, 0.97, 1.0) : (0.24, 0.26, 0.32)
            case .orbWeaver, .jumpingSpider:
                return isDarkMode ? (0.90, 0.93, 0.97) : (0.38, 0.41, 0.46)
            }
        }
    }

    static func drawWeb(sim: WorldSimulation, in ctx: CGContext, isDarkMode: Bool) {
        let web = sim.web
        let opacity = sim.settings.webOpacity
        guard opacity > 0.01 else { return }

        let baseColor = silkBaseColor(for: sim, isDarkMode: isDarkMode)

        // Batch still strands by kind; one path each is much faster than one per strand.
        let anchorAlpha = CGFloat(Math2D.clamp(opacity * 0.68, min: 0.08, max: 0.92))
        let spokeAlpha = CGFloat(Math2D.clamp(opacity * 0.58, min: 0.08, max: 0.90))
        let spiralAlpha = CGFloat(Math2D.clamp(opacity * 0.44, min: 0.08, max: 0.85))
        let spokeWidth: CGFloat = 0.85
        let spiralWidth = spokeWidth * 0.70

        let anchorPath = CGMutablePath()
        let spokePath = CGMutablePath()
        let spiralPath = CGMutablePath()
        let spiralBeadPath = CGMutablePath()
        let bridgePath = CGMutablePath()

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

        if !anchorPath.isEmpty {
            ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: anchorAlpha))
            ctx.setLineWidth(1.1)
            ctx.saveGState()
            ctx.setStrokeColor(silkHaloColor)
            ctx.setAlpha(anchorAlpha * 0.26)
            ctx.setLineWidth(2.2)
            ctx.addPath(anchorPath)
            ctx.strokePath()
            ctx.restoreGState()
            ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: anchorAlpha))
            ctx.setLineWidth(1.1)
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
            ctx.setLineWidth(0.95)
            ctx.saveGState()
            ctx.setStrokeColor(silkHaloColor)
            ctx.setAlpha(spokeAlpha * 0.9 * 0.26)
            ctx.setLineWidth(2.05)
            ctx.addPath(bridgePath)
            ctx.strokePath()
            ctx.restoreGState()
            ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: spokeAlpha * 0.9))
            ctx.setLineWidth(0.95)
            ctx.addPath(bridgePath)
            ctx.strokePath()
        }

        // The Orb Weaver's zig-zag through the hub.
        if web.hasStabilimentum && web.builtStrandCount > 18 {
            let hub = web.hubPosition
            let diag = sim.settings.homeCorner.inwardDiagonal
            let perp = diag.perpendicular()
            ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: CGFloat(opacity * 0.58)))
            ctx.setLineWidth(1.35)
            ctx.beginPath()
            for i in -5...5 {
                let along = Double(i) * 4.2
                let zig = (i % 2 == 0 ? -3.0 : 3.0)
                let pt = hub + diag * along + perp * zig
                if i == -5 {
                    ctx.move(to: CGPoint(x: pt.x, y: pt.y))
                } else {
                    ctx.addLine(to: CGPoint(x: pt.x, y: pt.y))
                }
            }
            ctx.strokePath()
        }

        // A few dew glints, more between 5 and 10 in the morning.
        if opacity > 0.35 && sim.settings.species != .inkMinimal {
            let isMorning = MainActor.assumeIsolated { isMorningHour() }
            let dewPath = CGMutablePath()
            let strideStep = isMorning ? 4 : 7
            let r: CGFloat = isMorning ? 1.55 : 1.25
            for node in web.nodes where !node.isPinned && !node.isHub && (node.id % strideStep == 0) {
                dewPath.addEllipse(in: CGRect(x: node.position.x - r, y: node.position.y - r, width: r * 2, height: r * 2))
            }
            if !dewPath.isEmpty {
                let dewColor: CGColor = sim.settings.species == .radioactiveOrigin
                    ? CGColor(srgbRed: 0.25, green: 0.88, blue: 1.0, alpha: CGFloat(opacity * 0.42))
                    : CGColor(srgbRed: 0.94, green: 0.98, blue: 1.0, alpha: CGFloat(opacity * (isMorning ? 0.44 : 0.28)))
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
            ctx.setStrokeColor(CGColor(srgbRed: 0.86, green: 0.88, blue: 0.92, alpha: CGFloat(alpha)))
            ctx.setLineWidth(0.9)
            ctx.strokeEllipse(in: CGRect(x: -11, y: -4.5, width: 10, height: 9))
            ctx.strokeEllipse(in: CGRect(x: -2, y: -3.5, width: 7, height: 7))
            ctx.restoreGState()
        }

        for cocoon in web.cachedCocoons {
            let fade = Math2D.clamp(cocoon.life / 30.0, min: 0.2, max: 1.0)
            ctx.setFillColor(CGColor(srgbRed: 0.92, green: 0.94, blue: 0.96, alpha: CGFloat(0.85 * fade * opacity)))
            let r = CGFloat(cocoon.radius)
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
        let baseColor = silkBaseColor(for: sim, isDarkMode: isDarkMode)
        let spokeWidth: CGFloat = 0.85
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

    static func drawSilkLine(from a: Vec2, to b: Vec2, sim: WorldSimulation, isDarkMode: Bool, in ctx: CGContext) {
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
}
