import SwiftUI
import SpiderCore

@MainActor
final class SpiderAppViewModel: ObservableObject {
    @Published var settings: SpiderSettings
    @Published var stats: SpiderStats
    /// Shortcuts another app already owns.
    @Published var unavailableHotkeys: [String] = []

    var onSettingsChanged: ((SpiderSettings) -> Void)?
    var onSpawnBug: ((BugKind?) -> Void)?
    var onSetWebFill: ((Double) -> Void)?
    var onOpenStudio: (() -> Void)?
    var onQuit: (() -> Void)?

    /// The palette last picked per species, used by the + button. Not published, to avoid a second redraw.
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

    func setSlot(_ slot: SpiderSlot, at index: Int) {
        let sp = slot.resolvedSpecies(in: settings.customSpiders)
        preferredSlotBySpecies[sp] = slot
        update { s in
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

    func removeSlot(at index: Int) {
        guard settings.activeRoster.count > 1, settings.activeRoster.indices.contains(index) else { return }
        update { s in
            s.activeRoster.remove(at: index)
            self.syncRosterFields(&s)
        }
    }

    func saveCustomSpider(_ preset: CustomSpiderPreset) {
        // The spider may have moved to another species.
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

    /// Three quick picks per species: classic, then saved spiders, then the
    /// built-in alternates.
    func paletteOptions(for species: SpiderSpecies) -> [PaletteDotOption] {
        let classicColors: (Color, Color) = {
            switch species {
            case .orbWeaver:
                return (Color(red: 0.78, green: 0.60, blue: 0.34), Color(red: 0.14, green: 0.10, blue: 0.07))
            case .jumpingSpider:
                return (Color(red: 0.94, green: 0.90, blue: 0.82), Color(red: 0.16, green: 0.16, blue: 0.17))
            case .inkMinimal:
                return (Color(white: 0.90), Color(white: 0.14))
            case .radioactiveOrigin:
                return (Color(red: 0.94, green: 0.14, blue: 0.20), Color(red: 0.10, green: 0.28, blue: 0.72))
            case .suitSpider:
                return (Color(red: 0.88, green: 0.12, blue: 0.18), Color(red: 0.10, green: 0.30, blue: 0.78))
            case .mossback:
                return (
                    Color(red: 0.48, green: 0.36, blue: 0.28),
                    Color(red: 0.24, green: 0.23, blue: 0.24)
                )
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
        // Make sure the one in use is among them.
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
