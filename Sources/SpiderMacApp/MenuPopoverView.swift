import SwiftUI
import SpiderCore

@MainActor
final class SpiderAppViewModel: ObservableObject {
    @Published var settings: SpiderSettings
    @Published var stats: SpiderStats

    var onSettingsChanged: ((SpiderSettings) -> Void)?
    var onSpawnBug: (() -> Void)?
    var onSetWebFill: ((Double) -> Void)?
    var onQuit: (() -> Void)?

    init(settings: SpiderSettings, stats: SpiderStats) {
        self.settings = settings
        self.stats = stats
    }

    func update(animated: Bool = true, _ transform: (inout SpiderSettings) -> Void) {
        var next = settings
        transform(&next)
        if animated {
            withAnimation(.spring(response: 0.26, dampingFraction: 1.0)) {
                settings = next
            }
        } else {
            settings = next
        }
        onSettingsChanged?(next)
    }
}

/// Minimal native macOS menu bar popover: clean hierarchy, custom 5-species spider icons,
/// instant web-fill presets, zero heavy card clutter, zero text clipping.
struct MenuPopoverView: View {
    @ObservedObject var viewModel: SpiderAppViewModel
    @State private var showOptions = false
    @State private var launchAtLogin = MacOSSystemBridge.isLaunchAtLoginEnabled

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // 1. Species (5 custom spider vector icons, clean native rows)
            VStack(spacing: 1) {
                ForEach(SpiderSpecies.allCases) { species in
                    speciesRow(species)
                }
            }

            Divider()

