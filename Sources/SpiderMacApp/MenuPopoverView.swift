import SwiftUI
import SpiderCore

@MainActor
final class SpiderAppViewModel: ObservableObject {
    @Published var settings: SpiderSettings
    @Published var stats: SpiderStats

    var onSettingsChanged: ((SpiderSettings) -> Void)?
    var onSpawnBug: ((BugKind?) -> Void)?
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
            withAnimation(.spring(response: 0.24, dampingFraction: 1.0)) {
                settings = next
            }
        } else {
            settings = next
        }
        onSettingsChanged?(next)
    }

    func count(of species: SpiderSpecies) -> Int {
        settings.activeSpecies.filter { $0 == species }.count
    }

    func selectOnly(_ species: SpiderSpecies) {
        update { s in
            s.species = species
            s.activeSpecies = [species]
            s.spiderCount = 1
        }
    }

    func addSpider(_ species: SpiderSpecies) {
        guard settings.activeSpecies.count < 3 else { return }
        update { s in
            s.activeSpecies.append(species)
            s.species = s.activeSpecies.first ?? species
            s.spiderCount = s.activeSpecies.count
        }
    }

    func removeSpider(_ species: SpiderSpecies) {
        guard settings.activeSpecies.count > 1,
              let idx = settings.activeSpecies.lastIndex(of: species) else { return }
        update { s in
            s.activeSpecies.remove(at: idx)
            if let first = s.activeSpecies.first {
                s.species = first
            }
            s.spiderCount = s.activeSpecies.count
        }
    }
}

private enum MenuTab: String, CaseIterable, Identifiable {
    case spiders = "Spiders"
    case web = "Web"
    case settings = "Settings"

    var id: String { rawValue }
}

/// Clean 3-tab native macOS menu bar popover:
/// - Explicit species roster (spawn any combination up to 3 spiders)
/// - Crisp left-aligned labels & right-aligned switches (never centered!)
/// - Compact height with zero jumping.
struct MenuPopoverView: View {
    @ObservedObject var viewModel: SpiderAppViewModel
    @State private var tab: MenuTab = .spiders
    @State private var launchAtLogin = MacOSSystemBridge.isLaunchAtLoginEnabled

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Top 3-tab switcher
            Picker("", selection: $tab) {
                ForEach(MenuTab.allCases) { item in
                    Text(item.rawValue).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)

            // Tab content
            switch tab {
            case .spiders:
                spidersTab
            case .web:
                webTab
            case .settings:
                settingsTab
            }

            Divider()

            // Minimal Footer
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
        .frame(width: 276)
        .onAppear {
            launchAtLogin = MacOSSystemBridge.isLaunchAtLoginEnabled
        }
    }

    // MARK: - Tab 1: Spiders (Explicit Roster Picker + Spawn Bug)

