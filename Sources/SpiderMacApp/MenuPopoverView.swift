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
        settings = next
        onSettingsChanged?(next)
    }
}

struct MenuPopoverView: View {
    @ObservedObject var viewModel: SpiderAppViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("spidermac")
                        .font(.headline)
                    Text(viewModel.settings.species.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Button(viewModel.settings.isHidden ? "Show" : "Hide") {
                    viewModel.update { $0.isHidden.toggle() }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            Divider()

            // Species Picker (5 styles)
            VStack(alignment: .leading, spacing: 6) {
                Text("Species")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                ForEach(SpiderSpecies.allCases) { species in
                    Button {
                        viewModel.update { $0.species = species }
                    } label: {
                        HStack(spacing: 8) {
                            speciesSwatch(species)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(species.displayName)
                                    .font(.callout.weight(viewModel.settings.species == species ? .semibold : .regular))
                                Text(species.subtitle)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if viewModel.settings.species == species {
                                Image(systemName: "checkmark")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.tint)
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(viewModel.settings.species == species ? Color.accentColor.opacity(0.14) : Color.clear)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            Divider()

            // Home Corner Picker
            VStack(alignment: .leading, spacing: 6) {
                Text("Home Corner")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                Picker("Corner", selection: Binding(
                    get: { viewModel.settings.homeCorner },
                    set: { corner in viewModel.update { $0.homeCorner = corner } }
                )) {
                    ForEach(HomeCorner.allCases) { corner in
                        Text(corner.displayName).tag(corner)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            // Sliders
            VStack(alignment: .leading, spacing: 8) {
                sliderRow(
                    label: "Size",
                    value: Binding(
                        get: { viewModel.settings.sizeScale },
                        set: { v in viewModel.update { $0.sizeScale = v } }
                    ),
                    range: 0.7...1.55
                )
                sliderRow(
                    label: "Web Opacity",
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
            }

            // Toggles
            VStack(alignment: .leading, spacing: 6) {
                Toggle("Ambient Bugs", isOn: Binding(
                    get: { viewModel.settings.ambientBugsEnabled },
                    set: { v in viewModel.update { $0.ambientBugsEnabled = v } }
                ))
                Toggle("Auto-Hide in Fullscreen", isOn: Binding(
                    get: { viewModel.settings.autoHideFullscreen },
                    set: { v in viewModel.update { $0.autoHideFullscreen = v } }
                ))
                Toggle("Option-Drag to Dangle (⌥)", isOn: Binding(
                    get: { viewModel.settings.interactiveDragEnabled },
                    set: { v in viewModel.update { $0.interactiveDragEnabled = v } }
                ))
            }
            .toggleStyle(.switch)
            .controlSize(.small)

            Divider()

            // Quick actions
            HStack(spacing: 6) {
                Button("Spawn Bug") {
                    viewModel.onSpawnBug?()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

                Button("Rebuild Web") {
                    viewModel.onRebuildWeb?()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button("Clear") {
                    viewModel.onClearWeb?()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            // Stats & Quit footer
            HStack {
                Text("Caught: \(viewModel.stats.bugsCaught)  •  Spun: \(viewModel.stats.strandsSpun)  •  Repaired: \(viewModel.stats.strandsRepaired)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Quit") {
                    viewModel.onQuit?()
                }
                .buttonStyle(.plain)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(width: 296)
    }

    private func sliderRow(label: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        HStack {
            Text(label)
                .font(.caption)
                .frame(width: 78, alignment: .leading)
            Slider(value: value, in: range)
                .controlSize(.small)
        }
    }

    @ViewBuilder
    private func speciesSwatch(_ species: SpiderSpecies) -> some View {
        switch species {
        case .orbWeaver:
            Circle()
                .fill(LinearGradient(colors: [Color(red: 0.32, green: 0.20, blue: 0.12), Color(red: 0.85, green: 0.64, blue: 0.34)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 14, height: 14)
        case .jumpingSpider:
            Circle()
                .fill(LinearGradient(colors: [Color(red: 0.16, green: 0.15, blue: 0.15), Color(red: 0.90, green: 0.84, blue: 0.74)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 14, height: 14)
        case .inkMinimal:
            Circle()
                .fill(Color.primary)
                .frame(width: 14, height: 14)
        case .radioactiveOrigin:
            Circle()
                .fill(LinearGradient(colors: [Color(red: 0.08, green: 0.25, blue: 0.68), Color(red: 0.92, green: 0.14, blue: 0.20), Color(red: 0.20, green: 0.88, blue: 1.0)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 14, height: 14)
        case .suitSpider:
            Circle()
                .fill(LinearGradient(colors: [Color(red: 0.88, green: 0.11, blue: 0.16), Color(red: 0.09, green: 0.30, blue: 0.76)], startPoint: .leading, endPoint: .trailing))
                .frame(width: 14, height: 14)
        }
    }
}
