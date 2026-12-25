import SwiftUI
import SpiderCore

@MainActor
final class SpiderAppViewModel: ObservableObject {
    /// What is running now, trimmed to Free/Pro and the connected displays.
    @Published private(set) var settings: SpiderSettings
    /// What the user asked for. This is the copy that gets saved.
    private(set) var saved: SpiderSettings
    @Published var stats: SpiderStats
    /// 0 = primary colony, 1 = secondary colony (when present).
    @Published var selectedColonyIndex: Int = 0
    /// Number of connected displays, updated by AppDelegate.
    @Published var monitorCount: Int = 1
    /// Shortcuts another app already owns.
    @Published var unavailableHotkeys: [String] = []
    /// Whether SpiderMac Pro ($2.99 one-time IAP) is unlocked.
    @Published var isPro: Bool = false

    var onSettingsChanged: ((SpiderSettings) -> Void)?
    /// (optional bug kind, target colony index 0 or 1)
    var onSpawnBug: ((BugKind?, Int) -> Void)?
    /// (web fill fraction 0...1, target colony index 0 or 1)
    var onSetWebFill: ((Double, Int) -> Void)?
    var onBringHome: ((Int) -> Void)?

    /// Counts openings of the controls, so they start on the main page each time.
    @Published var timesOpened = 0
    var onOpenStudio: (() -> Void)?
    var onShowSomeone: (() -> Void)?
    var onRequestUpgrade: ((ProFeature?) -> Void)?
    /// The locked spider that was clicked last, so the Pro window can open on her.
    var wantedSpider: SpiderSlot?
    var onQuit: (() -> Void)?

    /// The palette last picked per species, used by the + button. Not published, to avoid a second redraw.
    var preferredSlotBySpecies: [SpiderSpecies: SpiderSlot] = [:]

    /// Identities of the connected displays, main display first.
    private var displayIDs: [String]

    init(settings: SpiderSettings, stats: SpiderStats, monitorCount: Int = 1, displayIDs: [String] = [], isPro: Bool = false) {
        self.isPro = isPro
        self.displayIDs = displayIDs
        let settings = settings.onDisplays(displayIDs), monitorCount = max(monitorCount, displayIDs.count)
        let sanitized = settings.effective(isPro: isPro, monitorCount: monitorCount)
        self.saved = settings
        self.settings = sanitized
        self.stats = stats
        self.monitorCount = max(1, monitorCount)
        for slot in sanitized.activeRoster {
            let sp = slot.resolvedSpecies(in: sanitized.customSpiders)
            preferredSlotBySpecies[sp] = slot
        }
    }

    // MARK: - Multi-Colony Computed Properties

    var hasSecondColony: Bool {
        settings.secondaryColony != nil
    }

    var isEditingSecondary: Bool {
        selectedColonyIndex == 1 && settings.secondaryColony != nil
    }

    var canAddSecondColony: Bool {
        !hasSecondColony && ColonyRules.canAddSecondColony(
            primarySpan: settings.territorySpan,
            monitorCount: monitorCount
        )
    }

    var activeRoster: [SpiderSlot] {
        if isEditingSecondary, let sec = settings.secondaryColony {
            return sec.activeRoster
        }
        return settings.activeRoster
    }

    var activeHomeCorner: HomeCorner {
        if isEditingSecondary, let sec = settings.secondaryColony {
            return sec.homeCorner
        }
        return settings.homeCorner
    }

    var activeTerritorySpan: TerritorySpan {
        if isEditingSecondary, let sec = settings.secondaryColony {
            return sec.territorySpan
        }
        return settings.territorySpan
    }

    var activeSilkTint: SilkTint {
        if isEditingSecondary, let sec = settings.secondaryColony {
            return sec.silkTint
        }
        return settings.silkTint
    }

    var activeDisplayIndex: Int {
        if isEditingSecondary, let sec = settings.secondaryColony {
            return sec.displayIndex
        }
        return settings.displayIndex
    }

    var allowedSpansForActiveColony: [TerritorySpan] {
        if isEditingSecondary, let sec = settings.secondaryColony {
            return ColonyRules.allowedSpansForSecondary(
                primarySpan: settings.territorySpan,
                primaryDisplayIndex: settings.displayIndex,
                secondaryDisplayIndex: sec.displayIndex,
                monitorCount: monitorCount
            )
        }
        return ColonyRules.allowedSpansForPrimary(monitorCount: monitorCount)
    }

    /// Corner currently occupied by the OTHER colony on the same display, if any.
    var occupiedCornerByOtherColony: HomeCorner? {
        guard let sec = settings.secondaryColony, sec.displayIndex == settings.displayIndex else { return nil }
        return isEditingSecondary ? settings.homeCorner : sec.homeCorner
    }

