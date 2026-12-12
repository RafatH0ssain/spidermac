import SwiftUI
import SpiderCore

@MainActor
final class SpiderAppViewModel: ObservableObject {
    @Published var settings: SpiderSettings
    @Published var stats: SpiderStats
    /// Global shortcuts another app already owns (filled after hotkey registration).
    @Published var unavailableHotkeys: [String] = []

    var onSettingsChanged: ((SpiderSettings) -> Void)?
    var onSpawnBug: ((BugKind?) -> Void)?
    var onSetWebFill: ((Double) -> Void)?
    var onOpenStudio: (() -> Void)?
    var onQuit: (() -> Void)?

    /// Tracks the user's preferred palette slot per species row for instant `+` spawning (non-published to avoid double SwiftUI redraws!).
    var preferredSlotBySpecies: [SpiderSpecies: SpiderSlot] = [:]

    init(settings: SpiderSettings, stats: SpiderStats) {
        self.settings = settings
        self.stats = stats
        for slot in settings.activeRoster {
            let sp = slot.resolvedSpecies(in: settings.customSpiders)
            preferredSlotBySpecies[sp] = slot
        }
    }

    func update(animated: Bool = false, _ transform: (inout SpiderSettings) -> Void) {
        var next = settings
        transform(&next)
        settings = next
        onSettingsChanged?(next)
    }

    private func syncRosterFields(_ s: inout SpiderSettings) {
        let trimmed = s.activeRoster.isEmpty ? [.builtIn(s.species)] : Array(s.activeRoster.prefix(3))
        s.activeRoster = trimmed
        let resolved = trimmed.map { $0.resolvedSpecies(in: s.customSpiders) }
        s.activeSpecies = resolved
        s.species = resolved.first ?? s.species
        s.spiderCount = trimmed.count
    }

    func countInFamily(_ species: SpiderSpecies) -> Int {
        settings.activeRoster.filter { $0.resolvedSpecies(in: settings.customSpiders) == species }.count
    }

    func activeSlotInFamily(_ species: SpiderSpecies) -> SpiderSlot? {
        settings.activeRoster.last(where: { $0.resolvedSpecies(in: settings.customSpiders) == species })
    }

    func selectSlot(_ slot: SpiderSlot) {
        let sp = slot.resolvedSpecies(in: settings.customSpiders)
        preferredSlotBySpecies[sp] = slot
        update { s in
            s.activeRoster = [slot]
            self.syncRosterFields(&s)
        }
    }

    func selectPaletteDot(_ slot: SpiderSlot, for species: SpiderSpecies) {
        preferredSlotBySpecies[species] = slot
        update { s in
            if let existingIdx = s.activeRoster.lastIndex(where: { $0.resolvedSpecies(in: s.customSpiders) == species }) {
                s.activeRoster[existingIdx] = slot
            } else if s.activeRoster.count < 3 {
                s.activeRoster.append(slot)
            } else {
                s.activeRoster[s.activeRoster.count - 1] = slot
            }
            self.syncRosterFields(&s)
        }
    }

    func selectOnly(_ species: SpiderSpecies) {
        let slot = preferredSlotBySpecies[species] ?? .builtIn(species)
        selectSlot(slot)
    }

    func addSpider(_ species: SpiderSpecies) {
        guard settings.activeRoster.count < 3 else { return }
        let slot = preferredSlotBySpecies[species] ?? .builtIn(species)
        update { s in
            s.activeRoster.append(slot)
            self.syncRosterFields(&s)
        }
    }

    func removeSlot(at index: Int) {
        guard settings.activeRoster.count > 1, settings.activeRoster.indices.contains(index) else { return }
        update { s in
            s.activeRoster.remove(at: index)
            self.syncRosterFields(&s)
        }
    }

    func saveCustomSpider(_ preset: CustomSpiderPreset) {
        // Clean stale preferredSlotBySpecies entries if user changed this custom spider's behaviorSpecies
        for (sp, slot) in preferredSlotBySpecies where slot == .custom(preset.id) && sp != preset.behaviorSpecies {
            preferredSlotBySpecies.removeValue(forKey: sp)
        }
        update { s in
            if let idx = s.customSpiders.firstIndex(where: { $0.id == preset.id }) {
                s.customSpiders[idx] = preset
            } else {
                s.customSpiders.append(preset)
            }
            self.syncRosterFields(&s)
        }
    }

