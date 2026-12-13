import SwiftUI
import SpiderCore

/// Small spider icon in the colors of its species or palette.
struct SpiderMiniIcon: View, Equatable {
    let species: SpiderSpecies
    var custom: CustomSpiderPreset? = nil
    @Environment(\.colorScheme) private var colorScheme

    nonisolated static func == (lhs: SpiderMiniIcon, rhs: SpiderMiniIcon) -> Bool {
        lhs.species == rhs.species && lhs.custom == rhs.custom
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
                        Color(red: 0.24, green: 0.16, blue: 0.11),
                        Color(red: 0.16, green: 0.11, blue: 0.08),
                        Color(red: 0.12, green: 0.08, blue: 0.06),
                        Color(red: 0.80, green: 0.62, blue: 0.34)
                    )
                case .jumpingSpider:
                    return (
                        Color(red: 0.14, green: 0.18, blue: 0.22),
                        Color(red: 0.10, green: 0.13, blue: 0.16),
                        Color(red: 0.08, green: 0.20, blue: 0.22),
                        Color(red: 0.12, green: 0.82, blue: 0.68)
                    )
                case .inkMinimal:
                    let ink = colorScheme == .dark ? Color.white.opacity(0.92) : Color.black.opacity(0.88)
                    return (ink, ink, ink, Color.clear)
                case .radioactiveOrigin:
                    return (
                        Color(red: 0.10, green: 0.28, blue: 0.72),
                        Color(red: 0.08, green: 0.20, blue: 0.54),
                        Color(red: 0.10, green: 0.26, blue: 0.68),
                        Color(red: 0.94, green: 0.14, blue: 0.20)
                    )
                case .suitSpider:
                    return (
                        Color(red: 0.86, green: 0.12, blue: 0.18),
                        Color(red: 0.10, green: 0.30, blue: 0.78),
                        Color(red: 0.88, green: 0.12, blue: 0.18),
                        Color.white
                    )
                case .mossback:
                    return (
                        Color(red: 0.21, green: 0.20, blue: 0.20),
                        Color(red: 0.20, green: 0.19, blue: 0.20),
                        Color(red: 0.24, green: 0.23, blue: 0.24),
                        Color(red: 0.48, green: 0.36, blue: 0.28)
                    )
                }
            }()

            if species == .mossback {
                var bars = Path()
                var feet = Path()
                for side in [-1.0, 1.0] {
                    let direction = CGFloat(side)
                    for yOffset in [-5.0, -1.7, 1.7, 5.0] as [CGFloat] {
                        let inner = cx + direction * 1.8
                        let outer = cx + direction * 7.0
                        bars.addRect(CGRect(x: min(inner, outer), y: cy + yOffset - 0.6, width: abs(outer - inner), height: 1.2))
                        feet.addRect(CGRect(x: outer - 0.7, y: cy + yOffset - 0.7, width: 1.4, height: 1.4))
                    }
                }
                ctx.fill(bars, with: .color(legColor))
                ctx.fill(feet, with: .color(accentColor))
            } else {
                let legWidth: CGFloat = species == .jumpingSpider ? 1.5 : 1.15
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
            }

            if species == .mossback {
                var abdomen = Path()
                abdomen.addRect(CGRect(x: cx - 3.0, y: cy + 0.8, width: 6.0, height: 4.4))
                abdomen.addRect(CGRect(x: cx - 3.8, y: cy + 1.6, width: 7.6, height: 2.8))
                ctx.fill(abdomen, with: .color(abdColor))

                ctx.fill(Path(CGRect(x: cx - 1.0, y: cy - 0.2, width: 2.0, height: 1.2)), with: .color(headColor))
                var head = Path()
                head.addRect(CGRect(x: cx - 2.4, y: cy - 3.4, width: 4.8, height: 3.4))
                head.addRect(CGRect(x: cx - 3.0, y: cy - 2.6, width: 6.0, height: 1.8))
                ctx.fill(head, with: .color(headColor))
            } else {
                let abdW: CGFloat = species == .jumpingSpider ? 5.6 : 5.4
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
                var cross = Path()
                cross.move(to: CGPoint(x: cx, y: cy + 2.0))
                cross.addLine(to: CGPoint(x: cx, y: cy + 5.4))
                cross.move(to: CGPoint(x: cx - 1.4, y: cy + 3.4))
                cross.addLine(to: CGPoint(x: cx + 1.4, y: cy + 3.4))
                ctx.stroke(cross, with: .color(accentColor), lineWidth: 1.0)
            case .jumpingSpider:
                ctx.fill(Path(ellipseIn: CGRect(x: cx - 2.0, y: cy - 4.0, width: 1.6, height: 1.6)), with: .color(accentColor))
                ctx.fill(Path(ellipseIn: CGRect(x: cx + 0.4, y: cy - 4.0, width: 1.6, height: 1.6)), with: .color(accentColor))
            case .inkMinimal:
                break
            case .radioactiveOrigin:
                var d = Path()
                d.move(to: CGPoint(x: cx, y: cy + 1.8))
                d.addLine(to: CGPoint(x: cx + 1.7, y: cy + 3.8))
                d.addLine(to: CGPoint(x: cx, y: cy + 5.8))
                d.addLine(to: CGPoint(x: cx - 1.7, y: cy + 3.8))
                d.closeSubpath()
                ctx.fill(d, with: .color(accentColor))
            case .suitSpider:
                ctx.fill(Path(ellipseIn: CGRect(x: cx - 1.9, y: cy - 3.2, width: 1.5, height: 1.2)), with: .color(accentColor))
                ctx.fill(Path(ellipseIn: CGRect(x: cx + 0.4, y: cy - 3.2, width: 1.5, height: 1.2)), with: .color(accentColor))
            case .mossback:
                var moss = Path()
                moss.addRect(CGRect(x: cx - 3.5, y: cy + 1.8, width: 1.1, height: 1.1))
                moss.addRect(CGRect(x: cx - 1.8, y: cy + 2.0, width: 1.1, height: 1.1))
                moss.addRect(CGRect(x: cx - 0.6, y: cy + 2.9, width: 1.1, height: 1.1))
                moss.addRect(CGRect(x: cx + 0.6, y: cy + 3.8, width: 1.1, height: 1.1))
                ctx.fill(moss, with: .color(accentColor))

                let eyeColor = custom.map {
                    Color(red: $0.eyeColor.r, green: $0.eyeColor.g, blue: $0.eyeColor.b)
                } ?? Color(red: 0.86, green: 0.10, blue: 0.18)
                ctx.fill(Path(CGRect(x: cx - 1.5, y: cy - 2.8, width: 1.0, height: 1.0)), with: .color(eyeColor))
                ctx.fill(Path(CGRect(x: cx + 0.5, y: cy - 2.8, width: 1.0, height: 1.0)), with: .color(eyeColor))
            }
        }
    }
}
