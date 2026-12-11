import SwiftUI
import SpiderCore

@MainActor
final class SpiderAppViewModel: ObservableObject {
    @Published var settings: SpiderSettings
    @Published var stats: SpiderStats

    var onSettingsChanged: ((SpiderSettings) -> Void)?
    var onSpawnBug: (() -> Void)?
    var onRebuildWeb: (() -> Void)?
    var onClearWeb: (() -> Void)?
    var onQuit: (() -> Void)?

    init(settings: SpiderSettings, stats: SpiderStats) {
        self.settings = settings
        self.stats = stats
    }

    func update(_ transform: (inout SpiderSettings) -> Void) {
        var next = settings
        transform(&next)
        withAnimation(.spring(response: 0.28, dampingFraction: 1.0)) {
            settings = next
        }
        onSettingsChanged?(next)
    }
}

/// Native macOS Control-Center-style popover following Apple design principles:
/// translucent material, spatial mini-display territory mapping, critically damped springs, zero clipping.
struct MenuPopoverView: View {
    @ObservedObject var viewModel: SpiderAppViewModel
    @State private var showTuning = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("spidermac")
                        .font(.system(size: 14, weight: .semibold))
                        .tracking(-0.2)
                    Text(viewModel.settings.species.displayName)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    viewModel.update { $0.isHidden.toggle() }
                } label: {
                    Label(viewModel.settings.isHidden ? "Show" : "Hide",
                          systemImage: viewModel.settings.isHidden ? "eye" : "eye.slash")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            // Species Selector Card
            VStack(alignment: .leading, spacing: 4) {
                sectionHeader("SPECIES")
                VStack(spacing: 2) {
                    ForEach(SpiderSpecies.allCases) { species in
                        speciesRow(species)
                    }
                }
                .padding(4)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.primary.opacity(0.05))
                )
            }

            // Spatial Territory & Corner Card (Visual macOS Display Map — never clips!)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    sectionHeader("TERRITORY & CORNER")
                    Spacer()
                    Text(viewModel.settings.territorySpan.displayName)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                }

                VStack(spacing: 8) {
                    MiniDisplayMap(
                        corner: viewModel.settings.homeCorner,
                        span: viewModel.settings.territorySpan,
                        onSelectCorner: { c in viewModel.update { $0.homeCorner = c } }
                    )

                    // 4 clean span chips
                    HStack(spacing: 4) {
                        ForEach(TerritorySpan.allCases) { span in
                            let active = viewModel.settings.territorySpan == span
                            Button {
                                viewModel.update { $0.territorySpan = span }
                            } label: {
                                Text(span.displayName)
                                    .font(.system(size: 10.5, weight: active ? .semibold : .medium))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 5)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .fill(active ? Color.accentColor : Color.primary.opacity(0.06))
                                    )
                                    .foregroundStyle(active ? Color.white : Color.primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Text(viewModel.settings.territorySpan.shortDescription)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(8)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.primary.opacity(0.05))
                )
            }

            // Collapsible Fine Tuning (Simplicity first, advanced one click deeper)
            VStack(alignment: .leading, spacing: 6) {
                Button {
                    withAnimation(.spring(response: 0.30, dampingFraction: 1.0)) {
                        showTuning.toggle()
                    }
                } label: {
                    HStack {
                        sectionHeader("TUNING & BEHAVIOR")
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .rotationEffect(.degrees(showTuning ? 90 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if showTuning {
                    VStack(spacing: 8) {
                        sliderRow(
                            label: "Size",
                            value: Binding(
                                get: { viewModel.settings.sizeScale },
                                set: { v in viewModel.update { $0.sizeScale = v } }
                            ),
                            range: 0.7...1.5
                        )
                        sliderRow(
                            label: "Web",
                            value: Binding(
                                get: { viewModel.settings.webOpacity },
                                set: { v in viewModel.update { $0.webOpacity = v } }
                            ),
                            range: 0.15...1.0
                        )
                        sliderRow(
                            label: "Curiosity",
                            value: Binding(
                                get: { viewModel.settings.curiosity },
                                set: { v in viewModel.update { $0.curiosity = v } }
                            ),
                            range: 0.0...1.0
                        )

                        Divider().opacity(0.4)

                        toggleRow("Ambient Bugs", isOn: Binding(
                            get: { viewModel.settings.ambientBugsEnabled },
                            set: { v in viewModel.update { $0.ambientBugsEnabled = v } }
                        ))
                        toggleRow("Auto-Hide in Fullscreen", isOn: Binding(
                            get: { viewModel.settings.autoHideFullscreen },
                            set: { v in viewModel.update { $0.autoHideFullscreen = v } }
                        ))
                        toggleRow("Option-Drag to Dangle (⌥)", isOn: Binding(
                            get: { viewModel.settings.interactiveDragEnabled },
                            set: { v in viewModel.update { $0.interactiveDragEnabled = v } }
                        ))
                    }
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.primary.opacity(0.05))
                    )
                    .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                }
            }

            // Quick Actions
            HStack(spacing: 6) {
                Button {
                    viewModel.onSpawnBug?()
                } label: {
                    Label("Spawn Bug", systemImage: "ant.fill")
                        .font(.system(size: 11, weight: .medium))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

                Button {
                    viewModel.onRebuildWeb?()
                } label: {
                    Label("Rebuild", systemImage: "arrow.clockwise")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button {
                    viewModel.onClearWeb?()
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Clear Web")
            }

            // Subtle Stats & Quit Footer
            HStack(spacing: 6) {
                Text("Caught \(viewModel.stats.bugsCaught) · Spun \(viewModel.stats.strandsSpun) · Repaired \(viewModel.stats.strandsRepaired)")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                Button("Quit") {
                    viewModel.onQuit?()
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(width: 316)
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 10, weight: .semibold))
            .tracking(0.5)
            .foregroundStyle(.secondary)
    }

    private func speciesRow(_ species: SpiderSpecies) -> some View {
        let isSelected = viewModel.settings.species == species
        return Button {
            viewModel.update { $0.species = species }
        } label: {
            HStack(spacing: 9) {
                speciesSwatch(species)
                VStack(alignment: .leading, spacing: 1) {
                    Text(species.displayName)
                        .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(.primary)
                    Text(species.subtitle)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.accentColor)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.14) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func sliderRow(label: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .frame(width: 56, alignment: .leading)
            Slider(value: value, in: range)
                .controlSize(.small)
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

    @ViewBuilder
    private func speciesSwatch(_ species: SpiderSpecies) -> some View {
        switch species {
        case .orbWeaver:
            Circle()
                .fill(LinearGradient(colors: [Color(red: 0.12, green: 0.08, blue: 0.06), Color(red: 0.72, green: 0.54, blue: 0.30)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 14, height: 14)
        case .jumpingSpider:
            Circle()
                .fill(LinearGradient(colors: [Color(red: 0.06, green: 0.08, blue: 0.10), Color(red: 0.08, green: 0.72, blue: 0.62)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 14, height: 14)
        case .inkMinimal:
            Circle()
                .fill(Color.primary)
                .frame(width: 14, height: 14)
        case .radioactiveOrigin:
            Circle()
                .fill(LinearGradient(colors: [Color(red: 0.06, green: 0.18, blue: 0.52), Color(red: 0.92, green: 0.12, blue: 0.18), Color(red: 0.22, green: 0.85, blue: 1.0)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 14, height: 14)
        case .suitSpider:
            Circle()
                .fill(LinearGradient(colors: [Color(red: 0.86, green: 0.10, blue: 0.16), Color(red: 0.09, green: 0.29, blue: 0.77)], startPoint: .leading, endPoint: .trailing))
                .frame(width: 14, height: 14)
        }
    }
}

/// Visual spatial mini-display diagram so corner & territory selection maps 1:1 to your screen.
private struct MiniDisplayMap: View {
    let corner: HomeCorner
    let span: TerritorySpan
    let onSelectCorner: (HomeCorner) -> Void

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            ZStack {
                // Screen bezel
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(0.06))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.14), lineWidth: 1)
                    )

                // Active territory zone preview
                territoryZone(w: w, h: h)

                // Subtle macOS menu bar notch hint
                Capsule()
                    .fill(Color.primary.opacity(0.22))
                    .frame(width: 24, height: 3.5)
                    .position(x: w * 0.5, y: 4)

                // 4 tappable corner dots
                cornerDot(.topLeft, x: 16, y: 15)
                cornerDot(.topRight, x: w - 16, y: 15)
                cornerDot(.bottomLeft, x: 16, y: h - 14)
                cornerDot(.bottomRight, x: w - 16, y: h - 14)
            }
        }
        .frame(height: 62)
    }

    @ViewBuilder
    private func territoryZone(w: CGFloat, h: CGFloat) -> some View {
        switch span {
        case .corner:
            let cx: CGFloat = corner.isLeft ? w * 0.18 : w * 0.82
            let cy: CGFloat = corner.isTop ? h * 0.30 : h * 0.70
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.accentColor.opacity(0.22))
                .frame(width: w * 0.34, height: h * 0.54)
                .position(x: cx, y: cy)
        case .halfTop:
            let cx: CGFloat = corner.isLeft ? w * 0.26 : w * 0.74
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.accentColor.opacity(0.22))
                .frame(width: w * 0.50, height: h * 0.44)
                .position(x: cx, y: h * 0.25)
        case .fullTop:
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.accentColor.opacity(0.22))
                .frame(width: w - 6, height: h * 0.44)
                .position(x: w * 0.5, y: h * 0.25)
        case .allMonitors:
            HStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color.accentColor.opacity(0.24))
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color.accentColor.opacity(0.24))
            }
            .frame(width: w - 6, height: h * 0.44)
            .position(x: w * 0.5, y: h * 0.25)
        }
    }

    private func cornerDot(_ target: HomeCorner, x: CGFloat, y: CGFloat) -> some View {
        let isSelected = corner == target
        return Button {
            onSelectCorner(target)
        } label: {
            Circle()
                .fill(isSelected ? Color.accentColor : Color.primary.opacity(0.24))
                .frame(width: isSelected ? 11 : 8, height: isSelected ? 11 : 8)
                .overlay(
                    Circle()
                        .strokeBorder(Color.white.opacity(isSelected ? 0.9 : 0), lineWidth: 1.5)
                )
                .frame(width: 24, height: 24)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .position(x: x, y: y)
        .help(target.displayName)
    }
}
