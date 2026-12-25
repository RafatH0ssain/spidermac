import Foundation

/// Configuration for an optional second independent spider colony.
public struct SecondaryColonyConfig: Equatable, Codable, Sendable {
    /// Last active species (preserved when entering 0-spider web-only mode so web doesn't rebuild).
    public var species: SpiderSpecies
    /// Zero to three spiders (0 = web-only mode).
    public var activeRoster: [SpiderSlot]
    public var homeCorner: HomeCorner
    public var territorySpan: TerritorySpan
    /// Target monitor index (0 = primary display, 1+ = external displays).
    public var displayIndex: Int
    /// The display that was chosen, see `SpiderSettings.displayID`.
    public var displayID: String?
    public var silkTint: SilkTint

    public init(
        species: SpiderSpecies? = nil,
        activeRoster: [SpiderSlot] = [.builtIn(.jumpingSpider)],
        homeCorner: HomeCorner = .topLeft,
        territorySpan: TerritorySpan = .corner,
        displayIndex: Int = 0,
        displayID: String? = nil,
        silkTint: SilkTint = .natural
    ) {
        let trimmed = Array(activeRoster.prefix(3))
        self.activeRoster = trimmed
        if let species {
            self.species = species
        } else if case .builtIn(let sp) = trimmed.first {
            self.species = sp
        } else {
            self.species = .jumpingSpider
        }
        self.homeCorner = homeCorner
        self.territorySpan = territorySpan == .allMonitors ? .corner : territorySpan
        self.displayIndex = max(0, displayIndex)
        self.displayID = displayID
        self.silkTint = silkTint
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let decodedSlots = (try? c.decodeIfPresent([FailableDecodable<SpiderSlot>].self, forKey: .activeRoster))?
            .compactMap(\.value) ?? [.builtIn(.jumpingSpider)]
        let trimmed = Array(decodedSlots.prefix(3))
        self.activeRoster = trimmed
        let decodedSpecies = (try? c.decodeIfPresent(SpiderSpecies.self, forKey: .species))
        if let decodedSpecies {
            self.species = decodedSpecies
        } else if case .builtIn(let sp) = trimmed.first {
            self.species = sp
        } else {
            self.species = .jumpingSpider
        }
        self.homeCorner = (try? c.decodeIfPresent(HomeCorner.self, forKey: .homeCorner)) ?? .topLeft
        let rawSpan = (try? c.decodeIfPresent(TerritorySpan.self, forKey: .territorySpan)) ?? .corner
        self.territorySpan = rawSpan == .allMonitors ? .corner : rawSpan
        self.displayIndex = max(0, (try? c.decodeIfPresent(Int.self, forKey: .displayIndex)) ?? 0)
        self.displayID = (try? c.decodeIfPresent(String.self, forKey: .displayID)) ?? nil
        self.silkTint = (try? c.decodeIfPresent(SilkTint.self, forKey: .silkTint)) ?? .natural
    }
}

/// Pure, deterministic rules governing when and where a second colony can exist.
public enum ColonyRules {
    public static let maxColonies = 2

    /// Returns true if a second colony is permitted given the primary colony's span and connected monitor count.
    /// - If primary takes `.allMonitors`: never allowed.
    /// - If only 1 monitor is connected and primary takes `.fullTop`: never allowed.
    public static func canAddSecondColony(primarySpan: TerritorySpan, monitorCount: Int) -> Bool {
        let screens = max(1, monitorCount)
        if primarySpan == .allMonitors {
            return false
        }
        if screens <= 1 && primarySpan == .fullTop {
            return false
        }
        return true
    }

    /// Valid territory spans for Colony 2 given Colony 1's span and Colony 2's assigned display.
    public static func allowedSpansForSecondary(
        primarySpan: TerritorySpan,
        primaryDisplayIndex: Int = 0,
        secondaryDisplayIndex: Int,
        monitorCount: Int
    ) -> [TerritorySpan] {
        guard canAddSecondColony(primarySpan: primarySpan, monitorCount: monitorCount) else {
            return []
        }
        let screens = max(1, monitorCount)
        let clampedDisplay = min(max(0, secondaryDisplayIndex), screens - 1)
        if clampedDisplay == min(max(0, primaryDisplayIndex), screens - 1) {
            if primarySpan == .fullTop {
                return []
            }
            return [.corner, .halfTop]
        } else {
            return [.corner, .halfTop, .fullTop]
        }
    }

    /// Valid territory spans for Colony 1. All spans are selectable; picking `.allMonitors`
    /// or 1-monitor `.fullTop` will cleanly collapse Colony 2 during sanitization.
    public static func allowedSpansForPrimary(monitorCount: Int) -> [TerritorySpan] {
        TerritorySpan.allCases
    }

    /// Whether two colonies' territories conflict on the given monitor topology.
    public static func territoriesConflict(
        primarySpan: TerritorySpan,
        primaryCorner: HomeCorner,
        primaryDisplayIndex: Int = 0,
        secondarySpan: TerritorySpan,
        secondaryCorner: HomeCorner,
        secondaryDisplayIndex: Int,
        monitorCount: Int
    ) -> Bool {
        if primarySpan == .allMonitors || secondarySpan == .allMonitors {
            return true
        }
        let screens = max(1, monitorCount)
        let secDisplay = min(max(0, secondaryDisplayIndex), screens - 1)
        // Different displays never conflict.
        if secDisplay != min(max(0, primaryDisplayIndex), screens - 1) {
            return false
        }
        // On the same display, Full Top occupies the entire display and forbids a second colony on it.
        if primarySpan == .fullTop || secondarySpan == .fullTop {
            return true
        }
        // Same corner always conflicts.
        if primaryCorner == secondaryCorner {
            return true
        }
        return false
    }

