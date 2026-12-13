import AppKit
import CoreGraphics
import SpiderCore

extension SpiderRenderer {
    // MARK: - Orb Weaver

    static func drawOrbWeaverBody(in ctx: CGContext, s: CGFloat, breath: CGFloat, look: Vec2, abdomenLag: CGFloat) {
        let abdLen = 15.0 * s * breath
        let abdWid = 11.8 * s * breath
        let abdX = -11.5 * s

        ctx.saveGState()
        ctx.translateBy(x: -4.5 * s, y: 0)
        ctx.rotate(by: abdomenLag)
        ctx.translateBy(x: 4.5 * s, y: 0)

        // Abdomen
        let abdRect = CGRect(x: abdX - abdLen * 0.5, y: -abdWid * 0.5, width: abdLen, height: abdWid)
        ctx.setFillColor(CGColor(srgbRed: 0.11, green: 0.08, blue: 0.06, alpha: 0.99))
        ctx.fillEllipse(in: abdRect)
        ctx.setStrokeColor(CGColor(srgbRed: 0.04, green: 0.03, blue: 0.02, alpha: 0.95))
        ctx.setLineWidth(0.9 * s)
        ctx.strokeEllipse(in: abdRect)

        // Back marking
        ctx.saveGState()
        ctx.addEllipse(in: abdRect)
        ctx.clip()

        let gold = CGColor(srgbRed: 0.76, green: 0.58, blue: 0.34, alpha: 0.92)
        let dimGold = CGColor(srgbRed: 0.52, green: 0.38, blue: 0.22, alpha: 0.72)

        // Ribs
        ctx.setStrokeColor(dimGold)
        ctx.setLineWidth(0.85 * s)
        for offset in [-0.26, -0.05, 0.16] {
            let rx = abdX + abdLen * CGFloat(offset)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: rx - 1.5 * s, y: -abdWid * 0.36))
            ctx.addQuadCurve(to: CGPoint(x: rx - 1.5 * s, y: abdWid * 0.36), control: CGPoint(x: rx + 2.2 * s, y: 0))
            ctx.strokePath()
        }

        // Cross
        ctx.setFillColor(gold)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: abdX + abdLen * 0.34, y: 0))
        ctx.addLine(to: CGPoint(x: abdX + abdLen * 0.04, y: 1.55 * s))
        ctx.addLine(to: CGPoint(x: abdX - abdLen * 0.32, y: 0))
        ctx.addLine(to: CGPoint(x: abdX + abdLen * 0.04, y: -1.55 * s))
        ctx.closePath()
        ctx.fillPath()
        ctx.beginPath()
        ctx.move(to: CGPoint(x: abdX + abdLen * 0.10, y: -abdWid * 0.30))
        ctx.addLine(to: CGPoint(x: abdX + abdLen * 0.20, y: 0))
        ctx.addLine(to: CGPoint(x: abdX + abdLen * 0.10, y: abdWid * 0.30))
        ctx.addLine(to: CGPoint(x: abdX, y: 0))
        ctx.closePath()
        ctx.fillPath()
        ctx.restoreGState()
        ctx.restoreGState()

        // Head
        let cephRect = CGRect(x: -5.0 * s, y: -5.4 * s, width: 11.4 * s, height: 10.8 * s)
        ctx.setFillColor(CGColor(srgbRed: 0.08, green: 0.06, blue: 0.04, alpha: 0.99))
        ctx.fillEllipse(in: cephRect)
        drawTinyEyes(in: ctx, x: 5.0 * s, spread: 1.9 * s, r: 1.05 * s, look: look,
                     fill: CGColor(srgbRed: 0.02, green: 0.02, blue: 0.02, alpha: 1.0),
                     glint: CGColor(srgbRed: 0.9, green: 0.9, blue: 0.94, alpha: 0.85))
    }

    // MARK: - Jumping Spider

    static func drawJumpingSpiderBody(in ctx: CGContext, s: CGFloat, breath: CGFloat, look: Vec2, headTilt: CGFloat, abdomenLag: CGFloat) {
        let abdLen = 10.8 * s * breath
        let abdWid = 9.8 * s * breath
        let abdX = -9.2 * s

        ctx.saveGState()
        ctx.translateBy(x: -4.0 * s, y: 0)
        ctx.rotate(by: abdomenLag)
        ctx.translateBy(x: 4.0 * s, y: 0)

        // Abdomen (Bold Velvet matte charcoal)
        let abdRect = CGRect(x: abdX - abdLen * 0.5, y: -abdWid * 0.5, width: abdLen, height: abdWid)
        ctx.setFillColor(CGColor(srgbRed: 0.14, green: 0.14, blue: 0.15, alpha: 0.99))
        ctx.fillEllipse(in: abdRect)
        ctx.setStrokeColor(CGColor(srgbRed: 0.06, green: 0.06, blue: 0.07, alpha: 0.95))
        ctx.setLineWidth(0.9 * s)
        ctx.strokeEllipse(in: abdRect)

        // Warm ivory/cream velvet back marking
        ctx.saveGState()
        ctx.addEllipse(in: abdRect)
        ctx.clip()
        let ivory = CGColor(srgbRed: 0.94, green: 0.90, blue: 0.82, alpha: 0.94)
        let cream = CGColor(srgbRed: 0.98, green: 0.95, blue: 0.88, alpha: 0.95)

        ctx.setStrokeColor(ivory)
        ctx.setLineWidth(1.45 * s)
        for xOff in [0.06, -0.18] {
            let cx = abdX + abdLen * CGFloat(xOff)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: cx - 2.4 * s, y: -abdWid * 0.30))
            ctx.addLine(to: CGPoint(x: cx + 1.8 * s, y: 0))
            ctx.addLine(to: CGPoint(x: cx - 2.4 * s, y: abdWid * 0.30))
            ctx.strokePath()
        }
        ctx.setFillColor(cream)
        let cr = 1.1 * s
        ctx.fillEllipse(in: CGRect(x: abdX + abdLen * 0.25 - cr, y: -cr, width: cr * 2, height: cr * 2))
        ctx.fillEllipse(in: CGRect(x: abdX + abdLen * 0.14 - cr * 0.8, y: -2.6 * s - cr * 0.8, width: cr * 1.6, height: cr * 1.6))
        ctx.fillEllipse(in: CGRect(x: abdX + abdLen * 0.14 - cr * 0.8, y: 2.6 * s - cr * 0.8, width: cr * 1.6, height: cr * 1.6))
        ctx.restoreGState()
        ctx.restoreGState()

        // Head, which tilts while watching the cursor
        ctx.saveGState()
        ctx.rotate(by: headTilt)
        let headRect = CGRect(x: -4.2 * s, y: -7.4 * s, width: 12.2 * s, height: 14.8 * s)
        let headPath = CGPath(roundedRect: headRect, cornerWidth: 4.8 * s, cornerHeight: 4.8 * s, transform: nil)
        ctx.setFillColor(CGColor(srgbRed: 0.16, green: 0.16, blue: 0.17, alpha: 0.99))
        ctx.addPath(headPath)
        ctx.fillPath()
        ctx.setStrokeColor(CGColor(srgbRed: 0.28, green: 0.28, blue: 0.30, alpha: 0.72))
        ctx.setLineWidth(0.85 * s)
        ctx.addPath(headPath)
        ctx.strokePath()

        // Subtle metallic emerald-teal chelicerae
        ctx.setFillColor(CGColor(srgbRed: 0.14, green: 0.62, blue: 0.52, alpha: 0.96))
        for side in [-1.0, 1.0] {
            ctx.fillEllipse(in: CGRect(x: 7.2 * s, y: CGFloat(side) * 2.1 * s - 1.5 * s, width: 2.8 * s, height: 3.0 * s))
        }

        // Two large front eyes and a small pair at the sides
        let mainR = 2.25 * s
        let sideR = 1.25 * s
        let gx = CGFloat(look.x * 0.45) * s
        let gy = CGFloat(look.y * 0.45) * s
        for side in [-1.0, 1.0] {
            let ex = 6.8 * s
            let ey = CGFloat(side) * 2.55 * s
            ctx.setFillColor(CGColor(srgbRed: 0.01, green: 0.02, blue: 0.03, alpha: 1.0))
            ctx.fillEllipse(in: CGRect(x: ex - mainR, y: ey - mainR, width: mainR * 2, height: mainR * 2))
            ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.96))
            let r1 = mainR * 0.38
            ctx.fillEllipse(in: CGRect(x: ex + gx + 0.4 * s - r1, y: ey + gy - 0.5 * s - r1, width: r1 * 2, height: r1 * 2))

            let sx = 4.6 * s
            let sy = CGFloat(side) * 5.6 * s
            ctx.setFillColor(CGColor(srgbRed: 0.01, green: 0.02, blue: 0.03, alpha: 1.0))
            ctx.fillEllipse(in: CGRect(x: sx - sideR, y: sy - sideR, width: sideR * 2, height: sideR * 2))
        }
        ctx.restoreGState()
    }

    // MARK: - Ink Minimal

    static func drawInkMinimalBody(in ctx: CGContext, s: CGFloat, breath: CGFloat, isDarkMode: Bool, abdomenLag: CGFloat) {
        let ink = isDarkMode
            ? CGColor(srgbRed: 0.94, green: 0.95, blue: 0.97, alpha: 0.96)
            : CGColor(srgbRed: 0.07, green: 0.08, blue: 0.10, alpha: 0.96)
        ctx.setFillColor(ink)

        ctx.saveGState()
        ctx.translateBy(x: -5.2 * s, y: 0)
        ctx.rotate(by: abdomenLag)
        ctx.translateBy(x: 5.2 * s, y: 0)

        // Abdomen, with a gap at the waist
        let len = 14.5 * s * breath
        let wid = 9.2 * s * breath
        let startX = -5.8 * s
        ctx.beginPath()
        ctx.move(to: CGPoint(x: startX, y: 0))
        ctx.addCurve(
            to: CGPoint(x: startX - len, y: 0),
            control1: CGPoint(x: startX - len * 0.22, y: wid * 0.72),
            control2: CGPoint(x: startX - len * 0.78, y: wid * 0.62)
        )
        ctx.addCurve(
            to: CGPoint(x: startX, y: 0),
            control1: CGPoint(x: startX - len * 0.78, y: -wid * 0.62),
            control2: CGPoint(x: startX - len * 0.22, y: -wid * 0.72)
        )
        ctx.closePath()
        ctx.fillPath()
        ctx.restoreGState()

        // Head
        ctx.fillEllipse(in: CGRect(x: -3.2 * s, y: -4.4 * s, width: 9.8 * s, height: 8.8 * s))
    }

    // MARK: - Radioactive Origin

    static func drawRadioactiveOriginBody(in ctx: CGContext, s: CGFloat, breath: CGFloat, look: Vec2, bioPulse: CGFloat, abdomenLag: CGFloat) {
        let abdLen = 14.2 * s * breath
        let abdWid = 10.6 * s * breath
        let abdX = -11.0 * s
        let abdRect = CGRect(x: abdX - abdLen * 0.5, y: -abdWid * 0.5, width: abdLen, height: abdWid)

        ctx.saveGState()
        ctx.translateBy(x: -4.5 * s, y: 0)
        ctx.rotate(by: abdomenLag)
        ctx.translateBy(x: 4.5 * s, y: 0)

        // Abdomen
        ctx.setFillColor(CGColor(srgbRed: 0.05, green: 0.15, blue: 0.42, alpha: 0.99))
        ctx.fillEllipse(in: abdRect)
        ctx.setStrokeColor(CGColor(srgbRed: 0.03, green: 0.08, blue: 0.24, alpha: 0.95))
        ctx.setLineWidth(0.9 * s)
        ctx.strokeEllipse(in: abdRect)

        // Hourglass
        ctx.setFillColor(CGColor(srgbRed: 0.94, green: 0.10, blue: 0.18, alpha: 0.98))
        ctx.beginPath()
        ctx.move(to: CGPoint(x: abdX + abdLen * 0.32, y: 0))
        ctx.addLine(to: CGPoint(x: abdX + abdLen * 0.08, y: 3.2 * s))
        ctx.addLine(to: CGPoint(x: abdX, y: 1.2 * s))
        ctx.addLine(to: CGPoint(x: abdX - abdLen * 0.12, y: 3.4 * s))
        ctx.addLine(to: CGPoint(x: abdX - abdLen * 0.34, y: 0))
        ctx.addLine(to: CGPoint(x: abdX - abdLen * 0.12, y: -3.4 * s))
        ctx.addLine(to: CGPoint(x: abdX, y: -1.2 * s))
        ctx.addLine(to: CGPoint(x: abdX + abdLen * 0.08, y: -3.2 * s))
        ctx.closePath()
        ctx.fillPath()
        ctx.restoreGState()

        // Head
        let cephRect = CGRect(x: -4.8 * s, y: -5.4 * s, width: 11.4 * s, height: 10.8 * s)
        ctx.setFillColor(CGColor(srgbRed: 0.06, green: 0.19, blue: 0.52, alpha: 0.99))
        ctx.fillEllipse(in: cephRect)
        ctx.setStrokeColor(CGColor(srgbRed: 0.92, green: 0.12, blue: 0.18, alpha: 0.9))
        ctx.setLineWidth(0.95 * s)
        ctx.strokeEllipse(in: cephRect)

        // Eyes
        let eyeFill = bioPulse > 0.2
            ? CGColor(srgbRed: 0.30, green: 1.0, blue: 0.62, alpha: 1.0)
            : CGColor(srgbRed: 0.22, green: 0.82, blue: 1.0, alpha: 1.0)
        drawTinyEyes(in: ctx, x: 5.0 * s, spread: 1.9 * s, r: 1.25 * s, look: look,
                     fill: eyeFill,
                     glint: CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.95))
    }

    // MARK: - Suit Spider

    static func drawSuitSpiderBody(in ctx: CGContext, s: CGFloat, breath: CGFloat, squint: CGFloat, abdomenLag: CGFloat) {
        let abdLen = 13.6 * s * breath
        let abdWid = 10.8 * s * breath
        let abdX = -10.8 * s
        let abdRect = CGRect(x: abdX - abdLen * 0.5, y: -abdWid * 0.5, width: abdLen, height: abdWid)

        ctx.saveGState()
        ctx.translateBy(x: -4.5 * s, y: 0)
        ctx.rotate(by: abdomenLag)
        ctx.translateBy(x: 4.5 * s, y: 0)

        // Abdomen and center stripe
        ctx.setFillColor(CGColor(srgbRed: 0.09, green: 0.29, blue: 0.77, alpha: 0.99))
        ctx.fillEllipse(in: abdRect)

        ctx.saveGState()
        ctx.addEllipse(in: abdRect)
        ctx.clip()
        let stripeH = abdWid * 0.46
        ctx.setFillColor(CGColor(srgbRed: 0.86, green: 0.10, blue: 0.16, alpha: 0.99))
        ctx.fill(CGRect(x: abdRect.minX, y: -stripeH * 0.5, width: abdRect.width, height: stripeH))

        ctx.setStrokeColor(CGColor(srgbRed: 0.06, green: 0.06, blue: 0.08, alpha: 0.92))
        ctx.setLineWidth(0.75 * s)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: abdRect.minX, y: -stripeH * 0.5))
        ctx.addLine(to: CGPoint(x: abdRect.maxX, y: -stripeH * 0.5))
        ctx.move(to: CGPoint(x: abdRect.minX, y: stripeH * 0.5))
        ctx.addLine(to: CGPoint(x: abdRect.maxX, y: stripeH * 0.5))
        for frac in [0.25, 0.5, 0.75] {
            let rx = abdRect.minX + abdRect.width * CGFloat(frac)
            ctx.move(to: CGPoint(x: rx, y: -stripeH * 0.5))
            ctx.addLine(to: CGPoint(x: rx, y: stripeH * 0.5))
        }
        ctx.strokePath()
        ctx.restoreGState()

        ctx.setStrokeColor(CGColor(srgbRed: 0.06, green: 0.06, blue: 0.08, alpha: 0.92))
        ctx.setLineWidth(0.95 * s)
        ctx.strokeEllipse(in: abdRect)
        ctx.restoreGState()

        // Head with web lines
        let cephRect = CGRect(x: -5.2 * s, y: -6.2 * s, width: 12.6 * s, height: 12.4 * s)
        ctx.setFillColor(CGColor(srgbRed: 0.86, green: 0.10, blue: 0.16, alpha: 0.99))
        ctx.fillEllipse(in: cephRect)
        ctx.setStrokeColor(CGColor(srgbRed: 0.06, green: 0.06, blue: 0.08, alpha: 0.92))
        ctx.strokeEllipse(in: cephRect)

        // The eyes narrow while hunting and widen when startled.
        let lensSpread = (1.0 - squint * 0.35)
        for side in [-1.0, 1.0] {
            let sd = CGFloat(side)
            let p1 = CGPoint(x: 6.4 * s, y: sd * 0.9 * s)
            let p2 = CGPoint(x: 2.2 * s, y: sd * (4.6 * lensSpread) * s)
            let ctrlOut = CGPoint(x: 6.6 * s, y: sd * (4.2 * lensSpread) * s)
            let ctrlIn = CGPoint(x: 3.4 * s, y: sd * 1.4 * s)

            ctx.beginPath()
            ctx.move(to: p1)
            ctx.addQuadCurve(to: p2, control: ctrlOut)
            ctx.addQuadCurve(to: p1, control: ctrlIn)
            ctx.closePath()
            ctx.setFillColor(CGColor(srgbRed: 0.99, green: 0.99, blue: 1.0, alpha: 1.0))
            ctx.setStrokeColor(CGColor(srgbRed: 0.05, green: 0.05, blue: 0.07, alpha: 0.98))
            ctx.setLineWidth(1.05 * s)
            ctx.drawPath(using: .fillStroke)
        }
    }

    // MARK: - Blocky (Mossback)

    /// Stone, accent and eye colors for one Blocky look, plus its back pattern.
    struct MossbackPalette {
        var stone = RGBColor(r: 0.24, g: 0.23, b: 0.24)
        var legs = RGBColor(r: 0.21, g: 0.20, b: 0.20)
        var accent = RGBColor(r: 0.48, g: 0.36, b: 0.28)
        var eyes = RGBColor(r: 0.86, g: 0.10, b: 0.18)
        var marking: CustomMarking? = nil

        init() {}

        init(_ preset: CustomSpiderPreset) {
            stone = preset.bodyColor
            legs = preset.legColor
            accent = preset.accentColor
            eyes = preset.eyeColor
            marking = preset.marking
        }
    }

    private static func mossbackAbdomen(_ marking: CustomMarking?) -> [String] {
        switch marking {
        case .bioSpots:
            return [
                "##########",
                "#DDABMMBH#",
                "#DBMmCBAB#",
                "#DABCBAHH#",
                "#DBCMMBAB#",
                "#DABMmAAH#",
                "#DBCBCBAB#",
                "#DAMMBAAH#",
                "#DBMmCBAB#",
                "#DDABCBHH#",
                "##########"
            ]
        case .chevrons:
            return [
                "##########",
                "#DDABMABH#",
                "#DABMmBAH#",
                "#DBMmBAHH#",
                "#DMmBAMAB#",
                "#DmBAMmAH#",
                "#DMmBAMAB#",
                "#DBMmBAHH#",
                "#DABMmBAH#",
                "#DDABMABH#",
                "##########"
            ]
        default:
            return [
                "##########",
                "#DDABMMBH#",
                "#DABMmBAB#",
                "#DmABCBHH#",
                "#DAMBCBAB#",
                "#DABmCBAH#",
                "#DABCMBAB#",
                "#DABCAMAH#",
                "#DABCALAB#",
                "#DDABCBHH#",
                "##########"
            ]
        }
    }

    static func drawMossbackBody(in ctx: CGContext, s: CGFloat, breath _: CGFloat, look: Vec2, squint: CGFloat, headTurn: CGFloat, fangs: CGFloat, abdomenLag _: CGFloat, palette: MossbackPalette = MossbackPalette()) {
        let highlight = CGColor(
            srgbRed: min(1.0, CGFloat(palette.stone.r) + (1.0 - CGFloat(palette.stone.r)) * 0.14),
            green: min(1.0, CGFloat(palette.stone.g) + (1.0 - CGFloat(palette.stone.g)) * 0.14),
            blue: min(1.0, CGFloat(palette.stone.b) + (1.0 - CGFloat(palette.stone.b)) * 0.14),
            alpha: 1.0
        )
        let colors: [Character: CGColor] = [
            "#": cgColor(palette.stone, darken: 0.34),
            "A": cgColor(palette.stone),
            "B": cgColor(palette.stone, darken: 0.83),
            "C": cgColor(palette.stone, darken: 0.65),
            "D": cgColor(palette.stone, darken: 0.50),
            "H": highlight,
            "M": cgColor(palette.accent),
            "m": cgColor(palette.accent, darken: 0.77),
            "L": cgColor(palette.accent)
        ]
        let abdomen = mossbackAbdomen(palette.marking)
        let thorax = [
            "####",
            "#DA#",
            "#BM#",
            "#AB#",
            "#MB#",
            "#DA#",
            "####"
        ]
        let head = [
            "#######",
            "#DDABH#",
            "#DBAMH#",
            "#DABAH#",
            "#DAAAH#",
            "#DABAH#",
            "#DBAMH#",
            "#DDABH#",
            "#######"
        ]
        let cell = 1.28 * s

        ctx.saveGState()
        ctx.setShouldAntialias(false)

        func drawCells(_ rows: [String], center: CGPoint, size: CGFloat) {
            var paths: [Character: CGMutablePath] = [:]
            for (rowIndex, row) in rows.enumerated() {
                let minX = center.x - CGFloat(row.count) * size * 0.5
                let y = center.y + (CGFloat(rows.count - 1) * 0.5 - CGFloat(rowIndex)) * size
                for (column, symbol) in row.enumerated() where colors[symbol] != nil {
                    let path = paths[symbol] ?? CGMutablePath()
                    path.addRect(CGRect(x: minX + CGFloat(column) * size, y: y, width: size, height: size))
                    paths[symbol] = path
                }
            }
            for (symbol, path) in paths {
                guard let color = colors[symbol] else { continue }
                ctx.setFillColor(color)
                ctx.addPath(path)
                ctx.fillPath()
            }
        }

        // Sharp 3-box silhouette: stout abdomen cube, compact thorax, wide square head.
        drawCells(abdomen, center: CGPoint(x: -7.5 * cell, y: 0), size: cell)
        drawCells(thorax, center: CGPoint(x: -1.0 * cell, y: 0), size: cell)

        let headOffset = headTurn == 0 ? 0 : (headTurn > 0 ? cell : -cell)
        ctx.saveGState()
        ctx.translateBy(x: 0, y: headOffset)
        drawCells(head, center: CGPoint(x: 4.0 * cell, y: 0), size: cell)

        let eyeColor = cgColor(palette.eyes)
        let pupil = cgColor(palette.eyes, darken: 0.22)
        let blinking = squint >= 0.45
        let eyes = CGMutablePath()
        for side in [-1.0, 1.0] as [CGFloat] {
            let eyeY = side > 0 ? 1.0 * cell : -3.0 * cell
            eyes.addRect(CGRect(x: 5.2 * cell, y: eyeY, width: 2.0 * cell, height: blinking ? cell : 2.0 * cell))
            let smallY = side > 0 ? 3.1 * cell : -4.1 * cell
            eyes.addRect(CGRect(x: 4.0 * cell, y: smallY, width: cell, height: cell))
        }
        if !blinking {
            // A square glow around the two main eyes.
            let glow = CGMutablePath()
            for eyeY in [0.6 * cell, -3.4 * cell] {
                glow.addRect(CGRect(x: 4.8 * cell, y: eyeY, width: 2.8 * cell, height: 2.8 * cell))
            }
            ctx.setFillColor(cgColor(palette.eyes, alpha: 0.30))
            ctx.addPath(glow)
            ctx.fillPath()
        }
        ctx.setFillColor(eyeColor)
        ctx.addPath(eyes)
        ctx.fillPath()

        if !blinking {
            let pupils = CGMutablePath()
            let lookX: CGFloat = look.x >= 0 ? 1.0 : 0.0
            let lookY: CGFloat = look.y >= 0 ? 1.0 : 0.0
            for side in [-1.0, 1.0] as [CGFloat] {
                let eyeY = side > 0 ? 1.0 * cell : -3.0 * cell
                pupils.addRect(CGRect(
                    x: (5.2 + lookX) * cell,
                    y: eyeY + lookY * cell,
                    width: cell,
                    height: cell
                ))
            }
            ctx.setFillColor(pupil)
            ctx.addPath(pupils)
            ctx.fillPath()
        }

        // Chunky square fangs with dark outline.
        let fangReach = fangs >= 0.45 ? 2.4 * cell : 1.7 * cell
        let fangRim = CGMutablePath()
        fangRim.addRect(CGRect(x: 7.4 * cell, y: 0.4 * cell, width: fangReach, height: 1.4 * cell))
        fangRim.addRect(CGRect(x: 7.4 * cell, y: -1.8 * cell, width: fangReach, height: 1.4 * cell))
        ctx.setFillColor(colors["#"]!)
        ctx.addPath(fangRim)
        ctx.fillPath()

        let fangCore = CGMutablePath()
        fangCore.addRect(CGRect(x: 7.6 * cell, y: 0.6 * cell, width: fangReach - 0.5 * cell, height: 1.0 * cell))
        fangCore.addRect(CGRect(x: 7.6 * cell, y: -1.6 * cell, width: fangReach - 0.5 * cell, height: 1.0 * cell))
        ctx.setFillColor(colors["C"]!)
        ctx.addPath(fangCore)
        ctx.fillPath()

        ctx.restoreGState()
        ctx.restoreGState()
    }

    static func drawTinyEyes(
        in ctx: CGContext,
        x: CGFloat,
        spread: CGFloat,
        r: CGFloat,
        look: Vec2,
        fill: CGColor,
        glint: CGColor
    ) {
        let gx = CGFloat(look.x) * r * 0.35
        let gy = CGFloat(look.y) * r * 0.35
        for side in [-1.0, 1.0] {
            let ey = CGFloat(side) * spread
            ctx.setFillColor(fill)
            ctx.fillEllipse(in: CGRect(x: x - r, y: ey - r, width: r * 2, height: r * 2))
            let gr = r * 0.42
            ctx.setFillColor(glint)
            ctx.fillEllipse(in: CGRect(x: x + gx - gr, y: ey + gy - gr, width: gr * 2, height: gr * 2))
        }
    }
}
