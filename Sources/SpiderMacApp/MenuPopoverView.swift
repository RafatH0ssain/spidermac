import SwiftUI
import SpiderCore

private enum MenuTab: String, CaseIterable, Identifiable {
    case spiders = "Spiders"
    case web = "Web"
    case settings = "Settings"

    var id: String { rawValue }
}

struct MenuPopoverView: View {
    @ObservedObject var viewModel: SpiderAppViewModel
    @State private var tab: MenuTab = .spiders
    @State private var launchAtLogin = MacOSSystemBridge.isLaunchAtLoginEnabled
    @State private var hoveredSlot: Int?
    @State private var showShortcuts = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("", selection: $tab) {
                ForEach(MenuTab.allCases) { item in
                    Text(item.rawValue).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)

            switch tab {
            case .spiders:
                spidersTab
            case .web:
                webTab
            case .settings:
                settingsTab
            }

            Divider()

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

    // MARK: - Spiders tab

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

            // Fixed width so the dots line up across rows.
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

    // MARK: - Web tab

    private var webTab: some View {
        Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 9) {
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

    // MARK: - Settings tab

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
