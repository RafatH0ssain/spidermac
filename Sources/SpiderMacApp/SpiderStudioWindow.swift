import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers
import SpiderCore

/// Opens the Spider Studio window on demand and frees it on close.
@MainActor
final class SpiderStudioWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private weak var viewModel: SpiderAppViewModel?

    var isVisible: Bool {
        window?.isVisible == true
    }

    init(viewModel: SpiderAppViewModel) {
        self.viewModel = viewModel
    }

    func show() {
        guard let viewModel else { return }
        if let window {
            bringToFront(window)
            return
        }

        let studioView = SpiderStudioView(viewModel: viewModel)
        let hosting = NSHostingController(rootView: studioView)
        let win = NSWindow(contentViewController: hosting)
        win.title = "Spider Studio"
        win.styleMask = [.titled, .closable, .miniaturizable]
        win.titlebarAppearsTransparent = false
        win.setContentSize(NSSize(width: 660, height: 448))
        win.center()
        win.isReleasedWhenClosed = false
        win.delegate = self
        self.window = win
        bringToFront(win)
    }

    /// A menu bar app is often refused activation, which would leave the window behind other apps.
    private func bringToFront(_ window: NSWindow) {
        if window.isMiniaturized { window.deminiaturize(nil) }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    func windowWillClose(_ notification: Notification) {
        let closing = window
        window?.contentViewController = nil
        window = nil
        MacOSSystemBridge.giveFocusBack(closing: closing)
    }

    func close() {
        window?.close()
    }
}

// MARK: - Preview

private struct LiveSpiderPreviewCanvas: NSViewRepresentable {
    let preset: CustomSpiderPreset
    let darkBackdrop: Bool
    let lowResMode: Bool

    func makeNSView(context: Context) -> LivePreviewNSView {
        let view = LivePreviewNSView()
        view.preset = preset
        view.darkBackdrop = darkBackdrop
        view.lowResMode = lowResMode
        return view
    }

    func updateNSView(_ nsView: LivePreviewNSView, context: Context) {
        nsView.preset = preset
        nsView.darkBackdrop = darkBackdrop
        nsView.lowResMode = lowResMode
        nsView.needsDisplay = true
    }
}

private final class LivePreviewNSView: NSView {
    var preset: CustomSpiderPreset = .starterTemplate()
    var darkBackdrop: Bool = true
    var lowResMode: Bool = false
    private var timer: Timer?
    private var phase: Double = 0
    private var previewAgent: SpiderAgent?
    private var agentSpecies: SpiderSpecies?
    private var agentSize: CGSize = .zero
    private var windowObservers: [NSObjectProtocol] = []

    override var isOpaque: Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        for tok in windowObservers { NotificationCenter.default.removeObserver(tok) }
        windowObservers.removeAll()

