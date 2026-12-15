import AppKit
import CoreGraphics
import SpiderCore

extension SpiderRenderer {
    static func drawBugs(sim: WorldSimulation, in ctx: CGContext) {
        let s = CGFloat(sim.settings.sizeScale)
        for piece in sim.bugs.debris { drawDebris(piece, scale: s, in: ctx) }
        for bug in sim.bugs.bugs {
            ctx.saveGState()
            ctx.translateBy(x: bug.position.x, y: bug.position.y)
            ctx.scaleBy(x: s, y: s)
            var rotation = bug.heading
            switch bug.state {
            case .wrapped:
                // Struggles less and less.
                let kick = CGFloat(bug.exertion) * 1.3
                ctx.translateBy(x: CGFloat(sin(bug.wingPhase * 0.9)) * kick, y: CGFloat(cos(bug.wingPhase * 0.7)) * kick)
            case .eaten(let progress):
                // Drained a little at a time.
                let left = CGFloat(1.0 - progress * 0.5)
                ctx.scaleBy(x: left, y: left)
                rotation += bug.roll * 1.4
            default:
                break
            }
            ctx.rotate(by: CGFloat(rotation))
            drawBugBody(bug, time: sim.elapsedTime, in: ctx)
            if bug.silk > 0 { drawSilkWrap(bug: bug, in: ctx) }
            if bug.kind == .firefly { drawFireflyGlow(bug, in: ctx) }
            ctx.restoreGState()
        }
    }

    // MARK: - Bug bodies, all facing +X

    private static let bugDark = CGColor(srgbRed: 0.10, green: 0.09, blue: 0.09, alpha: 0.96)
    private static let bugLeg = CGColor(srgbRed: 0.16, green: 0.13, blue: 0.12, alpha: 0.9)
    private static let clearWing = CGColor(srgbRed: 0.80, green: 0.88, blue: 0.96, alpha: 0.50)
    private static let wingVein = CGColor(srgbRed: 0.35, green: 0.42, blue: 0.50, alpha: 0.55)
    private static let mothWing = CGColor(srgbRed: 0.80, green: 0.73, blue: 0.60, alpha: 0.96)
    private static let mothHindWing = CGColor(srgbRed: 0.70, green: 0.62, blue: 0.50, alpha: 0.96)
    private static let mothMark = CGColor(srgbRed: 0.42, green: 0.33, blue: 0.25, alpha: 0.85)
    private static let mothBody = CGColor(srgbRed: 0.50, green: 0.41, blue: 0.31, alpha: 1)
    private static let monarch = CGColor(srgbRed: 0.95, green: 0.52, blue: 0.13, alpha: 0.97)
    private static let beeYellow = CGColor(srgbRed: 0.97, green: 0.78, blue: 0.16, alpha: 1)
    private static let beeWhite = CGColor(srgbRed: 0.96, green: 0.94, blue: 0.88, alpha: 1)
    private static let ladybugRed = CGColor(srgbRed: 0.86, green: 0.15, blue: 0.13, alpha: 1)
    private static let dragonBlue = CGColor(srgbRed: 0.13, green: 0.62, blue: 0.78, alpha: 1)
    private static let beetleGold = CGColor(srgbRed: 0.88, green: 0.67, blue: 0.14, alpha: 1)
    private static let beetleShine = CGColor(srgbRed: 1.0, green: 0.95, blue: 0.70, alpha: 0.9)
    private static let fireflyShell = CGColor(srgbRed: 0.20, green: 0.16, blue: 0.14, alpha: 1)
    private static let fireflyHead = CGColor(srgbRed: 0.86, green: 0.42, blue: 0.28, alpha: 1)
    private static let huskColor = CGColor(srgbRed: 0.45, green: 0.38, blue: 0.30, alpha: 1)
    private static let silkWrapColor = CGColor(srgbRed: 0.93, green: 0.94, blue: 0.96, alpha: 1)

