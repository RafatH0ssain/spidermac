import SwiftUI
import SpiderCore

struct MenuPopoverView: View {
    @ObservedObject var viewModel: SpiderAppViewModel
    @State private var showingSettings = false
    @State private var launchAtLogin = MacOSSystemBridge.isLaunchAtLoginEnabled
    @State private var activePickerSlot: Int? = nil
    @State private var showShortcuts = false
    @State private var bugIntervalText = ""
    @FocusState private var isBugIntervalFocused: Bool

    private let menuWidth: CGFloat = 324
    private let menuHeight: CGFloat = 414

    private var isLowRes: Bool { viewModel.settings.lowResMode }
    private var uiCornerRadius: CGFloat { isLowRes ? 0 : 10 }
    private var uiInnerRadius: CGFloat { isLowRes ? 0 : 8 }
    private var uiPillRadius: CGFloat { isLowRes ? 0 : 5 }
    private var uiAccent: Color { isLowRes ? Color(red: 0.24, green: 0.90, blue: 0.56) : Color.accentColor }
    private var uiFontDesign: Font.Design { isLowRes ? .monospaced : .default }

    var body: some View {
        ZStack {
            if showingSettings {
                settingsView
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            } else {
                mainView
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.16), value: showingSettings)
        .frame(width: menuWidth, height: menuHeight)
        .overlay(alignment: .topLeading) { if isLowRes { pixelCornerTick } }
        .overlay(alignment: .topTrailing) { if isLowRes { pixelCornerTick } }
        .overlay(alignment: .bottomLeading) { if isLowRes { pixelCornerTick } }
        .overlay(alignment: .bottomTrailing) { if isLowRes { pixelCornerTick } }
        .overlay {
            if isLowRes {
                Rectangle()
                    .stroke(Color.primary.opacity(0.22), lineWidth: 1.5)
                    .allowsHitTesting(false)
            }
        }
        .fontDesign(uiFontDesign)
        .onAppear {
            launchAtLogin = MacOSSystemBridge.isLaunchAtLoginEnabled
            bugIntervalText = "\(Int(viewModel.settings.ambientBugInterval.rounded()))"
        }
        .onChange(of: showingSettings) { _, isShowing in
            if isShowing {
                bugIntervalText = "\(Int(viewModel.settings.ambientBugInterval.rounded()))"
            } else {
                commitBugInterval()
            }
        }
        .onChange(of: viewModel.selectedColonyIndex) { _, _ in
            activePickerSlot = nil
        }
        .onChange(of: viewModel.hasSecondColony) { _, hasSecond in
            if !hasSecond {
                activePickerSlot = nil
            }
        }
    }

    // MARK: - Main View (Draft B Bento Cards)

    private var mainView: some View {
        VStack(spacing: 10) {
            colonyCard
            quickActionsRow
            webCard
            Divider()
                .padding(.top, 2)
            footerBar
        }
        .padding(14)
        .frame(width: menuWidth, height: menuHeight, alignment: .top)
    }

