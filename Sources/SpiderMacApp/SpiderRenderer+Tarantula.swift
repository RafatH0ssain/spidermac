import CoreGraphics
import SpiderCore

extension SpiderRenderer {
    struct TarantulaLook {
        let shell: BodyRGB, shellRim: BodyRGB, belly: BodyRGB, bellyHair: BodyRGB
        let leg: BodyRGB, legHair: BodyRGB, band: BodyRGB, toe: BodyRGB
    }

    static func tarantulaLook(_ variant: Int) -> TarantulaLook {
        switch variant {
        case 1: // Skeleton
            return TarantulaLook(
                shell: BodyRGB(r: 0.16, g: 0.15, b: 0.14), shellRim: BodyRGB(r: 0.95, g: 0.90, b: 0.81),
                belly: BodyRGB(r: 0.11, g: 0.10, b: 0.10), bellyHair: BodyRGB(r: 0.79, g: 0.73, b: 0.64),
                leg: BodyRGB(r: 0.13, g: 0.12, b: 0.11), legHair: BodyRGB(r: 0.73, g: 0.68, b: 0.60),
                band: BodyRGB(r: 0.94, g: 0.89, b: 0.80), toe: BodyRGB(r: 0.17, g: 0.16, b: 0.15))
        case 2: // Pink Toe
            return TarantulaLook(
                shell: BodyRGB(r: 0.24, g: 0.22, b: 0.27), shellRim: BodyRGB(r: 0.62, g: 0.56, b: 0.66),
                belly: BodyRGB(r: 0.17, g: 0.15, b: 0.19), bellyHair: BodyRGB(r: 0.72, g: 0.48, b: 0.58),
                leg: BodyRGB(r: 0.19, g: 0.17, b: 0.22), legHair: BodyRGB(r: 0.56, g: 0.50, b: 0.60),
                band: BodyRGB(r: 0.25, g: 0.22, b: 0.29), toe: BodyRGB(r: 1.0, g: 0.58, b: 0.68))
        default: // Red Knee
            return TarantulaLook(
                shell: BodyRGB(r: 0.17, g: 0.13, b: 0.11), shellRim: BodyRGB(r: 0.80, g: 0.58, b: 0.38),
                belly: BodyRGB(r: 0.13, g: 0.10, b: 0.09), bellyHair: BodyRGB(r: 0.62, g: 0.42, b: 0.30),
                leg: BodyRGB(r: 0.13, g: 0.11, b: 0.11), legHair: BodyRGB(r: 0.50, g: 0.40, b: 0.34),
                band: BodyRGB(r: 0.93, g: 0.42, b: 0.12), toe: BodyRGB(r: 0.20, g: 0.16, b: 0.15))
        }
    }

    private static let noiseTable: [CGFloat] = (0..<1024).map { n in
        let v = sin(Double(n) * 12.9898) * 43758.5453
        return CGFloat(v - v.rounded(.down))
    }

    /// The same number from 0 to 1 every time, so the fur does not flicker.
    static func hairNoise(_ n: Int) -> CGFloat { noiseTable[n & 1023] }

    private static func addHairs(to path: CGMutablePath, from a: CGPoint, to b: CGPoint, w0: CGFloat, w1: CGFloat, length: CGFloat, count: Int, seed: Int) {
        let dx = b.x - a.x, dy = b.y - a.y, len = max(0.1, hypot(dx, dy))
        let ux = dx / len, uy = dy / len
        for i in 0..<count {
            for side in [CGFloat(-1), 1] {
                let k = seed * 131 + i * 7 + (side > 0 ? 3 : 0)
                let t = (CGFloat(i) + hairNoise(k + 5)) / CGFloat(count)
                let half = (w0 + (w1 - w0) * t) * 0.44
                let x = a.x + dx * t - uy * half * side, y = a.y + dy * t + ux * half * side
                let reach = length * (0.45 + hairNoise(k) * 0.85), lean = 0.35 + hairNoise(k + 11) * 0.75
                path.move(to: CGPoint(x: x, y: y))
                path.addLine(to: CGPoint(x: x + (-uy * side * 0.8 + ux * lean) * reach, y: y + (ux * side * 0.8 + uy * lean) * reach))
            }
        }
    }