    private var spidersTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Click to switch · + to add up to 3")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(viewModel.settings.activeSpecies.count)/3")
                    .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 2) {
                ForEach(SpiderSpecies.allCases) { species in
                    speciesRosterRow(species)
                }
            }

            Divider()

            HStack(spacing: 6) {
                Button {
                    viewModel.onSpawnBug?(nil)
                } label: {
                    HStack {
                        Image(systemName: "ant")
                            .font(.system(size: 11))
                        Text("Spawn Bug")
                            .font(.system(size: 12, weight: .medium))
                        Spacer()
                        if viewModel.stats.bugsCaught > 0 {
                            Text("\(viewModel.stats.bugsCaught)")
                                .font(.system(size: 10.5).monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.primary.opacity(0.06))
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Menu {
                    Button("Random Bug") { viewModel.onSpawnBug?(nil) }
                    Divider()
                    ForEach(BugKind.allCases) { kind in
                        Button(kind.displayName) {
                            viewModel.onSpawnBug?(kind)
                        }
                    }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .frame(width: 26, height: 26)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color.primary.opacity(0.06))
                        )
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: 26)
                .help("Pick specific bug to spawn")
            }
        }
    }

    private func speciesRosterRow(_ species: SpiderSpecies) -> some View {
        let count = viewModel.count(of: species)
        let isActive = count > 0
        let canAdd = viewModel.settings.activeSpecies.count < 3
        let canRemove = count > 0 && viewModel.settings.activeSpecies.count > 1

        return HStack(spacing: 8) {
            Button {
                viewModel.selectOnly(species)
            } label: {
                HStack(spacing: 8) {
                    SpiderMiniIcon(species: species)
                        .frame(width: 20, height: 20)
                    Text(species.displayName)
                        .font(.system(size: 12.5, weight: isActive ? .medium : .regular))
                        .foregroundStyle(.primary)
                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if count > 0 {
                Text("\(count)")
                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Color.accentColor)
                    .frame(minWidth: 14)
            }

            HStack(spacing: 2) {
                if canRemove {
                    Button {
                        viewModel.removeSpider(species)
                    } label: {
                        Image(systemName: "minus")
                            .font(.system(size: 9, weight: .bold))
                            .frame(width: 18, height: 18)
                            .background(RoundedRectangle(cornerRadius: 4).fill(Color.primary.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                    .help("Remove \(species.displayName)")
                }

                Button {
                    viewModel.addSpider(species)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 9, weight: .bold))
                        .frame(width: 18, height: 18)
                        .background(RoundedRectangle(cornerRadius: 4).fill(Color.primary.opacity(canAdd ? 0.08 : 0.03)))
                        .foregroundStyle(canAdd ? .primary : .tertiary)
                }
                .buttonStyle(.plain)
                .disabled(!canAdd)
                .help("Add \(species.displayName) to canopy")
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isActive ? Color.primary.opacity(0.07) : Color.clear)
        )
    }

    // MARK: - Tab 2: Web & Territory

    private var webTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Corner selector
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
                            .frame(width: 26, height: 22)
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

            // Territory span
            VStack(alignment: .leading, spacing: 5) {
                Text("Area")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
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

            // Instant Web Fill
            HStack(spacing: 4) {
                Text("Web Fill")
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

            // Silk Tint
            HStack(spacing: 8) {
                Text("Silk")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(width: 48, alignment: .leading)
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

            Divider()

            sliderRow("Size", value: Binding(
                get: { viewModel.settings.sizeScale },
                set: { v in viewModel.update(animated: false) { $0.sizeScale = v } }
            ), range: 0.7...1.5)

            sliderRow("Opacity", value: Binding(
                get: { viewModel.settings.webOpacity },
                set: { v in viewModel.update(animated: false) { $0.webOpacity = v } }
            ), range: 0.15...1.0)

            alignedToggle("Window-Edge Silk", isOn: Binding(
                get: { viewModel.settings.windowEdgeWebbing },
                set: { v in viewModel.update { $0.windowEdgeWebbing = v } }
            ))
        }
    }

    // MARK: - Tab 3: Settings (Clean Left-Aligned Labels + Right-Aligned Switches)

    private var settingsTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            sliderRow("Curiosity", value: Binding(
                get: { viewModel.settings.curiosity },
                set: { v in viewModel.update(animated: false) { $0.curiosity = v } }
            ), range: 0.0...1.0)

            Divider()

            VStack(spacing: 6) {
                alignedToggle("Ambient Bugs", isOn: Binding(
                    get: { viewModel.settings.ambientBugsEnabled },
                    set: { v in viewModel.update { $0.ambientBugsEnabled = v } }
                ))
                alignedToggle("Auto-Hide Fullscreen", isOn: Binding(
                    get: { viewModel.settings.autoHideFullscreen },
                    set: { v in viewModel.update { $0.autoHideFullscreen = v } }
                ))
                alignedToggle("Auto-Hide Screen Share", isOn: Binding(
                    get: { viewModel.settings.autoHideScreenShare },
                    set: { v in viewModel.update { $0.autoHideScreenShare = v } }
                ))
                alignedToggle("Option-Drag Dangle", isOn: Binding(
                    get: { viewModel.settings.interactiveDragEnabled },
                    set: { v in viewModel.update { $0.interactiveDragEnabled = v } }
                ))
                alignedToggle("Trackpad Gestures", isOn: Binding(
                    get: { viewModel.settings.trackpadGesturesEnabled },
                    set: { v in viewModel.update { $0.trackpadGesturesEnabled = v } }
                ))
                alignedToggle("Stay Where Dropped", isOn: Binding(
                    get: { viewModel.settings.stayWhereDropped },
                    set: { v in viewModel.update { $0.stayWhereDropped = v } }
                ))
                alignedToggle("Trackpad Haptics", isOn: Binding(
                    get: { viewModel.settings.hapticsEnabled },
                    set: { v in viewModel.update { $0.hapticsEnabled = v } }
                ))
                alignedToggle("Subtle Sound", isOn: Binding(
                    get: { viewModel.settings.soundEnabled },
                    set: { v in viewModel.update { $0.soundEnabled = v } }
                ))
                alignedToggle("Launch at Login", isOn: Binding(
                    get: { launchAtLogin },
                    set: { v in
                        if MacOSSystemBridge.setLaunchAtLogin(v) {
                            launchAtLogin = v
                        }
                    }
                ))
            }

            Text("⌥⌘S hide · ⌥⌘B bug · ⌃ lure · 2-finger drag/pinch/twist")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
                .padding(.top, 2)
        }
    }

    // MARK: - Helpers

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
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .frame(width: 56, alignment: .leading)
            Slider(value: value, in: range)
                .controlSize(.mini)
        }
    }

    /// Properly left-aligned label + right-aligned native macOS switch!
    private func alignedToggle(_ label: String, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(.primary)
            Spacer()
            Toggle("", isOn: isOn)
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.mini)
        }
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

            let abdW: CGFloat = species == .jumpingSpider ? 5.6 : 5.4
            let abdH: CGFloat = species == .jumpingSpider ? 5.8 : 6.8
            let abdRect = CGRect(x: cx - abdW * 0.5, y: cy + 0.4, width: abdW, height: abdH)
            ctx.fill(Path(ellipseIn: abdRect), with: .color(abdColor))

            let headW: CGFloat = species == .jumpingSpider ? 6.0 : 4.4
            let headH: CGFloat = species == .jumpingSpider ? 4.8 : 4.4
            let headRect = CGRect(x: cx - headW * 0.5, y: cy - headH + 0.6, width: headW, height: headH)
            ctx.fill(Path(ellipseIn: headRect), with: .color(headColor))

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
            }
        }
    }
}