            // 2. Territory & Corner
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text("Corner")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Spacer()
                    ForEach(HomeCorner.allCases) { corner in
                        let selected = viewModel.settings.homeCorner == corner
                        Button {
                            viewModel.update { $0.homeCorner = corner }
                        } label: {
                            Image(systemName: cornerSymbol(corner))
                                .font(.system(size: 10, weight: .semibold))
                                .frame(width: 24, height: 20)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(selected ? Color.accentColor : Color.primary.opacity(0.07))
                                )
                                .foregroundStyle(selected ? Color.white : Color.primary)
                        }
                        .buttonStyle(.plain)
                        .help(corner.displayName)
                    }
                }

                Picker("", selection: Binding(
                    get: { viewModel.settings.territorySpan },
                    set: { span in viewModel.update { $0.territorySpan = span } }
                )) {
                    Text("Corner").tag(TerritorySpan.corner)
                    Text("Half").tag(TerritorySpan.halfTop)
                    Text("Full").tag(TerritorySpan.fullTop)
                    Text("All").tag(TerritorySpan.allMonitors)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.small)
            }

            Divider()

            // 3. Instant Web Fill & Bug Action
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 4) {
                    Text("Web")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Spacer()
                    ForEach([(0.0, "0%"), (0.25, "25%"), (0.5, "50%"), (1.0, "100%")], id: \.1) { frac, label in
                        Button(label) {
                            viewModel.onSetWebFill?(frac)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                }

                Button {
                    viewModel.onSpawnBug?()
                } label: {
                    HStack {
                        Image(systemName: "ant")
                            .font(.system(size: 11))
                        Text("Spawn Bug")
                            .font(.system(size: 12, weight: .medium))
                        Spacer()
                        if viewModel.stats.bugsCaught > 0 {
                            Text("\(viewModel.stats.bugsCaught)")
                                .font(.system(size: 11).monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.primary.opacity(0.06))
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            Divider()

            // 4. Collapsible Options (crisp non-jumping toggle)
            Button {
                showOptions.toggle()
            } label: {
                HStack {
                    Text("Options")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(showOptions ? 90 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showOptions {
                VStack(spacing: 7) {
                    sliderRow("Size", value: Binding(
                        get: { viewModel.settings.sizeScale },
                        set: { v in viewModel.update(animated: false) { $0.sizeScale = v } }
                    ), range: 0.7...1.5)
                    sliderRow("Opacity", value: Binding(
                        get: { viewModel.settings.webOpacity },
                        set: { v in viewModel.update(animated: false) { $0.webOpacity = v } }
                    ), range: 0.15...1.0)
                    sliderRow("Curiosity", value: Binding(
                        get: { viewModel.settings.curiosity },
                        set: { v in viewModel.update(animated: false) { $0.curiosity = v } }
                    ), range: 0.0...1.0)

                    HStack(spacing: 6) {
                        Text("Colony")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .frame(width: 52, alignment: .leading)
                        Picker("", selection: Binding(
                            get: { viewModel.settings.spiderCount },
                            set: { c in viewModel.update(animated: false) { $0.spiderCount = c } }
                        )) {
                            Text("1").tag(1)
                            Text("2").tag(2)
                            Text("3").tag(3)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .controlSize(.mini)
                    }

                    HStack(spacing: 6) {
                        Text("Silk")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .frame(width: 52, alignment: .leading)
                        Picker("", selection: Binding(
                            get: { viewModel.settings.silkTint },
                            set: { t in viewModel.update(animated: false) { $0.silkTint = t } }
                        )) {
                            ForEach(SilkTint.allCases) { tint in
                                Text(tint.displayName).tag(tint)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .controlSize(.mini)
                    }

                    toggleRow("Ambient Bugs", isOn: Binding(
                        get: { viewModel.settings.ambientBugsEnabled },
                        set: { v in viewModel.update { $0.ambientBugsEnabled = v } }
                    ))
                    toggleRow("Window-Edge Silk", isOn: Binding(
                        get: { viewModel.settings.windowEdgeWebbing },
                        set: { v in viewModel.update { $0.windowEdgeWebbing = v } }
                    ))
                    toggleRow("Auto-Hide Fullscreen", isOn: Binding(
                        get: { viewModel.settings.autoHideFullscreen },
                        set: { v in viewModel.update { $0.autoHideFullscreen = v } }
                    ))
                    toggleRow("Auto-Hide Screen Share", isOn: Binding(
                        get: { viewModel.settings.autoHideScreenShare },
                        set: { v in viewModel.update { $0.autoHideScreenShare = v } }
                    ))
                    toggleRow("Option-Drag Dangle", isOn: Binding(
                        get: { viewModel.settings.interactiveDragEnabled },
                        set: { v in viewModel.update { $0.interactiveDragEnabled = v } }
                    ))
                    toggleRow("Stay Where Dropped", isOn: Binding(
                        get: { viewModel.settings.stayWhereDropped },
                        set: { v in viewModel.update { $0.stayWhereDropped = v } }
                    ))
                    toggleRow("Trackpad Haptics", isOn: Binding(
                        get: { viewModel.settings.hapticsEnabled },
                        set: { v in viewModel.update { $0.hapticsEnabled = v } }
                    ))
                    toggleRow("Subtle Sound", isOn: Binding(
                        get: { viewModel.settings.soundEnabled },
                        set: { v in viewModel.update { $0.soundEnabled = v } }
                    ))
                    toggleRow("Launch at Login", isOn: Binding(
                        get: { launchAtLogin },
                        set: { v in
                            if MacOSSystemBridge.setLaunchAtLogin(v) {
                                launchAtLogin = v
                            }
                        }
                    ))

                    Text("⌥⌘S hide · ⌥⌘B bug · Hold ⌃ firefly lure")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 2)
                }
                .padding(.top, 2)
            }

            Divider()

            // 5. Minimal Footer
            HStack {
                Button(viewModel.settings.isHidden ? "Show Spider" : "Hide Spider") {
                    viewModel.update { $0.isHidden.toggle() }
                }
                .buttonStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)

                Spacer()

                Button("Quit") {
                    viewModel.onQuit?()
                }
                .buttonStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .frame(width: 264)
        .onAppear {
            launchAtLogin = MacOSSystemBridge.isLaunchAtLoginEnabled
        }
    }

    private func speciesRow(_ species: SpiderSpecies) -> some View {
        let isSelected = viewModel.settings.species == species
        return Button {
            viewModel.update { $0.species = species }
        } label: {
            HStack(spacing: 8) {
                SpiderMiniIcon(species: species)
                    .frame(width: 20, height: 20)
                Text(species.displayName)
                    .font(.system(size: 12.5, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(.primary)
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isSelected ? Color.primary.opacity(0.08) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func cornerSymbol(_ corner: HomeCorner) -> String {
        switch corner {
        case .topLeft: return "arrow.up.left"
        case .topRight: return "arrow.up.right"
        case .bottomLeft: return "arrow.down.left"
        case .bottomRight: return "arrow.down.right"
        }
    }

    private func sliderRow(_ label: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .frame(width: 52, alignment: .leading)
            Slider(value: value, in: range)
                .controlSize(.mini)
        }
    }

    private func toggleRow(_ label: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Text(label)
                .font(.system(size: 11.5))
        }
        .toggleStyle(.switch)
        .controlSize(.mini)
    }
}

/// Custom crisp 20×20 vector spider icon tailored to each of the 5 species.
private struct SpiderMiniIcon: View {
    let species: SpiderSpecies
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Canvas { ctx, size in
            let cx = size.width * 0.5
            let cy = size.height * 0.52

            let (legColor, abdColor, headColor, accentColor): (Color, Color, Color, Color) = {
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
                }
            }()

            // 8 bilateral crisp legs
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

            // Abdomen
            let abdW: CGFloat = species == .jumpingSpider ? 5.6 : 5.4
            let abdH: CGFloat = species == .jumpingSpider ? 5.8 : 6.8
            let abdRect = CGRect(x: cx - abdW * 0.5, y: cy + 0.4, width: abdW, height: abdH)
            ctx.fill(Path(ellipseIn: abdRect), with: .color(abdColor))

            // Head
            let headW: CGFloat = species == .jumpingSpider ? 6.0 : 4.4
            let headH: CGFloat = species == .jumpingSpider ? 4.8 : 4.4
            let headRect = CGRect(x: cx - headW * 0.5, y: cy - headH + 0.6, width: headW, height: headH)
            ctx.fill(Path(ellipseIn: headRect), with: .color(headColor))

            // Species signature micro-detail
            switch species {
            case .orbWeaver:
                // Tiny antique-gold cross on back
                var cross = Path()
                cross.move(to: CGPoint(x: cx, y: cy + 2.0))
                cross.addLine(to: CGPoint(x: cx, y: cy + 5.4))
                cross.move(to: CGPoint(x: cx - 1.4, y: cy + 3.4))
                cross.addLine(to: CGPoint(x: cx + 1.4, y: cy + 3.4))
                ctx.stroke(cross, with: .color(accentColor), lineWidth: 1.0)
            case .jumpingSpider:
                // Emerald fangs + bright front eyes
                ctx.fill(Path(ellipseIn: CGRect(x: cx - 2.0, y: cy - 4.0, width: 1.6, height: 1.6)), with: .color(accentColor))
                ctx.fill(Path(ellipseIn: CGRect(x: cx + 0.4, y: cy - 4.0, width: 1.6, height: 1.6)), with: .color(accentColor))
            case .inkMinimal:
                break
            case .radioactiveOrigin:
                // Scarlet diamond hourglass on back
                var d = Path()
                d.move(to: CGPoint(x: cx, y: cy + 1.8))
                d.addLine(to: CGPoint(x: cx + 1.7, y: cy + 3.8))
                d.addLine(to: CGPoint(x: cx, y: cy + 5.8))
                d.addLine(to: CGPoint(x: cx - 1.7, y: cy + 3.8))
                d.closeSubpath()
                ctx.fill(d, with: .color(accentColor))
            case .suitSpider:
                // Tiny white Spider-Man lenses on red head
                ctx.fill(Path(ellipseIn: CGRect(x: cx - 1.9, y: cy - 3.2, width: 1.5, height: 1.2)), with: .color(accentColor))
                ctx.fill(Path(ellipseIn: CGRect(x: cx + 0.4, y: cy - 3.2, width: 1.5, height: 1.2)), with: .color(accentColor))
            }
        }
    }
}
