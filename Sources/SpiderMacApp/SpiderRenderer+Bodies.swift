import AppKit
import CoreGraphics
import SpiderCore

extension SpiderRenderer {
    // MARK: - Shared Color & Geometry Helpers

    struct BodyRGB {
        let r: CGFloat, g: CGFloat, b: CGFloat
        func mix(_ other: BodyRGB, _ t: CGFloat) -> BodyRGB {
            BodyRGB(r: r + (other.r - r) * t, g: g + (other.g - g) * t, b: b + (other.b - b) * t)
        }
        func scaled(_ k: CGFloat) -> BodyRGB {
            BodyRGB(r: min(1, max(0, r * k)), g: min(1, max(0, g * k)), b: min(1, max(0, b * k)))
        }
        func cg(_ a: CGFloat = 1.0) -> CGColor {
            CGColor(srgbRed: r, green: g, blue: b, alpha: a)
        }
    }

    @MainActor private static let jumpingEyeGradient: CGGradient = CGGradient(
        colorsSpace: sRGBSpace,
        colors: [
            CGColor(srgbRed: 0.08, green: 0.14, blue: 0.20, alpha: 1),
            CGColor(srgbRed: 0.02, green: 0.02, blue: 0.04, alpha: 1)
        ] as CFArray,
        locations: [0, 1]
    )!

    /// Realistic pear-shouldered arachnid abdomen extending along -X (waist near x = -2.2*s, tail near x = -len*s).
    static func pearAbdomenPath(s: CGFloat, breath: CGFloat, rx: CGFloat = 6.4, len: CGFloat = 17.2) -> CGPath {
        let w = rx * s * breath
        let l = len * s * breath
        let startX = -2.2 * s
        let endX = startX - l
        let shX = startX - l * 0.34
        let p = CGMutablePath()
        p.move(to: CGPoint(x: startX, y: 0))
        p.addCurve(
            to: CGPoint(x: shX, y: w),
            control1: CGPoint(x: startX - l * 0.04, y: w * 0.74),
            control2: CGPoint(x: startX - l * 0.18, y: w * 1.06)
        )
        p.addCurve(
            to: CGPoint(x: endX, y: 0),
            control1: CGPoint(x: startX - l * 0.66, y: w * 0.92),
            control2: CGPoint(x: endX + l * 0.06, y: w * 0.42)
        )
        p.addCurve(
            to: CGPoint(x: shX, y: -w),
            control1: CGPoint(x: endX + l * 0.06, y: -w * 0.42),
            control2: CGPoint(x: startX - l * 0.66, y: -w * 0.92)
        )
        p.addCurve(
            to: CGPoint(x: startX, y: 0),
            control1: CGPoint(x: startX - l * 0.18, y: -w * 1.06),
            control2: CGPoint(x: startX - l * 0.04, y: -w * 0.74)
        )
        p.closeSubpath()
        return p
    }

    // MARK: - 1. Black Widow Trio (R1 Ruby / R5b Sapphire / W3b+P18 Tiger)