    private static func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
        CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h)
    }

    /// Three legs a side, kicking while it struggles.
    private static func drawBugLegs(_ bug: DesktopBug, front: CGFloat, back: CGFloat, reach: CGFloat, width: CGFloat, in ctx: CGContext) {
        guard bug.silk < 0.5 else { return }
        var kick: CGFloat = 0
        if case .trapped = bug.state { kick = CGFloat(bug.exertion) }
        ctx.beginPath()
        for pair in 0..<3 {
            let x = front + (back - front) * CGFloat(pair) / 2
            for side in [-1.0, 1.0] as [CGFloat] {
                let swing = CGFloat(sin(bug.wanderPhase * 5.0 + Double(pair) * 2.1 + Double(side))) * kick * 0.9
                let lean = (1 - CGFloat(pair)) * reach * 0.42 + swing
                ctx.move(to: CGPoint(x: x, y: 0))
                ctx.addLine(to: CGPoint(x: x + lean * 0.5, y: side * reach * 0.68))
                ctx.addLine(to: CGPoint(x: x + lean * 1.1, y: side * reach))
            }
        }
        ctx.setStrokeColor(bugLeg)
        ctx.setLineWidth(width)
        ctx.strokePath()
    }

    private static func drawAntennae(x: CGFloat, length: CGFloat, spread: CGFloat, width: CGFloat = 0.45, in ctx: CGContext) {
        ctx.beginPath()
        for side in [-1.0, 1.0] as [CGFloat] {
            ctx.move(to: CGPoint(x: x, y: side * 0.4))
            ctx.addQuadCurve(to: CGPoint(x: x + length, y: side * spread), control: CGPoint(x: x + length * 0.6, y: side * spread * 0.3))
        }
        ctx.setStrokeColor(bugLeg)
        ctx.setLineWidth(width)
        ctx.strokePath()
    }

    /// One pair of realistic translucent veined wings. `spread` narrows them as they beat or fold.
    private static func drawWings(x: CGFloat, length: CGFloat, width: CGFloat, sweep: CGFloat, spread: CGFloat, color: CGColor, veins: Bool = false, pterostigma: Bool = false, in ctx: CGContext) {
        for side in [-1.0, 1.0] as [CGFloat] {
            ctx.saveGState()
            ctx.translateBy(x: x, y: side * 0.6)
            ctx.rotate(by: side * (.pi / 2 + sweep + (1 - spread) * (.pi / 2 - sweep) * 0.85))
            let wp = CGMutablePath()
            wp.move(to: .zero)
            wp.addCurve(to: CGPoint(x: length, y: 0.15), control1: CGPoint(x: length * 0.34, y: width * 0.68), control2: CGPoint(x: length * 0.86, y: width * 0.56))
            wp.addCurve(to: .zero, control1: CGPoint(x: length * 0.82, y: -width * 0.54), control2: CGPoint(x: length * 0.30, y: -width * 0.62))
            ctx.setFillColor(color)
            ctx.addPath(wp)
            ctx.fillPath()
            ctx.setStrokeColor(wingVein)
            ctx.setLineWidth(0.38)
            ctx.addPath(wp)
            ctx.strokePath()
            if veins {
                ctx.beginPath()
                ctx.move(to: .zero)
                ctx.addLine(to: CGPoint(x: length * 0.92, y: 0.1))
                ctx.move(to: CGPoint(x: length * 0.35, y: 0.05))
                ctx.addLine(to: CGPoint(x: length * 0.72, y: width * 0.36))
                ctx.setStrokeColor(wingVein)
                ctx.setLineWidth(0.30)
                ctx.strokePath()
            }
            if pterostigma {
                ctx.setFillColor(CGColor(srgbRed: 0.14, green: 0.22, blue: 0.26, alpha: 0.85))
                ctx.fill(CGRect(x: length * 0.72, y: width * 0.16, width: length * 0.13, height: width * 0.22))
            }
            ctx.restoreGState()
        }
    }

    /// Broad scaled wings (Emperor Moth with tailed hindwings & ringed eyespots, or Monarch Butterfly with dark venation & white margin pearls).
    private static func drawScaledWings(spread: CGFloat, isMonarch: Bool, size: CGFloat, in ctx: CGContext) {
        let foreColor = isMonarch ? monarch : mothWing
        let hindColor = isMonarch ? CGColor(srgbRed: 0.94, green: 0.58, blue: 0.16, alpha: 0.96) : mothHindWing
        for side in [-1.0, 1.0] as [CGFloat] {
            ctx.saveGState()
            ctx.scaleBy(x: size, y: side * size * max(0.16, spread))
            let hindPath = CGMutablePath()
            hindPath.move(to: CGPoint(x: -0.2, y: 0.4))
            if isMonarch {
                hindPath.addCurve(to: CGPoint(x: -5.4, y: 4.6), control1: CGPoint(x: -0.4, y: 5.6), control2: CGPoint(x: -3.6, y: 6.8))
                hindPath.addQuadCurve(to: CGPoint(x: -0.2, y: 0.4), control: CGPoint(x: -4.4, y: 0.8))
            } else {
                // Luna/Emperor graceful hindwing tail
                hindPath.addCurve(to: CGPoint(x: -2.8, y: 5.4), control1: CGPoint(x: -0.4, y: 3.8), control2: CGPoint(x: -1.4, y: 6.0))
                hindPath.addCurve(to: CGPoint(x: -6.8, y: 3.4), control1: CGPoint(x: -4.8, y: 5.0), control2: CGPoint(x: -6.2, y: 4.4))
                hindPath.addQuadCurve(to: CGPoint(x: -0.2, y: 0.4), control: CGPoint(x: -4.4, y: 1.4))
            }
            hindPath.closeSubpath()

            let forePath = CGMutablePath()
            forePath.move(to: CGPoint(x: 1.8, y: 0.4))
            forePath.addQuadCurve(to: CGPoint(x: 3.8, y: 8.2), control: CGPoint(x: 5.2, y: 4.2))
            forePath.addQuadCurve(to: CGPoint(x: -1.8, y: 5.8), control: CGPoint(x: 0.4, y: 8.2))
            forePath.addQuadCurve(to: CGPoint(x: 1.8, y: 0.4), control: CGPoint(x: -0.6, y: 2.2))
            forePath.closeSubpath()

            for (path, color) in [(hindPath, hindColor), (forePath, foreColor)] {
                ctx.addPath(path)
                ctx.setFillColor(color)
                ctx.setStrokeColor(isMonarch ? bugDark : mothMark)
                ctx.setLineWidth(isMonarch ? 0.78 : 0.40)
                ctx.drawPath(using: .fillStroke)
            }

            if isMonarch {
                // Dark Monarch wing venation + crisp white margin pearls
                ctx.setStrokeColor(bugDark)
                ctx.setLineWidth(0.36)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: 1.2, y: 0.6)); ctx.addLine(to: CGPoint(x: 2.8, y: 6.8))
                ctx.move(to: CGPoint(x: 0.4, y: 0.5)); ctx.addLine(to: CGPoint(x: 0.4, y: 6.4))
                ctx.move(to: CGPoint(x: -0.5, y: 0.5)); ctx.addLine(to: CGPoint(x: -3.6, y: 4.4))
                ctx.strokePath()
                ctx.setFillColor(beeWhite)
                for pt in [CGPoint(x: 3.3, y: 7.4), CGPoint(x: 1.8, y: 7.2), CGPoint(x: 0.1, y: 6.4), CGPoint(x: -4.8, y: 4.2)] {
                    ctx.fillEllipse(in: oval(pt.x, pt.y, 0.72, 0.72))
                }
            } else {
                // Natural ringed moth eyespot + subtle submarginal dark band
                ctx.setFillColor(CGColor(srgbRed: 0.28, green: 0.20, blue: 0.15, alpha: 0.92))
                ctx.fillEllipse(in: oval(1.1, 4.4, 1.75, 1.75))
                ctx.setFillColor(CGColor(srgbRed: 0.84, green: 0.66, blue: 0.36, alpha: 0.95))
                ctx.fillEllipse(in: oval(1.1, 4.4, 1.05, 1.05))
                ctx.setFillColor(CGColor(srgbRed: 0.18, green: 0.13, blue: 0.10, alpha: 0.95))
                ctx.fillEllipse(in: oval(1.1, 4.4, 0.48, 0.48))
            }
            ctx.restoreGState()
        }
    }

    private static func drawBugBody(_ bug: DesktopBug, time: Double, in ctx: CGContext) {
        let effort = CGFloat(bug.exertion)
        let beat = CGFloat(0.5 + 0.5 * cos(bug.wingPhase))
        let folded = 1 - CGFloat(min(1, bug.silk * 1.3))
        let broad = (1 - effort * 0.75 * beat) * (0.55 + 0.45 * effort) * folded
        let quick = (0.72 + 0.28 * beat) * (0.35 + 0.65 * effort) * folded

        // Subtle soft contact shadow under each bug
        ctx.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.16))
        ctx.fillEllipse(in: oval(-0.5, -1.2, 7.5, 5.0))

        switch bug.kind {
        case .gnat:
            drawBugLegs(bug, front: 0.9, back: -1.0, reach: 3.1, width: 0.28, in: ctx)
            if bug.hasWings { drawWings(x: 0.2, length: 4.4, width: 1.5, sweep: 0.52, spread: quick, color: clearWing, veins: true, in: ctx) }
            ctx.setFillColor(gnatBodyColor)
            ctx.fillEllipse(in: oval(-1.6, 0, 3.8, 1.35))
            ctx.fillEllipse(in: oval(0.8, 0, 2.0, 1.85))
            ctx.fillEllipse(in: oval(2.2, 0, 1.25, 1.15))
            drawAntennae(x: 2.6, length: 1.4, spread: 1.1, width: 0.25, in: ctx)

        case .mosquito:
            drawBugLegs(bug, front: 1.3, back: -1.4, reach: 6.6, width: 0.32, in: ctx)
            if bug.hasWings { drawWings(x: 0.5, length: 6.2, width: 1.35, sweep: 0.52, spread: quick, color: clearWing, veins: true, in: ctx) }
            // Banded needle abdomen
            ctx.setFillColor(bugDark)
            ctx.fillEllipse(in: oval(-2.8, 0, 6.0, 1.4))
            ctx.setFillColor(CGColor(srgbRed: 0.84, green: 0.80, blue: 0.74, alpha: 0.80))
            for bx in [-4.4, -3.2, -2.0, -0.8] as [CGFloat] {
                ctx.fill(CGRect(x: bx, y: -0.6, width: 0.45, height: 1.2))
            }
            // Slender crimson-brown proboscis
            ctx.setStrokeColor(CGColor(srgbRed: 0.58, green: 0.24, blue: 0.22, alpha: 0.95))
            ctx.setLineWidth(0.42)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: 2.8, y: 0))
            ctx.addLine(to: CGPoint(x: 6.0, y: 0))
            ctx.strokePath()
            drawAntennae(x: 2.8, length: 1.8, spread: 1.4, width: 0.26, in: ctx)
            ctx.setFillColor(bugLeg)
            ctx.fillEllipse(in: oval(0.8, 0, 2.5, 2.1))
            ctx.fillEllipse(in: oval(2.4, 0, 1.3, 1.2))

        case .moth:
            if bug.hasWings { drawScaledWings(spread: broad, isMonarch: false, size: 0.95, in: ctx) }
            ctx.setFillColor(CGColor(srgbRed: 0.36, green: 0.29, blue: 0.22, alpha: 1))
            ctx.fillEllipse(in: oval(-2.2, 0, 6.2, 2.4))
            ctx.setFillColor(mothBody)
            ctx.fillEllipse(in: oval(1.3, 0, 3.4, 3.1))
            drawAntennae(x: 2.9, length: 2.8, spread: 2.1, width: 0.72, in: ctx)

        case .butterfly:
            if bug.hasWings { drawScaledWings(spread: broad, isMonarch: true, size: 1.15, in: ctx) }
            ctx.setFillColor(bugDark)
            ctx.fillEllipse(in: oval(-2.0, 0, 6.6, 1.45))
            ctx.fillEllipse(in: oval(1.8, 0, 2.9, 1.85))
            drawAntennae(x: 3.0, length: 3.9, spread: 1.9, width: 0.38, in: ctx)
            ctx.fillEllipse(in: oval(6.9, 1.9, 0.8, 0.8))
            ctx.fillEllipse(in: oval(6.9, -1.9, 0.8, 0.8))

        case .ladybug:
            drawBugLegs(bug, front: 2.0, back: -2.0, reach: 4.5, width: 0.48, in: ctx)
            let open = bug.state == .flying || bug.state == .dragged
            if open { drawWings(x: 0.4, length: 7.0, width: 2.4, sweep: 0.35, spread: quick, color: clearWing, veins: true, in: ctx) }
            ctx.setFillColor(bugDark)
            ctx.fillEllipse(in: oval(3.1, 0, 2.6, 3.8))
            if open { ctx.fillEllipse(in: oval(-0.6, 0, 6.2, 4.2)) }
            for side in [-1.0, 1.0] as [CGFloat] {
                ctx.saveGState()
                ctx.translateBy(x: 2.2, y: side * 0.14)
                if open { ctx.rotate(by: -side * 0.75) }
                ctx.scaleBy(x: 1, y: side)
                ctx.beginPath()
                ctx.move(to: .zero)
                ctx.addCurve(to: CGPoint(x: -6.6, y: 0), control1: CGPoint(x: -0.4, y: 4.5), control2: CGPoint(x: -5.8, y: 4.7))
                ctx.closePath()
                ctx.setFillColor(ladybugRed)
                ctx.fillPath()
                ctx.setFillColor(bugDark)
                ctx.fillEllipse(in: oval(-1.6, 1.8, 1.15, 1.15))
                ctx.fillEllipse(in: oval(-4.2, 1.7, 1.25, 1.25))
                ctx.fillEllipse(in: oval(-2.9, 0.8, 1.0, 1.0))
                if side < 0 {
                    // Glossy curved lacquer highlight
                    ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.34))
                    ctx.fillEllipse(in: oval(-2.4, 2.4, 2.6, 1.1))
                }
                ctx.restoreGState()
            }
            ctx.setFillColor(beeWhite)
            ctx.fillEllipse(in: oval(3.5, 1.25, 0.82, 0.88))
            ctx.fillEllipse(in: oval(3.5, -1.25, 0.82, 0.88))

        case .dragonfly:
            if bug.hasWings {
                drawWings(x: 1.8, length: 10.4, width: 2.1, sweep: -0.10 + 0.14 * beat * effort, spread: 0.4 + 0.6 * folded, color: clearWing, veins: true, pterostigma: true, in: ctx)
                drawWings(x: 0.2, length: 9.4, width: 2.4, sweep: 0.28 - 0.14 * beat * effort, spread: 0.4 + 0.6 * folded, color: clearWing, veins: true, pterostigma: true, in: ctx)
            }
            // Segmented metallic blue-green tail tapering toward tip
            for seg in 0..<6 {
                let sx = -1.6 - CGFloat(seg) * 1.6
                let sw = max(0.85, 1.65 - CGFloat(seg) * 0.12)
                ctx.setFillColor(seg % 2 == 0 ? dragonBlue : CGColor(srgbRed: 0.08, green: 0.36, blue: 0.48, alpha: 1))
                ctx.fillEllipse(in: oval(sx, 0, 1.8, sw))
            }
            ctx.setFillColor(CGColor(srgbRed: 0.12, green: 0.46, blue: 0.48, alpha: 1))
            ctx.fillEllipse(in: oval(1.3, 0, 4.4, 2.8))
            // Glossy wrap-around emerald-cyan compound eyes
            for side in [-1.0 as CGFloat, 1.0 as CGFloat] {
                ctx.setFillColor(CGColor(srgbRed: 0.14, green: 0.62, blue: 0.66, alpha: 1))
                ctx.fillEllipse(in: oval(3.9, side * 0.92, 1.9, 1.8))
                ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.45))
                ctx.fillEllipse(in: oval(4.3, side * 0.72, 0.55, 0.55))
            }

        case .bumblebee:
            drawBugLegs(bug, front: 2.0, back: -1.6, reach: 4.5, width: 0.50, in: ctx)
            ctx.setFillColor(beeWhite)
            ctx.fillEllipse(in: oval(-4.2, 0, 3.2, 3.8))
            ctx.setFillColor(bugDark)
            ctx.fillEllipse(in: oval(-2.6, 0, 4.0, 5.2))
            ctx.setFillColor(CGColor(srgbRed: 0.90, green: 0.70, blue: 0.18, alpha: 1))
            ctx.fillEllipse(in: oval(-1.2, 0, 3.0, 5.5))
            ctx.setFillColor(bugDark)
            ctx.fillEllipse(in: oval(0.6, 0, 3.4, 5.2))
            ctx.setFillColor(CGColor(srgbRed: 0.86, green: 0.64, blue: 0.18, alpha: 1))
            ctx.fillEllipse(in: oval(2.3, 0, 2.9, 4.6))
            ctx.setFillColor(bugDark)
            ctx.fillEllipse(in: oval(4.2, 0, 2.2, 2.7))
            if bug.hasWings {
                drawWings(x: 1.2, length: 6.4, width: 2.3, sweep: 0.42, spread: quick, color: clearWing, veins: true, in: ctx)
                drawWings(x: 0.2, length: 4.4, width: 1.8, sweep: 0.80, spread: quick, color: clearWing, in: ctx)
            }
            drawAntennae(x: 5.0, length: 1.9, spread: 1.6, width: 0.40, in: ctx)

        case .goldenBeetle:
            let glint = CGFloat(0.72 + 0.28 * sin(time * 3.0))
            drawBugLegs(bug, front: 2.6, back: -2.2, reach: 5.2, width: 0.62, in: ctx)
            if bug.state == .flying { drawWings(x: 0.6, length: 8.0, width: 2.8, sweep: 0.4, spread: quick, color: clearWing, veins: true, in: ctx) }
            // Curved scarab mandibles
            ctx.setStrokeColor(CGColor(srgbRed: 0.86, green: 0.68, blue: 0.24, alpha: 1))
            ctx.setLineWidth(0.55)
            for side in [-1.0 as CGFloat, 1.0 as CGFloat] {
                ctx.beginPath()
                ctx.move(to: CGPoint(x: 5.4, y: side * 0.9))
                ctx.addQuadCurve(to: CGPoint(x: 7.4, y: side * 0.4), control: CGPoint(x: 6.6, y: side * 2.0))
                ctx.strokePath()
            }
            ctx.setFillColor(CGColor(srgbRed: 0.68, green: 0.48, blue: 0.12, alpha: 1))
            ctx.fillEllipse(in: oval(4.6, 0, 2.3, 2.6))
            ctx.setFillColor(beetleGold)
            ctx.fillEllipse(in: oval(2.8, 0, 3.4, 4.8))
            ctx.fillEllipse(in: oval(-1.6, 0, 8.2, 6.2))
            ctx.setStrokeColor(CGColor(srgbRed: 0.36, green: 0.22, blue: 0.04, alpha: 0.9))
            ctx.setLineWidth(0.45)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: 1.6, y: 0)); ctx.addLine(to: CGPoint(x: -5.6, y: 0))
            ctx.move(to: CGPoint(x: 1.7, y: -2.2)); ctx.addQuadCurve(to: CGPoint(x: 1.7, y: 2.2), control: CGPoint(x: 1.1, y: 0))
            ctx.strokePath()
            ctx.setFillColor(beetleShine.copy(alpha: 0.78 * glint) ?? beetleShine)
            ctx.fillEllipse(in: oval(-0.8, -1.6, 3.4, 1.25))

        case .glitchBug:
            // Realistic holographic micro-cicada with RGB chromatic split
            let jitter = CGFloat(sin(time * 36.0 + Double(bug.id)) * 0.9 * max(0.3, bug.exertion))
            let layers: [(CGFloat, CGFloat, CGColor)] = [
                (-0.7 + jitter, 0.3, CGColor(srgbRed: 0.95, green: 0.18, blue: 0.44, alpha: 0.58)),
                (0.7 - jitter * 0.5, -0.3, CGColor(srgbRed: 0.14, green: 0.86, blue: 0.96, alpha: 0.62)),
                (0, 0, CGColor(srgbRed: 0.84, green: 0.88, blue: 0.94, alpha: 0.92))
            ]
            for (dx, dy, col) in layers {
                ctx.saveGState()
                ctx.translateBy(x: dx, y: dy)
                if bug.hasWings {
                    for side in [-1.0 as CGFloat, 1.0 as CGFloat] {
                        let w = CGMutablePath()
                        w.move(to: CGPoint(x: 1.8, y: side * 0.8))
                        w.addLine(to: CGPoint(x: 3.4, y: side * 7.2 * max(0.25, quick)))
                        w.addLine(to: CGPoint(x: -2.4, y: side * 5.2 * max(0.25, quick)))
                        w.addLine(to: CGPoint(x: -3.2, y: side * 1.0))
                        w.closeSubpath()
                        ctx.setFillColor(col.copy(alpha: 0.18) ?? col)
                        ctx.addPath(w); ctx.fillPath()
                        ctx.setStrokeColor(col)
                        ctx.setLineWidth(0.55)
                        ctx.addPath(w); ctx.strokePath()
                    }
                }
                let core = CGMutablePath()
                core.move(to: CGPoint(x: 4.4, y: 0))
                core.addLine(to: CGPoint(x: 2.0, y: -1.9))
                core.addLine(to: CGPoint(x: -4.2, y: -1.4))
                core.addLine(to: CGPoint(x: -5.4, y: 0))
                core.addLine(to: CGPoint(x: -4.2, y: 1.4))
                core.addLine(to: CGPoint(x: 2.0, y: 1.9))
                core.closeSubpath()
                ctx.setFillColor(col)
                ctx.addPath(core); ctx.fillPath()
                ctx.restoreGState()
            }

        case .firefly:
            drawBugLegs(bug, front: 1.8, back: -1.0, reach: 3.6, width: 0.42, in: ctx)
            if bug.state == .flying { drawWings(x: 0.8, length: 6.0, width: 2.1, sweep: 0.48, spread: quick, color: clearWing, veins: true, in: ctx) }
            // Slender dark elytra with realistic ochre margin border
            ctx.setFillColor(fireflyShell)
            ctx.fillEllipse(in: oval(-1.3, 0, 7.2, 3.0))
            ctx.setStrokeColor(CGColor(srgbRed: 0.84, green: 0.62, blue: 0.28, alpha: 0.85))
            ctx.setLineWidth(0.45)
            ctx.strokeEllipse(in: oval(-1.3, 0, 7.2, 3.0))
            ctx.setFillColor(fireflyHead)
            ctx.fillEllipse(in: oval(2.5, 0, 2.2, 2.7))
            ctx.setFillColor(bugDark)
            ctx.fillEllipse(in: oval(2.6, 0, 1.0, 1.1))
            drawAntennae(x: 3.4, length: 2.5, spread: 1.7, width: 0.36, in: ctx)
        }
    }

    /// The lamp at the tail. It shows through the silk.
    private static func drawFireflyGlow(_ bug: DesktopBug, in ctx: CGContext) {
        var glow = bug.fireflyGlow
        if case .eaten(let progress) = bug.state { glow *= max(0, 1 - progress * 2.5) }
        let g = CGFloat(glow)
        ctx.setFillColor(CGColor(srgbRed: 0.86, green: 0.94, blue: 0.40, alpha: 0.35 + 0.65 * g))
        if bug.silk < 0.5 || g > 0.05 { ctx.fillEllipse(in: oval(-4.2, 0, 2.6, 2.4)) }
        guard g > 0.05 else { return }
        for (size, alpha) in [(18.0, 0.10), (11.0, 0.20), (6.0, 0.35)] as [(CGFloat, CGFloat)] {
            ctx.setFillColor(CGColor(srgbRed: 0.90, green: 0.96, blue: 0.35, alpha: alpha * g))
            ctx.fillEllipse(in: oval(-4.0, 0, size, size))
        }
    }

    /// Length and width of each bug once it is bundled up.
    private static func parcelSize(_ kind: BugKind) -> (length: CGFloat, width: CGFloat) {
        switch kind {
        case .gnat: return (4.4, 2.6)
        case .mosquito: return (8.0, 3.0)
        case .moth: return (10.4, 6.4)
        case .butterfly: return (11.5, 6.6)
        case .firefly: return (9.6, 5.0)
        case .ladybug: return (9.6, 7.4)
        case .dragonfly: return (17.0, 5.4)
        case .bumblebee: return (12.4, 7.8)
        case .goldenBeetle: return (12.8, 8.0)
        case .glitchBug: return (9.6, 7.6)
        }
    }

    /// Silk building up over the prey. The bands travel as it is rolled.
    private static func drawSilkWrap(bug: DesktopBug, in ctx: CGContext) {
        let size = parcelSize(bug.kind)
        let middle: CGFloat = bug.kind == .dragonfly ? -2.8 : -0.4
        let rx = size.length / 2 * CGFloat(0.94 + bug.silk * 0.10)
        let ry = size.width / 2 * CGFloat(0.94 + bug.silk * 0.10)
        let rect = oval(middle, 0, rx * 2, ry * 2)
        ctx.saveGState()
        ctx.setFillColor(silkWrapColor.copy(alpha: CGFloat(bug.silk * bug.silk * 0.9)) ?? silkWrapColor)
        ctx.fillEllipse(in: rect)

        ctx.addEllipse(in: rect)
        ctx.clip()
        ctx.beginPath()
        let bands = 2 + Int(bug.silk * 3.0)
        for i in 0..<bands {
            let across = (Double(i) / Double(bands) + bug.roll).truncatingRemainder(dividingBy: 1.0)
            let x = middle + rx * CGFloat(across * 2.0 - 1.0)
            ctx.move(to: CGPoint(x: x - rx * 0.30, y: -ry))
            ctx.addQuadCurve(to: CGPoint(x: x + rx * 0.30, y: ry), control: CGPoint(x: x + rx * 0.28, y: 0))
        }
        ctx.setStrokeColor(CGColor(srgbRed: 0.64, green: 0.67, blue: 0.73, alpha: 0.85))
        ctx.setLineWidth(0.6)
        ctx.strokePath()
        ctx.restoreGState()
    }

    private static func cubeBodyColor(_ kind: BugKind) -> CGColor {
        switch kind {
        case .gnat: return gnatBodyColor
        case .mosquito: return bugLeg
        case .moth: return mothBody
        case .butterfly: return monarch
        case .firefly: return fireflyShell
        case .ladybug: return ladybugRed
        case .dragonfly: return dragonBlue
        case .bumblebee: return beeYellow
        case .goldenBeetle: return beetleGold
        case .glitchBug: return CGColor(srgbRed: 0.10, green: 0.90, blue: 0.96, alpha: 0.92)
        }
    }

    private static func drawDebris(_ piece: BugDebris, scale: CGFloat, in ctx: CGContext) {
        let left = CGFloat(max(0, piece.life / piece.maxLife))
        ctx.saveGState()
        ctx.translateBy(x: piece.position.x, y: piece.position.y)
        ctx.scaleBy(x: scale, y: scale)
        if piece.kind != .cube && piece.kind != .stonePuff { ctx.rotate(by: CGFloat(piece.angle)) }
        ctx.setAlpha(min(1, left * 2.5))
        switch piece.kind {
        case .scale:
            ctx.setFillColor(piece.bug == .butterfly ? monarch : mothWing)
            ctx.fillEllipse(in: oval(0, 0, 1.5, 0.9))
        case .wing:
            let dragonfly = piece.bug == .dragonfly
            ctx.setFillColor(dragonfly ? clearWing : (piece.bug == .butterfly ? monarch : mothWing))
            // Tumbles edge on and flat.
            let tumble = CGFloat(0.35 + 0.65 * abs(cos(piece.life * 4.0)))
            ctx.fillEllipse(in: oval(0, 0, dragonfly ? 9.6 : 7.2, (dragonfly ? 2.4 : 4.6) * tumble))
        case .husk:
            let size = parcelSize(piece.bug)
            let rect = oval(0, 0, size.length * 0.46, size.width * 0.40)
            ctx.setFillColor(huskColor)
            ctx.fillEllipse(in: rect)
            if piece.silk > 0 {
                ctx.setFillColor(silkWrapColor.copy(alpha: CGFloat(piece.silk * 0.7)) ?? silkWrapColor)
                ctx.fillEllipse(in: rect)
            }
        case .drop:
            ctx.setFillColor(beeYellow)
            ctx.fillEllipse(in: oval(0, 0, 1.8, 1.8))
        case .puff:
            let r = 2.5 + (1 - left) * 7
            ctx.setFillColor(CGColor(srgbRed: 0.85, green: 0.78, blue: 0.55, alpha: 0.35))
            ctx.fillEllipse(in: oval(0, 0, r * 2, r * 2))
        case .cube:
            ctx.saveGState()
            ctx.setShouldAntialias(false)
            let size = 3.2 * left
            ctx.setFillColor(cubeBodyColor(piece.bug))
            ctx.fill(CGRect(x: -size / 2, y: -size / 2, width: size, height: size))
            ctx.restoreGState()
        case .stonePuff:
            ctx.saveGState()
            ctx.setShouldAntialias(false)
            ctx.setFillColor(CGColor(srgbRed: 0.48, green: 0.50, blue: 0.48, alpha: 0.65))
            ctx.fill(CGRect(x: -1.2, y: -1.2, width: 2.4, height: 2.4))
            ctx.restoreGState()
        }
        ctx.restoreGState()
    }

    @MainActor private static let venomDropletGradient: CGGradient = CGGradient(
        colorsSpace: sRGBSpace,
        colors: [
            CGColor(srgbRed: 0.96, green: 1.0, blue: 0.32, alpha: 0.96),
            CGColor(srgbRed: 0.62, green: 0.96, blue: 0.06, alpha: 0.92),
            CGColor(srgbRed: 0.12, green: 0.24, blue: 0.02, alpha: 0.94)
        ] as CFArray,
        locations: [0, 0.48, 1]
    )!

    @MainActor private static let venomMistGradient: CGGradient = CGGradient(
        colorsSpace: sRGBSpace,
        colors: [
            CGColor(srgbRed: 0.62, green: 0.96, blue: 0.06, alpha: 0.26),
            CGColor(srgbRed: 0.14, green: 0.32, blue: 0.02, alpha: 0)
        ] as CFArray,
        locations: [0, 1]
    )!

    /// Glistening translucent liquid acid-venom droplets and mist splatters for Acid Cyber.
    @MainActor static func drawVenom(agent: SpiderAgent, scale: Double = 1.0, in ctx: CGContext) {
        guard !agent.venomProjectiles.isEmpty || !agent.venomSplatters.isEmpty else { return }
        let s = CGFloat(scale)
        ctx.saveGState()
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)
        ctx.setLineCap(.round)

        for proj in agent.venomProjectiles {
            let p = proj.position
            let dir = proj.velocity.normalized
            let tailEnd = p - dir * Double(16.0 * s)
            ctx.setStrokeColor(CGColor(srgbRed: 0.62, green: 0.96, blue: 0.06, alpha: 0.36))
            ctx.setLineWidth(1.4 * s)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: tailEnd.x, y: tailEnd.y))
            ctx.addLine(to: CGPoint(x: p.x, y: p.y))
            ctx.strokePath()

            for step in [1, 2] {
                let tp = p - dir * Double(step * 6) * Double(s)
                let tr: CGFloat = (step == 1 ? 1.8 : 1.1) * s
                ctx.setFillColor(CGColor(srgbRed: 0.62, green: 0.96, blue: 0.06, alpha: step == 1 ? 0.76 : 0.48))
                ctx.fillEllipse(in: CGRect(x: CGFloat(tp.x) - tr, y: CGFloat(tp.y) - tr, width: tr * 2, height: tr * 2))
            }

            let r: CGFloat = 3.6 * s
            let pt = CGPoint(x: p.x, y: p.y)
            ctx.saveGState()
            ctx.addEllipse(in: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2))
            ctx.clip()
            ctx.drawRadialGradient(venomDropletGradient, startCenter: CGPoint(x: pt.x - r * 0.28, y: pt.y + r * 0.28), startRadius: 0.2, endCenter: pt, endRadius: r * 1.15, options: [])
            ctx.restoreGState()
            ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.88))
            ctx.fillEllipse(in: CGRect(x: pt.x - r * 0.42, y: pt.y + r * 0.12, width: r * 0.44, height: r * 0.44))
        }

        for splat in agent.venomSplatters {
            let a = CGFloat(Math2D.clamp(splat.life / max(0.01, splat.maxLife), min: 0, max: 1))
            let r = max(2.2, CGFloat(splat.radius) * 0.65) * s
            let pt = CGPoint(x: splat.position.x, y: splat.position.y)
            ctx.saveGState()
            ctx.setAlpha(a)
            ctx.drawRadialGradient(venomMistGradient, startCenter: pt, startRadius: 0.5, endCenter: pt, endRadius: r * 2.4, options: [])
            ctx.restoreGState()
            ctx.setFillColor(CGColor(srgbRed: 0.54, green: 0.88, blue: 0.05, alpha: 0.80 * a))
            ctx.fillEllipse(in: CGRect(x: pt.x - r, y: pt.y - r * 0.85, width: r * 2, height: r * 1.7))
            ctx.setFillColor(CGColor(srgbRed: 0.96, green: 1.0, blue: 0.42, alpha: 0.82 * a))
            ctx.fillEllipse(in: CGRect(x: pt.x - r * 0.35, y: pt.y + r * 0.1, width: r * 0.42, height: r * 0.38))
            for k in 0..<3 {
                let ang = CGFloat(k) * 2.1 + CGFloat(splat.radius)
                let dist = r * (1.35 + (1.0 - a) * 0.6)
                let dp = CGPoint(x: pt.x + cos(ang) * dist, y: pt.y + sin(ang) * dist)
                let dr = r * 0.28
                ctx.setFillColor(CGColor(srgbRed: 0.62, green: 0.96, blue: 0.06, alpha: 0.72 * a))
                ctx.fillEllipse(in: CGRect(x: dp.x - dr, y: dp.y - dr, width: dr * 2, height: dr * 2))
            }
        }

        ctx.restoreGState()
    }

    @MainActor static func drawFireflyLure(at pt: Vec2, time: Double, in ctx: CGContext) {
        let flicker = (sin(time * 9.0) + 0.5 * sin(time * 23.0)) / 1.5
        let outerR = CGFloat(26.0 * (1.0 + 0.08 * flicker))
        ctx.drawRadialGradient(
            fireflyGradient,
            startCenter: CGPoint(x: pt.x, y: pt.y),
            startRadius: 0,
            endCenter: CGPoint(x: pt.x, y: pt.y),
            endRadius: outerR,
            options: [.drawsAfterEndLocation]
        )
        ctx.setFillColor(CGColor(srgbRed: 1.0, green: 0.96, blue: 0.62, alpha: 0.95))
        ctx.fillEllipse(in: CGRect(x: pt.x - 3.0, y: pt.y - 3.0, width: 6.0, height: 6.0))
    }

    static func drawInkRipples(agent: SpiderAgent, in ctx: CGContext) {
        guard !agent.inkRipples.isEmpty else { return }
        for ripple in agent.inkRipples {
            let alpha = CGFloat(Math2D.clamp(ripple.life / ripple.maxLife, min: 0, max: 1))
            let r = CGFloat(ripple.radius)
            let base: CGColor
            switch agent.variantIndex {
            case 1: // Sumi Black
                base = CGColor(srgbRed: 0.05, green: 0.05, blue: 0.07, alpha: 1.0)
            case 2: // Gold Ink
                base = CGColor(srgbRed: 0.88, green: 0.72, blue: 0.34, alpha: 1.0)
            default: // White Mist
                base = CGColor(srgbRed: 0.92, green: 0.93, blue: 0.96, alpha: 1.0)
            }
            // Outer soft wash ring + inner fine ink ring
            ctx.setStrokeColor(base.copy(alpha: alpha * 0.28) ?? base)
            ctx.setLineWidth(1.9)
            ctx.strokeEllipse(in: CGRect(x: ripple.position.x - r, y: ripple.position.y - r, width: r * 2, height: r * 2))
            ctx.setStrokeColor(base.copy(alpha: alpha * 0.56) ?? base)
            ctx.setLineWidth(0.75)
            let ir = r * 0.78
            ctx.strokeEllipse(in: CGRect(x: ripple.position.x - ir, y: ripple.position.y - ir, width: ir * 2, height: ir * 2))
        }
    }

    /// Smooth, light 4-stage Phantom Warp animation (Phase Charge → Phase Slit Implosion → Gliding Rift Filament → Scanline Materialize).
    static func drawEnderParticles(agent: SpiderAgent, in ctx: CGContext) {
        let warp = agent.warpState
        let arrive = agent.warpArrivePulse
        guard warp != nil || arrive > 0.02 || !agent.enderParticles.isEmpty else { return }

        ctx.saveGState()
        ctx.setLineCap(.round)

        // 4-stage smooth warp choreography
        if let w = warp {
            if w.progress < 0 {
                // Stage 1: Light, smooth Phase Charge (delicate contracting violet-cyan halo)
                let charge = CGFloat(Math2D.smoothstep(Math2D.clamp(1.0 + w.progress * 3.0, min: 0, max: 1)))
                let c = CGPoint(x: agent.position.x, y: agent.position.y)
                let r = 24.0 - charge * 11.0
                ctx.setStrokeColor(CGColor(srgbRed: 0.72, green: 0.36, blue: 1.0, alpha: charge * 0.42))
                ctx.setLineWidth(1.1)
                ctx.strokeEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
                let dx = charge * 3.0
                ctx.setStrokeColor(CGColor(srgbRed: 0.24, green: 0.92, blue: 1.0, alpha: charge * 0.28))
                ctx.setLineWidth(0.85)
                ctx.strokeEllipse(in: CGRect(x: c.x - dx - r * 0.72, y: c.y - r * 0.72, width: r * 1.44, height: r * 1.44))
            } else {
                // Stage 2: Smooth departure phase-slit implosion (progress 0.0 -> 0.42)
                if w.progress < 0.42 {
                    let u = CGFloat(w.progress / 0.42)
                    let inv = 1.0 - CGFloat(Math2D.smoothstep(Double(u)))
                    let c = CGPoint(x: w.start.x, y: w.start.y)
                    let slitH = 26.0 * inv + 3.0
                    let slitW = max(1.0, 2.8 * inv)
                    if let g = CGGradient(
                        colorsSpace: sRGBSpace,
                        colors: [
                            CGColor(srgbRed: 0.96, green: 0.92, blue: 1.0, alpha: inv * 0.55),
                            CGColor(srgbRed: 0.68, green: 0.28, blue: 1.0, alpha: inv * 0.22),
                            CGColor(srgbRed: 0.45, green: 0.12, blue: 0.85, alpha: 0)
                        ] as CFArray,
                        locations: [0, 0.4, 1]
                    ) {
                        ctx.drawRadialGradient(g, startCenter: c, startRadius: 0.5, endCenter: c, endRadius: 22.0, options: [])
                    }
                    ctx.setFillColor(CGColor(srgbRed: 0.96, green: 0.96, blue: 1.0, alpha: inv * 0.82))
                    ctx.fillEllipse(in: CGRect(x: c.x - slitW * 0.5, y: c.y - slitH * 0.5, width: slitW, height: slitH))
                    let ringR = 8.0 + u * 22.0
                    ctx.setStrokeColor(CGColor(srgbRed: 0.30, green: 0.92, blue: 1.0, alpha: inv * 0.45))
                    ctx.setLineWidth(1.0)
                    ctx.strokeEllipse(in: CGRect(x: c.x - ringR, y: c.y - ringR, width: ringR * 2, height: ringR * 2))
                }

                // Stage 3: Light gliding subspace rift filament from start -> target (progress 0.08 -> 0.94)
                if w.progress >= 0.08 && w.progress <= 0.94 {
                    let tHead = Math2D.smoothstep(Math2D.clamp((w.progress - 0.08) / 0.62, min: 0, max: 1))
                    let tTail = Math2D.smoothstep(Math2D.clamp((w.progress - 0.26) / 0.68, min: 0, max: 1))
                    if tHead > tTail + 0.01 {
                        let pTail = Vec2.lerp(w.start, w.target, t: tTail)
                        let pHead = Vec2.lerp(w.start, w.target, t: tHead)
                        let env = CGFloat(sin(Math2D.clamp((w.progress - 0.08) / 0.86, min: 0, max: 1) * .pi))
                        ctx.setStrokeColor(CGColor(srgbRed: 0.66, green: 0.28, blue: 1.0, alpha: env * 0.32))
                        ctx.setLineWidth(4.5)
                        ctx.beginPath()
                        ctx.move(to: CGPoint(x: pTail.x, y: pTail.y))
                        ctx.addLine(to: CGPoint(x: pHead.x, y: pHead.y))
                        ctx.strokePath()
                        ctx.setStrokeColor(CGColor(srgbRed: 0.30, green: 0.94, blue: 1.0, alpha: env * 0.68))
                        ctx.setLineWidth(1.6)
                        ctx.beginPath()
                        ctx.move(to: CGPoint(x: pTail.x, y: pTail.y))
                        ctx.addLine(to: CGPoint(x: pHead.x, y: pHead.y))
                        ctx.strokePath()
                        ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: env * 0.82))
                        ctx.setLineWidth(0.85)
                        ctx.beginPath()
                        ctx.move(to: CGPoint(x: pTail.x, y: pTail.y))
                        ctx.addLine(to: CGPoint(x: pHead.x, y: pHead.y))
                        ctx.strokePath()
                    }
                }

                // Pre-arrival target shimmer (progress 0.72 -> 1.0)
                if w.progress >= 0.72 {
                    let u = CGFloat((w.progress - 0.72) / 0.28)
                    let c = CGPoint(x: w.target.x, y: w.target.y)
                    let r = 16.0 * (1.0 - u * 0.55)
                    ctx.setStrokeColor(CGColor(srgbRed: 0.28, green: 0.94, blue: 1.0, alpha: u * 0.50))
                    ctx.setLineWidth(1.0)
                    ctx.strokeEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
                }
            }
        }

        // Stage 4: Smooth arrival hologram scanline sweep
        if arrive > 0.02 {
            let p = CGFloat(arrive)
            let c = CGPoint(x: agent.position.x, y: agent.position.y)
            let sweepY = c.y + (-14.0 + (1.0 - p) * 28.0)
            ctx.setStrokeColor(CGColor(srgbRed: 0.28, green: 0.95, blue: 1.0, alpha: p * 0.62))
            ctx.setLineWidth(1.4)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: c.x - 18.0, y: sweepY))
            ctx.addLine(to: CGPoint(x: c.x + 18.0, y: sweepY))
            ctx.strokePath()
            let ringR = 10.0 + (1.0 - p) * 18.0
            ctx.setStrokeColor(CGColor(srgbRed: 0.74, green: 0.38, blue: 1.0, alpha: p * 0.34))
            ctx.setLineWidth(1.0)
            ctx.strokeEllipse(in: CGRect(x: c.x - ringR, y: c.y - ringR, width: ringR * 2, height: ringR * 2))
        }

        // Light floating micro-sparks (refined & subtle)
        for particle in agent.enderParticles {
            let t = CGFloat(Math2D.clamp(particle.life / max(0.01, particle.maxLife), min: 0, max: 1))
            let pt = CGPoint(x: particle.position.x, y: particle.position.y)
            let vel = particle.velocity
            let spd = max(1.0, vel.length)
            let dx = CGFloat(vel.x / spd)
            let dy = CGFloat(vel.y / spd)
            let streakLen = CGFloat(particle.size) * (1.8 + (1.0 - t) * 1.4)

            let coreColor: CGColor
            switch particle.shade {
            case 0: coreColor = CGColor(srgbRed: 0.84, green: 0.56, blue: 1.0, alpha: t * 0.65)
            case 1: coreColor = CGColor(srgbRed: 0.36, green: 0.94, blue: 1.0, alpha: t * 0.62)
            default: coreColor = CGColor(srgbRed: 0.98, green: 0.96, blue: 1.0, alpha: t * 0.70)
            }

            let tail = CGPoint(x: pt.x - dx * streakLen * 0.55, y: pt.y - dy * streakLen * 0.55)
            let head = CGPoint(x: pt.x + dx * streakLen * 0.35, y: pt.y + dy * streakLen * 0.35)
            ctx.setStrokeColor(coreColor)
            ctx.setLineWidth(max(0.75, CGFloat(particle.size) * 0.34 * t))
            ctx.beginPath()
            ctx.move(to: tail)
            ctx.addLine(to: head)
            ctx.strokePath()
        }
        ctx.restoreGState()
    }

    static func drawIsotopeMotes(agent: SpiderAgent, custom: CustomSpiderPreset?, in ctx: CGContext) {
        guard !agent.isotopeMotes.isEmpty else { return }
        let rgb = radioactiveGlowRGB(custom: custom)
        guard let sg = CGGradient(
            colorsSpace: sRGBSpace,
            colors: [
                CGColor(srgbRed: min(1, rgb.r + 0.45), green: min(1, rgb.g + 0.45), blue: min(1, rgb.b + 0.45), alpha: 0.72),
                CGColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: 0.0)
            ] as CFArray,
            locations: [0, 1]
        ) else { return }
        ctx.saveGState()
        for mote in agent.isotopeMotes {
            let t = CGFloat(Math2D.clamp(mote.life / max(0.01, mote.maxLife), min: 0, max: 1))
            let r = CGFloat(mote.radius) * (0.4 + 0.45 * t)
            let pt = CGPoint(x: mote.position.x, y: mote.position.y)
            ctx.setAlpha(t)
            ctx.drawRadialGradient(sg, startCenter: pt, startRadius: 0.1, endCenter: pt, endRadius: r * 2.8, options: [])
        }
        ctx.restoreGState()
    }

    /// Subtle organic deep-sea bioluminescent proximity shimmer around cursor (ZERO sparks or jagged arcs).
    static func drawCursorRadiation(sim: WorldSimulation, in ctx: CGContext) {
        guard sim.cursorRadiation > 0.02 || !sim.cursorIsotopes.isEmpty else { return }
        let custom = sim.cursorRadiationCustomId.flatMap { CustomSpiderPreset.resolve(id: $0, in: sim.settings.customSpiders) }
        let rgb = radioactiveGlowRGB(custom: custom)

        ctx.saveGState()
        if !sim.cursorIsotopes.isEmpty, let sg = CGGradient(
            colorsSpace: sRGBSpace,
            colors: [
                CGColor(srgbRed: min(1, rgb.r + 0.45), green: min(1, rgb.g + 0.45), blue: min(1, rgb.b + 0.45), alpha: 0.65),
                CGColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: 0.0)
            ] as CFArray,
            locations: [0, 1]
        ) {
            for mote in sim.cursorIsotopes {
                let t = CGFloat(Math2D.clamp(mote.life / max(0.01, mote.maxLife), min: 0, max: 1))
                let r = CGFloat(mote.radius) * (0.45 + 0.4 * t)
                let pt = CGPoint(x: mote.position.x, y: mote.position.y)
                ctx.setAlpha(t)
                ctx.drawRadialGradient(sg, startCenter: pt, startRadius: 0.1, endCenter: pt, endRadius: r * 2.4, options: [])
            }
            ctx.setAlpha(1.0)
        }

        if sim.cursorRadiation > 0.03 && sim.bounds.contains(sim.cursorPosition) {
            let level = CGFloat(sim.cursorRadiation)
            let pt = CGPoint(x: sim.cursorPosition.x, y: sim.cursorPosition.y)
            let auraR: CGFloat = 14.0 + level * 14.0
            let colors = [
                CGColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: level * 0.24),
                CGColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: level * 0.07),
                CGColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: 0.0)
            ] as CFArray
            if let gradient = CGGradient(colorsSpace: sRGBSpace, colors: colors, locations: [0.0, 0.55, 1.0]) {
                ctx.drawRadialGradient(
                    gradient,
                    startCenter: pt,
                    startRadius: 0,
                    endCenter: pt,
                    endRadius: auraR,
                    options: [.drawsAfterEndLocation]
                )
            }
        }
        ctx.restoreGState()
    }
}