    func deleteCustomSpider(id: UUID) {
        for (sp, slot) in preferredSlotBySpecies where slot == .custom(id) {
            preferredSlotBySpecies.removeValue(forKey: sp)
        }
        update { s in
            s.customSpiders.removeAll { $0.id == id }
            s.activeRoster.removeAll { $0 == .custom(id) }
            if s.activeRoster.isEmpty {
                s.activeRoster = [.builtIn(.orbWeaver)]
            }
            self.syncRosterFields(&s)
        }
    }

    struct PaletteDotOption: Identifiable {
        let id: String
        let slot: SpiderSlot
        let name: String
        let primaryColor: Color
        let secondaryColor: Color
        let isUserCustom: Bool
    }

    /// Returns 3 palette/preset quick-pick dots for each species row:
    /// Classic + up to 2 user-saved presets for that species (filled with curated alternates).
    func paletteOptions(for species: SpiderSpecies) -> [PaletteDotOption] {
        let classicColors: (Color, Color) = {
            switch species {
            case .orbWeaver:
                return (Color(red: 0.78, green: 0.60, blue: 0.34), Color(red: 0.14, green: 0.10, blue: 0.07))
            case .jumpingSpider:
                return (Color(red: 0.12, green: 0.82, blue: 0.68), Color(red: 0.10, green: 0.14, blue: 0.18))
            case .inkMinimal:
                return (Color(white: 0.90), Color(white: 0.14))
            case .radioactiveOrigin:
                return (Color(red: 0.94, green: 0.14, blue: 0.20), Color(red: 0.10, green: 0.28, blue: 0.72))
            case .suitSpider:
                return (Color(red: 0.88, green: 0.12, blue: 0.18), Color(red: 0.10, green: 0.30, blue: 0.78))
            }
        }()

        var options: [PaletteDotOption] = [
            PaletteDotOption(
                id: "classic-\(species.rawValue)",
                slot: .builtIn(species),
                name: "\(species.displayName) (Classic)",
                primaryColor: classicColors.0,
                secondaryColor: classicColors.1,
                isUserCustom: false
            )
        ]

        let userSaved = settings.customSpiders.filter { $0.behaviorSpecies == species }
        var shownCustom = Array(userSaved.prefix(2))
        // If user spawned a 3rd+ custom spider for this species, ensure its active dot is visible!
        if let activeSlot = activeSlotInFamily(species),
           case .custom(let activeId) = activeSlot,
           let activePreset = userSaved.first(where: { $0.id == activeId }),
           !shownCustom.contains(where: { $0.id == activeId }) {
            if shownCustom.count >= 2 {
                shownCustom[1] = activePreset
            } else {
                shownCustom.append(activePreset)
            }
        }
        for preset in shownCustom {
            options.append(PaletteDotOption(
                id: preset.id.uuidString,
                slot: .custom(preset.id),
                name: "\(preset.name) (Custom)",
                primaryColor: Color(red: preset.accentColor.r, green: preset.accentColor.g, blue: preset.accentColor.b),
                secondaryColor: Color(red: preset.bodyColor.r, green: preset.bodyColor.g, blue: preset.bodyColor.b),
                isUserCustom: true
            ))
        }

        if options.count < 3 {
            let curated = CustomSpiderPreset.curatedAlternates(for: species)
            for preset in curated.prefix(3 - options.count) {
                options.append(PaletteDotOption(
                    id: preset.id.uuidString,
                    slot: .custom(preset.id),
                    name: preset.name,
                    primaryColor: Color(red: preset.accentColor.r, green: preset.accentColor.g, blue: preset.accentColor.b),
                    secondaryColor: Color(red: preset.bodyColor.r, green: preset.bodyColor.g, blue: preset.bodyColor.b),
                    isUserCustom: false
                ))
            }
        }

        return options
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
    @State private var hoveredSlot: Int?
    @State private var showShortcuts = false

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
        .frame(width: 316)
        .onAppear {
            launchAtLogin = MacOSSystemBridge.isLaunchAtLoginEnabled
        }
    }