    static func drawTarantulaLegs(_ legs: [SpiderLeg], variant: Int, hop: Double, scale: Double, isLeaping: Bool, in ctx: CGContext) {
        let look = tarantulaLook(variant), s = CGFloat(scale), footHop = isLeaping ? 1.0 : 0.55
        let hairs = CGMutablePath(), under = CGMutablePath()
        struct Joints { let hip, knee, ankle, foot: CGPoint; let w: CGFloat }
        var all: [Joints] = []
        for (i, leg) in legs.enumerated() {
            let lift = leg.liftAmount * 4.2 * scale
            let hip = CGPoint(x: leg.worldHip.x, y: leg.worldHip.y + hop)
            let knee = CGPoint(x: leg.worldKnee.x, y: leg.worldKnee.y + hop + lift)
            let ankle = CGPoint(x: leg.worldAnkle.x, y: leg.worldAnkle.y + hop + lift * 0.6)
            let foot = CGPoint(x: leg.worldFoot.x, y: leg.worldFoot.y + hop * footHop + lift * 0.25)
            let w: CGFloat = (leg.pair == 0 || leg.pair == 3 ? 4.1 : 3.7) * s
            all.append(Joints(hip: hip, knee: knee, ankle: ankle, foot: foot, w: w))
            for (hairs, L, N, D) in [(under, CGFloat(1.5), 11, 500), (hairs, CGFloat(2.0), 6, 0)] {
            addHairs(to: hairs, from: hip, to: knee, w0: w, w1: w * 0.92, length: L * s, count: N, seed: i * 3 + D)
            addHairs(to: hairs, from: knee, to: ankle, w0: w * 0.9, w1: w * 0.74, length: L * s, count: N, seed: i * 3 + 1 + D)
            addHairs(to: hairs, from: ankle, to: foot, w0: w * 0.66, w1: w * 0.5, length: L * 0.7 * s, count: N * 2 / 3, seed: i * 3 + 2 + D)
            }
        }
        let shadow = CGMutablePath()
        for j in all { shadow.move(to: CGPoint(x: j.hip.x + 1.6, y: j.hip.y - 3)); for p in [j.knee, j.ankle, j.foot] { shadow.addLine(to: CGPoint(x: p.x + 1.4, y: p.y - 2.8)) } }
        ctx.setLineCap(.round); ctx.setLineJoin(.round)
        ctx.setStrokeColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.18)); ctx.setLineWidth(3.2 * s); ctx.addPath(shadow); ctx.strokePath()
        ctx.setStrokeColor(look.leg.mix(look.legHair, 0.25).cg(0.95)); ctx.setLineWidth(0.34 * s); ctx.addPath(under); ctx.strokePath()
        ctx.setStrokeColor(look.legHair.cg(0.62)); ctx.setLineWidth(0.24 * s); ctx.addPath(hairs); ctx.strokePath()
        func stroke(_ a: CGPoint, _ b: CGPoint, _ w: CGFloat, _ c: BodyRGB) {
            ctx.setStrokeColor(c.cg()); ctx.setLineWidth(w); ctx.move(to: a); ctx.addLine(to: b); ctx.strokePath()
        }
        func mid(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint { CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t) }
        for j in all {
            stroke(j.ankle, j.foot, j.w * 0.52, look.toe)
            stroke(j.knee, j.ankle, j.w * 0.78, look.leg)
            stroke(j.hip, j.knee, j.w, look.leg)
            stroke(mid(j.hip, j.knee, 0.80), mid(j.knee, j.ankle, 0.22), j.w * 0.86, look.band)
            // Soft light along the top of each leg.
            stroke(mid(j.hip, j.knee, 0.15), mid(j.hip, j.knee, 0.7), j.w * 0.22, look.leg.mix(look.legHair, 0.45))
        }
    }

    static func drawTarantulaBody(in ctx: CGContext, s: CGFloat, breath: CGFloat, abdomenLag: CGFloat, variant: Int) {
        let look = tarantulaLook(variant)
        func fuzz(center: CGPoint, rx: CGFloat, ry: CGFloat, length: CGFloat, count: Int, seed: Int, color: BodyRGB) {
            let p = CGMutablePath()
            for i in 0..<count {
                let a = (CGFloat(i) + hairNoise(seed + i * 3)) / CGFloat(count) * 2 * .pi, r = hairNoise(seed + i * 13), lean = 0.2 + hairNoise(seed + i * 17) * 0.7
                let x = center.x + cos(a) * rx * 0.95, y = center.y + sin(a) * ry * 0.95
                // Swept back, away from the head.
                p.move(to: CGPoint(x: x, y: y))
                p.addLine(to: CGPoint(x: x + (cos(a) - lean) * length * (0.4 + r * 0.8), y: y + sin(a) * length * (0.4 + r * 0.8)))
            }
            ctx.setStrokeColor(color.cg(0.75)); ctx.setLineWidth(0.28 * s); ctx.addPath(p); ctx.strokePath()
        }
        func ball(_ rect: CGRect, _ base: BodyRGB, _ light: BodyRGB) {
            ctx.saveGState(); ctx.addEllipse(in: rect); ctx.clip()
            if let g = CGGradient(colorsSpace: sRGBSpace, colors: [base.mix(light, 0.42).cg(), base.cg(), base.scaled(0.55).cg()] as CFArray, locations: [0, 0.55, 1]) {
                ctx.drawRadialGradient(g, startCenter: CGPoint(x: rect.midX + rect.width * 0.12, y: rect.midY + rect.height * 0.16), startRadius: 0,
                                       endCenter: CGPoint(x: rect.midX, y: rect.midY), endRadius: max(rect.width, rect.height) * 0.56, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            }
            ctx.restoreGState()
        }
        ctx.setLineCap(.round)
        ctx.saveGState()
        ctx.translateBy(x: -3.6 * s, y: 0); ctx.rotate(by: abdomenLag); ctx.translateBy(x: 3.6 * s, y: 0)
        let al = 15.5 * s * breath, aw = 13.6 * s * breath, ax = -12.2 * s
        fuzz(center: CGPoint(x: ax, y: 0), rx: al / 2, ry: aw / 2, length: 2.0 * s, count: 64, seed: 5, color: look.belly.mix(look.bellyHair, 0.35))
        fuzz(center: CGPoint(x: ax, y: 0), rx: al / 2, ry: aw / 2, length: 2.8 * s, count: 40, seed: 77, color: look.bellyHair)
        ball(CGRect(x: ax - al / 2, y: -aw / 2, width: al, height: aw), look.belly, look.bellyHair)
        // Fur lying on the abdomen.
        let fur = CGMutablePath()
        for i in 0..<72 {
            let r = sqrt(hairNoise(i * 5 + 1)) * 0.86, a = hairNoise(i * 9 + 2) * 2 * .pi
            let x = ax + cos(a) * r * al / 2, y = sin(a) * r * aw / 2
            fur.move(to: CGPoint(x: x, y: y)); fur.addLine(to: CGPoint(x: x - 1.7 * s, y: y + y * 0.10))
        }
        ctx.setStrokeColor(look.bellyHair.cg(0.5)); ctx.setLineWidth(0.26 * s); ctx.addPath(fur); ctx.strokePath()
        ctx.restoreGState()

        let cw = 12.2 * s, ch = 11.0 * s, cx = 0.9 * s
        fuzz(center: CGPoint(x: cx, y: 0), rx: cw / 2, ry: ch / 2, length: 1.2 * s, count: 36, seed: 90, color: look.shellRim)
        ball(CGRect(x: cx - cw / 2, y: -ch / 2, width: cw, height: ch), look.shell, look.shellRim)
        // Grooves that run out from the middle of the carapace.
        let grooves = CGMutablePath()
        for a in [CGFloat(0.75), 1.45, 2.25, -0.75, -1.45, -2.25] {
            grooves.move(to: CGPoint(x: cx - 1.0 * s + cos(a) * 1.0 * s, y: sin(a) * 1.0 * s))
            grooves.addLine(to: CGPoint(x: cx - 1.0 * s + cos(a) * 4.0 * s, y: sin(a) * 4.0 * s))
        }
        ctx.setStrokeColor(look.shell.scaled(0.5).cg(0.8)); ctx.setLineWidth(0.5 * s); ctx.addPath(grooves); ctx.strokePath()
        ctx.setStrokeColor(look.shellRim.cg(0.55)); ctx.setLineWidth(0.6 * s)
        ctx.strokeEllipse(in: CGRect(x: cx - cw / 2 + 0.4 * s, y: -ch / 2 + 0.4 * s, width: cw - 0.8 * s, height: ch - 0.8 * s))
        // Two friendly front eyes and a small cluster.
        for y in [CGFloat(-1.35), 1.35] {
            ctx.setFillColor(CGColor(srgbRed: 0.02, green: 0.02, blue: 0.03, alpha: 1)); ctx.fillEllipse(in: CGRect(x: cx + 3.3 * s, y: (y - 0.95) * s, width: 1.9 * s, height: 1.9 * s))
            ctx.setFillColor(CGColor(gray: 1, alpha: 0.95)); ctx.fillEllipse(in: CGRect(x: cx + 4.3 * s, y: (y + 0.05) * s, width: 0.62 * s, height: 0.62 * s))
        }
    }
}