    // MARK: - Mutations

    func update(animated: Bool = false, _ transform: (inout SpiderSettings) -> Void) {
        var next = settings
        transform(&next)
        commit(next)
    }

    private func commit(_ edited: SpiderSettings) {
        saved = saved.applyingEdits(from: settings, to: edited).onDisplays(displayIDs)
        run(saved.effective(isPro: isPro, monitorCount: monitorCount))
    }

    private func run(_ next: SpiderSettings) {
        if next.secondaryColony == nil && selectedColonyIndex != 0 {
            selectedColonyIndex = 0
        }
        settings = next
        onSettingsChanged?(next)
    }

    /// Rebuilds the running copy after Pro or the display count changes.
    private func reapplySaved() {
        let next = saved.effective(isPro: isPro, monitorCount: monitorCount)
        guard next != settings else { return }
        for slot in next.activeRoster {
            preferredSlotBySpecies[slot.resolvedSpecies(in: next.customSpiders)] = slot
        }
        run(next)
    }

    func setProUnlocked(_ unlocked: Bool) {
        guard isPro != unlocked else { return }
        isPro = unlocked
        if !unlocked {
            for (sp, slot) in preferredSlotBySpecies where ProEntitlements.isProSlot(slot, customSpiders: settings.customSpiders) {
                preferredSlotBySpecies.removeValue(forKey: sp)
            }
        }
        reapplySaved()
    }

    func syncSanitizedSettings(_ sanitized: SpiderSettings, monitorCount: Int) {
        let clamped = max(1, monitorCount)
        if self.monitorCount != clamped {
            self.monitorCount = clamped
        }
        if sanitized.secondaryColony == nil && selectedColonyIndex != 0 {
            selectedColonyIndex = 0
        }
        if settings != sanitized {
            settings = sanitized
        }
    }

    func updateDisplays(_ connected: [String]) {
        displayIDs = connected
        monitorCount = max(1, connected.count)
        saved = saved.onDisplays(connected)
        reapplySaved()
    }

    func addSecondColony() {
        guard isPro else {
            onRequestUpgrade?(.secondColony)
            return
        }
        guard canAddSecondColony,
              let sec = ColonyRules.defaultSecondaryColony(for: settings, monitorCount: monitorCount) else {
            return
        }
        var next = settings
        next.secondaryColony = sec
        commit(next)
        selectedColonyIndex = hasSecondColony ? 1 : 0
    }

    func removeSecondColony() {
        guard settings.secondaryColony != nil else { return }
        selectedColonyIndex = 0
        update { $0.secondaryColony = nil }
    }

    func setActiveCorner(_ corner: HomeCorner) {
        // Picking the corner it already has brings a dropped web back.
        if corner == activeHomeCorner { onBringHome?(selectedColonyIndex) }
        update { s in
            if self.isEditingSecondary, s.secondaryColony != nil {
                if s.secondaryColony?.displayIndex == s.displayIndex && corner == s.homeCorner {
                    // Swap corners cleanly so both colonies remain valid.
                    s.homeCorner = s.secondaryColony!.homeCorner
                }
                s.secondaryColony?.homeCorner = corner
            } else {
                if s.secondaryColony?.displayIndex == s.displayIndex && s.secondaryColony?.homeCorner == corner {
                    s.secondaryColony?.homeCorner = s.homeCorner
                }
                s.homeCorner = corner
            }
        }
    }

    func setActiveTerritorySpan(_ span: TerritorySpan) {
        update { s in
            if self.isEditingSecondary, s.secondaryColony != nil {
                s.secondaryColony?.territorySpan = span
            } else {
                s.territorySpan = span
            }
        }
    }

    func setActiveSilkTint(_ tint: SilkTint) {
        update(animated: false) { s in
            if self.isEditingSecondary, s.secondaryColony != nil {
                s.secondaryColony?.silkTint = tint
            } else {
                s.silkTint = tint
            }
        }
    }

    func setActiveDisplayIndex(_ index: Int) {
        let display = max(0, min(monitorCount - 1, index))
        // As with corners, picking the display it already has brings a dropped web back.
        if display == activeDisplayIndex { onBringHome?(selectedColonyIndex) }
        let id = displayIDs.indices.contains(display) ? displayIDs[display] : nil
        update { s in
            if self.isEditingSecondary {
                s.secondaryColony?.displayIndex = display
                s.secondaryColony?.displayID = id
            } else {
                s.displayIndex = display
                s.displayID = id
            }
        }
    }

    private func syncRosterFields(_ s: inout SpiderSettings) {
        let trimmed = Array(s.activeRoster.prefix(3))
        s.activeRoster = trimmed
        let resolved = trimmed.map { $0.resolvedSpecies(in: s.customSpiders) }
        s.activeSpecies = resolved
        if let first = resolved.first {
            s.species = first
        }
        s.spiderCount = trimmed.count
    }