        if let win = window {
            startTimer()
            let nc = NotificationCenter.default
            windowObservers.append(nc.addObserver(forName: NSWindow.willMiniaturizeNotification, object: win, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.stopTimer() }
            })
            windowObservers.append(nc.addObserver(forName: NSWindow.didDeminiaturizeNotification, object: win, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.startTimer() }
            })
        } else {
            stopTimer()
        }
    }

    private func startTimer() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: 1.0 / 24.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.phase += 1.0 / 24.0
                self.advanceAgent(dt: 1.0 / 24.0)
                self.needsDisplay = true
            }
        }
        t.tolerance = 0.01
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    override func removeFromSuperview() {
        stopTimer()
        for tok in windowObservers {
            NotificationCenter.default.removeObserver(tok)
        }
        windowObservers.removeAll()
        super.removeFromSuperview()
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let bg = darkBackdrop
            ? CGColor(srgbRed: 0.10, green: 0.11, blue: 0.14, alpha: 1.0)
            : CGColor(srgbRed: 0.94, green: 0.95, blue: 0.97, alpha: 1.0)
        ctx.setFillColor(bg)
        ctx.fill(bounds)

        resetAgentIfNeeded()
        guard var previewAgent else { return }

        if lowResMode {
            // Subtle pixel grid backdrop in Spider Studio when Low-Res Mode is active
            ctx.saveGState()
            ctx.setStrokeColor(darkBackdrop
                ? CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.05)
                : CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.06))
            ctx.setLineWidth(1.0)
            for gx in stride(from: CGFloat(0), through: bounds.width, by: 12) {
                ctx.move(to: CGPoint(x: gx, y: 0)); ctx.addLine(to: CGPoint(x: gx, y: bounds.height))
            }
            for gy in stride(from: CGFloat(0), through: bounds.height, by: 12) {
                ctx.move(to: CGPoint(x: 0, y: gy)); ctx.addLine(to: CGPoint(x: bounds.width, y: gy))
            }
            ctx.strokePath()
            ctx.restoreGState()

            SpiderRenderer.drawLowResSpider(
                agent: previewAgent,
                species: preset.behaviorSpecies,
                custom: preset,
                scale: 2.6,
                elapsedTime: phase,
                in: ctx,
                isDarkMode: darkBackdrop,
                forceCustomRendering: true
            )
            self.previewAgent = previewAgent
            return
        }

        SpiderRenderer.renderCustomPreview(
            preset: preset,
            agent: &previewAgent,
            in: ctx,
            size: bounds.size,
            phase: phase,
            isDarkMode: darkBackdrop
        )
        self.previewAgent = previewAgent
    }

    private func resetAgentIfNeeded() {
        let hub = Vec2(x: Double(bounds.width * 0.5), y: Double(bounds.height * 0.56))
        if previewAgent == nil || agentSpecies != preset.behaviorSpecies || agentSize != bounds.size {
            var agent = SpiderAgent(position: hub, heading: .pi * 0.5, agentIndex: 0)
            agent.ik.reset(bodyPosition: hub, heading: .pi * 0.5, species: preset.behaviorSpecies, sizeScale: 2.6)
            previewAgent = agent
            agentSpecies = preset.behaviorSpecies
            agentSize = bounds.size
        }
    }

    private func advanceAgent(dt: Double) {
        resetAgentIfNeeded()
        guard var agent = previewAgent else { return }
        let hub = Vec2(x: Double(bounds.width * 0.5), y: Double(bounds.height * 0.56))
        let loop = phase.truncatingRemainder(dividingBy: 9.0)
        let reducedMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let walking = loop < 3.5 && !reducedMotion
        // One lap of an ellipse through the hub, so the walk starts and ends there.
        let omega = 2.0 * .pi / 3.5
        let angle = loop * omega
        let position = walking ? hub + Vec2(x: 18.0 * sin(angle), y: 8.0 * (cos(angle) - 1.0)) : hub
        let velocity = walking ? Vec2(x: 18.0 * omega * cos(angle), y: -8.0 * omega * sin(angle)) : .zero
        let heading = walking ? .pi * 0.5 + 0.35 * sin(angle) : .pi * 0.5
        let posture: LimbPosture = loop >= 6.0 && loop < 8.0 ? .grooming : .normal
        agent.position = position
        agent.heading = heading
        agent.abdomenAngle = heading
        agent.breathPhase = phase * 2.2
        agent.lookTarget = position + Vec2.fromAngle(heading + sin(phase * 1.1) * 0.35, length: 60)
        agent.ik.update(bodyPosition: position, heading: heading, velocity: velocity,
                        species: preset.behaviorSpecies, sizeScale: 2.6, posture: posture,
                        web: nil, dt: dt)
        previewAgent = agent
    }
}

@MainActor private final class ColorPanelCoordinator: NSObject {
    private var activeBinding: Binding<SpiderCore.RGBColor>?
    private var onChange: (() -> Void)?

    /// Stop listening to the color panel.
    func detach() {
        guard activeBinding != nil else { return }
        activeBinding = nil
        onChange = nil
        NSColorPanel.shared.setTarget(nil)
        NSColorPanel.shared.setAction(nil)
        NSColorPanel.shared.orderOut(nil)
    }

    func show(binding: Binding<SpiderCore.RGBColor>, onChange: @escaping () -> Void) {
        activeBinding = binding
        self.onChange = onChange
        let panel = NSColorPanel.shared
        panel.showsAlpha = false
        let rgb = binding.wrappedValue
        panel.color = NSColor(srgbRed: CGFloat(rgb.r), green: CGFloat(rgb.g), blue: CGFloat(rgb.b), alpha: 1)
        panel.setTarget(self)
        panel.setAction(#selector(colorChanged(_:)))
        panel.makeKeyAndOrderFront(nil)
    }

    @objc private func colorChanged(_ sender: NSColorPanel) {
        guard let ns = sender.color.usingColorSpace(.sRGB), let activeBinding else { return }
        activeBinding.wrappedValue = SpiderCore.RGBColor(
            r: Double(ns.redComponent), g: Double(ns.greenComponent), b: Double(ns.blueComponent)
        )
        onChange?()
    }
}

private struct ColorSwatchButton: View {
    let label: String
    @Binding var rgb: SpiderCore.RGBColor
    let coordinator: ColorPanelCoordinator
    let onChange: () -> Void
    @State private var hovering = false