    // MARK: - Tab 1: Spiders (Explicit Roster Picker + 3 Quick Palette/Preset Dots + Studio + Spawn Bug)

    private var spidersTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Colony")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(viewModel.settings.activeRoster.count) of 3")
                        .font(.system(size: 10.5).monospacedDigit())
                        .foregroundStyle(.tertiary)
                }

                HStack(spacing: 6) {
                    ForEach(0..<3, id: \.self) { index in
                        colonySlot(index)
                    }
                }
                .animation(.easeOut(duration: 0.15), value: viewModel.settings.activeRoster)
            }

            VStack(spacing: 2) {
                ForEach(SpiderSpecies.allCases) { species in
                    speciesRosterRow(species)
                }
            }

            VStack(spacing: 4) {
                Button {
                    viewModel.onOpenStudio?()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "paintbrush.pointed")
                            .font(.system(size: 11))
                        Text("Spider Studio")
                            .font(.system(size: 12, weight: .medium))
                        Spacer()
                        if !viewModel.settings.customSpiders.isEmpty {
                            Text("\(viewModel.settings.customSpiders.count) saved")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                        } else {
                            Text("Create custom")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                        }
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.primary.opacity(0.06))
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                HStack(spacing: 6) {
                    Button {
                        viewModel.onSpawnBug?(nil)
                    } label: {
                        HStack(spacing: 6) {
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
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Divider()
                        .frame(width: 1, height: 16)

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
                            .font(.system(size: 9.5, weight: .semibold))
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .frame(width: 22)
                    .help("Pick specific bug to spawn")
                    .accessibilityLabel("Pick specific bug to spawn")
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                )
            }
        }
    }

    @ViewBuilder
    private func colonySlot(_ index: Int) -> some View {
        let roster = viewModel.settings.activeRoster
        if roster.indices.contains(index) {
            let slot = roster[index]
            let custom = slot.resolvedCustom(in: viewModel.settings.customSpiders)
            let species = slot.resolvedSpecies(in: viewModel.settings.customSpiders)
            let name = custom?.name ?? species.displayName

            ZStack(alignment: .topTrailing) {
                VStack(spacing: 2) {
                    SpiderMiniIcon(species: species, custom: custom)
                        .equatable()
                        .frame(width: 20, height: 20)
                        .scaleEffect(1.4)
                    Text(name)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if roster.count > 1 && hoveredSlot == index {
                    Button {
                        viewModel.removeSlot(at: index)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 8, weight: .bold))
                            .frame(width: 16, height: 16)
                            .background(Circle().fill(Color.primary.opacity(0.12)))
                    }
                    .buttonStyle(.plain)
                    .help("Remove \(name) from colony")
                    .accessibilityLabel("Remove \(name) from colony")
                    .padding(3)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(0.07))
            )
            .onHover { hovering in
                if hovering {
                    hoveredSlot = index
                } else if hoveredSlot == index {
                    hoveredSlot = nil
                }
            }
        } else {
            VStack(spacing: 2) {
                Image(systemName: "plus")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            )
            .help("Add a spider with + below")
        }
    }

    private func speciesRosterRow(_ species: SpiderSpecies) -> some View {
        let count = viewModel.countInFamily(species)
        let isActive = count > 0
        let canAdd = viewModel.settings.activeRoster.count < 3
        let activeSlot = viewModel.activeSlotInFamily(species) ?? viewModel.preferredSlotBySpecies[species] ?? .builtIn(species)
        let activeCustom = activeSlot.resolvedCustom(in: viewModel.settings.customSpiders)
        let paletteOptions = viewModel.paletteOptions(for: species)

        return HStack(spacing: 6) {
            Button {
                viewModel.selectOnly(species)
            } label: {
                HStack(spacing: 7) {
                    SpiderMiniIcon(species: species, custom: activeCustom)
                        .equatable()
                        .frame(width: 20, height: 20)
                    Text(species.displayName)
                        .font(.system(size: 12, weight: isActive ? .medium : .regular))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer(minLength: 2)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // 3 quick palette / user preset dots right between species name and + button!
            HStack(spacing: 4) {
                ForEach(paletteOptions) { opt in
                    let isSelectedDot = (isActive && viewModel.settings.activeRoster.contains(opt.slot)) || (!isActive && activeSlot == opt.slot)
                    Button {
                        viewModel.selectPaletteDot(opt.slot, for: species)
                    } label: {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [opt.primaryColor, opt.secondaryColor],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 10, height: 10)
                            .overlay(
                                Circle()
                                    .stroke(isSelectedDot ? Color.accentColor : Color.primary.opacity(0.22), lineWidth: isSelectedDot ? 1.5 : 0.7)
                                    .padding(-1.5)
                            )
                            .frame(width: 14, height: 14)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(opt.name)
                    .accessibilityLabel(opt.name)
                }
            }

            // Fixed-width trailing cluster so the 3 palette dots stay perfectly vertically aligned across all 5 rows!
            HStack(spacing: 3) {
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
                .accessibilityLabel("Add \(species.displayName) to canopy")
            }
            .frame(width: 22, alignment: .trailing)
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
        Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 9) {
            // Corner selector
            GridRow {
                webLabel("Corner")
                HStack(spacing: 6) {
                    ForEach(HomeCorner.allCases) { corner in
                        let selected = viewModel.settings.homeCorner == corner
                        Button {
                            viewModel.update { $0.homeCorner = corner }
                        } label: {
                            Image(systemName: cornerSymbol(corner))
                                .font(.system(size: 10, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .frame(height: 22)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(selected ? Color.accentColor : Color.primary.opacity(0.07))
                                )
                                .foregroundStyle(selected ? Color.white : Color.primary)
                        }
                        .buttonStyle(.plain)
                        .controlSize(.small)
                        .frame(maxWidth: .infinity)
                        .help(corner.displayName)
                        .accessibilityLabel(corner.displayName)
                    }
                }
                .frame(maxWidth: .infinity)
            }

            // Territory span
            GridRow {
                webLabel("Area")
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
                .frame(maxWidth: .infinity)
            }

            // Instant Web Fill
            GridRow {
                webLabel("Web Fill")
                HStack(spacing: 4) {
                    ForEach([(0.0, "0%"), (0.25, "25%"), (0.5, "50%"), (1.0, "100%")], id: \.1) { frac, label in
                        Button(label) {
                            viewModel.onSetWebFill?(frac)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(maxWidth: .infinity)
            }

            // Silk Tint
            GridRow {
                webLabel("Silk")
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
                .controlSize(.small)
                .frame(maxWidth: .infinity)
            }

            GridRow {
                Divider()
                    .gridCellColumns(2)
            }

            gridSliderRow("Size", value: Binding(
                get: { viewModel.settings.sizeScale },
                set: { v in viewModel.update(animated: false) { $0.sizeScale = v } }
            ), range: 0.7...1.5)

            gridSliderRow("Opacity", value: Binding(
                get: { viewModel.settings.webOpacity },
                set: { v in viewModel.update(animated: false) { $0.webOpacity = v } }
            ), range: 0.15...1.0)

            GridRow {
                HStack {
                    Text("Window-Edge Silk")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { viewModel.settings.windowEdgeWebbing },
                        set: { v in viewModel.update { $0.windowEdgeWebbing = v } }
                    ))
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .controlSize(.mini)
                }
                .frame(maxWidth: .infinity)
                .gridCellColumns(2)
            }
        }
    }

    // MARK: - Tab 3: Settings (Clean Left-Aligned Labels + Right-Aligned Switches)

    private var settingsTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            settingsHeader("Behavior", topPadding: false)
            curiosityRow
            alignedToggle("Ambient Bugs", isOn: Binding(
                get: { viewModel.settings.ambientBugsEnabled },
                set: { v in viewModel.update { $0.ambientBugsEnabled = v } }
            ))
            alignedToggle("Stay Where Dropped", isOn: Binding(
                get: { viewModel.settings.stayWhereDropped },
                set: { v in viewModel.update { $0.stayWhereDropped = v } }
            ))

            settingsHeader("Input")
            alignedToggle("Option-Drag Dangle", isOn: Binding(
                get: { viewModel.settings.interactiveDragEnabled },
                set: { v in viewModel.update { $0.interactiveDragEnabled = v } }
            ))
            alignedToggle("Trackpad Gestures", isOn: Binding(
                get: { viewModel.settings.trackpadGesturesEnabled },
                set: { v in viewModel.update { $0.trackpadGesturesEnabled = v } }
            ))
            alignedToggle("Trackpad Haptics", isOn: Binding(
                get: { viewModel.settings.hapticsEnabled },
                set: { v in viewModel.update { $0.hapticsEnabled = v } }
            ))

            settingsHeader("Visibility")
            alignedToggle("Auto-Hide Fullscreen", isOn: Binding(
                get: { viewModel.settings.autoHideFullscreen },
                set: { v in viewModel.update { $0.autoHideFullscreen = v } }
            ))
            alignedToggle("Auto-Hide Screen Share", isOn: Binding(
                get: { viewModel.settings.autoHideScreenShare },
                set: { v in viewModel.update { $0.autoHideScreenShare = v } }
            ))

            settingsHeader("App")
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

            shortcutsRow
                .padding(.top, 2)
        }
        .popover(isPresented: $showShortcuts, arrowEdge: .trailing) {
            shortcutsPopover
        }
    }

    private var curiosityRow: some View {
        HStack(spacing: 8) {
            Text("Curiosity")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .frame(width: 56, alignment: .leading)
            HStack(spacing: 6) {
                Text("Shy")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                Slider(value: Binding(
                    get: { viewModel.settings.curiosity },
                    set: { v in viewModel.update(animated: false) { $0.curiosity = v } }
                ), in: 0.0...1.0)
                .controlSize(.mini)
                Text("Nosy")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private var shortcutsRow: some View {
        Button {
            showShortcuts.toggle()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "keyboard")
                    .font(.system(size: 11))
                Text("Shortcuts")
                    .font(.system(size: 12, weight: .medium))
                Spacer()
                if !viewModel.unavailableHotkeys.isEmpty {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(.orange)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(0.06))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Show keyboard shortcuts")
        .accessibilityLabel("Show keyboard shortcuts")
    }

    private var shortcutsPopover: some View {
        VStack(alignment: .leading, spacing: 6) {
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
                shortcutRow(key: "⌥⌘S", desc: "Hide or show spiders", hotkey: "⌥⌘S")
                shortcutRow(key: "⌥⌘B", desc: "Spawn a bug", hotkey: "⌥⌘B")
                shortcutRow(key: "⌃ hold", desc: "Lure spiders to the cursor")
                shortcutRow(key: "Two fingers", desc: "Drag, pinch or twist a spider")
            }
        }
        .padding(12)
        .frame(width: 240)
    }

    private func shortcutRow(key: String, desc: String, hotkey: String? = nil) -> some View {
        let taken = hotkey.map { viewModel.unavailableHotkeys.contains($0) } ?? false
        return GridRow {
            Text(key)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(.primary)
            if taken {
                VStack(alignment: .leading, spacing: 2) {
                    Text(desc)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Text("Taken by another app")
                        .font(.system(size: 10))
                        .foregroundStyle(.orange)
                }
            } else {
                Text(desc)
                    .font(.system(size: 11))
            }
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

    private func settingsHeader(_ title: String, topPadding: Bool = true) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.top, topPadding ? 6 : 0)
    }

    private func webLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .gridColumnAlignment(.leading)
            .frame(width: 62, alignment: .leading)
    }

    private func gridSliderRow(_ label: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        GridRow {
            webLabel(label)
            Slider(value: value, in: range)
                .controlSize(.mini)
                .frame(maxWidth: .infinity)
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

/// Custom crisp 20×20 vector spider icon tailored to each of the 5 species (and custom palettes!).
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