    private var colonyCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                if viewModel.hasSecondColony {
                    HStack(spacing: 3) {
                        colonyTabPill(title: "Colony 1", index: 0)
                        colonyTabPill(title: "Colony 2", index: 1)
                    }
                    Spacer()
                    Button {
                        activePickerSlot = nil
                        viewModel.removeSecondColony()
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "minus.circle")
                                .font(.system(size: 10, weight: .medium))
                            Text("Remove 2nd")
                                .font(.system(size: 10, weight: .medium))
                        }
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .frame(height: 20)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(Color.primary.opacity(0.06))
                        )
                    }
                    .buttonStyle(.plain)
                    .help("Remove second colony")
                } else {
                    Text("Colony")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                    if viewModel.stats.bugsCaught > 0 {
                        Text("· \(viewModel.stats.bugsCaught) caught")
                            .font(.system(size: 10).monospacedDigit())
                            .foregroundStyle(.tertiary)
                    }
                    Spacer()
                    Button {
                        activePickerSlot = nil
                        if viewModel.isPro {
                            viewModel.addSecondColony()
                        } else {
                            viewModel.onRequestUpgrade?(.secondColony)
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: viewModel.isPro ? "plus" : "lock.fill")
                                .font(.system(size: viewModel.isPro ? 9.5 : 8.5, weight: .semibold))
                            Text("2nd Colony")
                                .font(.system(size: 10, weight: .medium))
                        }
                        .foregroundStyle((!viewModel.isPro || viewModel.canAddSecondColony) ? Color.primary : Color.secondary.opacity(0.45))
                        .padding(.horizontal, 7)
                        .frame(height: 20)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(Color.primary.opacity((!viewModel.isPro || viewModel.canAddSecondColony) ? 0.08 : 0.035))
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.isPro && !viewModel.canAddSecondColony)
                    .help(!viewModel.isPro
                          ? "Unlock Pro to run a 2nd independent colony"
                          : (viewModel.canAddSecondColony
                             ? "Add a second independent spider colony"
                             : "Switch Area from Full/All (or connect a 2nd monitor) to add a 2nd colony"))
                }
            }

            HStack(spacing: 7) {
                ForEach(0..<3, id: \.self) { index in
                    colonySlotButton(index)
                }
            }
        }
        .padding(10)
        .background(bentoCardBackground)
    }

    private func colonyTabPill(title: String, index: Int) -> some View {
        let selected = viewModel.selectedColonyIndex == index
        return Button {
            activePickerSlot = nil
            viewModel.selectedColonyIndex = index
        } label: {
            Text(title)
                .font(.system(size: 10.5, weight: selected ? .semibold : .medium))
                .foregroundStyle(selected ? Color.white : Color.secondary)
                .padding(.horizontal, 8)
                .frame(height: 20)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(selected ? Color.accentColor : Color.primary.opacity(0.06))
                )
        }
        .buttonStyle(.plain)
    }

    private func colonySlotButton(_ index: Int) -> some View {
        let roster = viewModel.activeRoster
        let isFilled = roster.indices.contains(index)
        let isPicking = activePickerSlot == index

        return ZStack(alignment: .topTrailing) {
            Button {
                activePickerSlot = (activePickerSlot == index) ? nil : index
            } label: {
                if isFilled {
                    let slot = roster[index]
                    let custom = slot.resolvedCustom(in: viewModel.settings.customSpiders)
                    let species = slot.resolvedSpecies(in: viewModel.settings.customSpiders)
                    let title = custom?.name ?? species.classicVariantName
                    let subtitle = species.displayName

                    VStack(spacing: 2) {
                        SpiderMiniIcon(species: species, custom: custom, lowRes: isLowRes)
                            .equatable()
                            .frame(width: 18, height: 18)
                            .scaleEffect(1.25)
                        Text(title)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Text(subtitle)
                            .font(.system(size: 9))
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 4)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(
                        RoundedRectangle(cornerRadius: uiInnerRadius, style: .continuous)
                            .fill(Color.primary.opacity(isPicking ? 0.12 : 0.065))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: uiInnerRadius, style: .continuous)
                            .stroke(isPicking ? uiAccent : Color.primary.opacity(isLowRes ? 0.16 : 0.08), lineWidth: isPicking ? 1.4 : (isLowRes ? 1.0 : 0.7))
                    )
                    .contentShape(Rectangle())
                } else {
                    VStack(spacing: 2) {
                        Image(systemName: "plus")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.tertiary)
                        Text("Add")
                            .font(.system(size: 9.5))
                            .foregroundStyle(.tertiary)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(
                        RoundedRectangle(cornerRadius: uiInnerRadius, style: .continuous)
                            .fill(Color.primary.opacity(isPicking ? 0.08 : 0.03))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: uiInnerRadius, style: .continuous)
                            .strokeBorder(
                                isPicking ? uiAccent : Color.primary.opacity(0.20),
                                style: StrokeStyle(lineWidth: isPicking ? 1.4 : 1, dash: (isPicking || isLowRes) ? [] : [3, 3])
                            )
                    )
                    .contentShape(Rectangle())
                }
            }
            .buttonStyle(.plain)

            if isFilled {
                Button {
                    if activePickerSlot == index { activePickerSlot = nil }
                    viewModel.removeSlot(at: index)
                } label: {
                    Image(systemName: "minus.circle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, Color.secondary.opacity(0.75))
                        .padding(3)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Remove spider")
            }
        }
        .popover(isPresented: Binding(
            get: { activePickerSlot == index },
            set: { open in
                if !open && activePickerSlot == index {
                    activePickerSlot = nil
                }
            }
        ), arrowEdge: .trailing) {
            slotPickerPopover(for: index)
        }
    }

    private var quickActionsRow: some View {
        HStack(spacing: 8) {
            // Split Spawn Bug pill: tap left for random bug, tap chevron for specific bug.
            HStack(spacing: 0) {
                Button {
                    viewModel.onSpawnBug?(nil, viewModel.selectedColonyIndex)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "ant")
                            .font(.system(size: 10.5, weight: .medium))
                        Text("Spawn Bug")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Rectangle()
                    .fill(Color.primary.opacity(0.12))
                    .frame(width: 1, height: 14)

                if viewModel.isPro {
                    ZStack {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 26, height: 28)

                        Menu {
                            Button("Random Bug") { viewModel.onSpawnBug?(nil, viewModel.selectedColonyIndex) }
                            Divider()
                            ForEach(BugKind.allCases) { kind in
                                Button(kind.displayName) {
                                    viewModel.onSpawnBug?(kind, viewModel.selectedColonyIndex)
                                }
                            }
                        } label: {
                            Color.clear
                                .frame(width: 26, height: 28)
                                .contentShape(Rectangle())
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .frame(width: 26, height: 28)
                    }
                    .frame(width: 26, height: 28)
                    .help("Pick specific bug to spawn")
                    .accessibilityLabel("Pick specific bug to spawn")
                } else {
                    Button {
                        viewModel.onRequestUpgrade?(.specificBugPicker)
                    } label: {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 26, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Unlock Pro to pick specific bug types")
                    .accessibilityLabel("Specific bug picker (Pro)")
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 28)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(0.065))
            )

            Button {
                viewModel.onOpenStudio?()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "paintbrush.pointed")
                        .font(.system(size: 10.5, weight: .medium))
                    Text("Spider Studio")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .frame(maxWidth: .infinity)
                .frame(height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.065))
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private var webCard: some View {
        VStack(spacing: 10) {
            // Header + Display pill (when 2+ monitors & Colony 2) + 4 inline corner arrows
            HStack(spacing: 6) {
                Text(viewModel.hasSecondColony ? "Web \(viewModel.selectedColonyIndex + 1)" : "Web")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)

                if viewModel.isEditingSecondary && viewModel.monitorCount >= 2 {
                    Menu {
                        ForEach(0..<viewModel.monitorCount, id: \.self) { idx in
                            let blocked = (idx == 0 && viewModel.settings.territorySpan == .fullTop)
                            Button {
                                viewModel.setSecondaryDisplayIndex(idx)
                            } label: {
                                if viewModel.activeDisplayIndex == idx {
                                    Label("Display \(idx + 1)", systemImage: "checkmark")
                                } else {
                                    Text("Display \(idx + 1)")
                                }
                            }
                            .disabled(blocked)
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "display")
                                .font(.system(size: 9))
                            Text("Display \(viewModel.activeDisplayIndex + 1)")
                                .font(.system(size: 10, weight: .medium))
                        }
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .frame(height: 20)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(Color.primary.opacity(0.07))
                        )
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }

                Spacer()
                HStack(spacing: 4) {
                    let occupiedByOther = viewModel.occupiedCornerByOtherColony
                    ForEach(HomeCorner.allCases) { corner in
                        let selected = viewModel.activeHomeCorner == corner
                        let isOther = occupiedByOther == corner
                        Button {
                            viewModel.setActiveCorner(corner)
                        } label: {
                            Image(systemName: cornerSymbol(corner))
                                .font(.system(size: 9.5, weight: .semibold))
                                .frame(width: 24, height: 20)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(selected ? Color.accentColor : Color.primary.opacity(isOther ? 0.03 : 0.07))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .stroke(isOther ? Color.primary.opacity(0.18) : Color.clear, style: StrokeStyle(lineWidth: 0.7, dash: [2, 2]))
                                )
                                .foregroundStyle(selected ? Color.white : (isOther ? Color.secondary : Color.primary))
                        }
                        .buttonStyle(.plain)
                        .help(isOther ? "\(corner.displayName) (swap with other colony)" : corner.displayName)
                        .accessibilityLabel(corner.displayName)
                    }
                }
            }

            // Area & Silk dropdown pills — visual SwiftUI pill + transparent native Menu overlay for exact alignment.
            HStack(spacing: 8) {
                ZStack {
                    dropdownPill(label: "Area", value: shortSpanName(viewModel.activeTerritorySpan))
                    Menu {
                        ForEach(viewModel.allowedSpansForActiveColony) { span in
                            let locked = !viewModel.isPro && ProEntitlements.isProTerritory(span)
                            Button {
                                if locked {
                                    viewModel.onRequestUpgrade?(.fullAndAllWebs)
                                } else {
                                    viewModel.setActiveTerritorySpan(span)
                                }
                            } label: {
                                if viewModel.activeTerritorySpan == span {
                                    Label(span.displayName, systemImage: "checkmark")
                                } else if locked {
                                    Label("\(span.displayName) · Pro", systemImage: "lock.fill")
                                } else {
                                    Text(span.displayName)
                                }
                            }
                        }
                    } label: {
                        Color.clear
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(Rectangle())
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 26)

                ZStack {
                    dropdownPill(label: "Silk", value: viewModel.activeSilkTint.displayName)
                    Menu {
                        ForEach(SilkTint.allCases) { tint in
                            let locked = !viewModel.isPro && ProEntitlements.isProSilk(tint)
                            Button {
                                if locked {
                                    viewModel.onRequestUpgrade?(.premiumSilk)
                                } else {
                                    viewModel.setActiveSilkTint(tint)
                                }
                            } label: {
                                if viewModel.activeSilkTint == tint {
                                    Label(tint.displayName, systemImage: "checkmark")
                                } else if locked {
                                    Label("\(tint.displayName) · Pro", systemImage: "lock.fill")
                                } else {
                                    Text(tint.displayName)
                                }
                            }
                        }
                    } label: {
                        Color.clear
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(Rectangle())
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 26)
            }

            // Web Fill row
            HStack(spacing: 8) {
                Text("Fill")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .frame(width: 46, alignment: .leading)

                HStack(spacing: 4) {
                    ForEach([(0.0, "0%"), (0.25, "25%"), (0.5, "50%"), (1.0, "100%")], id: \.1) { frac, label in
                        Button {
                            viewModel.onSetWebFill?(frac, viewModel.selectedColonyIndex)
                        } label: {
                            Text(label)
                                .font(.system(size: 10.5, weight: .medium))
                                .frame(maxWidth: .infinity)
                                .frame(height: 22)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(Color.primary.opacity(0.07))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Size slider + live readout
            HStack(spacing: 8) {
                Text(isLowRes ? "SIZE" : "Size")
                    .font(.system(size: isLowRes ? 10 : 11.5))
                    .foregroundStyle(.secondary)
                    .frame(width: 46, alignment: .leading)
                if isLowRes {
                    pixelSegmentedSlider(
                        value: Binding(
                            get: { viewModel.settings.sizeScale },
                            set: { v in viewModel.update(animated: false) { $0.sizeScale = v } }
                        ),
                        range: 0.5...1.5
                    )
                } else {
                    Slider(value: Binding(
                        get: { viewModel.settings.sizeScale },
                        set: { v in viewModel.update(animated: false) { $0.sizeScale = v } }
                    ), in: 0.5...1.5)
                    .controlSize(.mini)
                }
                Text(String(format: "%.1f×", viewModel.settings.sizeScale))
                    .font(.system(size: 10.5).monospacedDigit())
                    .foregroundStyle(.tertiary)
                    .frame(width: 32, alignment: .trailing)
            }

            // Opacity slider + live readout
            HStack(spacing: 8) {
                Text(isLowRes ? "OPAC" : "Opacity")
                    .font(.system(size: isLowRes ? 10 : 11.5))
                    .foregroundStyle(.secondary)
                    .frame(width: 46, alignment: .leading)
                if isLowRes {
                    pixelSegmentedSlider(
                        value: Binding(
                            get: { viewModel.settings.webOpacity },
                            set: { v in viewModel.update(animated: false) { $0.webOpacity = v } }
                        ),
                        range: 0.15...1.0
                    )
                } else {
                    Slider(value: Binding(
                        get: { viewModel.settings.webOpacity },
                        set: { v in viewModel.update(animated: false) { $0.webOpacity = v } }
                    ), in: 0.15...1.0)
                    .controlSize(.mini)
                }
                Text("\(Int((viewModel.settings.webOpacity * 100).rounded()))%")
                    .font(.system(size: 10.5).monospacedDigit())
                    .foregroundStyle(.tertiary)
                    .frame(width: 32, alignment: .trailing)
            }

            // 1-Click Low-Res Pixel Mode Bar
            Button {
                viewModel.update { $0.lowResMode.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.grid.3x3.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(isLowRes ? uiAccent : .secondary)
                    Text(isLowRes ? "LOW-RES PIXEL MODE" : "Low-Res Pixel Mode")
                        .font(.system(size: isLowRes ? 10 : 11, weight: .semibold))
                        .foregroundStyle(isLowRes ? uiAccent : .primary)
                    Spacer()
                    ZStack(alignment: isLowRes ? .trailing : .leading) {
                        RoundedRectangle(cornerRadius: isLowRes ? 0 : 7, style: .continuous)
                            .fill(isLowRes ? uiAccent : Color.primary.opacity(0.16))
                            .frame(width: 28, height: 14)
                        RoundedRectangle(cornerRadius: isLowRes ? 0 : 5, style: .continuous)
                            .fill(isLowRes ? Color.black.opacity(0.85) : Color.white)
                            .frame(width: 10, height: 10)
                            .padding(2)
                    }
                }
                .padding(.horizontal, 8)
                .frame(height: 26)
                .background(
                    RoundedRectangle(cornerRadius: uiPillRadius, style: .continuous)
                        .fill(isLowRes ? uiAccent.opacity(0.10) : Color.primary.opacity(0.055))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: uiPillRadius, style: .continuous)
                        .stroke(isLowRes ? uiAccent.opacity(0.85) : Color.primary.opacity(0.08), lineWidth: isLowRes ? 1.1 : 0.7)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Toggle retro voxel spiders, pixel webs, 16-bit bugs & pixel UI")
        .accessibilityLabel("Low-Res Mode")
        }
        .padding(10)
        .background(bentoCardBackground)
    }

    private func dropdownPill(label: String, value: String) -> some View {
        HStack(spacing: 4) {
            Text("\(label):")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
            Spacer(minLength: 2)
            Image(systemName: "chevron.down")
                .font(.system(size: 8.5, weight: .semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity)
        .frame(height: 26)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.primary.opacity(0.07))
        )
        .contentShape(Rectangle())
    }

    private var footerBar: some View {
        HStack {
            Button(viewModel.settings.isHidden ? "Show" : "Hide") {
                viewModel.update { $0.isHidden.toggle() }
            }
            .buttonStyle(.plain)
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)
            .frame(width: 60, alignment: .leading)

            Spacer()

            if !viewModel.isPro {
                Button {
                    viewModel.onRequestUpgrade?(nil)
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 9, weight: .semibold))
                        Text("Pro")
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(uiAccent)
                    .padding(.horizontal, 7)
                    .frame(height: 19)
                    .background(
                        RoundedRectangle(cornerRadius: isLowRes ? 0 : 999, style: .continuous)
                            .fill(uiAccent.opacity(0.14))
                    )
                }
                .buttonStyle(.plain)
                .help("Unlock SpiderMac Pro ($2.99 one-time)")
            }

            Button {
                showingSettings = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 10.5))
                    Text("Settings")
                        .font(.system(size: 11.5, weight: .medium))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .foregroundStyle(.primary)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer()

            Button("Quit") {
                viewModel.onQuit?()
            }
            .buttonStyle(.plain)
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)
            .frame(width: 60, alignment: .trailing)
        }
    }

    // MARK: - Window 2: Colony Slot Picker Popup (Draft B Visual 2×3 Grid)

    private func slotPickerPopover(for index: Int) -> some View {
        let roster = viewModel.activeRoster
        let currentSlot: SpiderSlot? = roster.indices.contains(index) ? roster[index] : nil
        let canRemove = currentSlot != nil
        let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Slot \(index + 1) Spider")
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                if canRemove {
                    Button("Remove") {
                        viewModel.removeSlot(at: index)
                        activePickerSlot = nil
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.red)
                }
            }

            LazyVGrid(columns: columns, spacing: 7) {
                ForEach(SpiderSpecies.allCases) { species in
                    speciesGridCard(species, forSlot: index, currentSlot: currentSlot)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Custom")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.tertiary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(viewModel.settings.customSpiders) { preset in
                            let isSelected = currentSlot == .custom(preset.id)
                            let locked = !viewModel.isPro
                            Button {
                                activePickerSlot = nil
                                if locked {
                                    viewModel.onRequestUpgrade?(.customSpiderDeploy)
                                } else {
                                    viewModel.setSlot(.custom(preset.id), at: index)
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    SpiderMiniIcon(species: preset.behaviorSpecies, custom: preset, lowRes: isLowRes)
                                        .equatable()
                                        .frame(width: 16, height: 16)
                                    Text(preset.name)
                                        .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                                        .lineLimit(1)
                                    if locked {
                                        Image(systemName: "lock.fill")
                                            .font(.system(size: 8.5, weight: .semibold))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .padding(.horizontal, 8)
                                .frame(height: 26)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(Color.primary.opacity(isSelected ? 0.14 : 0.065))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 1.2)
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        Button {
                            activePickerSlot = nil
                            viewModel.onOpenStudio?()
                        } label: {
                            Text("+ New in Studio")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 10)
                                .frame(height: 26)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(Color.primary.opacity(0.04))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .stroke(Color.primary.opacity(0.14), lineWidth: 0.8)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(12)
        .frame(width: 282)
    }

    private func speciesGridCard(_ species: SpiderSpecies, forSlot index: Int, currentSlot: SpiderSlot?) -> some View {
        let paletteOptions = viewModel.paletteOptions(for: species)
        let isFamilySelected = currentSlot?.resolvedSpecies(in: viewModel.settings.customSpiders) == species
        let previewSlot = (isFamilySelected ? currentSlot : nil) ?? viewModel.preferredSlotBySpecies[species] ?? .builtIn(species)
        let previewCustom = previewSlot.resolvedCustom(in: viewModel.settings.customSpiders)
        let isLocked = !viewModel.isPro && ProEntitlements.isProSpecies(species)

        return ZStack(alignment: .topTrailing) {
            VStack(spacing: 5) {
                Button {
                    activePickerSlot = nil
                    if isLocked {
                        viewModel.onRequestUpgrade?(.proSpecies)
                    } else {
                        viewModel.setSlot(previewSlot, at: index)
                    }
                } label: {
                    VStack(spacing: 3) {
                        SpiderMiniIcon(species: species, custom: previewCustom, lowRes: isLowRes)
                            .equatable()
                            .frame(width: 20, height: 20)
                            .scaleEffect(1.2)
                        Text(species.displayName)
                            .font(.system(size: 10.5, weight: isFamilySelected ? .semibold : .medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                HStack(spacing: 6) {
                    ForEach(paletteOptions) { opt in
                        let isSelectedDot = currentSlot == opt.slot || (!isFamilySelected && previewSlot == opt.slot)
                        let dotLocked = isLocked || (!viewModel.isPro && ProEntitlements.isProSlot(opt.slot, customSpiders: viewModel.settings.customSpiders))
                        Button {
                            activePickerSlot = nil
                            if dotLocked {
                                viewModel.onRequestUpgrade?(opt.isUserCustom ? .customSpiderDeploy : .proSpecies)
                            } else {
                                viewModel.setSlot(opt.slot, at: index)
                            }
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
                                        .stroke(isSelectedDot ? Color.accentColor : Color.primary.opacity(0.24), lineWidth: isSelectedDot ? 1.6 : 0.7)
                                        .padding(-1.5)
                                )
                                .frame(width: 14, height: 14)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(isLocked ? "\(opt.name) (Pro)" : opt.name)
                        .accessibilityLabel(isLocked ? "\(opt.name) (Pro)" : opt.name)
                    }
                }
            }
            .opacity(isLocked ? 0.68 : 1.0)

            if isLocked {
                Image(systemName: "lock.fill")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(4)
                    .allowsHitTesting(false)
            }
        }
        .padding(.vertical, 7)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.primary.opacity(isFamilySelected ? 0.12 : 0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(isFamilySelected ? Color.accentColor : Color.primary.opacity(0.07), lineWidth: isFamilySelected ? 1.4 : 0.7)
        )
    }

    // MARK: - Settings Slide-Over View (Exact Same 324×368 Frame, Symmetric 14pt Padding)

    private var settingsView: some View {
        VStack(spacing: 7) {
            ZStack {
                HStack {
                    Button {
                        showingSettings = false
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text("Back")
                                .font(.system(size: 11, weight: .medium))
                        }
                        .padding(.horizontal, 8)
                        .frame(height: 22)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color.primary.opacity(0.07))
                        )
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }
                Text("Settings")
                    .font(.system(size: 12.5, weight: .semibold))
            }
            .frame(height: 22)

            // Card 1: Behavior
            VStack(spacing: 4) {
                HStack(spacing: 6) {
                    HStack(spacing: 3) {
                        Text("Curiosity")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                        if !viewModel.isPro {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 8.5, weight: .semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .fixedSize()
                    Text("Shy")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.tertiary)
                    Slider(value: Binding(
                        get: { viewModel.settings.curiosity },
                        set: { v in viewModel.update(animated: false) { $0.curiosity = v } }
                    ), in: 0.0...1.0)
                    .controlSize(.mini)
                    .disabled(!viewModel.isPro)
                    .allowsHitTesting(viewModel.isPro)
                    .opacity(viewModel.isPro ? 1.0 : 0.45)
                    Text("Nosy")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.tertiary)
                }
                .frame(height: 18)
                .contentShape(Rectangle())
                .onTapGesture {
                    if !viewModel.isPro {
                        viewModel.onRequestUpgrade?(.curiosityControl)
                    }
                }

                HStack(spacing: 6) {
                    Text("Ambient Bugs")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.primary)
                    Spacer()
                    HStack(spacing: 3) {
                        Text("every")
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                        TextField("25", text: $bugIntervalText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .multilineTextAlignment(.center)
                            .frame(width: 34, height: 17)
                            .background(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(Color.primary.opacity(0.08))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .stroke(
                                        isBugIntervalFocused ? Color.accentColor : Color.primary.opacity(0.14),
                                        lineWidth: isBugIntervalFocused ? 1.1 : 0.7
                                    )
                            )
                            .focused($isBugIntervalFocused)
                            .onSubmit { commitBugInterval() }
                            .onChange(of: bugIntervalText) { _, newValue in
                                let filtered = newValue.filter { $0.isNumber }
                                if filtered != newValue {
                                    bugIntervalText = filtered
                                }
                                if let secs = Double(filtered), secs >= 1 {
                                    let clamped = Math2D.clamp(secs, min: 1.0, max: 600.0)
                                    if abs(viewModel.settings.ambientBugInterval - clamped) > 0.01 {
                                        viewModel.update(animated: false) { $0.ambientBugInterval = clamped }
                                    }
                                }
                            }
                            .onChange(of: isBugIntervalFocused) { _, focused in
                                if !focused { commitBugInterval() }
                            }
                        Text("s")
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                    }
                    .opacity(viewModel.settings.ambientBugsEnabled ? 1.0 : 0.4)
                    .disabled(!viewModel.settings.ambientBugsEnabled)

                    Toggle("", isOn: Binding(
                        get: { viewModel.settings.ambientBugsEnabled },
                        set: { v in viewModel.update { $0.ambientBugsEnabled = v } }
                    ))
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .controlSize(.mini)
                }
                .frame(height: 17)
                alignedToggle("Window-Edge Patrol", isOn: Binding(
                    get: { viewModel.settings.windowEdgeWebbing },
                    set: { v in viewModel.update { $0.windowEdgeWebbing = v } }
                ))
                if viewModel.isPro {
                    alignedToggle("Stay Where Dropped", isOn: Binding(
                        get: { viewModel.settings.stayWhereDropped },
                        set: { v in viewModel.update { $0.stayWhereDropped = v } }
                    ))
                } else {
                    Button {
                        viewModel.onRequestUpgrade?(.stayWhereDropped)
                    } label: {
                        HStack {
                            Text("Stay Where Dropped")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                            Spacer()
                            HStack(spacing: 3) {
                                Image(systemName: "lock.fill")
                                    .font(.system(size: 8.5, weight: .semibold))
                                Text("Pro")
                                    .font(.system(size: 9.5, weight: .semibold))
                            }
                            .foregroundStyle(.secondary)
                        }
                        .frame(height: 17)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Unlock Pro to build a web wherever you drop a spider")
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(bentoCardBackground)

            // Card 2: Input
            VStack(spacing: 4) {
                alignedToggle("Option / ⌘-Drag Dangle", isOn: Binding(
                    get: { viewModel.settings.interactiveDragEnabled },
                    set: { v in viewModel.update { $0.interactiveDragEnabled = v } }
                ))
                alignedToggle("Trackpad Gestures", isOn: Binding(
                    get: { viewModel.settings.trackpadGesturesEnabled },
                    set: { v in viewModel.update { $0.trackpadGesturesEnabled = v } }
                ))
                .help("2-finger drag on a spider, or hold ⌥/⌘ + pinch to resize / twist to spin")
                alignedToggle("Trackpad Haptics", isOn: Binding(
                    get: { viewModel.settings.hapticsEnabled },
                    set: { v in viewModel.update { $0.hapticsEnabled = v } }
                ))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(bentoCardBackground)

            // Card 3: Visibility & App
            VStack(spacing: 4) {
                alignedToggle("Auto-Hide Fullscreen", isOn: Binding(
                    get: { viewModel.settings.autoHideFullscreen },
                    set: { v in viewModel.update { $0.autoHideFullscreen = v } }
                ))
                alignedToggle("Auto-Hide Screen Share", isOn: Binding(
                    get: { viewModel.settings.autoHideScreenShare },
                    set: { v in viewModel.update { $0.autoHideScreenShare = v } }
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
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(bentoCardBackground)

            Spacer(minLength: 0)

            Button {
                showShortcuts.toggle()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "keyboard")
                        .font(.system(size: 10.5))
                    Text("Keyboard Shortcuts")
                        .font(.system(size: 11.5, weight: .medium))
                    Spacer()
                    if !viewModel.unavailableHotkeys.isEmpty {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(.orange)
                    }
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.primary.opacity(0.065))
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .popover(isPresented: $showShortcuts, arrowEdge: .trailing) {
                shortcutsPopover
            }
        }
        .padding(14)
        .frame(width: menuWidth, height: menuHeight, alignment: .top)
    }

    private var shortcutsPopover: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Shortcuts & Gestures")
                .font(.system(size: 11.5, weight: .semibold))
            VStack(alignment: .leading, spacing: 6) {
                shortcutRow(key: "⌥⌘S", desc: "Hide or show spiders", hotkey: "⌥⌘S")
                shortcutRow(key: "⌥⌘B", desc: "Spawn a bug", hotkey: "⌥⌘B")
                shortcutRow(key: "⌃ hold", desc: "Lure spiders to cursor")
                shortcutRow(key: "2 fingers", desc: "Drag, pinch, or twist")
            }
        }
        .padding(12)
        .frame(width: 248)
    }

    private func shortcutRow(key: String, desc: String, hotkey: String? = nil) -> some View {
        let taken = hotkey.map { viewModel.unavailableHotkeys.contains($0) } ?? false
        return HStack(spacing: 8) {
            Text(key)
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .frame(width: 66, height: 18)
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color.primary.opacity(0.08))
                )
            if taken {
                VStack(alignment: .leading, spacing: 1) {
                    Text(desc)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Text("Taken by another app")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.orange)
                }
            } else {
                Text(desc)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: - Helpers

    private var bentoCardBackground: some View {
        RoundedRectangle(cornerRadius: uiCornerRadius, style: .continuous)
            .fill(Color.primary.opacity(isLowRes ? 0.065 : 0.045))
            .overlay(
                RoundedRectangle(cornerRadius: uiCornerRadius, style: .continuous)
                    .stroke(Color.primary.opacity(isLowRes ? 0.18 : 0.08), lineWidth: isLowRes ? 1.2 : 0.7)
            )
    }

    private var pixelCornerTick: some View {
        Rectangle()
            .fill(uiAccent)
            .frame(width: 5, height: 5)
            .allowsHitTesting(false)
    }

    private func pixelSegmentedSlider(value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        let segments = 10
        let frac = (value.wrappedValue - range.lowerBound) / max(0.0001, range.upperBound - range.lowerBound)
        return HStack(spacing: 3) {
            ForEach(0..<segments, id: \.self) { idx in
                let threshold = Double(idx) / Double(segments - 1)
                let filled = frac + 0.04 >= threshold
                Button {
                    let target = range.lowerBound + threshold * (range.upperBound - range.lowerBound)
                    value.wrappedValue = min(range.upperBound, max(range.lowerBound, target))
                } label: {
                    Rectangle()
                        .fill(filled ? uiAccent : Color.primary.opacity(0.14))
                        .frame(height: 8)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func shortSpanName(_ span: TerritorySpan) -> String {
        switch span {
        case .corner: return "Corner"
        case .halfTop: return "Half"
        case .fullTop: return "Full"
        case .allMonitors: return "All"
        }
    }

    private func cornerSymbol(_ corner: HomeCorner) -> String {
        switch corner {
        case .topLeft: return "arrow.up.left"
        case .topRight: return "arrow.up.right"
        case .bottomLeft: return "arrow.down.left"
        case .bottomRight: return "arrow.down.right"
        }
    }

    private func commitBugInterval() {
        let clamped: Double
        if let parsed = Double(bugIntervalText), parsed >= 1 {
            clamped = Math2D.clamp(parsed, min: 1.0, max: 600.0)
        } else {
            clamped = Math2D.clamp(viewModel.settings.ambientBugInterval, min: 1.0, max: 600.0)
        }
        if abs(viewModel.settings.ambientBugInterval - clamped) > 0.01 {
            viewModel.update(animated: false) { $0.ambientBugInterval = clamped }
        }
        bugIntervalText = "\(Int(clamped.rounded()))"
    }

    private func alignedToggle(_ label: String, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(.primary)
            Spacer()
            Toggle("", isOn: isOn)
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.mini)
                .accessibilityLabel(label)
        }
        .frame(height: 17)
    }
}