    static func drawOrbWeaverBody(
        in ctx: CGContext,
        s: CGFloat,
        breath: CGFloat,
        look: Vec2,
        abdomenLag: CGFloat,
        variant: Int = 0
    ) {
        let baseChitin: BodyRGB
        let rimLight: BodyRGB
        let darkEdge: BodyRGB
        switch variant {
        case 1: // R5b · Sapphire (midnight-navy lacquer + icy-cobalt lance spine)
            baseChitin = BodyRGB(r: 0.05, g: 0.08, b: 0.16)
            rimLight = BodyRGB(r: 0.24, g: 0.40, b: 0.68)
            darkEdge = BodyRGB(r: 0.015, g: 0.025, b: 0.06)
        case 2: // W3b + P18 · Tiger (espresso-bronze lacquer + antique-gold tiger brindle)
            baseChitin = BodyRGB(r: 0.18, g: 0.11, b: 0.06)
            rimLight = BodyRGB(r: 0.54, g: 0.38, b: 0.20)
            darkEdge = BodyRGB(r: 0.05, g: 0.03, b: 0.02)
        default: // R1 · Ruby (piano-black 3D lacquer + razor ruby hourglass)
            baseChitin = BodyRGB(r: 0.055, g: 0.055, b: 0.065)
            rimLight = BodyRGB(r: 0.30, g: 0.32, b: 0.38)
            darkEdge = BodyRGB(r: 0.015, g: 0.015, b: 0.02)
        }

        ctx.saveGState()
        ctx.translateBy(x: -2.8 * s, y: 0)
        ctx.rotate(by: abdomenLag)
        ctx.translateBy(x: 2.8 * s, y: 0)

        let abd = pearAbdomenPath(s: s, breath: breath, rx: 6.8, len: 16.4)
        ctx.saveGState()
        ctx.addPath(abd)
        ctx.clip()

        // 3D glossy lacquer chitin dome shading
        if let ag = CGGradient(
            colorsSpace: sRGBSpace,
            colors: [rimLight.mix(baseChitin, 0.52).cg(), baseChitin.cg(), darkEdge.cg()] as CFArray,
            locations: [0, 0.50, 1]
        ) {
            ctx.drawRadialGradient(
                ag,
                startCenter: CGPoint(x: -7.8 * s, y: -2.4 * s),
                startRadius: 0.6 * s,
                endCenter: CGPoint(x: -10.4 * s, y: 0.9 * s),
                endRadius: 11.4 * s,
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
        }

        if variant == 0 {
            // R1: Razor-sharp ruby hourglass
            let hg = CGMutablePath()
            hg.move(to: CGPoint(x: -7.4 * s, y: -2.35 * s))
            hg.addLine(to: CGPoint(x: -7.4 * s, y: 2.35 * s))
            hg.addLine(to: CGPoint(x: -10.3 * s, y: 0.42 * s))
            hg.addLine(to: CGPoint(x: -13.3 * s, y: 2.05 * s))
            hg.addLine(to: CGPoint(x: -13.3 * s, y: -2.05 * s))
            hg.addLine(to: CGPoint(x: -10.3 * s, y: -0.42 * s))
            hg.closeSubpath()
            ctx.setFillColor(CGColor(srgbRed: 0.88, green: 0.08, blue: 0.13, alpha: 0.98))
            ctx.addPath(hg)
            ctx.fillPath()
            // Hot scarlet inner highlight
            let inner = CGMutablePath()
            inner.move(to: CGPoint(x: -7.9 * s, y: -1.45 * s))
            inner.addLine(to: CGPoint(x: -7.9 * s, y: 1.45 * s))
            inner.addLine(to: CGPoint(x: -10.3 * s, y: 0.18 * s))
            inner.addLine(to: CGPoint(x: -12.7 * s, y: 1.25 * s))
            inner.addLine(to: CGPoint(x: -12.7 * s, y: -1.25 * s))
            inner.addLine(to: CGPoint(x: -10.3 * s, y: -0.18 * s))
            inner.closeSubpath()
            ctx.setFillColor(CGColor(srgbRed: 1.0, green: 0.25, blue: 0.22, alpha: 0.72))
            ctx.addPath(inner)
            ctx.fillPath()
        } else if variant == 1 {
            // R5b: Sharp icy-cobalt Lance Spine
            let lance = CGMutablePath()
            lance.move(to: CGPoint(x: -5.4 * s, y: 0))
            lance.addLine(to: CGPoint(x: -8.2 * s, y: -1.55 * s))
            lance.addLine(to: CGPoint(x: -15.6 * s, y: 0))
            lance.addLine(to: CGPoint(x: -8.2 * s, y: 1.55 * s))
            lance.closeSubpath()
            ctx.setFillColor(CGColor(srgbRed: 0.22, green: 0.56, blue: 0.98, alpha: 0.96))
            ctx.addPath(lance)
            ctx.fillPath()
            // Icy-white inner filament
            let core = CGMutablePath()
            core.move(to: CGPoint(x: -6.4 * s, y: 0))
            core.addLine(to: CGPoint(x: -8.3 * s, y: -0.58 * s))
            core.addLine(to: CGPoint(x: -14.0 * s, y: 0))
            core.addLine(to: CGPoint(x: -8.3 * s, y: 0.58 * s))
            core.closeSubpath()
            ctx.setFillColor(CGColor(srgbRed: 0.80, green: 0.94, blue: 1.0, alpha: 0.92))
            ctx.addPath(core)
            ctx.fillPath()
        } else {
            // W3b + P18: Burnished antique-gold Tiger Brindle (tapered curved lateral stripes)
            let gold = BodyRGB(r: 0.86, g: 0.65, b: 0.26)
            let stripes: [(CGFloat, CGFloat, CGFloat)] = [
                (-5.8, 5.6, 1.55),
                (-8.4, 6.4, 1.40),
                (-11.2, 5.9, 1.35),
                (-13.9, 4.6, 1.25)
            ]
            for (sx, outerY, innerY) in stripes {
                for side in [-1.0 as CGFloat, 1.0 as CGFloat] {
                    let stripe = CGMutablePath()
                    stripe.move(to: CGPoint(x: (sx + 0.55) * s, y: side * outerY * s))
                    stripe.addQuadCurve(
                        to: CGPoint(x: (sx - 0.85) * s, y: side * innerY * s),
                        control: CGPoint(x: (sx - 0.15) * s, y: side * (outerY * 0.55) * s)
                    )
                    stripe.addQuadCurve(
                        to: CGPoint(x: (sx - 0.55) * s, y: side * outerY * s),
                        control: CGPoint(x: (sx - 0.75) * s, y: side * (outerY * 0.55) * s)
                    )
                    stripe.closeSubpath()
                    ctx.setFillColor(gold.cg(0.90))
                    ctx.addPath(stripe)
                    ctx.fillPath()
                }
            }
        }

        // Glossy curved lacquer specular crescent on upper-left flank
        ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: variant == 2 ? 0.16 : 0.24))
        ctx.fillEllipse(in: CGRect(x: -11.4 * s, y: -5.1 * s, width: 5.8 * s, height: 1.9 * s))
        ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.10))
        ctx.fillEllipse(in: CGRect(x: -9.8 * s, y: -4.4 * s, width: 3.4 * s, height: 1.1 * s))
        ctx.restoreGState()

        ctx.setStrokeColor(rimLight.cg(0.32))
        ctx.setLineWidth(0.48 * s)
        ctx.addPath(abd)
        ctx.strokePath()
        ctx.restoreGState()

        // Sculpted glossy cephalothorax + 4 microscopic obsidian eyes
        let cephRect = CGRect(x: -2.9 * s, y: -3.7 * s, width: 8.4 * s, height: 7.4 * s)
        ctx.saveGState()
        ctx.addEllipse(in: cephRect)
        ctx.clip()
        if let cg = CGGradient(
            colorsSpace: sRGBSpace,
            colors: [rimLight.mix(baseChitin, 0.55).cg(), baseChitin.cg(), darkEdge.cg()] as CFArray,
            locations: [0, 0.56, 1]
        ) {
            ctx.drawRadialGradient(cg, startCenter: CGPoint(x: 2.1 * s, y: -1.3 * s), startRadius: 0.3 * s, endCenter: CGPoint(x: 1.2 * s, y: 0.3 * s), endRadius: 5.4 * s, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.16))
        ctx.fillEllipse(in: CGRect(x: -0.2 * s, y: -2.6 * s, width: 3.0 * s, height: 1.1 * s))
        ctx.restoreGState()
        ctx.setStrokeColor(rimLight.cg(0.28))
        ctx.setLineWidth(0.45 * s)
        ctx.strokeEllipse(in: cephRect)

        let gx = CGFloat(look.x) * 0.20 * s
        let gy = CGFloat(look.y) * 0.20 * s
        for (ex, ey, er) in [(4.9, -0.95, 0.52), (4.9, 0.95, 0.52), (4.4, -1.9, 0.36), (4.4, 1.9, 0.36)] as [(CGFloat, CGFloat, CGFloat)] {
            ctx.setFillColor(CGColor(srgbRed: 0.01, green: 0.01, blue: 0.02, alpha: 1))
            ctx.fillEllipse(in: CGRect(x: (ex - er) * s, y: (ey - er) * s, width: er * 2 * s, height: er * 2 * s))
            ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.80))
            ctx.fillEllipse(in: CGRect(x: ex * s + gx - er * 0.2 * s, y: ey * s + gy - er * 0.35 * s, width: er * 0.52 * s, height: er * 0.52 * s))
        }
    }

    // MARK: - 2. Realistic Jumping Spider (Personal-v1.2 Silhouette: JP1 Midnight / JP4+P07 Copper / JP8+P04 Ghost)

    struct JumpingLook {
        let thigh: BodyRGB, shin: BodyRGB, toe: BodyRGB, band: BodyRGB, rim: BodyRGB, fuzz: BodyRGB, fang: BodyRGB
    }

    static func jumpingLook(_ variant: Int) -> JumpingLook {
        switch variant {
        case 1: // Copper
            return JumpingLook(
                thigh: BodyRGB(r: 0.60, g: 0.31, b: 0.18), shin: BodyRGB(r: 0.47, g: 0.23, b: 0.13), toe: BodyRGB(r: 0.24, g: 0.11, b: 0.07),
                band: BodyRGB(r: 0.93, g: 0.79, b: 0.60), rim: BodyRGB(r: 0.95, g: 0.74, b: 0.54), fuzz: BodyRGB(r: 0.80, g: 0.51, b: 0.32), fang: BodyRGB(r: 0.10, g: 0.62, b: 0.60))
        case 2: // Ghost
            return JumpingLook(
                thigh: BodyRGB(r: 0.86, g: 0.84, b: 0.80), shin: BodyRGB(r: 0.74, g: 0.72, b: 0.69), toe: BodyRGB(r: 0.36, g: 0.36, b: 0.39),
                band: BodyRGB(r: 0.42, g: 0.43, b: 0.47), rim: BodyRGB(r: 1.0, g: 0.99, b: 0.97), fuzz: BodyRGB(r: 0.62, g: 0.60, b: 0.58), fang: BodyRGB(r: 0.16, g: 0.52, b: 0.60))
        default: // Midnight
            return JumpingLook(
                thigh: BodyRGB(r: 0.13, g: 0.13, b: 0.15), shin: BodyRGB(r: 0.10, g: 0.10, b: 0.12), toe: BodyRGB(r: 0.05, g: 0.05, b: 0.06),
                band: BodyRGB(r: 0.82, g: 0.81, b: 0.77), rim: BodyRGB(r: 0.52, g: 0.54, b: 0.58), fuzz: BodyRGB(r: 0.34, g: 0.35, b: 0.39), fang: BodyRGB(r: 0.09, g: 0.70, b: 0.44))
        }
    }

    /// Short hairs around the edge of a rounded shape, combed towards the back, so the pattern inside stays sharp.
    private static func drawEdgeFuzz(in ctx: CGContext, center: CGPoint, rx: CGFloat, ry: CGFloat, length: CGFloat, count: Int, seed: Int, color: BodyRGB, width: CGFloat) {
        let hairs = CGMutablePath()
        for i in 0..<count {
            let a = (CGFloat(i) + hairNoise(seed + i)) / CGFloat(count) * 2 * .pi, reach = length * (0.55 + hairNoise(seed + i * 3) * 0.75)
            let x = center.x + cos(a) * rx, y = center.y + sin(a) * ry
            hairs.move(to: CGPoint(x: x, y: y))
            hairs.addLine(to: CGPoint(x: x + (cos(a) - 0.45) * reach, y: y + sin(a) * reach))
        }
        ctx.setLineCap(.round)
        ctx.setStrokeColor(color.cg(0.8))
        ctx.setLineWidth(width)
        ctx.addPath(hairs)
        ctx.strokePath()
    }

    @MainActor static func drawJumpingSpiderBody(
        in ctx: CGContext,
        s: CGFloat,
        breath: CGFloat,
        look: Vec2,
        headTilt: CGFloat,
        abdomenLag: CGFloat,
        variant: Int = 0
    ) {
        let base: BodyRGB
        let crown: BodyRGB
        let dark: BodyRGB
        let mark: BodyRGB
        let chel: BodyRGB
        let palp: BodyRGB
        switch variant {
        case 1: // JP4 + P07 · Copper (warm chestnut-peach velvet + antique-cream Damascus Wave + aqua fangs)
            base = BodyRGB(r: 0.56, g: 0.29, b: 0.17)
            crown = BodyRGB(r: 0.74, g: 0.44, b: 0.28)
            dark = BodyRGB(r: 0.24, g: 0.11, b: 0.07)
            mark = BodyRGB(r: 0.95, g: 0.88, b: 0.76)
            chel = BodyRGB(r: 0.12, g: 0.68, b: 0.66)
            palp = BodyRGB(r: 0.64, g: 0.36, b: 0.22)
        case 2: // JP8 + P04 · Ghost (pearl-ivory velvet + charcoal-slate Botanical Fern + teal fangs)
            base = BodyRGB(r: 0.82, g: 0.80, b: 0.76)
            crown = BodyRGB(r: 0.94, g: 0.93, b: 0.90)
            dark = BodyRGB(r: 0.44, g: 0.43, b: 0.42)
            mark = BodyRGB(r: 0.24, g: 0.26, b: 0.30)
            chel = BodyRGB(r: 0.14, g: 0.54, b: 0.58)
            palp = BodyRGB(r: 0.88, g: 0.87, b: 0.84)
        default: // JP1 · Midnight (obsidian velvet + warm ivory Phidippus chevron & flecks + emerald fangs)
            base = BodyRGB(r: 0.11, g: 0.11, b: 0.13)
            crown = BodyRGB(r: 0.24, g: 0.25, b: 0.28)
            dark = BodyRGB(r: 0.04, g: 0.04, b: 0.05)
            mark = BodyRGB(r: 0.93, g: 0.91, b: 0.85)
            chel = BodyRGB(r: 0.10, g: 0.68, b: 0.44)
            palp = BodyRGB(r: 0.20, g: 0.20, b: 0.23)
        }

        // Compact oval abdomen (smaller than the broad head — authentic Salticid / personal-v1.2 proportion)
        ctx.saveGState()
        ctx.translateBy(x: -3.6 * s, y: 0)
        ctx.rotate(by: abdomenLag)
        ctx.translateBy(x: 3.6 * s, y: 0)

        let abdLen = 12.4 * s * breath
        let abdWid = 10.8 * s * breath
        let abdX = -9.6 * s
        let abdRect = CGRect(x: abdX - abdLen * 0.5, y: -abdWid * 0.5, width: abdLen, height: abdWid)
        let fuzz = jumpingLook(variant).fuzz
        drawEdgeFuzz(in: ctx, center: CGPoint(x: abdX, y: 0), rx: abdLen * 0.47, ry: abdWid * 0.47, length: 1.45 * s, count: 120, seed: 11, color: fuzz, width: 0.2 * s)

        ctx.saveGState()
        ctx.addEllipse(in: abdRect)
        ctx.clip()

        if let ag = CGGradient(
            colorsSpace: sRGBSpace,
            colors: [crown.cg(), base.cg(), dark.cg()] as CFArray,
            locations: [0, 0.54, 1]
        ) {
            ctx.drawRadialGradient(
                ag,
                startCenter: CGPoint(x: abdX + 1.4 * s, y: -1.6 * s),
                startRadius: 0.5 * s,
                endCenter: CGPoint(x: abdX - 0.6 * s, y: 0.6 * s),
                endRadius: abdLen * 0.66,
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
        }

        if variant == 0 {
            // JP1: Phidippus audax ivory dorsal crescent rim, central triangle fleck & twin rear dots
            ctx.setStrokeColor(mark.cg(0.84))
            ctx.setLineWidth(1.05 * s)
            ctx.setLineCap(.round)
            ctx.beginPath()
            ctx.addArc(center: CGPoint(x: abdX + 0.6 * s, y: 0), radius: 3.8 * s, startAngle: -0.95, endAngle: 0.95, clockwise: false)
            ctx.strokePath()
            let tri = CGMutablePath()
            tri.move(to: CGPoint(x: abdX + 1.4 * s, y: 0))
            tri.addLine(to: CGPoint(x: abdX - 1.1 * s, y: -1.55 * s))
            tri.addLine(to: CGPoint(x: abdX - 1.1 * s, y: 1.55 * s))
            tri.closeSubpath()
            ctx.setFillColor(mark.cg(0.92))
            ctx.addPath(tri)
            ctx.fillPath()
            ctx.fillEllipse(in: CGRect(x: abdX - 3.3 * s, y: -2.1 * s, width: 1.3 * s, height: 1.1 * s))
            ctx.fillEllipse(in: CGRect(x: abdX - 3.3 * s, y: 1.0 * s, width: 1.3 * s, height: 1.1 * s))
        } else if variant == 1 {
            // JP4 + P07: Damascus Wave flowing topographic contour bands
            ctx.setStrokeColor(mark.cg(0.76))
            ctx.setLineCap(.round)
            for (idx, xOff) in ([-2.8, -0.8, 1.2, 3.0] as [CGFloat]).enumerated() {
                ctx.setLineWidth((idx == 1 || idx == 2 ? 0.95 : 0.72) * s)
                let wave = CGMutablePath()
                let x0 = abdX + xOff * s
                wave.move(to: CGPoint(x: x0 - 0.8 * s, y: -4.6 * s))
                wave.addCurve(
                    to: CGPoint(x: x0 + 0.6 * s, y: 0),
                    control1: CGPoint(x: x0 + 0.7 * s, y: -3.0 * s),
                    control2: CGPoint(x: x0 - 0.6 * s, y: -1.4 * s)
                )
                wave.addCurve(
                    to: CGPoint(x: x0 - 0.8 * s, y: 4.6 * s),
                    control1: CGPoint(x: x0 - 0.6 * s, y: 1.4 * s),
                    control2: CGPoint(x: x0 + 0.7 * s, y: 3.0 * s)
                )
                ctx.addPath(wave)
                ctx.strokePath()
            }
        } else {
            // JP8 + P04: Botanical Fern delicate central stem + paired angled leaflets
            ctx.setStrokeColor(mark.cg(0.84))
            ctx.setLineWidth(0.75 * s)
            ctx.setLineCap(.round)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: abdX + 3.6 * s, y: 0))
            ctx.addLine(to: CGPoint(x: abdX - 3.8 * s, y: 0))
            ctx.strokePath()
            let fronds: [(CGFloat, CGFloat, CGFloat)] = [
                (2.2, 2.3, 1.1),
                (0.4, 3.0, 1.3),
                (-1.4, 2.6, 1.2),
                (-3.0, 1.7, 0.9)
            ]
            for (fx, span, sweep) in fronds {
                for side in [-1.0 as CGFloat, 1.0 as CGFloat] {
                    let leaf = CGMutablePath()
                    leaf.move(to: CGPoint(x: abdX + fx * s, y: 0))
                    leaf.addQuadCurve(
                        to: CGPoint(x: abdX + (fx - sweep) * s, y: side * span * s),
                        control: CGPoint(x: abdX + (fx - sweep * 0.25) * s, y: side * (span * 0.65) * s)
                    )
                    ctx.setLineWidth(0.82 * s)
                    ctx.addPath(leaf)
                    ctx.strokePath()
                }
            }
        }
        ctx.restoreGState()

        ctx.setStrokeColor(dark.cg(0.42))
        ctx.setLineWidth(0.4 * s)
        ctx.strokeEllipse(in: abdRect)
        ctx.restoreGState()

        // Broad rounded-rect Salticid carapace (personal-v1.2 signature silhouette, tilts with headTilt)
        ctx.saveGState()
        ctx.rotate(by: headTilt)

        let cephRect = CGRect(x: -4.0 * s, y: -7.2 * s, width: 11.8 * s, height: 14.4 * s)
        let cephPath = CGPath(roundedRect: cephRect, cornerWidth: 5.4 * s, cornerHeight: 5.4 * s, transform: nil)
        drawEdgeFuzz(in: ctx, center: CGPoint(x: 1.2 * s, y: 0), rx: 5.4 * s, ry: 6.9 * s, length: 1.15 * s, count: 120, seed: 47, color: fuzz, width: 0.2 * s)

        ctx.saveGState()
        ctx.addPath(cephPath)
        ctx.clip()
        if let hg = CGGradient(
            colorsSpace: sRGBSpace,
            colors: [crown.cg(), base.cg(), dark.cg()] as CFArray,
            locations: [0, 0.55, 1]
        ) {
            ctx.drawRadialGradient(
                hg,
                startCenter: CGPoint(x: 3.4 * s, y: -2.0 * s),
                startRadius: 0.6 * s,
                endCenter: CGPoint(x: 1.6 * s, y: 0.4 * s),
                endRadius: 8.8 * s,
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
        }
        // Subtle ocular crown band
        ctx.setStrokeColor(mark.cg(variant == 2 ? 0.35 : 0.24))
        ctx.setLineWidth(0.95 * s)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: 2.2 * s, y: -5.4 * s))
        ctx.addQuadCurve(to: CGPoint(x: 2.2 * s, y: 5.4 * s), control: CGPoint(x: 3.4 * s, y: 0))
        ctx.strokePath()
        ctx.restoreGState()

        ctx.setStrokeColor(dark.cg(0.45))
        ctx.setLineWidth(0.4 * s)
        ctx.addPath(cephPath)
        ctx.strokePath()

        // Metallic iridescent chelicerae + compact velvety pedipalps
        for side in [-1.0 as CGFloat, 1.0 as CGFloat] {
            let chelRect = CGRect(x: 7.0 * s, y: side > 0 ? 0.25 * s : -2.15 * s, width: 2.1 * s, height: 1.9 * s)
            ctx.setFillColor(chel.cg(0.96))
            ctx.fillEllipse(in: chelRect)
            ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.38))
            ctx.fillEllipse(in: CGRect(x: 7.5 * s, y: side > 0 ? 0.55 * s : -1.75 * s, width: 0.8 * s, height: 0.6 * s))

            let palpRect = CGRect(x: 5.9 * s, y: side > 0 ? 2.4 * s : -4.7 * s, width: 2.5 * s, height: 2.3 * s)
            ctx.setFillColor(palp.cg(0.95))
            ctx.fillEllipse(in: palpRect)
            ctx.setStrokeColor(dark.cg(0.55))
            ctx.setLineWidth(0.45 * s)
            ctx.strokeEllipse(in: palpRect)
        }

        // Realistic curved optical glass lenses (deep obsidian + curved sky-arc reflection, NO flat cartoon circles)
        let gx = CGFloat(look.x) * 0.34 * s
        let gy = CGFloat(look.y) * 0.34 * s
        let eyes: [(CGFloat, CGFloat, CGFloat, Bool)] = [
            (7.1, -1.85, 2.02, true),
            (7.1,  1.85, 2.02, true),
            (6.4, -4.55, 1.16, false),
            (6.4,  4.55, 1.16, false),
            (1.9, -5.25, 0.72, false),
            (1.9,  5.25, 0.72, false)
        ]
        for (ex, ey, er, isMain) in eyes {
            let cx = ex * s
            let cy = ey * s
            let r = er * s
            let eyeRect = CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)
            ctx.saveGState()
            ctx.addEllipse(in: eyeRect)
            ctx.clip()
            ctx.drawRadialGradient(
                jumpingEyeGradient,
                startCenter: CGPoint(x: cx + gx - r * 0.22, y: cy + gy - r * 0.25),
                startRadius: 0.1 * s,
                endCenter: CGPoint(x: cx, y: cy),
                endRadius: r,
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
            // Curved optical glass lens reflection arc
            ctx.setStrokeColor(CGColor(srgbRed: 0.88, green: 0.94, blue: 1.0, alpha: isMain ? 0.78 : 0.62))
            ctx.setLineWidth(isMain ? 0.62 * s : 0.42 * s)
            ctx.setLineCap(.round)
            ctx.beginPath()
            ctx.addArc(
                center: CGPoint(x: cx + gx * 0.5, y: cy + gy * 0.5),
                radius: r * 0.64,
                startAngle: -2.25,
                endAngle: -0.95,
                clockwise: false
            )
            ctx.strokePath()
            if isMain {
                ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.52))
                ctx.fillEllipse(in: CGRect(x: cx + gx * 0.5 + r * 0.18, y: cy + gy * 0.5 + r * 0.22, width: r * 0.28, height: r * 0.28))
            }
            ctx.restoreGState()
            ctx.setStrokeColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.85))
            ctx.setLineWidth(0.42 * s)
            ctx.strokeEllipse(in: eyeRect)
        }
        ctx.restoreGState()
    }

    // MARK: - 4. Bioluminescent (B-A Lagoon / B-C Jelly / B-F Ember)

    static func drawBioluminescentBody(
        in ctx: CGContext,
        s: CGFloat,
        breath: CGFloat,
        look: Vec2,
        bioPulse: CGFloat,
        abdomenLag: CGFloat,
        variant: Int = 0
    ) {
        let pulseBoost = 1.0 + bioPulse * 0.30

        ctx.saveGState()
        ctx.translateBy(x: -3.0 * s, y: 0)
        ctx.rotate(by: abdomenLag)
        ctx.translateBy(x: 3.0 * s, y: 0)

        let abd = pearAbdomenPath(s: s, breath: breath, rx: 6.4, len: 17.2)

        if variant == 0 {
            // B-A · Lagoon (dark abyssal sea-glass + electric glacier-cyan hairline meridian spine)
            let glass = BodyRGB(r: 0.08, g: 0.20, b: 0.28)
            let deep = BodyRGB(r: 0.02, g: 0.05, b: 0.09)
            let glow = BodyRGB(r: 0.14, g: 0.90, b: 1.0)
            let core = BodyRGB(r: 0.86, g: 0.98, b: 1.0)

            ctx.saveGState()
            ctx.addPath(abd)
            ctx.clip()
            if let vol = CGGradient(colorsSpace: sRGBSpace, colors: [glass.cg(0.92), deep.cg(0.98)] as CFArray, locations: [0.12, 1.0]) {
                ctx.drawRadialGradient(vol, startCenter: CGPoint(x: -8.0 * s, y: -1.6 * s), startRadius: 0.6 * s, endCenter: CGPoint(x: -10.2 * s, y: 0), endRadius: 10.4 * s, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            }
            if let aura = CGGradient(colorsSpace: sRGBSpace, colors: [glow.cg(min(1, 0.32 * pulseBoost)), glow.cg(0)] as CFArray, locations: [0, 1]) {
                ctx.drawRadialGradient(aura, startCenter: CGPoint(x: -9.8 * s, y: 0), startRadius: 0.4 * s, endCenter: CGPoint(x: -9.8 * s, y: 0), endRadius: 5.5 * s, options: [])
            }
            ctx.setLineCap(.round)
            ctx.setStrokeColor(glow.cg(min(1, 0.50 * pulseBoost)))
            ctx.setLineWidth(2.1 * s)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: -4.4 * s, y: 0)); ctx.addLine(to: CGPoint(x: -16.4 * s, y: 0))
            ctx.strokePath()
            ctx.setStrokeColor(core.cg(min(1, 0.94 * pulseBoost)))
            ctx.setLineWidth(0.70 * s)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: -4.8 * s, y: 0)); ctx.addLine(to: CGPoint(x: -16.0 * s, y: 0))
            ctx.strokePath()
            ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.16))
            ctx.fillEllipse(in: CGRect(x: -11.4 * s, y: -4.7 * s, width: 5.6 * s, height: 1.6 * s))
            ctx.restoreGState()
            ctx.setStrokeColor(glass.mix(glow, 0.38).cg(0.58))
            ctx.setLineWidth(0.48 * s)
            ctx.addPath(abd)
            ctx.strokePath()
        } else if variant == 1 {
            // B-C · Jelly (deep ocean-plum shell + glowing abyssal rose-pink concentric rings)
            let shell = BodyRGB(r: 0.20, g: 0.07, b: 0.14)
            let deep = BodyRGB(r: 0.06, g: 0.02, b: 0.05)
            let glow = BodyRGB(r: 1.0, g: 0.30, b: 0.64)
            let core = BodyRGB(r: 1.0, g: 0.84, b: 0.92)

            ctx.saveGState()
            ctx.addPath(abd)
            ctx.clip()
            if let fg = CGGradient(
                colorsSpace: sRGBSpace,
                colors: [shell.cg(), deep.cg(), BodyRGB(r: 0.03, g: 0.01, b: 0.025).cg()] as CFArray,
                locations: [0, 0.58, 1.0]
            ) {
                ctx.drawRadialGradient(fg, startCenter: CGPoint(x: -8.6 * s, y: -1.4 * s), startRadius: 0.6 * s, endCenter: CGPoint(x: -10.2 * s, y: 0.4 * s), endRadius: 10.6 * s, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            }
            let outerRing = CGRect(x: -14.2 * s, y: -3.5 * s, width: 8.6 * s, height: 7.0 * s)
            let innerRing = CGRect(x: -12.4 * s, y: -2.0 * s, width: 5.0 * s, height: 4.0 * s)
            for ring in [outerRing, innerRing] {
                ctx.setStrokeColor(glow.cg(min(1, 0.48 * pulseBoost)))
                ctx.setLineWidth(1.9 * s)
                ctx.strokeEllipse(in: ring)
                ctx.setStrokeColor(core.cg(min(1, 0.90 * pulseBoost)))
                ctx.setLineWidth(0.65 * s)
                ctx.strokeEllipse(in: ring)
            }
            ctx.setFillColor(core.cg(0.14))
            ctx.fillEllipse(in: CGRect(x: -11.0 * s, y: -4.4 * s, width: 4.8 * s, height: 1.6 * s))
            ctx.restoreGState()
            ctx.setStrokeColor(glow.cg(0.55))
            ctx.setLineWidth(0.48 * s)
            ctx.addPath(abd)
            ctx.strokePath()
        } else {
            // B-F · Ember (deep twilight-indigo shell + warm coral-orange glowing reef spots)
            let shell = BodyRGB(r: 0.14, g: 0.14, b: 0.20)
            let deep = BodyRGB(r: 0.04, g: 0.04, b: 0.08)
            let glow = BodyRGB(r: 1.0, g: 0.44, b: 0.22)
            let core = BodyRGB(r: 1.0, g: 0.88, b: 0.70)

            ctx.saveGState()
            ctx.addPath(abd)
            ctx.clip()
            if let ag = CGGradient(colorsSpace: sRGBSpace, colors: [shell.cg(), deep.cg(), BodyRGB(r: 0.02, g: 0.02, b: 0.04).cg()] as CFArray, locations: [0, 0.56, 1]) {
                ctx.drawRadialGradient(ag, startCenter: CGPoint(x: -7.8 * s, y: -1.8 * s), startRadius: 0.8 * s, endCenter: CGPoint(x: -10.2 * s, y: 0.4 * s), endRadius: 10.6 * s, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            }
            let spots: [(CGFloat, CGFloat, CGFloat)] = [
                (-6.2, -2.6, 0.65), (-6.4, 2.3, 0.58),
                (-8.4, -0.6, 0.72), (-9.0, -3.5, 0.52), (-8.8, 3.2, 0.62),
                (-11.0, 1.1, 0.68), (-11.6, -2.2, 0.55),
                (-13.6, -0.4, 0.58), (-14.2, 2.0, 0.42), (-14.4, -2.0, 0.40)
            ]
            let spotGrad = CGGradient(colorsSpace: sRGBSpace, colors: [glow.cg(min(1, 0.72 * pulseBoost)), glow.cg(0)] as CFArray, locations: [0, 1])
            for (sx, sy, sr) in spots {
                let pt = CGPoint(x: sx * s, y: sy * s)
                if let pg = spotGrad {
                    ctx.drawRadialGradient(pg, startCenter: pt, startRadius: 0.1 * s, endCenter: pt, endRadius: sr * 3.0 * s, options: [])
                }
                ctx.setFillColor(core.cg(0.95))
                ctx.fillEllipse(in: CGRect(x: pt.x - sr * s, y: pt.y - sr * s, width: sr * 2 * s, height: sr * 2 * s))
            }
            ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.14))
            ctx.fillEllipse(in: CGRect(x: -11.0 * s, y: -4.4 * s, width: 5.0 * s, height: 1.8 * s))
            ctx.restoreGState()
            ctx.setStrokeColor(glow.cg(0.55))
            ctx.setLineWidth(0.48 * s)
            ctx.addPath(abd)
            ctx.strokePath()
        }
        ctx.restoreGState()

        // Cephalothorax + eyes
        let ceph = CGRect(x: -2.9 * s, y: -3.7 * s, width: 8.2 * s, height: 7.4 * s)
        let (cephFill, eyeGlow, eyeCore): (BodyRGB, BodyRGB, BodyRGB) = {
            switch variant {
            case 1: return (BodyRGB(r: 0.14, g: 0.05, b: 0.10), BodyRGB(r: 1.0, g: 0.30, b: 0.64), BodyRGB(r: 1.0, g: 0.84, b: 0.92))
            case 2: return (BodyRGB(r: 0.10, g: 0.10, b: 0.15), BodyRGB(r: 1.0, g: 0.44, b: 0.22), BodyRGB(r: 1.0, g: 0.88, b: 0.70))
            default: return (BodyRGB(r: 0.06, g: 0.16, b: 0.22), BodyRGB(r: 0.14, g: 0.90, b: 1.0), BodyRGB(r: 0.86, g: 0.98, b: 1.0))
            }
        }()
        ctx.setFillColor(cephFill.cg(0.94))
        ctx.fillEllipse(in: ceph)
        ctx.setStrokeColor(eyeGlow.cg(0.55))
        ctx.setLineWidth(0.48 * s)
        ctx.strokeEllipse(in: ceph)
        for (ex, ey, er) in [(4.7, -0.95, 0.56), (4.7, 0.95, 0.56), (4.2, -1.9, 0.38), (4.2, 1.9, 0.38)] as [(CGFloat, CGFloat, CGFloat)] {
            ctx.setFillColor(eyeGlow.cg(0.95))
            ctx.fillEllipse(in: CGRect(x: (ex - er) * s, y: (ey - er) * s, width: er * 2 * s, height: er * 2 * s))
            ctx.setFillColor(eyeCore.cg(0.95))
            ctx.fillEllipse(in: CGRect(x: (ex - er * 0.22) * s, y: (ey - er * 0.32) * s, width: er * 0.5 * s, height: er * 0.5 * s))
        }
    }

    // MARK: - 5. Realistic Origami Spider V2 (Lantern / S1 Shadow / Crane)

    static func drawOrigamiBody(
        in ctx: CGContext,
        s: CGFloat,
        breath: CGFloat,
        abdomenLag: CGFloat,
        variant: Int = 0
    ) {
        let lit: BodyRGB
        let mid: BodyRGB
        let shd: BodyRGB
        let edge: BodyRGB
        switch variant {
        case 1: // Shadow — S1 Shuriken-Star Fold
            lit = BodyRGB(r: 0.30, g: 0.33, b: 0.40)
            mid = BodyRGB(r: 0.19, g: 0.21, b: 0.26)
            shd = BodyRGB(r: 0.10, g: 0.11, b: 0.15)
            edge = BodyRGB(r: 0.84, g: 0.88, b: 0.95)
        case 2: // Crane
            lit = BodyRGB(r: 0.94, g: 0.80, b: 0.42)
            mid = BodyRGB(r: 0.76, g: 0.58, b: 0.20)
            shd = BodyRGB(r: 0.50, g: 0.35, b: 0.10)
            edge = BodyRGB(r: 1.0, g: 0.96, b: 0.78)
        default: // Lantern
            lit = BodyRGB(r: 0.88, g: 0.30, b: 0.24)
            mid = BodyRGB(r: 0.72, g: 0.20, b: 0.17)
            shd = BodyRGB(r: 0.48, g: 0.11, b: 0.11)
            edge = BodyRGB(r: 0.98, g: 0.92, b: 0.82)
        }

        func facet(_ pts: [CGPoint], _ col: BodyRGB) {
            let p = CGMutablePath()
            p.move(to: pts[0])
            for pt in pts.dropFirst() { p.addLine(to: pt) }
            p.closeSubpath()
            ctx.setFillColor(col.cg())
            ctx.addPath(p)
            ctx.fillPath()
            ctx.setStrokeColor(shd.scaled(0.5).cg(0.45))
            ctx.setLineWidth(0.38 * s)
            ctx.addPath(p)
            ctx.strokePath()
        }

        ctx.saveGState()
        ctx.translateBy(x: -2.2 * s, y: 0)
        ctx.rotate(by: abdomenLag)
        ctx.translateBy(x: 2.2 * s, y: 0)

        let b = breath
        let top = CGPoint(x: -2.0 * s, y: 0)
        let ridge = CGPoint(x: -9.6 * s * b, y: 0)
        let tail = CGPoint(x: -19.8 * s * b, y: 0)

        if variant == 0 {
            // Lantern: 2-sided cream reverse paper peeking beneath crimson kite diamond
            facet([top, CGPoint(x: -8.2 * s * b, y: -7.8 * s * b), CGPoint(x: -14.8 * s * b, y: -4.8 * s * b), tail], edge.mix(lit, 0.25))
            facet([top, CGPoint(x: -8.2 * s * b, y: 7.8 * s * b), CGPoint(x: -14.8 * s * b, y: 4.8 * s * b), tail], edge.mix(mid, 0.45))
            let lFlap = CGPoint(x: -8.8 * s * b, y: -5.8 * s * b)
            let rFlap = CGPoint(x: -8.8 * s * b, y: 5.8 * s * b)
            let flapTip = CGPoint(x: -18.0 * s * b, y: 0)
            facet([top, lFlap, ridge], lit)
            facet([top, rFlap, ridge], mid)
            facet([lFlap, flapTip, ridge], lit.mix(mid, 0.30))
            facet([rFlap, flapTip, ridge], shd)
            ctx.setStrokeColor(edge.cg(0.80))
            ctx.setLineWidth(0.55 * s)
            ctx.beginPath()
            ctx.move(to: top); ctx.addLine(to: flapTip)
            ctx.move(to: lFlap); ctx.addLine(to: ridge); ctx.addLine(to: rFlap)
            ctx.strokePath()
        } else if variant == 1 {
            // S1: Shuriken-Star Fold (overlapping star-kite charcoal flaps with sharp silver spine)
            facet([top, CGPoint(x: -6.2 * s * b, y: -9.2 * s * b), CGPoint(x: -11.6 * s * b, y: -3.6 * s * b)], lit)
            facet([top, CGPoint(x: -6.2 * s * b, y: 9.2 * s * b), CGPoint(x: -11.6 * s * b, y: 3.6 * s * b)], shd)
            facet([CGPoint(x: -7.0 * s * b, y: 0), CGPoint(x: -14.0 * s * b, y: -7.6 * s * b), tail], mid)
            facet([CGPoint(x: -7.0 * s * b, y: 0), CGPoint(x: -14.0 * s * b, y: 7.6 * s * b), tail], shd)
            facet([top, CGPoint(x: -10.0 * s * b, y: -4.2 * s * b), CGPoint(x: -17.2 * s * b, y: 0)], lit.mix(edge, 0.18))
            facet([top, CGPoint(x: -10.0 * s * b, y: 4.2 * s * b), CGPoint(x: -17.2 * s * b, y: 0)], mid)
            ctx.setStrokeColor(edge.cg(0.84))
            ctx.setLineWidth(0.55 * s)
            ctx.beginPath()
            ctx.move(to: top); ctx.addLine(to: tail)
            ctx.strokePath()
        } else {
            // Crane: Flared crane-wing side fins + elongated folded tail spike
            let lw = CGPoint(x: -10.8 * s * b, y: -9.8 * s * b)
            let rw = CGPoint(x: -10.8 * s * b, y: 9.8 * s * b)
            let tailLong = CGPoint(x: -21.8 * s * b, y: 0)
            facet([top, lw, CGPoint(x: -13.0 * s * b, y: -3.4 * s * b)], lit)
            facet([top, rw, CGPoint(x: -13.0 * s * b, y: 3.4 * s * b)], shd)
            facet([top, CGPoint(x: -9.2 * s * b, y: -4.4 * s * b), ridge], lit)
            facet([top, CGPoint(x: -9.2 * s * b, y: 4.4 * s * b), ridge], mid)
            facet([CGPoint(x: -9.2 * s * b, y: -4.4 * s * b), tailLong, ridge], mid)
            facet([CGPoint(x: -9.2 * s * b, y: 4.4 * s * b), tailLong, ridge], shd)
            ctx.setStrokeColor(edge.cg(0.82))
            ctx.setLineWidth(0.55 * s)
            ctx.beginPath()
            ctx.move(to: top); ctx.addLine(to: tailLong)
            ctx.strokePath()
        }
        ctx.restoreGState()

        // Folded triangular origami cephalothorax
        let nose = CGPoint(x: 7.8 * s, y: 0)
        let hl = CGPoint(x: 1.8 * s, y: -4.6 * s)
        let hr = CGPoint(x: 1.8 * s, y: 4.6 * s)
        let hc = CGPoint(x: 1.6 * s, y: 0)
        facet([CGPoint(x: 6.2 * s, y: -1.5 * s), CGPoint(x: 9.4 * s, y: -3.0 * s), CGPoint(x: 7.2 * s, y: -0.7 * s)], lit)
        facet([CGPoint(x: 6.2 * s, y: 1.5 * s), CGPoint(x: 9.4 * s, y: 3.0 * s), CGPoint(x: 7.2 * s, y: 0.7 * s)], shd)
        facet([nose, hl, hc], lit)
        facet([nose, hr, hc], mid)
        facet([hl, top, hc], mid)
        facet([hr, top, hc], shd)
        ctx.setStrokeColor(edge.cg(0.78))
        ctx.setLineWidth(0.55 * s)
        ctx.beginPath()
        ctx.move(to: nose); ctx.addLine(to: top)
        ctx.strokePath()
    }

    // MARK: - 6. Realistic Robot Spider V2 (Machined Metal: Stealth / Toxic / Warp)

    static func drawCyberBotBody(
        in ctx: CGContext,
        s: CGFloat,
        breath: CGFloat,
        abdomenLag: CGFloat,
        variant: Int = 0
    ) {
        let chassis: BodyRGB
        let plate: BodyRGB
        let bevel: BodyRGB
        let metalPin: BodyRGB
        let opticTint: BodyRGB
        switch variant {
        case 1: // Toxic — V2 Bio-Hazard Bile (dark gunmetal armor + bubbling radioactive yellow-green dome + shorter needles)
            chassis = BodyRGB(r: 0.21, g: 0.23, b: 0.25)
            plate = BodyRGB(r: 0.36, g: 0.40, b: 0.43)
            bevel = BodyRGB(r: 0.74, g: 0.78, b: 0.80)
            metalPin = BodyRGB(r: 0.68, g: 0.72, b: 0.75)
            opticTint = BodyRGB(r: 0.62, g: 0.96, b: 0.06)
        case 2: // Warp (violet alloy + cyan lens)
            chassis = BodyRGB(r: 0.23, g: 0.14, b: 0.41)
            plate = BodyRGB(r: 0.36, g: 0.22, b: 0.63)
            bevel = BodyRGB(r: 0.72, g: 0.60, b: 0.95)
            metalPin = BodyRGB(r: 0.89, g: 0.84, b: 1.0)
            opticTint = BodyRGB(r: 0.30, g: 0.94, b: 1.0)
        default: // Stealth (matte carbon-graphite + brushed steel hinges + crimson rangefinder lens)
            chassis = BodyRGB(r: 0.12, g: 0.13, b: 0.15)
            plate = BodyRGB(r: 0.21, g: 0.22, b: 0.26)
            bevel = BodyRGB(r: 0.56, g: 0.58, b: 0.62)
            metalPin = BodyRGB(r: 0.72, g: 0.74, b: 0.78)
            opticTint = BodyRGB(r: 0.88, g: 0.18, b: 0.22)
        }

        ctx.saveGState()
        ctx.translateBy(x: -2.2 * s, y: 0)
        ctx.rotate(by: abdomenLag * 0.45)
        ctx.translateBy(x: 2.2 * s, y: 0)

        let b = breath
        let hull = CGMutablePath()
        hull.move(to: CGPoint(x: -1.8 * s, y: 0))
        hull.addLine(to: CGPoint(x: -6.2 * s * b, y: -7.5 * s * b))
        hull.addLine(to: CGPoint(x: -15.0 * s * b, y: -5.6 * s * b))
        hull.addLine(to: CGPoint(x: -18.8 * s * b, y: 0))
        hull.addLine(to: CGPoint(x: -15.0 * s * b, y: 5.6 * s * b))
        hull.addLine(to: CGPoint(x: -6.2 * s * b, y: 7.5 * s * b))
        hull.closeSubpath()

        ctx.saveGState()
        ctx.addPath(hull)
        ctx.clip()
        if let mg = CGGradient(
            colorsSpace: sRGBSpace,
            colors: [bevel.mix(plate, 0.58).cg(), plate.cg(), chassis.scaled(0.55).cg()] as CFArray,
            locations: [0, 0.48, 1]
        ) {
            ctx.drawLinearGradient(mg, start: CGPoint(x: -4 * s, y: -7 * s), end: CGPoint(x: -18 * s, y: 7 * s), options: [])
        }

        if variant == 1 {
            // V2 Bio-Hazard Bile: pressurized radioactive yellow-green dome with toxic bubbles & subtle hull glow spill
            let domeCenter = CGPoint(x: -10.3 * s, y: 0)
            let domeR = 4.2 * s
            let domeRect = CGRect(x: domeCenter.x - domeR, y: domeCenter.y - domeR, width: domeR * 2, height: domeR * 2)
            ctx.setFillColor(CGColor(srgbRed: 0.06, green: 0.12, blue: 0.01, alpha: 1.0))
            ctx.fillEllipse(in: domeRect.insetBy(dx: -0.78 * s, dy: -0.78 * s))

            // Toxic acid glow spill onto gunmetal hull
            if let spill = CGGradient(colorsSpace: sRGBSpace, colors: [opticTint.cg(0.36), opticTint.cg(0)] as CFArray, locations: [0, 1]) {
                ctx.drawRadialGradient(spill, startCenter: domeCenter, startRadius: domeR * 0.8, endCenter: domeCenter, endRadius: domeR * 1.7, options: [])
            }

            ctx.saveGState()
            ctx.addEllipse(in: domeRect)
            ctx.clip()
            if let dg = CGGradient(
                colorsSpace: sRGBSpace,
                colors: [
                    CGColor(srgbRed: 0.96, green: 1.0, blue: 0.30, alpha: 1.0),
                    CGColor(srgbRed: 0.62, green: 0.96, blue: 0.06, alpha: 1.0),
                    CGColor(srgbRed: 0.12, green: 0.24, blue: 0.02, alpha: 1.0)
                ] as CFArray,
                locations: [0.0, 0.52, 1.0]
            ) {
                ctx.drawRadialGradient(
                    dg,
                    startCenter: CGPoint(x: domeCenter.x + 1.0 * s, y: -1.0 * s),
                    startRadius: 0.2 * s,
                    endCenter: domeCenter,
                    endRadius: domeR,
                    options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
                )
            }
            // Suspended toxic venom bubbles inside glass vat
            for (bx, by, br) in [(-1.3, 1.3, 0.92), (1.1, 1.6, 0.62), (-0.4, -1.6, 0.70), (-2.0, -0.5, 0.50)] as [(CGFloat, CGFloat, CGFloat)] {
                let bRect = CGRect(x: domeCenter.x + (bx - br) * s, y: domeCenter.y + (by - br) * s, width: br * 2 * s, height: br * 2 * s)
                ctx.setFillColor(CGColor(srgbRed: 0.96, green: 1.0, blue: 0.36, alpha: 0.76))
                ctx.fillEllipse(in: bRect)
                ctx.setStrokeColor(CGColor(srgbRed: 0.12, green: 0.24, blue: 0.02, alpha: 0.55))
                ctx.setLineWidth(0.35 * s)
                ctx.strokeEllipse(in: bRect)
            }
            // Curved specular glass reflection on dome
            ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.46))
            ctx.fillEllipse(in: CGRect(x: domeCenter.x - 1.2 * s, y: -2.8 * s, width: 3.0 * s, height: 1.25 * s))
            ctx.restoreGState()

            // 4 machined gunmetal-silver cross-clamps locking the glass dome
            ctx.setStrokeColor(bevel.cg(0.95))
            ctx.setLineWidth(0.95 * s)
            ctx.setLineCap(.round)
            for angle in [CGFloat.pi * 0.25, CGFloat.pi * 0.75, CGFloat.pi * 1.25, CGFloat.pi * 1.75] {
                let c = cos(angle), sn = sin(angle)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: domeCenter.x + c * (domeR * 0.58), y: domeCenter.y + sn * (domeR * 0.58)))
                ctx.addLine(to: CGPoint(x: domeCenter.x + c * (domeR + 1.15 * s), y: domeCenter.y + sn * (domeR + 1.15 * s)))
                ctx.strokePath()
            }
        } else {
            // Machined dorsal hatch plate + beveled seam
            let hatch = CGMutablePath()
            hatch.move(to: CGPoint(x: -3.6 * s, y: 0))
            hatch.addLine(to: CGPoint(x: -7.6 * s, y: -3.8 * s))
            hatch.addLine(to: CGPoint(x: -15.0 * s, y: -2.7 * s))
            hatch.addLine(to: CGPoint(x: -16.8 * s, y: 0))
            hatch.addLine(to: CGPoint(x: -15.0 * s, y: 2.7 * s))
            hatch.addLine(to: CGPoint(x: -7.6 * s, y: 3.8 * s))
            hatch.closeSubpath()
            ctx.setFillColor(chassis.mix(plate, 0.45).cg())
            ctx.addPath(hatch)
            ctx.fillPath()
            ctx.setStrokeColor(bevel.cg(0.42))
            ctx.setLineWidth(0.50 * s)
            ctx.addPath(hatch)
            ctx.strokePath()

            // Cooling louver slots + tiny machined steel rivets
            ctx.setStrokeColor(chassis.scaled(0.32).cg())
            ctx.setLineWidth(0.60 * s)
            for xOff in [-8.4, -10.3, -12.2] as [CGFloat] {
                ctx.beginPath()
                ctx.move(to: CGPoint(x: xOff * s, y: -6.0 * s)); ctx.addLine(to: CGPoint(x: (xOff - 0.5) * s, y: -4.0 * s))
                ctx.move(to: CGPoint(x: xOff * s, y: 6.0 * s)); ctx.addLine(to: CGPoint(x: (xOff - 0.5) * s, y: 4.0 * s))
                ctx.strokePath()
            }
            ctx.setFillColor(metalPin.cg(0.80))
            for pt in [CGPoint(x: -7.8 * s, y: -2.5 * s), CGPoint(x: -7.8 * s, y: 2.5 * s),
                       CGPoint(x: -14.0 * s, y: -1.9 * s), CGPoint(x: -14.0 * s, y: 1.9 * s)] {
                ctx.fillEllipse(in: CGRect(x: pt.x - 0.38 * s, y: pt.y - 0.38 * s, width: 0.76 * s, height: 0.76 * s))
            }

            // Single restrained 1px hardware status LED pip
            ctx.setFillColor(opticTint.cg(0.92))
            ctx.fillEllipse(in: CGRect(x: -11.4 * s, y: -0.65 * s, width: 1.3 * s, height: 1.3 * s))
        }
        ctx.restoreGState()

        ctx.setStrokeColor(bevel.cg(0.36))
        ctx.setLineWidth(0.55 * s)
        ctx.addPath(hull)
        ctx.strokePath()
        ctx.restoreGState()

        // Machined sensor turret head + coated dark-glass optical lenses
        let head = CGMutablePath()
        head.move(to: CGPoint(x: 7.4 * s, y: 0))
        head.addLine(to: CGPoint(x: 2.7 * s, y: -4.6 * s))
        head.addLine(to: CGPoint(x: -2.2 * s, y: -3.5 * s))
        head.addLine(to: CGPoint(x: -2.2 * s, y: 3.5 * s))
        head.addLine(to: CGPoint(x: 2.7 * s, y: 4.6 * s))
        head.closeSubpath()

        ctx.saveGState()
        ctx.addPath(head)
        ctx.clip()
        if let mg = CGGradient(
            colorsSpace: sRGBSpace,
            colors: [bevel.mix(plate, 0.58).cg(), plate.cg(), chassis.scaled(0.55).cg()] as CFArray,
            locations: [0, 0.48, 1]
        ) {
            ctx.drawLinearGradient(mg, start: CGPoint(x: 7 * s, y: -4 * s), end: CGPoint(x: -2 * s, y: 4 * s), options: [])
        }
        ctx.restoreGState()
        ctx.setStrokeColor(bevel.cg(0.42))
        ctx.setLineWidth(0.55 * s)
        ctx.addPath(head)
        ctx.strokePath()

        // Shorter precision emerald surgical injector needles on Toxic (M4)
        if variant == 1 {
            for side in [-1.0 as CGFloat, 1.0 as CGFloat] {
                ctx.setStrokeColor(metalPin.cg(0.95))
                ctx.setLineWidth(1.05 * s)
                ctx.setLineCap(.round)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: 5.8 * s, y: side * 1.45 * s))
                ctx.addLine(to: CGPoint(x: 7.9 * s, y: side * 1.15 * s))
                ctx.strokePath()
                ctx.setStrokeColor(opticTint.cg(0.96))
                ctx.setLineWidth(0.68 * s)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: 7.4 * s, y: side * 1.22 * s))
                ctx.addLine(to: CGPoint(x: 8.8 * s, y: side * 0.92 * s))
                ctx.strokePath()
            }
        }

        for (ex, ey, er) in [(4.3, 0.0, 1.35), (2.8, -2.2, 0.78), (2.8, 2.2, 0.78)] as [(CGFloat, CGFloat, CGFloat)] {
            ctx.setFillColor(metalPin.cg(0.90))
            ctx.fillEllipse(in: CGRect(x: (ex - er - 0.28) * s, y: (ey - er - 0.28) * s, width: (er * 2 + 0.56) * s, height: (er * 2 + 0.56) * s))
            ctx.setFillColor(CGColor(srgbRed: 0.03, green: 0.04, blue: 0.05, alpha: 1))
            ctx.fillEllipse(in: CGRect(x: (ex - er) * s, y: (ey - er) * s, width: er * 2 * s, height: er * 2 * s))
            ctx.setFillColor(opticTint.cg(0.55))
            ctx.fillEllipse(in: CGRect(x: (ex - er * 0.45) * s, y: (ey - er * 0.45) * s, width: er * 0.90 * s, height: er * 0.90 * s))
            ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.75))
            ctx.fillEllipse(in: CGRect(x: (ex + er * 0.12) * s, y: (ey - er * 0.40) * s, width: er * 0.42 * s, height: er * 0.36 * s))
        }
    }
}