    var body: some View {
        Button {
            coordinator.show(binding: $rgb, onChange: onChange)
        } label: {
            VStack(spacing: 3) {
                Circle()
                    .fill(Color(red: rgb.r, green: rgb.g, blue: rgb.b))
                    .frame(width: 26, height: 26)
                    .overlay(Circle().stroke(Color.primary.opacity(0.25), lineWidth: 1))
                    .overlay(Circle().stroke(Color.accentColor, lineWidth: 2).padding(-3).opacity(hovering ? 1 : 0))
                Text(label)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(rgb.hexString)
        .accessibilityLabel("\(label) color")
        .frame(maxWidth: .infinity)
    }
}

// MARK: - View

private enum AppearanceTab: String, CaseIterable, Identifiable {
    case procedural = "Drawn"
    case sprite = "Image"
    var id: String { rawValue }
}

private struct SpiderStudioView: View {
    @ObservedObject var viewModel: SpiderAppViewModel
    @State private var selectedId: UUID?
    @State private var draft: CustomSpiderPreset = .starterTemplate()
    @State private var darkPreview: Bool = true
    @State private var appearanceTab: AppearanceTab = .procedural
    @State private var statusBanner: String? = nil
    @State private var nameCommitPending = false
    @State private var colorCommitWorkItem: DispatchWorkItem? = nil
    @State private var colorPanelCoordinator = ColorPanelCoordinator()
    @FocusState private var nameFocused: Bool

    var body: some View {
        HStack(spacing: 0) {
            leftRail
            Divider()
            inspectorPane
        }
        .frame(width: 660, height: 448)
        .onDisappear {
            let hadPendingColor = (colorCommitWorkItem != nil)
            colorCommitWorkItem?.cancel()
            colorCommitWorkItem = nil
            if nameCommitPending || hadPendingColor {
                commitDraft()
            }
            colorPanelCoordinator.detach()
        }
        .onAppear {
            if let first = viewModel.settings.customSpiders.first {
                selectPreset(first)
            } else {
                // Keep a draft until the user edits or spawns, so opening Studio changes nothing.
                selectedId = nil
                draft = .starterTemplate()
                appearanceTab = .procedural
            }
        }
    }

    // MARK: - Left Rail (Live Preview + Saved Spiders)

    private var leftRail: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack {
                LiveSpiderPreviewCanvas(preset: draft, darkBackdrop: darkPreview, lowResMode: viewModel.settings.lowResMode)
                    .frame(height: 196)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Color.primary.opacity(0.10), lineWidth: 1)
                    )

                VStack {
                    HStack {
                        Spacer()
                        Button {
                            darkPreview.toggle()
                        } label: {
                            Text(darkPreview ? "Dark" : "Light")
                                .font(.system(size: 10, weight: .medium))
                                .padding(.horizontal, 8)
                                .frame(height: 20)
                                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .help("Toggle Light / Dark preview backdrop")
                    }
                    Spacer()
                    HStack {
                        Text("\(draft.name.isEmpty ? "Untitled" : draft.name) • \(draft.behaviorSpecies.displayName)")
                            .font(.system(size: 10))
                            .foregroundStyle(darkPreview ? Color.white.opacity(0.65) : Color.black.opacity(0.60))
                            .lineLimit(1)
                        Spacer()
                    }
                }
                .padding(8)
            }
            .frame(height: 196)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Saved Spiders")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Menu("Import") {
                        Button("Import JSON File…") { importFromFile() }
                        Button("Paste JSON") { importFromClipboard() }
                    }
                    .menuStyle(.button)
                    .buttonStyle(.plain)
                    .menuIndicator(.hidden)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .fixedSize()

