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

    /// One pair of wings. `spread` narrows them as they beat or fold.
    private static func drawWings(x: CGFloat, length: CGFloat, width: CGFloat, sweep: CGFloat, spread: CGFloat, color: CGColor, veins: Bool = false, in ctx: CGContext) {
        for side in [-1.0, 1.0] as [CGFloat] {
            ctx.saveGState()
            ctx.translateBy(x: x, y: side * 0.6)
            // Folded wings lie back along the body.
            ctx.rotate(by: side * (.pi / 2 + sweep + (1 - spread) * (.pi / 2 - sweep) * 0.85))
            ctx.setFillColor(color)
            ctx.fillEllipse(in: CGRect(x: 0, y: -width / 2, width: length, height: width))
            if veins {
                ctx.beginPath()
                ctx.move(to: CGPoint(x: 0, y: 0))
                ctx.addLine(to: CGPoint(x: length * 0.92, y: 0))
                ctx.setStrokeColor(wingVein)
                ctx.setLineWidth(0.35)
                ctx.strokePath()
            }
            ctx.restoreGState()
        }
    }

    /// Broad scaled wings, drawn as curved triangles.
    private static func drawScaledWings(spread: CGFloat, fore: CGColor, hind: CGColor, size: CGFloat, rim: CGColor?, spots: CGColor, in ctx: CGContext) {
        for side in [-1.0, 1.0] as [CGFloat] {
            ctx.saveGState()
            // Seen from above, beating wings get narrower.
            ctx.scaleBy(x: size, y: side * size * max(0.16, spread))
            let hindPath = CGMutablePath()
            hindPath.move(to: CGPoint(x: -0.2, y: 0.4))
            hindPath.addCurve(to: CGPoint(x: -5.2, y: 4.4), control1: CGPoint(x: -0.4, y: 5.8), control2: CGPoint(x: -3.4, y: 6.8))
            hindPath.addQuadCurve(to: CGPoint(x: -0.2, y: 0.4), control: CGPoint(x: -4.2, y: 0.8))
            let forePath = CGMutablePath()
            forePath.move(to: CGPoint(x: 1.6, y: 0.4))
            forePath.addQuadCurve(to: CGPoint(x: 3.6, y: 8.0), control: CGPoint(x: 4.8, y: 4.2))
            forePath.addQuadCurve(to: CGPoint(x: -1.6, y: 5.6), control: CGPoint(x: 0.2, y: 7.8))
            forePath.addQuadCurve(to: CGPoint(x: 1.6, y: 0.4), control: CGPoint(x: -0.6, y: 2.2))
            for (path, color) in [(hindPath, hind), (forePath, fore)] {
                ctx.addPath(path)
                ctx.setFillColor(color)
                if let rim {
                    ctx.setStrokeColor(rim)
                    ctx.setLineWidth(0.8)
                    ctx.drawPath(using: .fillStroke)
                } else {
                    ctx.fillPath()
                }
            }
            ctx.setFillColor(spots)
            ctx.fillEllipse(in: oval(1.6, 5.4, 1.3, 1.3))
            ctx.fillEllipse(in: oval(-3.0, 4.2, 1.1, 1.1))
            ctx.restoreGState()
        }
    }

    private static func drawBugBody(_ bug: DesktopBug, time: Double, in ctx: CGContext) {
        // Wings beat with effort, rest half open and fold under the silk.
        let effort = CGFloat(bug.exertion)
        let beat = CGFloat(0.5 + 0.5 * cos(bug.wingPhase))
        let folded = 1 - CGFloat(min(1, bug.silk * 1.3))
        let broad = (1 - effort * 0.75 * beat) * (0.55 + 0.45 * effort) * folded
        let quick = (0.72 + 0.28 * beat) * (0.35 + 0.65 * effort) * folded

        switch bug.kind {
        case .gnat:
            drawBugLegs(bug, front: 0.8, back: -0.8, reach: 2.6, width: 0.3, in: ctx)
            if bug.hasWings { drawWings(x: 0.2, length: 4.0, width: 1.7, sweep: 0.5, spread: quick, color: clearWing, in: ctx) }
            ctx.setFillColor(gnatBodyColor)
            ctx.fillEllipse(in: oval(-1.4, 0, 3.4, 1.5))
            ctx.fillEllipse(in: oval(0.8, 0, 2.0, 1.9))
            ctx.fillEllipse(in: oval(2.1, 0, 1.2, 1.2))

        case .mosquito:
            // Long legs trail behind.
            drawBugLegs(bug, front: 1.2, back: -1.2, reach: 6.2, width: 0.35, in: ctx)
            if bug.hasWings { drawWings(x: 0.4, length: 5.8, width: 1.5, sweep: 0.55, spread: quick, color: clearWing, veins: true, in: ctx) }
            ctx.setStrokeColor(bugLeg)
            ctx.setLineWidth(1.2)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: 0, y: 0))
            ctx.addQuadCurve(to: CGPoint(x: -5.4, y: 0), control: CGPoint(x: -2.6, y: 0.8))
            ctx.strokePath()
            ctx.setLineWidth(0.4)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: 2.6, y: 0))
            ctx.addLine(to: CGPoint(x: 5.4, y: 0))
            ctx.strokePath()
            ctx.setFillColor(bugLeg)
            ctx.fillEllipse(in: oval(0.8, 0, 2.6, 2.2))
            ctx.fillEllipse(in: oval(2.5, 0, 1.3, 1.3))

        case .moth:
            if bug.hasWings { drawScaledWings(spread: broad, fore: mothWing, hind: mothHindWing, size: 0.92, rim: nil, spots: mothMark, in: ctx) }
            ctx.setFillColor(mothBody)
            ctx.fillEllipse(in: oval(-2.2, 0, 6.2, 2.3))
            ctx.fillEllipse(in: oval(1.4, 0, 3.4, 3.2))
            drawAntennae(x: 3.0, length: 3.0, spread: 2.2, width: 0.9, in: ctx)

        case .butterfly:
            if bug.hasWings { drawScaledWings(spread: broad, fore: monarch, hind: monarch, size: 1.15, rim: bugDark, spots: beeWhite, in: ctx) }
            ctx.setFillColor(bugDark)
            ctx.fillEllipse(in: oval(-2.0, 0, 6.6, 1.5))
            ctx.fillEllipse(in: oval(1.8, 0, 3.0, 1.9))
            drawAntennae(x: 3.0, length: 4.0, spread: 2.0, in: ctx)
            ctx.fillEllipse(in: oval(7.0, 2.0, 0.9, 0.9))
            ctx.fillEllipse(in: oval(7.0, -2.0, 0.9, 0.9))

        case .ladybug:
            drawBugLegs(bug, front: 2.0, back: -2.0, reach: 4.6, width: 0.55, in: ctx)
            let open = bug.state == .flying || bug.state == .dragged
            if open { drawWings(x: 0.4, length: 7.0, width: 2.6, sweep: 0.35, spread: quick, color: clearWing, in: ctx) }
            ctx.setFillColor(bugDark)
            ctx.fillEllipse(in: oval(3.2, 0, 2.8, 3.8))
            if open { ctx.fillEllipse(in: oval(-0.6, 0, 6.2, 4.2)) }
            // The shell splits open to fly.
            for side in [-1.0, 1.0] as [CGFloat] {
                ctx.saveGState()
                ctx.translateBy(x: 2.2, y: side * 0.15)
                if open { ctx.rotate(by: -side * 0.75) }
                ctx.scaleBy(x: 1, y: side)
                ctx.beginPath()
                ctx.move(to: .zero)
                ctx.addCurve(to: CGPoint(x: -6.6, y: 0), control1: CGPoint(x: -0.4, y: 4.6), control2: CGPoint(x: -5.8, y: 4.8))
                ctx.closePath()
                ctx.setFillColor(ladybugRed)
                ctx.fillPath()
                ctx.setFillColor(bugDark)
                ctx.fillEllipse(in: oval(-1.8, 1.7, 1.3, 1.3))
                ctx.fillEllipse(in: oval(-4.2, 1.6, 1.4, 1.4))
                ctx.restoreGState()
            }
            ctx.setFillColor(beeWhite)
            ctx.fillEllipse(in: oval(3.6, 1.2, 0.8, 0.9))
            ctx.fillEllipse(in: oval(3.6, -1.2, 0.8, 0.9))

        case .dragonfly:
            if bug.hasWings {
                drawWings(x: 1.8, length: 10.0, width: 2.3, sweep: -0.10 + 0.14 * beat * effort, spread: 0.4 + 0.6 * folded, color: clearWing, veins: true, in: ctx)
                drawWings(x: 0.2, length: 9.2, width: 2.8, sweep: 0.30 - 0.14 * beat * effort, spread: 0.4 + 0.6 * folded, color: clearWing, veins: true, in: ctx)
            }
            ctx.setLineCap(.round)
            ctx.setStrokeColor(dragonBlue)
            ctx.setLineWidth(1.7)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: 0, y: 0))
            ctx.addLine(to: CGPoint(x: -10.5, y: 0))
            ctx.strokePath()
            ctx.setStrokeColor(bugDark)
            ctx.setLineWidth(0.5)
            ctx.beginPath()
            for x in stride(from: -2.6, through: -9.0, by: -1.6) as StrideThrough<CGFloat> {
                ctx.move(to: CGPoint(x: x, y: -0.9))
                ctx.addLine(to: CGPoint(x: x, y: 0.9))
            }
            ctx.strokePath()
            ctx.setFillColor(dragonBlue)
            ctx.fillEllipse(in: oval(1.2, 0, 4.6, 3.0))
            ctx.setFillColor(bugDark)
            ctx.fillEllipse(in: oval(3.9, 0.95, 1.9, 1.8))
            ctx.fillEllipse(in: oval(3.9, -0.95, 1.9, 1.8))

        case .bumblebee:
            drawBugLegs(bug, front: 2.0, back: -1.6, reach: 4.6, width: 0.6, in: ctx)
            // Round and furry: overlapping bands from tail to head.
            ctx.setFillColor(beeWhite)
            ctx.fillEllipse(in: oval(-4.2, 0, 3.4, 4.0))
            ctx.setFillColor(bugDark)
            ctx.fillEllipse(in: oval(-2.6, 0, 4.2, 5.6))
            ctx.setFillColor(beeYellow)
            ctx.fillEllipse(in: oval(-1.2, 0, 3.2, 5.9))
            ctx.setFillColor(bugDark)
            ctx.fillEllipse(in: oval(0.6, 0, 3.6, 5.5))
            ctx.setFillColor(beeYellow)
            ctx.fillEllipse(in: oval(2.3, 0, 3.0, 4.9))
            ctx.setFillColor(bugDark)
            ctx.fillEllipse(in: oval(4.4, 0, 2.4, 2.9))
            if bug.hasWings {
                drawWings(x: 1.2, length: 6.6, width: 2.6, sweep: 0.45, spread: quick, color: clearWing, veins: true, in: ctx)
                drawWings(x: 0.2, length: 4.6, width: 2.0, sweep: 0.85, spread: quick, color: clearWing, in: ctx)
            }
            drawAntennae(x: 5.2, length: 2.0, spread: 1.7, in: ctx)

        case .goldenBeetle:
            let glint = CGFloat(0.7 + 0.3 * sin(time * 3.0))
            drawBugLegs(bug, front: 2.6, back: -2.2, reach: 5.4, width: 0.8, in: ctx)
            if bug.state == .flying { drawWings(x: 0.6, length: 8.0, width: 3.0, sweep: 0.4, spread: quick, color: clearWing, in: ctx) }
            ctx.setFillColor(bugDark)
            ctx.fillEllipse(in: oval(4.8, 0, 2.6, 2.8))
            ctx.setFillColor(beetleGold)
            ctx.fillEllipse(in: oval(3.0, 0, 3.6, 4.8))
            ctx.fillEllipse(in: oval(-1.6, 0, 8.4, 6.2))
            ctx.setStrokeColor(bugLeg)
            ctx.setLineWidth(0.45)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: 1.8, y: 0))
            ctx.addLine(to: CGPoint(x: -5.6, y: 0))
            ctx.move(to: CGPoint(x: 1.9, y: -2.2))
            ctx.addQuadCurve(to: CGPoint(x: 1.9, y: 2.2), control: CGPoint(x: 1.3, y: 0))
            ctx.strokePath()
            ctx.setFillColor(beetleShine.copy(alpha: 0.8 * glint) ?? beetleShine)
            ctx.fillEllipse(in: oval(-0.6, 1.6, 3.6, 1.1))
            drawAntennae(x: 5.8, length: 2.6, spread: 2.4, width: 0.6, in: ctx)

        case .glitchBug:
            let jitter = CGFloat(sin(time * 38.0 + Double(bug.id)) * 1.4 * bug.exertion)
            // A beetle in pixels, its colours out of line.
            let cells: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [(-4, -2, 6, 4), (2, -1.5, 2, 3), (-3, 2, 1.2, 1.6), (0, 2, 1.2, 1.6), (-3, -3.6, 1.2, 1.6), (0, -3.6, 1.2, 1.6)]
            for (offset, color) in [(jitter, CGColor(srgbRed: 1.0, green: 0.16, blue: 0.62, alpha: 0.75)), (-jitter * 0.5, CGColor(srgbRed: 0.10, green: 0.90, blue: 0.96, alpha: 0.92))] {
                ctx.setFillColor(color)
                for c in cells { ctx.fill(CGRect(x: c.0 + offset, y: c.1, width: c.2, height: c.3)) }
            }
            ctx.setFillColor(beeWhite)
            ctx.fill(CGRect(x: 2.4, y: -1.2, width: 0.9, height: 0.9))
            ctx.fill(CGRect(x: 2.4, y: 0.4, width: 0.9, height: 0.9))

        case .firefly:
            drawBugLegs(bug, front: 1.8, back: -1.0, reach: 3.6, width: 0.45, in: ctx)
            if bug.state == .flying { drawWings(x: 0.8, length: 6.0, width: 2.2, sweep: 0.5, spread: quick, color: clearWing, in: ctx) }
            ctx.setFillColor(fireflyShell)
            ctx.fillEllipse(in: oval(-1.4, 0, 7.4, 3.0))
            ctx.setFillColor(fireflyHead)
            ctx.fillEllipse(in: oval(2.5, 0, 2.2, 2.8))
            drawAntennae(x: 3.4, length: 2.6, spread: 1.8, in: ctx)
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

    static func drawVenom(agent: SpiderAgent, scale: Double = 1.0, in ctx: CGContext) {
        if agent.spitsBlockyVenom {
            drawBlockyVenom(agent: agent, scale: CGFloat(scale), in: ctx)
            return
        }
        let s = CGFloat(scale)
        for proj in agent.venomProjectiles {
            let p = proj.position
            let tail = p - proj.velocity.normalized * (8.0 * scale)
            ctx.setStrokeColor(venomTrailColor)
            ctx.setLineWidth(2.4 * s)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: tail.x, y: tail.y))
            ctx.addLine(to: CGPoint(x: p.x, y: p.y))
            ctx.strokePath()

            ctx.setFillColor(venomGlowColor)
            ctx.fillEllipse(in: CGRect(x: p.x - 5.5 * s, y: p.y - 5.5 * s, width: 11 * s, height: 11 * s))
            ctx.setFillColor(venomCoreColor)
            ctx.fillEllipse(in: CGRect(x: p.x - 2.3 * s, y: p.y - 2.3 * s, width: 4.6 * s, height: 4.6 * s))
        }

        for splat in agent.venomSplatters {
            let alpha = Math2D.clamp(splat.life / splat.maxLife, min: 0, max: 1)
            let r = CGFloat(splat.radius) * s
            ctx.setFillColor(CGColor(srgbRed: 0.16, green: 0.92, blue: 0.48, alpha: CGFloat(0.28 * alpha)))
            ctx.fillEllipse(in: CGRect(x: splat.position.x - r * 1.5, y: splat.position.y - r * 1.5, width: r * 3.0, height: r * 3.0))
            ctx.setFillColor(CGColor(srgbRed: 0.42, green: 1.0, blue: 0.64, alpha: CGFloat(0.75 * alpha)))
            ctx.fillEllipse(in: CGRect(x: splat.position.x - r, y: splat.position.y - r, width: r * 2.0, height: r * 2.0))
        }
    }

    /// Minecraft-style pixelated poison cubes and stepped pixel splatters for Cave Blocky.
    private static func drawBlockyVenom(agent: SpiderAgent, scale s: CGFloat, in ctx: CGContext) {
        guard !agent.venomProjectiles.isEmpty || !agent.venomSplatters.isEmpty else { return }
        ctx.saveGState()
        ctx.setShouldAntialias(false)

        let darkRim = CGColor(srgbRed: 0.12, green: 0.30, blue: 0.08, alpha: 0.96)
        let poisonMid = CGColor(srgbRed: 0.34, green: 0.72, blue: 0.20, alpha: 0.98)
        let poisonBright = CGColor(srgbRed: 0.64, green: 0.96, blue: 0.30, alpha: 0.98)

        for proj in agent.venomProjectiles {
            let p = proj.position
            let dir = proj.velocity.normalized
            // Pixel trail blocks behind the poison cube.
            for step in [1, 2] {
                let tp = p - dir * Double(step * 6) * Double(s)
                let sz: CGFloat = (step == 1 ? 3.5 : 2.5) * s
                ctx.setFillColor(CGColor(srgbRed: 0.36, green: 0.78, blue: 0.22, alpha: step == 1 ? 0.72 : 0.45))
                ctx.fill(CGRect(x: CGFloat(tp.x) - sz * 0.5, y: CGFloat(tp.y) - sz * 0.5, width: sz, height: sz))
            }

            // Main Minecraft poison cube with dark rim and bright top-left highlight pixel.
            let x = CGFloat(p.x).rounded()
            let y = CGFloat(p.y).rounded()
            ctx.setFillColor(darkRim)
            ctx.fill(CGRect(x: x - 4.0 * s, y: y - 4.0 * s, width: 8.0 * s, height: 8.0 * s))
            ctx.setFillColor(poisonMid)
            ctx.fill(CGRect(x: x - 3.0 * s, y: y - 3.0 * s, width: 6.0 * s, height: 6.0 * s))
            ctx.setFillColor(poisonBright)
            ctx.fill(CGRect(x: x - 2.0 * s, y: y, width: 2.5 * s, height: 2.5 * s))
        }

        for splat in agent.venomSplatters {
            let a = CGFloat(Math2D.clamp(splat.life / max(0.01, splat.maxLife), min: 0, max: 1))
            let cell = max(2.2, CGFloat(splat.radius) * 0.48) * s
            let cx = CGFloat(splat.position.x).rounded()
            let cy = CGFloat(splat.position.y).rounded()

            // Stepped pixel cross puddle + tiny floating poison particle pixel.
            ctx.setFillColor(CGColor(srgbRed: 0.14, green: 0.36, blue: 0.10, alpha: 0.78 * a))
            ctx.fill(CGRect(x: cx - cell * 1.5, y: cy - cell * 0.5, width: cell * 3.0, height: cell))
            ctx.fill(CGRect(x: cx - cell * 0.5, y: cy - cell * 1.5, width: cell, height: cell * 3.0))

            ctx.setFillColor(CGColor(srgbRed: 0.38, green: 0.78, blue: 0.22, alpha: 0.90 * a))
            ctx.fill(CGRect(x: cx - cell, y: cy - cell, width: cell * 2.0, height: cell * 2.0))

            ctx.setFillColor(CGColor(srgbRed: 0.68, green: 0.98, blue: 0.34, alpha: 0.92 * a))
            ctx.fill(CGRect(x: cx - cell * 0.5, y: cy, width: cell * 0.85, height: cell * 0.85))

            // Rising potion-bubble pixel drifting slightly upward as it fades.
            let rise = (1.0 - a) * 9.0
            ctx.setFillColor(CGColor(srgbRed: 0.56, green: 0.94, blue: 0.28, alpha: 0.80 * a))
            ctx.fill(CGRect(x: cx + cell * 0.8, y: cy + cell + rise, width: cell * 0.75, height: cell * 0.75))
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

    static func drawInkRipples(agent: SpiderAgent, in ctx: CGContext, isDarkMode: Bool) {
        guard !agent.inkRipples.isEmpty else { return }
        for ripple in agent.inkRipples {
            let alpha = Math2D.clamp(ripple.life / ripple.maxLife, min: 0, max: 1) * 0.35
            let r = CGFloat(ripple.radius)
            let base = isDarkMode ? inkRippleDarkBase : inkRippleLightBase
            ctx.setStrokeColor(base.copy(alpha: CGFloat(alpha)) ?? base)
            ctx.setLineWidth(0.9)
            ctx.strokeEllipse(in: CGRect(x: ripple.position.x - r, y: ripple.position.y - r, width: r * 2, height: r * 2))
        }
    }

    static func drawEnderParticles(agent: SpiderAgent, in ctx: CGContext) {
        guard !agent.enderParticles.isEmpty else { return }
        ctx.saveGState()
        ctx.setShouldAntialias(false)
        for particle in agent.enderParticles {
            let t = CGFloat(Math2D.clamp(particle.life / max(0.01, particle.maxLife), min: 0, max: 1))
            let sz = CGFloat(particle.size) * (0.55 + 0.45 * t)
            let rect = CGRect(
                x: CGFloat(particle.position.x) - sz * 0.5,
                y: CGFloat(particle.position.y) - sz * 0.5,
                width: sz,
                height: sz
            )
            let glowRect = rect.insetBy(dx: -sz * 0.35, dy: -sz * 0.35)
            ctx.setFillColor(CGColor(srgbRed: 0.78, green: 0.24, blue: 0.96, alpha: t * 0.30))
            ctx.fill(glowRect)

            let color: CGColor
            switch particle.shade {
            case 0:
                color = CGColor(srgbRed: 0.90, green: 0.32, blue: 1.0, alpha: t * 0.95)
            case 1:
                color = CGColor(srgbRed: 0.68, green: 0.22, blue: 0.88, alpha: t * 0.92)
            default:
                color = CGColor(srgbRed: 0.96, green: 0.72, blue: 1.0, alpha: t * 0.95)
            }
            ctx.setFillColor(color)
            ctx.fill(rect)
        }
        ctx.restoreGState()
    }

    static func drawIsotopeMotes(agent: SpiderAgent, custom: CustomSpiderPreset?, in ctx: CGContext) {
        guard !agent.isotopeMotes.isEmpty else { return }
        let rgb = radioactiveGlowRGB(custom: custom)
        ctx.saveGState()
        for mote in agent.isotopeMotes {
            let t = CGFloat(Math2D.clamp(mote.life / max(0.01, mote.maxLife), min: 0, max: 1))
            let r = CGFloat(mote.radius) * (0.45 + 0.55 * t)
            let haloR = r * 2.4
            ctx.setFillColor(CGColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: t * 0.24))
            ctx.fillEllipse(in: CGRect(x: mote.position.x - haloR, y: mote.position.y - haloR, width: haloR * 2, height: haloR * 2))
            ctx.setFillColor(CGColor(
                srgbRed: min(1.0, rgb.r + (1.0 - rgb.r) * 0.55),
                green: min(1.0, rgb.g + (1.0 - rgb.g) * 0.55),
                blue: min(1.0, rgb.b + (1.0 - rgb.b) * 0.55),
                alpha: t * 0.88
            ))
            ctx.fillEllipse(in: CGRect(x: mote.position.x - r, y: mote.position.y - r, width: r * 2, height: r * 2))
        }
        ctx.restoreGState()
    }

    static func drawCursorRadiation(sim: WorldSimulation, in ctx: CGContext) {
        guard sim.cursorRadiation > 0.02 || !sim.cursorIsotopes.isEmpty else { return }
        let custom = sim.cursorRadiationCustomId.flatMap { CustomSpiderPreset.resolve(id: $0, in: sim.settings.customSpiders) }
        let rgb = radioactiveGlowRGB(custom: custom)

        ctx.saveGState()
        // Lingering radiation residue motes trailing off the cursor.
        for mote in sim.cursorIsotopes {
            let t = CGFloat(Math2D.clamp(mote.life / max(0.01, mote.maxLife), min: 0, max: 1))
            let r = CGFloat(mote.radius) * (0.5 + 0.5 * t)
            let haloR = r * 2.2
            ctx.setFillColor(CGColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: t * 0.22))
            ctx.fillEllipse(in: CGRect(x: mote.position.x - haloR, y: mote.position.y - haloR, width: haloR * 2, height: haloR * 2))
            ctx.setFillColor(CGColor(
                srgbRed: min(1.0, rgb.r + (1.0 - rgb.r) * 0.55),
                green: min(1.0, rgb.g + (1.0 - rgb.g) * 0.55),
                blue: min(1.0, rgb.b + (1.0 - rgb.b) * 0.55),
                alpha: t * 0.85
            ))
            ctx.fillEllipse(in: CGRect(x: mote.position.x - r, y: mote.position.y - r, width: r * 2, height: r * 2))
        }

        if sim.cursorRadiation > 0.03 && sim.bounds.contains(sim.cursorPosition) {
            let level = CGFloat(sim.cursorRadiation)
            let pt = CGPoint(x: sim.cursorPosition.x, y: sim.cursorPosition.y)
            let auraR: CGFloat = 14.0 + level * 14.0
            let colors = [
                CGColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: level * 0.34),
                CGColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: level * 0.10),
                CGColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: 0.0)
            ] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: colors, locations: [0.0, 0.55, 1.0]) {
                ctx.drawRadialGradient(
                    gradient,
                    startCenter: pt,
                    startRadius: 0,
                    endCenter: pt,
                    endRadius: auraR,
                    options: [.drawsAfterEndLocation]
                )
            }

            // Subtle broken Geiger interference arcs rotating around the pointer.
            let ringR: CGFloat = 11.0 + level * 5.0
            let spin = CGFloat(sim.elapsedTime * (2.6 + Double(level) * 3.4))
            ctx.setStrokeColor(CGColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: level * 0.52))
            ctx.setLineWidth(1.0)
            for k in 0..<3 {
                let startAngle = spin + CGFloat(k) * (2.0 * .pi / 3.0)
                let sweep: CGFloat = 0.55 + level * 0.35
                ctx.beginPath()
                ctx.addArc(center: pt, radius: ringR, startAngle: startAngle, endAngle: startAngle + sweep, clockwise: false)
                ctx.strokePath()
            }

            // Snap a quick micro-arc from the spider to the cursor when very close.
            if let src = sim.cursorRadiationSource, !sim.reduceMotion {
                let tick = floor(sim.elapsedTime * 14.0)
                let hash = sin(tick * 17.31) * 43758.5453
                if (hash - floor(hash)) > 0.35 {
                    drawJaggedArc(
                        from: src,
                        to: sim.cursorPosition,
                        segments: 4,
                        jitter: 5.5,
                        seed: tick * 5.1,
                        rgb: rgb,
                        alpha: min(1.0, level * 1.1),
                        coreWidth: 0.95,
                        in: ctx
                    )
                }
            }
        }
        ctx.restoreGState()
    }
}