    func activeSlotInFamily(_ species: SpiderSpecies) -> SpiderSlot? {
        activeRoster.last(where: { $0.resolvedSpecies(in: settings.customSpiders) == species })
    }

    func setSlot(_ slot: SpiderSlot, at index: Int) {
        let sp = slot.resolvedSpecies(in: settings.customSpiders)
        preferredSlotBySpecies[sp] = slot
        update { s in
            if self.isEditingSecondary, var sec = s.secondaryColony {
                if sec.activeRoster.indices.contains(index) {
                    sec.activeRoster[index] = slot
                } else if sec.activeRoster.count < 3 {
                    sec.activeRoster.append(slot)
                } else {
                    sec.activeRoster[sec.activeRoster.count - 1] = slot
                }
                s.secondaryColony = sec
            } else {
                if s.activeRoster.indices.contains(index) {
                    s.activeRoster[index] = slot
                } else if s.activeRoster.count < 3 {
                    s.activeRoster.append(slot)
                } else {
                    s.activeRoster[s.activeRoster.count - 1] = slot
                }
                self.syncRosterFields(&s)
            }
        }
    }

    func removeSlot(at index: Int) {
        guard activeRoster.indices.contains(index) else { return }
        update { s in
            if self.isEditingSecondary, var sec = s.secondaryColony {
                sec.activeRoster.remove(at: index)
                s.secondaryColony = sec
            } else {
                s.activeRoster.remove(at: index)
                self.syncRosterFields(&s)
            }
        }
    }

    func saveCustomSpider(_ preset: CustomSpiderPreset) {
        for (sp, slot) in preferredSlotBySpecies where slot == .custom(preset.id) && sp != preset.behaviorSpecies {
            preferredSlotBySpecies.removeValue(forKey: sp)
        }
        update { s in
            if let idx = s.customSpiders.firstIndex(where: { $0.id == preset.id }) {
                s.customSpiders[idx] = preset
            } else if s.customSpiders.count < 50 {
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
            let primaryHadDeleted = s.activeRoster.contains(.custom(id))
            s.activeRoster.removeAll { $0 == .custom(id) }
            if primaryHadDeleted && s.activeRoster.isEmpty {
                s.activeRoster = [.builtIn(.orbWeaver)]
            }
            if var sec = s.secondaryColony {
                let secondHadDeleted = sec.activeRoster.contains(.custom(id))
                sec.activeRoster.removeAll { $0 == .custom(id) }
                if secondHadDeleted && sec.activeRoster.isEmpty {
                    sec.activeRoster = [.builtIn(.orbWeaver)]
                }
                s.secondaryColony = sec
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
    }

    func paletteOptions(for species: SpiderSpecies) -> [PaletteDotOption] {
        let classicColors: (Color, Color) = {
            switch species {
            case .orbWeaver:
                return (Color(red: 0.90, green: 0.10, blue: 0.16), Color(red: 0.06, green: 0.06, blue: 0.08))
            case .jumpingSpider:
                return (Color(red: 0.94, green: 0.90, blue: 0.82), Color(red: 0.12, green: 0.12, blue: 0.14))
            case .tarantula:
                return (Color(red: 0.93, green: 0.42, blue: 0.12), Color(red: 0.17, green: 0.13, blue: 0.11))
            case .radioactiveOrigin:
                return (Color(red: 0.22, green: 0.92, blue: 1.0), Color(red: 0.06, green: 0.14, blue: 0.24))
            case .suitSpider:
                return (Color(red: 0.88, green: 0.22, blue: 0.18), Color(red: 0.98, green: 0.92, blue: 0.80))
            case .mossback:
                return (Color(red: 0.96, green: 0.20, blue: 0.24), Color(red: 0.20, green: 0.22, blue: 0.26))
            }
        }()

        var options: [PaletteDotOption] = [
            PaletteDotOption(
                id: "classic-\(species.rawValue)",
                slot: .builtIn(species),
                name: species.classicVariantName,
                primaryColor: classicColors.0,
                secondaryColor: classicColors.1
            )
        ]

        if options.count < 3 {
            let curated = CustomSpiderPreset.curatedAlternates(for: species)
            for preset in curated.prefix(3 - options.count) {
                options.append(PaletteDotOption(
                    id: preset.id.uuidString,
                    slot: .custom(preset.id),
                    name: preset.name,
                    primaryColor: Color(red: preset.accentColor.r, green: preset.accentColor.g, blue: preset.accentColor.b),
                    secondaryColor: Color(red: preset.bodyColor.r, green: preset.bodyColor.g, blue: preset.bodyColor.b)
                ))
            }
        }

        return options
    }
}