                    Menu("Export") {
                        Button("Copy JSON") { copyJSONToClipboard() }
                        Button("Export to File…") { exportToFile() }
                    }
                    .menuStyle(.button)
                    .buttonStyle(.plain)
                    .menuIndicator(.hidden)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .fixedSize()
                }

                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(viewModel.settings.customSpiders) { preset in
                            let isSelected = preset.id == selectedId
                            Button {
                                selectPreset(preset)
                            } label: {
                                HStack(spacing: 8) {
                                    SpiderMiniIcon(species: preset.behaviorSpecies, custom: preset, lowRes: viewModel.settings.lowResMode)
                                        .equatable()
                                        .frame(width: 20, height: 20)
                                    Text(preset.name)
                                        .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                                        .lineLimit(1)
                                    Spacer()
                                }
                                .padding(.horizontal, 8)
                                .frame(height: 30)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(Color.primary.opacity(isSelected ? 0.12 : 0.04))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .stroke(isSelected ? Color.accentColor.opacity(0.75) : Color.clear, lineWidth: 1)
                                )
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }

                        Button {
                            createNewSpider()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "plus")
                                    .font(.system(size: 10, weight: .semibold))
                                Text("New Spider")
                                    .font(.system(size: 11.5, weight: .medium))
                            }
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 28)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Color.primary.opacity(0.03))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.16), style: StrokeStyle(lineWidth: 0.9, dash: [3, 3]))
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(14)
        .frame(width: 244)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.45))
    }

    // MARK: - Right Inspector (Strictly Aligned 72pt Labels)

    private var inspectorPane: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("Name")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(width: 68, alignment: .leading)
                TextField("Spider name", text: Binding(
                    get: { draft.name },
                    set: { val in
                        guard draft.name != val else { return }
                        draft.name = val
                        nameCommitPending = true
                    }
                ))
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
                .focused($nameFocused)
                .accessibilityLabel("Name")
                .onSubmit {
                    if nameCommitPending {
                        commitDraft()
                        nameCommitPending = false
                    }
                }
                .onChange(of: nameFocused) { _, focused in
                    if !focused && nameCommitPending {
                        commitDraft()
                        nameCommitPending = false
                    }
                }
            }

            HStack(spacing: 8) {
                Text("Behavior")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(width: 68, alignment: .leading)
                Picker("", selection: Binding(
                    get: { draft.behaviorSpecies },
                    set: { sp in
                        draft.behaviorSpecies = sp
                        commitDraft()
                    }
                )) {
                    ForEach(SpiderSpecies.allCases) { sp in
                        Text(sp.displayName).tag(sp)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .frame(maxWidth: .infinity)
                .accessibilityLabel("Behavior")
            }

            Picker("Body", selection: $appearanceTab) {
                ForEach(AppearanceTab.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)

            ScrollView(.vertical, showsIndicators: false) {
                if appearanceTab == .procedural {
                    proceduralControls
                } else {
                    spriteControls
                }
            }
            .frame(maxHeight: .infinity)

            Divider()

            HStack(spacing: 8) {
                if let sel = selectedId, viewModel.settings.customSpiders.contains(where: { $0.id == sel }) {
                    Button {
                        askToDelete()
                    } label: {
                        Text("Delete")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.red)
                            .padding(.horizontal, 12)
                            .frame(height: 26)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Color.red.opacity(0.14))
                            )
                    }
                    .buttonStyle(.plain)
                    .help("Delete spider")
                }

                if let statusBanner {
                    Text(statusBanner)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else if !viewModel.isPro {
                    Text("Designing her is free. Putting her on your desktop is Pro.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer()

                Button {
                    commitDraft()
                    guard viewModel.isPro else {
                        viewModel.onRequestUpgrade?(.customSpiderDeploy)
                        return
                    }
                    let currentRoster = viewModel.activeRoster
                    if currentRoster.count >= 3 {
                        flashStatus("Three spiders is the most. Remove one first.")
                    } else {
                        viewModel.setSlot(.custom(draft.id), at: currentRoster.count)
                        flashStatus("Added \(draft.name)")
                    }
                } label: {
                    HStack(spacing: 5) {
                        if !viewModel.isPro {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        Text(!viewModel.isPro ? "Add to Desktop · Pro" : (isOnWeb ? "On " : "Add to ") + (viewModel.hasSecondColony ? "Web \(viewModel.selectedColonyIndex + 1)" : "Desktop"))
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .frame(height: 26)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.accentColor.opacity(isOnWeb ? 0.35 : 1))
                    )
                }
                .buttonStyle(.plain)
                .disabled(isOnWeb)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// The draft is already among the spiders of the web being edited.
    private var isOnWeb: Bool {
        viewModel.isPro && viewModel.activeRoster.contains(.custom(draft.id))
    }

    private var proceduralControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            if draft.spritePNGData != nil {
                HStack(spacing: 8) {
                    Image(systemName: "photo")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Text("An image is covering the drawn body.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Clear Image") {
                        draft.spritePNGData = nil
                        commitDraft()
                        flashStatus("Back to the drawn body")
                    }
                    .controlSize(.mini)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.06)))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Colors")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    colorSwatch("Body", rgb: Binding(get: { draft.bodyColor }, set: { draft.bodyColor = $0 }))
                        .frame(maxWidth: .infinity)
                    colorSwatch("Abdomen", rgb: Binding(get: { draft.abdomenColor }, set: { draft.abdomenColor = $0 }))
                        .frame(maxWidth: .infinity)
                    colorSwatch("Legs", rgb: Binding(get: { draft.legColor }, set: { draft.legColor = $0 }))
                        .frame(maxWidth: .infinity)
                    colorSwatch("Accent", rgb: Binding(get: { draft.accentColor }, set: { draft.accentColor = $0 }))
                        .frame(maxWidth: .infinity)
                    colorSwatch("Eyes", rgb: Binding(get: { draft.eyeColor }, set: { draft.eyeColor = $0 }))
                        .frame(maxWidth: .infinity)
                }
            }

            HStack(alignment: .top, spacing: 8) {
                Text("Marking")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(width: 68, alignment: .leading)
                    .padding(.top, 3)

                let cols = Array(repeating: GridItem(.flexible(), spacing: 5), count: 6)
                LazyVGrid(columns: cols, spacing: 5) {
                    ForEach(CustomMarking.allCases) { m in
                        let example = { var copy = draft; copy.marking = m; copy.spritePNGData = nil; return copy }()
                        let selected = draft.marking == m
                        Button {
                            draft.marking = m
                            commitDraft()
                        } label: {
                            SpiderMiniIcon(species: draft.behaviorSpecies, custom: example, closeUp: true)
                                .equatable()
                                .frame(width: 38, height: 38)
                                .frame(maxWidth: .infinity)
                                .frame(height: 46)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(Color.primary.opacity(selected ? 0.14 : 0.06))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .stroke(selected ? Color.accentColor : Color.clear, lineWidth: 2)
                                )
                        }
                        .buttonStyle(.plain)
                        .help(m.displayName)
                        .accessibilityLabel(m.displayName)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }

            HStack(spacing: 8) {
                Text("Legs")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(width: 68, alignment: .leading)

                HStack(spacing: 5) {
                    ForEach(CustomLegSilhouette.allCases) { s in
                        let selected = draft.legSilhouette == s
                        Button {
                            draft.legSilhouette = s
                            commitDraft()
                        } label: {
                            Text(s.displayName)
                                .font(.system(size: 11, weight: selected ? .semibold : .regular))
                                .foregroundStyle(selected ? .white : .primary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 22)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(selected ? Color.accentColor : Color.primary.opacity(0.07))
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(s.displayName) legs")
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }

            HStack(spacing: 8) {
                Text("Start from")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .frame(width: 68, alignment: .leading)

                HStack(spacing: 4) {
                    ForEach(SpiderSpecies.allCases) { species in
                        Button {
                            applyStartFrom(species)
                        } label: {
                            SpiderMiniIcon(species: species, custom: Self.startingPoints[species], lowRes: viewModel.settings.lowResMode)
                                .equatable()
                                .frame(width: 18, height: 18)
                                .frame(maxWidth: .infinity)
                                .frame(height: 26)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(Color.primary.opacity(0.06))
                                )
                        }
                        .buttonStyle(.plain)
                        .help("Start from \(species.displayName)")
                        .accessibilityLabel("Start from \(species.displayName)")
                    }
                }
            }
        }
    }

    private var spriteControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Button("Choose Image…") {
                    pickSpriteImage()
                }
                .controlSize(.small)

                if draft.spritePNGData != nil {
                    Button("Clear Image") {
                        draft.spritePNGData = nil
                        commitDraft()
                        flashStatus("Cleared image")
                    }
                    .controlSize(.small)
                }

                Spacer()

                Text(draft.spritePNGData == nil ? "No image loaded" : "Image loaded")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Toggle("Draw moving legs under the image", isOn: Binding(
                get: { draft.spriteDrawsProceduralLegs },
                set: { v in draft.spriteDrawsProceduralLegs = v; commitDraft() }
            ))
            .toggleStyle(.switch)
            .controlSize(.small)
            .font(.system(size: 12))

            Text("Transparent PNGs work best. Use a view from above, facing up.")
                .font(.system(size: 10.5))
                .foregroundStyle(.tertiary)
        }
    }

    private func colorSwatch(_ label: String, rgb: Binding<SpiderCore.RGBColor>) -> some View {
        ColorSwatchButton(label: label, rgb: rgb, coordinator: colorPanelCoordinator, onChange: scheduleColorCommit)
    }

    /// The look each "Start from" button really gives: the colours on the plain Studio body.
    private static let startingPoints: [SpiderSpecies: CustomSpiderPreset] = Dictionary(uniqueKeysWithValues: SpiderSpecies.allCases.map { species in
        var look = CustomSpiderPreset.starterTemplate()
        look.takeColors(from: CustomSpiderPreset.curatedAlternates(for: species)[0])
        look.behaviorSpecies = species
        return (species, look)
    })

    private func applyStartFrom(_ species: SpiderSpecies) {
        if let source = CustomSpiderPreset.curatedAlternates(for: species).first {
            draft.takeColors(from: source)
        }
        draft.behaviorSpecies = species
        commitDraft()
    }

    // MARK: - Actions

    private func selectPreset(_ preset: CustomSpiderPreset) {
        let hadPendingColor = (colorCommitWorkItem != nil)
        colorCommitWorkItem?.cancel()
        colorCommitWorkItem = nil
        colorPanelCoordinator.detach()
        if nameCommitPending || hadPendingColor {
            commitDraft()
        }
        selectedId = preset.id
        draft = preset
        appearanceTab = preset.spritePNGData != nil ? .sprite : .procedural
    }

    private func createNewSpider() {
        guard viewModel.settings.customSpiders.count < 50 else {
            flashStatus("Max 50 custom spiders reached")
            return
        }
        let hadPendingColor = (colorCommitWorkItem != nil)
        colorCommitWorkItem?.cancel()
        colorCommitWorkItem = nil
        colorPanelCoordinator.detach()
        if nameCommitPending || hadPendingColor {
            commitDraft()
        }
        var next = CustomSpiderPreset.starterTemplate()
        if !viewModel.settings.customSpiders.isEmpty {
            next.name = CustomSpiderPreset.unusedName(among: viewModel.settings.customSpiders)
        }
        viewModel.saveCustomSpider(next)
        selectPreset(next)
    }

    private func commitDraft() {
        nameCommitPending = false
        colorCommitWorkItem?.cancel()
        colorCommitWorkItem = nil
        let trimmed = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            draft.name = "Untitled Spider"
        } else if trimmed.count > 64 {
            draft.name = String(trimmed.prefix(64))
        }
        selectedId = draft.id
        viewModel.saveCustomSpider(draft)
    }

    private func scheduleColorCommit() {
        colorCommitWorkItem?.cancel()
        let item = DispatchWorkItem {
            colorCommitWorkItem = nil
            commitDraft()
        }
        colorCommitWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1, execute: item)
    }

    /// An AppKit alert, because a SwiftUI one stops the app from quitting while it is open.
    private func askToDelete() {
        guard let window = NSApp.keyWindow, let id = selectedId else { return }
        let onDesktop = (viewModel.settings.activeRoster + (viewModel.settings.secondaryColony?.activeRoster ?? [])).contains(.custom(id))
        let alert = NSAlert()
        alert.messageText = "Delete \u{201C}\(draft.name)\u{201D}?"
        alert.informativeText = (onDesktop ? "It also leaves your desktop. " : "") + "This can\u{2019}t be undone."
        alert.addButton(withTitle: "Delete").hasDestructiveAction = true
        alert.buttons[0].keyEquivalent = ""
        alert.addButton(withTitle: "Cancel")
        alert.window.preventsApplicationTerminationWhenModal = false
        alert.beginSheetModal(for: window) { answer in
            if answer == .alertFirstButtonReturn { deleteSelected() }
        }
    }

    private func deleteSelected() {
        colorCommitWorkItem?.cancel()
        colorCommitWorkItem = nil
        nameCommitPending = false
        colorPanelCoordinator.detach()
        guard let id = selectedId else { return }
        viewModel.deleteCustomSpider(id: id)
        if let first = viewModel.settings.customSpiders.first {
            selectPreset(first)
        } else {
            selectedId = nil
            draft = .starterTemplate()
            appearanceTab = .procedural
        }
    }

    private func pickSpriteImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg, .webP, .tiff]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if let url = panel.ask() {
            // Fail closed on file size and safely downsample via CGImageSource to prevent decompression bombs.
            guard let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize,
                  bytes > 0, bytes <= 20_000_000,
                  let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let png = safeDownscaledPNGData(from: source, maxDimension: 160) else {
                flashStatus("Image is too large or unreadable")
                return
            }
            draft.spritePNGData = png
            commitDraft()
            flashStatus("Loaded image")
        }
    }

    private func safeDownscaledPNGData(from source: CGImageSource, maxDimension: CGFloat) -> Data? {
        guard let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let pw = props[kCGImagePropertyPixelWidth] as? Int,
              let ph = props[kCGImagePropertyPixelHeight] as? Int,
              pw > 0, ph > 0, pw <= 8192, ph <= 8192, pw * ph <= 64_000_000 else {
            return nil
        }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: Int(maxDimension),
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, opts as CFDictionary) else { return nil }
        let rep = NSBitmapImageRep(cgImage: thumb)
        return rep.representation(using: .png, properties: [:])
    }

    private func sanitizedImportedPreset(_ preset: CustomSpiderPreset) -> CustomSpiderPreset {
        var clean = preset
        if let data = clean.spritePNGData {
            if data.count <= 2 * 1024 * 1024,
               let source = CGImageSourceCreateWithData(data as CFData, nil) {
                clean.spritePNGData = safeDownscaledPNGData(from: source, maxDimension: 160)
            } else {
                clean.spritePNGData = nil
            }
        }
        return clean
    }

    private func copyJSONToClipboard() {
        if let json = try? draft.exportJSON() {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(json, forType: .string)
            flashStatus("Copied JSON!")
        }
    }

    private func exportToFile() {
        guard let json = try? draft.exportJSON() else {
            flashStatus("Export failed")
            return
        }
        let safeBase = draft.name
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: " ", with: "_")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "\(safeBase.isEmpty ? "spider" : safeBase).json"
        if let url = panel.ask() {
            do {
                try json.write(to: url, atomically: true, encoding: .utf8)
                flashStatus("Exported JSON")
            } catch {
                flashStatus("Save failed")
            }
        }
    }

    private func importFromClipboard() {
        guard viewModel.settings.customSpiders.count < 50 else {
            flashStatus("Max 50 custom spiders reached")
            return
        }
        guard let str = NSPasteboard.general.string(forType: .string),
              str.utf8.count <= 2 * 1024 * 1024,
              let imported = try? CustomSpiderPreset.importJSON(str) else {
            flashStatus("Invalid JSON in clipboard")
            return
        }
        let clean = sanitizedImportedPreset(imported)
        viewModel.saveCustomSpider(clean)
        selectPreset(clean)
        flashStatus("Imported \(clean.name)")
    }

    private func importFromFile() {
        guard viewModel.settings.customSpiders.count < 50 else {
            flashStatus("Max 50 custom spiders reached")
            return
        }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        if let url = panel.ask() {
            guard let fileSize = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize,
                  fileSize > 0, fileSize <= 2 * 1024 * 1024 else {
                flashStatus("JSON file is empty or over 2 MB")
                return
            }
            if let str = try? String(contentsOf: url, encoding: .utf8),
               let imported = try? CustomSpiderPreset.importJSON(str) {
                let clean = sanitizedImportedPreset(imported)
                viewModel.saveCustomSpider(clean)
                selectPreset(clean)
                flashStatus("Imported \(clean.name)")
            } else {
                flashStatus("Invalid JSON file")
            }
        }
    }

    private func flashStatus(_ text: String) {
        statusBanner = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            if statusBanner == text {
                statusBanner = nil
            }
        }
    }
}

private extension NSSavePanel {
    /// Runs the panel and gives the keyboard back to the window it came from, which AppKit does not always do here.
    func ask() -> URL? {
        let window = NSApp.keyWindow ?? NSApp.mainWindow
        defer { window?.makeKeyAndOrderFront(nil) }
        return runModal() == .OK ? url : nil
    }
}