    /// Picks the best non-conflicting corner on the same display for a companion colony.
    public static func oppositeCorner(of corner: HomeCorner) -> HomeCorner {
        switch corner {
        case .topRight: return .topLeft
        case .topLeft: return .topRight
        case .bottomRight: return .bottomLeft
        case .bottomLeft: return .bottomRight
        }
    }

    /// Valid corners for Colony 2 given Colony 1's corner and Colony 2's display.
    public static func allowedCornersForSecondary(
        primaryCorner: HomeCorner,
        primaryDisplayIndex: Int = 0,
        secondaryDisplayIndex: Int,
        monitorCount: Int
    ) -> [HomeCorner] {
        let screens = max(1, monitorCount)
        let secDisplay = min(max(0, secondaryDisplayIndex), screens - 1)
        if secDisplay != min(max(0, primaryDisplayIndex), screens - 1) {
            return HomeCorner.allCases
        }
        return HomeCorner.allCases.filter { $0 != primaryCorner }
    }

    /// Creates a sensible default Colony 2 configuration, or nil if a 2nd colony is disallowed.
    public static func defaultSecondaryColony(
        for primary: SpiderSettings,
        monitorCount: Int
    ) -> SecondaryColonyConfig? {
        guard canAddSecondColony(primarySpan: primary.territorySpan, monitorCount: monitorCount) else {
            return nil
        }
        let screens = max(1, monitorCount)
        let primaryDisplay = min(max(0, primary.displayIndex), screens - 1)
        let displayIdx: Int
        let corner: HomeCorner
        if primary.territorySpan == .fullTop && screens >= 2 {
            displayIdx = primaryDisplay == 0 ? 1 : 0
            corner = primary.homeCorner
        } else {
            displayIdx = primaryDisplay
            corner = oppositeCorner(of: primary.homeCorner)
        }
        let primarySpecies = primary.activeRoster.first?.resolvedSpecies(in: primary.customSpiders) ?? primary.species
        let defaultSpecies: SpiderSpecies = (primarySpecies == .orbWeaver) ? .jumpingSpider : .orbWeaver
        return SecondaryColonyConfig(
            activeRoster: [.builtIn(defaultSpecies)],
            homeCorner: corner,
            territorySpan: .corner,
            displayIndex: displayIdx,
            silkTint: primary.silkTint
        )
    }

    /// Enforces all multi-colony invariants on `settings` for the current connected `monitorCount`.
    /// Call after any mutation and whenever displays are connected or disconnected.
    public static func sanitize(_ settings: inout SpiderSettings, monitorCount: Int) {
        // Always strip dangling custom preset references from primary roster first.
        let hadPrimarySlots = !settings.activeRoster.isEmpty
        settings.activeRoster = Array(settings.activeRoster.filter { slot in
            switch slot {
            case .builtIn: return true
            case .custom(let id): return CustomSpiderPreset.resolve(id: id, in: settings.customSpiders) != nil
            }
        }.prefix(3))
        if hadPrimarySlots && settings.activeRoster.isEmpty {
            settings.activeRoster = [.builtIn(settings.species)]
        }
        settings.activeSpecies = settings.activeRoster.map { $0.resolvedSpecies(in: settings.customSpiders) }
        if let first = settings.activeSpecies.first {
            settings.species = first
        }
        settings.spiderCount = settings.activeRoster.count

        let screens = max(1, monitorCount)
        settings.displayIndex = min(max(0, settings.displayIndex), screens - 1)
        guard var sec = settings.secondaryColony else { return }

        // 1. Check whether a second colony is allowed at all.
        guard canAddSecondColony(primarySpan: settings.territorySpan, monitorCount: screens) else {
            settings.secondaryColony = nil
            return
        }

        // 2. Clamp display index to connected monitors.
        sec.displayIndex = min(max(0, sec.displayIndex), screens - 1)

        // 3. A Full web leaves no room on its display, so Colony 2 must live on another one.
        if settings.territorySpan == .fullTop {
            if screens >= 2 {
                if sec.displayIndex == settings.displayIndex {
                    sec.displayIndex = settings.displayIndex == 0 ? 1 : 0
                }
            } else {
                settings.secondaryColony = nil
                return
            }
        }

        // 4. Clamp secondary span to allowed values.
        let allowedSpans = allowedSpansForSecondary(
            primarySpan: settings.territorySpan,
            primaryDisplayIndex: settings.displayIndex,
            secondaryDisplayIndex: sec.displayIndex,
            monitorCount: screens
        )
        if !allowedSpans.contains(sec.territorySpan) {
            if let fallback = allowedSpans.last {
                sec.territorySpan = fallback
            } else {
                settings.secondaryColony = nil
                return
            }
        }

        // 5. Ensure non-conflicting corner when sharing a display.
        if sec.displayIndex == settings.displayIndex && sec.homeCorner == settings.homeCorner {
            sec.homeCorner = oppositeCorner(of: settings.homeCorner)
        }

        // 6. Sanitize roster: remove any deleted user custom presets FIRST, then cap to 3 slots.
        sec.activeRoster = Array(sec.activeRoster.filter { slot in
            switch slot {
            case .builtIn:
                return true
            case .custom(let id):
                return CustomSpiderPreset.resolve(id: id, in: settings.customSpiders) != nil
            }
        }.prefix(3))
        if let first = sec.activeRoster.first {
            sec.species = first.resolvedSpecies(in: settings.customSpiders)
        }

        settings.secondaryColony = sec
    }
}
