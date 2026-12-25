import SwiftUI
import SpiderCore

/// Small spider icon in the colors of its species or palette.
struct SpiderMiniIcon: View, Equatable {
    let species: SpiderSpecies
    var custom: CustomSpiderPreset? = nil
    var lowRes: Bool = false
    @Environment(\.colorScheme) private var colorScheme

    nonisolated static func == (lhs: SpiderMiniIcon, rhs: SpiderMiniIcon) -> Bool {
        lhs.species == rhs.species && lhs.custom == rhs.custom && lhs.lowRes == rhs.lowRes
    }

    var body: some View {
        Canvas { ctx, size in
            let cx = size.width * 0.5
            let cy = size.height * 0.52

            let (legColor, abdColor, headColor, accentColor): (Color, Color, Color, Color) = {
                if let custom {
                    return (
                        Color(red: custom.legColor.r, green: custom.legColor.g, blue: custom.legColor.b),
                        Color(red: custom.abdomenColor.r, green: custom.abdomenColor.g, blue: custom.abdomenColor.b),
                        Color(red: custom.bodyColor.r, green: custom.bodyColor.g, blue: custom.bodyColor.b),
                        Color(red: custom.accentColor.r, green: custom.accentColor.g, blue: custom.accentColor.b)
                    )
                }
                switch species {
                case .orbWeaver:
                    return (
                        Color(red: 0.14, green: 0.14, blue: 0.16),
                        Color(red: 0.06, green: 0.06, blue: 0.08),
                        Color(red: 0.08, green: 0.08, blue: 0.10),
                        Color(red: 0.90, green: 0.12, blue: 0.16)
                    )
                case .jumpingSpider:
                    return (
                        Color(red: 0.20, green: 0.20, blue: 0.23),
                        Color(red: 0.11, green: 0.11, blue: 0.13),
                        Color(red: 0.12, green: 0.12, blue: 0.14),
                        Color(red: 0.92, green: 0.90, blue: 0.84)
                    )
                case .tarantula:
                    return (
                        Color(red: 0.36, green: 0.27, blue: 0.21),
                        Color(red: 0.26, green: 0.18, blue: 0.14),
                        Color(red: 0.24, green: 0.19, blue: 0.17),
                        Color(red: 0.93, green: 0.42, blue: 0.12)
                    )
                case .radioactiveOrigin:
                    return (
                        Color(red: 0.08, green: 0.20, blue: 0.28),
                        Color(red: 0.06, green: 0.16, blue: 0.22),
                        Color(red: 0.08, green: 0.20, blue: 0.28),
                        Color(red: 0.14, green: 0.90, blue: 1.0)
                    )
                case .suitSpider:
                    return (
                        Color(red: 0.76, green: 0.22, blue: 0.18),
                        Color(red: 0.86, green: 0.28, blue: 0.22),
                        Color(red: 0.88, green: 0.30, blue: 0.24),
                        Color(red: 0.98, green: 0.92, blue: 0.82)
                    )
                case .mossback:
                    return (
                        Color(red: 0.34, green: 0.36, blue: 0.40),
                        Color(red: 0.20, green: 0.22, blue: 0.26),
                        Color(red: 0.26, green: 0.28, blue: 0.32),
                        Color(red: 0.96, green: 0.22, blue: 0.26)
                    )
                }
            }()

            if lowRes {
                let p = max(1.0, (min(size.width, size.height) / 16.0).rounded())
                let ox = (size.width * 0.5).rounded()
                let oy = (size.height * 0.5).rounded()
                func px(_ x: Int, _ y: Int, _ w: Int = 1, _ h: Int = 1, _ col: Color) {
                    let r = CGRect(x: ox + CGFloat(x) * p, y: oy + CGFloat(y) * p, width: CGFloat(w) * p, height: CGFloat(h) * p)
                    ctx.fill(Path(r), with: .color(col))
                }
                let eyeCol: Color = {
                    if let c = custom {
                        return Color(red: c.eyeColor.r, green: c.eyeColor.g, blue: c.eyeColor.b)
                    }
                    return accentColor == .clear ? (colorScheme == .dark ? Color.black : Color.white) : accentColor
                }()
                // 8 stepped pixel legs (mirrored symmetrically left/right)
                for s in [-1, 1] {
                    func legPx(_ offset: Int, _ y: Int, _ w: Int, _ col: Color) {
                        px(s > 0 ? offset : -(offset + w), y, w, 1, col)
                    }
                    legPx(3, -5, 2, legColor); legPx(5, -6, 2, legColor)
                    legPx(3, -2, 3, legColor); legPx(6, -3, 1, accentColor == .clear ? legColor : accentColor)
                    legPx(3,  1, 3, legColor); legPx(6,  2, 1, accentColor == .clear ? legColor : accentColor)
                    legPx(3,  4, 2, legColor); legPx(5,  5, 2, legColor)
                }
                // Blocky outline + abdomen
                px(-4, 0, 8, 7, Color.black.opacity(0.75))
                px(-3, 1, 6, 5, abdColor)
                if accentColor != .clear {
                    px(-1, 2, 2, 3, accentColor)
                }
                // Blocky head + glowing pixel eyes
                px(-3, -6, 6, 6, Color.black.opacity(0.75))
                px(-2, -5, 4, 4, headColor)
                px(-2, -5, 1, 1, eyeCol)
                px( 1, -5, 1, 1, eyeCol)
                return
            }

            let legWidth: CGFloat = species == .tarantula ? 2.0 : species == .jumpingSpider ? 1.5 : 1.15
            var legs = Path()
            let pairs: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
                (-1.5, -5.5, -6.5, -7.2),
                (-0.5, -1.8, -7.4, -2.6),
                ( 0.8,  1.6, -7.2,  2.4),
                ( 2.0,  4.8, -6.0,  7.4)
            ]
            for side in [-1.0, 1.0] {
                let s = CGFloat(side)
                for (hy, ky, fx, fy) in pairs {
                    let start = CGPoint(x: cx + s * 1.6, y: cy + hy)
                    let knee = CGPoint(x: cx + s * abs(fx) * 0.62, y: cy + ky)
                    let foot = CGPoint(x: cx + s * abs(fx), y: cy + fy)
                    legs.move(to: start)
                    legs.addLine(to: knee)
                    legs.addLine(to: foot)
                }
            }
            ctx.stroke(legs, with: .color(legColor), style: StrokeStyle(lineWidth: legWidth, lineCap: .round, lineJoin: .round))

            if species == .suitSpider {
                // Crisp folded origami diamond abdomen & triangular head
                var abd = Path()
                abd.move(to: CGPoint(x: cx, y: cy + 0.2))
                abd.addLine(to: CGPoint(x: cx + 3.2, y: cy + 3.4))
                abd.addLine(to: CGPoint(x: cx, y: cy + 7.4))
                abd.addLine(to: CGPoint(x: cx - 3.2, y: cy + 3.4))
                abd.closeSubpath()
                ctx.fill(abd, with: .color(abdColor))

                var head = Path()
                head.move(to: CGPoint(x: cx, y: cy - 4.4))
                head.addLine(to: CGPoint(x: cx + 2.5, y: cy - 0.6))
                head.addLine(to: CGPoint(x: cx, y: cy + 0.6))
                head.addLine(to: CGPoint(x: cx - 2.5, y: cy - 0.6))
                head.closeSubpath()
                ctx.fill(head, with: .color(headColor))
            } else if species == .mossback {
                // Swept hexagonal stealth-drone hull & angular turret head
                var hull = Path()
                hull.move(to: CGPoint(x: cx, y: cy + 0.4))
                hull.addLine(to: CGPoint(x: cx + 3.2, y: cy + 2.4))
                hull.addLine(to: CGPoint(x: cx + 2.4, y: cy + 5.8))
                hull.addLine(to: CGPoint(x: cx, y: cy + 7.2))
                hull.addLine(to: CGPoint(x: cx - 2.4, y: cy + 5.8))
                hull.addLine(to: CGPoint(x: cx - 3.2, y: cy + 2.4))
                hull.closeSubpath()
                ctx.fill(hull, with: .color(abdColor))

                var head = Path()
                head.move(to: CGPoint(x: cx, y: cy - 4.2))
                head.addLine(to: CGPoint(x: cx + 2.4, y: cy - 1.4))
                head.addLine(to: CGPoint(x: cx + 1.8, y: cy + 0.6))
                head.addLine(to: CGPoint(x: cx - 1.8, y: cy + 0.6))
                head.addLine(to: CGPoint(x: cx - 2.4, y: cy - 1.4))
                head.closeSubpath()
                ctx.fill(head, with: .color(headColor))
            } else {
                let abdW: CGFloat = species == .tarantula ? 7.0 : species == .jumpingSpider ? 5.6 : 5.4
                let abdH: CGFloat = species == .jumpingSpider ? 5.8 : 6.8
                let abdRect = CGRect(x: cx - abdW * 0.5, y: cy + 0.4, width: abdW, height: abdH)
                ctx.fill(Path(ellipseIn: abdRect), with: .color(abdColor))

                let headW: CGFloat = species == .jumpingSpider ? 6.0 : 4.4
                let headH: CGFloat = species == .jumpingSpider ? 4.8 : 4.4
                let headRect = CGRect(x: cx - headW * 0.5, y: cy - headH + 0.6, width: headW, height: headH)
                ctx.fill(Path(ellipseIn: headRect), with: .color(headColor))
            }

            switch species {
            case .orbWeaver:
                // Black Widow hourglass
                var hg = Path()
                hg.move(to: CGPoint(x: cx - 1.4, y: cy + 2.0))
                hg.addLine(to: CGPoint(x: cx + 1.4, y: cy + 2.0))
                hg.addLine(to: CGPoint(x: cx - 1.2, y: cy + 5.2))
                hg.addLine(to: CGPoint(x: cx + 1.2, y: cy + 5.2))
                hg.closeSubpath()
                ctx.fill(hg, with: .color(accentColor))
            case .jumpingSpider:
                ctx.fill(Path(ellipseIn: CGRect(x: cx - 2.0, y: cy - 4.0, width: 1.5, height: 1.5)), with: .color(accentColor))
                ctx.fill(Path(ellipseIn: CGRect(x: cx + 0.5, y: cy - 4.0, width: 1.5, height: 1.5)), with: .color(accentColor))
            case .tarantula:
                for side in [CGFloat(-1), 1] {
                    for (x, y) in [(CGFloat(4.0), CGFloat(-5.5)), (4.6, -1.8), (4.5, 1.6), (3.7, 4.8)] {
                        ctx.fill(Path(ellipseIn: CGRect(x: cx + side * x - 1.2, y: cy + y - 1.2, width: 2.4, height: 2.4)), with: .color(accentColor))
                    }
                }
            case .radioactiveOrigin:
                ctx.fill(Path(ellipseIn: CGRect(x: cx - 1.4, y: cy + 2.4, width: 2.8, height: 2.8)), with: .color(accentColor))
            case .suitSpider:
                var crease = Path()
                crease.move(to: CGPoint(x: cx, y: cy - 4.0))
                crease.addLine(to: CGPoint(x: cx, y: cy + 7.0))
                ctx.stroke(crease, with: .color(accentColor.opacity(0.8)), lineWidth: 0.8)
            case .mossback:
                let led = custom.map {
                    Color(red: $0.accentColor.r, green: $0.accentColor.g, blue: $0.accentColor.b)
                } ?? Color(red: 0.96, green: 0.22, blue: 0.26)
                ctx.fill(Path(ellipseIn: CGRect(x: cx - 1.0, y: cy - 2.8, width: 2.0, height: 2.0)), with: .color(led))
                var vent = Path()
                vent.move(to: CGPoint(x: cx - 1.3, y: cy + 3.2))
                vent.addLine(to: CGPoint(x: cx, y: cy + 4.6))
                vent.addLine(to: CGPoint(x: cx + 1.3, y: cy + 3.2))
                ctx.stroke(vent, with: .color(led), lineWidth: 0.9)
            }
        }
    }
}
