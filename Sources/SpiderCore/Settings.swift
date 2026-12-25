import Foundation

public enum SpiderSpecies: String, CaseIterable, Identifiable, Codable, Sendable {
    case orbWeaver = "orb_weaver"
    case jumpingSpider = "jumping_spider"
    case tarantula = "ink_minimal" // The spider it replaced. Saved settings still use this name.
    case radioactiveOrigin = "radioactive_origin"
    case suitSpider = "suit_spider"
    case mossback = "mossback"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .orbWeaver: return "Black Widow"
        case .jumpingSpider: return "Jumping Spider"
        case .tarantula: return "Tarantula"
        case .radioactiveOrigin: return "Glow Spider"
        case .suitSpider: return "Origami Spider"
        case .mossback: return "Robot Spider"
        }
    }

    public var classicVariantName: String {
        switch self {
        case .orbWeaver: return "Ruby"
        case .jumpingSpider: return "Midnight"
        case .tarantula: return "Red Knee"
        case .radioactiveOrigin: return "Lagoon"
        case .suitSpider: return "Lantern"
        case .mossback: return "Stealth"
        }
    }

    public var isProSpecies: Bool {
        switch self {
        case .orbWeaver, .jumpingSpider: return false
        case .tarantula, .radioactiveOrigin, .suitSpider, .mossback: return true
        }
    }

    public var profile: SpeciesProfile {
        switch self {
        case .orbWeaver:
            return SpeciesProfile(
                bodyRadius: 6.8,
                abdomenLength: 14.5,
                abdomenWidth: 11.2,
                legScale: 1.12,
                spokeCount: 9,
                ringCount: 9,
                webRadius: 210,
                walkSpeed: 105,
                sprintSpeed: 245,
                curiosityBias: 0.55,
                shynessBias: 0.55,
                canHop: false,
                prefersHammock: false,
                hasStabilimentum: false,
                catenarySag: 0.10,
                shootsVenom: false,
                canWebZip: false,
                canRappel: false
            )
        case .jumpingSpider:
            return SpeciesProfile(
                bodyRadius: 8.5,
                abdomenLength: 10.2,
                abdomenWidth: 9.2,
                legScale: 0.82,
                spokeCount: 9,
                ringCount: 9,
                webRadius: 210,
                walkSpeed: 128,
                sprintSpeed: 300,
                curiosityBias: 0.94,
                shynessBias: 0.25,
                canHop: true,
                prefersHammock: false,
                hasStabilimentum: false,
                catenarySag: 0.10,
                shootsVenom: false,
                canWebZip: false,
                canRappel: false
            )
        case .tarantula:
            return SpeciesProfile(
                bodyRadius: 8.4,
                abdomenLength: 15.5,
                abdomenWidth: 13.6,
                legScale: 0.98,
                spokeCount: 9,
                ringCount: 9,
                webRadius: 210,
                walkSpeed: 84,
                sprintSpeed: 210,
                curiosityBias: 0.45,
                shynessBias: 0.40,
                canHop: false,
                prefersHammock: false,
                hasStabilimentum: false,
                catenarySag: 0.10,
                shootsVenom: false,
                canWebZip: false,
                canRappel: false
            )
        case .radioactiveOrigin:
            return SpeciesProfile(
                bodyRadius: 7.0,
                abdomenLength: 13.2,
                abdomenWidth: 9.8,
                legScale: 1.14,
                spokeCount: 9,
                ringCount: 9,
                webRadius: 210,
                walkSpeed: 138,
                sprintSpeed: 325,
                curiosityBias: 0.84,
                shynessBias: 0.28,
                canHop: true,
                prefersHammock: false,
                hasStabilimentum: false,
                catenarySag: 0.10,
                shootsVenom: false,
                canWebZip: false,
                canRappel: true
            )
        case .suitSpider:
            return SpeciesProfile(
                bodyRadius: 7.6,
                abdomenLength: 12.6,
                abdomenWidth: 10.0,
                legScale: 1.06,
                spokeCount: 9,
                ringCount: 9,
                webRadius: 210,
                walkSpeed: 140,
                sprintSpeed: 340,
                curiosityBias: 0.88,
                shynessBias: 0.22,
                canHop: true,
                prefersHammock: false,
                hasStabilimentum: false,
                catenarySag: 0.10,
                shootsVenom: false,
                canWebZip: true,
                canRappel: false
            )
        case .mossback:
            return SpeciesProfile(
                bodyRadius: 8.4,
                abdomenLength: 10.0,
                abdomenWidth: 14.0,
                legScale: 0.96,
                spokeCount: 9,
                ringCount: 9,
                webRadius: 210,
                walkSpeed: 108,
                sprintSpeed: 285,
                curiosityBias: 0.62,
                shynessBias: 0.48,
                canHop: true,
                prefersHammock: false,
                hasStabilimentum: false,
                catenarySag: 0.10,
                shootsVenom: false,
                canWebZip: false,
                canRappel: false
            )
        }
    }
}

public struct SpeciesProfile: Equatable, Sendable {
    public let bodyRadius: Double
    public let abdomenLength: Double
    public let abdomenWidth: Double
    public let legScale: Double
    public let spokeCount: Int
    public let ringCount: Int
    public let webRadius: Double
    public let walkSpeed: Double
    public let sprintSpeed: Double
    public let curiosityBias: Double
    public let shynessBias: Double
    public let canHop: Bool
    public let prefersHammock: Bool
    public let hasStabilimentum: Bool
    public let catenarySag: Double
    public let shootsVenom: Bool
    public let canWebZip: Bool
    public let canRappel: Bool
}

public enum HomeCorner: String, CaseIterable, Identifiable, Codable, Sendable {
    case topLeft = "top_left"
    case topRight = "top_right"
    case bottomLeft = "bottom_left"
    case bottomRight = "bottom_right"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .topLeft: return "Top Left"
        case .topRight: return "Top Right"
        case .bottomLeft: return "Bottom Left"
        case .bottomRight: return "Bottom Right"
        }
    }

    public var isTop: Bool {
        self == .topLeft || self == .topRight
    }

    public var isLeft: Bool {
        self == .topLeft || self == .bottomLeft
    }

    public func cornerPoint(in bounds: Rect2) -> Vec2 {
        switch self {
        case .topRight: return Vec2(x: bounds.maxX, y: bounds.maxY)
        case .topLeft: return Vec2(x: bounds.minX, y: bounds.maxY)
        case .bottomRight: return Vec2(x: bounds.maxX, y: bounds.minY)
        case .bottomLeft: return Vec2(x: bounds.minX, y: bounds.minY)
        }
    }

    public var inwardDiagonal: Vec2 {
        let inv = 1.0 / sqrt(2.0)
        switch self {
        case .topRight: return Vec2(x: -inv, y: -inv)
        case .topLeft: return Vec2(x: inv, y: -inv)
        case .bottomRight: return Vec2(x: -inv, y: inv)
        case .bottomLeft: return Vec2(x: inv, y: inv)
        }
    }

    public var sweepAngles: (start: Double, end: Double) {
        switch self {
        case .topRight: return (.pi, 1.5 * .pi)
        case .topLeft: return (1.5 * .pi, 2.0 * .pi)
        case .bottomRight: return (0.5 * .pi, .pi)
        case .bottomLeft: return (0.0, 0.5 * .pi)
        }
    }
}

/// How much of the screen the spider's overlay covers.
public enum TerritorySpan: String, CaseIterable, Identifiable, Codable, Sendable {
    case corner = "corner"
    case halfTop = "half_top"
    case fullTop = "full_top"
    case allMonitors = "all_monitors"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .corner: return "Corner"
        case .halfTop: return "Half"
        case .fullTop: return "Full"
        case .allMonitors: return "All Displays"
        }
    }

    public var shortDescription: String {
        switch self {
        case .corner: return "Compact corner overlay (~2 MB VRAM)"
        case .halfTop: return "Roams half of the top edge"
        case .fullTop: return "Patrols the full top bar of your display"
        case .allMonitors: return "Spans top edges across connected displays"
        }
    }
}

public struct SpiderSettings: Equatable, Codable, Sendable {
    public var species: SpiderSpecies
    /// Built-in species on screen, one to three.
    public var activeSpecies: [SpiderSpecies]
    /// Custom spiders the user has saved.
    public var customSpiders: [CustomSpiderPreset]
    /// Everything on screen, built-in and custom, one to three.
    public var activeRoster: [SpiderSlot]
    public var homeCorner: HomeCorner
    public var territorySpan: TerritorySpan
    /// 0 is the main display.
    public var displayIndex: Int
    /// Which physical display was chosen. The index changes when displays come, go or swap places.
    /// Nil until the user picks one: then it is whichever display is the main one.
    public var displayID: String?
    public var sizeScale: Double
    public var webOpacity: Double
    public var curiosity: Double
    public var autoHideFullscreen: Bool
    public var autoHideScreenShare: Bool
    public var windowEdgeWebbing: Bool
    public var hapticsEnabled: Bool
    public var soundEnabled: Bool
    public var silkTint: SilkTint
    public var spiderCount: Int
    public var ambientBugsEnabled: Bool
    public var ambientBugInterval: Double
    public var bugFrequency: Double
    public var interactiveDragEnabled: Bool
    public var trackpadGesturesEnabled: Bool
    public var stayWhereDropped: Bool
    public var isHidden: Bool
    /// Low-Res Pixel/Voxel mode: blocky spiders, dual-tone pixel web, 16-bit bugs, voxel VFX & pixel UI.
    public var lowResMode: Bool
    /// ⌥⌘S and ⌥⌘B. Off until asked for, since Finder and browsers use the same keys.
    public var globalShortcutsEnabled: Bool
    /// Optional second independent spider colony (up to 2 colonies total).
    public var secondaryColony: SecondaryColonyConfig?

    public init(
        species: SpiderSpecies = .orbWeaver,
        activeSpecies: [SpiderSpecies]? = nil,
        customSpiders: [CustomSpiderPreset] = [],
        activeRoster: [SpiderSlot]? = nil,
        homeCorner: HomeCorner = .topRight,
        territorySpan: TerritorySpan = .corner,
        displayIndex: Int = 0,
        displayID: String? = nil,
        sizeScale: Double = 1.0,
        webOpacity: Double = 0.72,
        curiosity: Double = 0.65,
        autoHideFullscreen: Bool = true,
        autoHideScreenShare: Bool = true,
        windowEdgeWebbing: Bool = true,
        hapticsEnabled: Bool = false,
        soundEnabled: Bool = false,
        silkTint: SilkTint = .natural,
        spiderCount: Int = 1,
        ambientBugsEnabled: Bool = true,
        ambientBugInterval: Double = SpiderSettings.usualBugInterval,
        bugFrequency: Double = 1.0,
        interactiveDragEnabled: Bool = true,
        trackpadGesturesEnabled: Bool = true,
        stayWhereDropped: Bool = false,
        isHidden: Bool = false,
        lowResMode: Bool = false,
        globalShortcutsEnabled: Bool = false,
        secondaryColony: SecondaryColonyConfig? = nil
    ) {
        self.customSpiders = customSpiders
        if let activeRoster {
            let trimmed = Array(activeRoster.prefix(3))
            self.activeRoster = trimmed
            let resolved = trimmed.map { $0.resolvedSpecies(in: customSpiders) }
            self.activeSpecies = resolved
            self.species = resolved.first ?? species
        } else {
            let resolvedRoster = activeSpecies ?? [species]
            let trimmedSpecies = Array(resolvedRoster.prefix(3))
            self.activeSpecies = trimmedSpecies
            self.species = trimmedSpecies.first ?? species
            self.activeRoster = trimmedSpecies.map { .builtIn($0) }
        }
        self.homeCorner = homeCorner
        self.territorySpan = territorySpan
        self.displayIndex = max(0, displayIndex)
        self.displayID = displayID
        self.sizeScale = Math2D.clamp(sizeScale, min: 0.5, max: 1.5)
        self.webOpacity = Math2D.clamp(webOpacity, min: 0.15, max: 1.0)
        self.curiosity = Math2D.clamp(curiosity, min: 0.0, max: 1.0)
        self.autoHideFullscreen = autoHideFullscreen
        self.autoHideScreenShare = autoHideScreenShare
        self.windowEdgeWebbing = windowEdgeWebbing
        self.hapticsEnabled = hapticsEnabled
        self.soundEnabled = soundEnabled
        self.silkTint = silkTint
        self.spiderCount = self.activeRoster.count
        self.ambientBugsEnabled = ambientBugsEnabled
        self.ambientBugInterval = Math2D.clamp(ambientBugInterval, min: 1.0, max: 600.0)
        self.bugFrequency = Math2D.clamp(bugFrequency, min: 0.1, max: 10.0)
        self.interactiveDragEnabled = interactiveDragEnabled
        self.trackpadGesturesEnabled = trackpadGesturesEnabled
        self.stayWhereDropped = stayWhereDropped
        self.isHidden = isHidden
        self.lowResMode = lowResMode
        self.globalShortcutsEnabled = globalShortcutsEnabled
        self.secondaryColony = secondaryColony
    }

    /// She finishes a corner web herself. Without her, or along the top where the far end
    /// would stay bare for minutes, it starts whole.
    var startingWebFraction: Double {
        activeRoster.isEmpty || territorySpan != .corner ? 1.0 : 0.75
    }

    /// Seconds between stray bugs. Each visit keeps her moving for a while, so this decides most of the energy used.
    public static let usualBugInterval = 60.0

    /// What a new user sees: Copper, the friendliest of the free spiders, large enough to notice.
    public static var firstRun: SpiderSettings {
        SpiderSettings(activeRoster: [.custom(CustomSpiderPreset.regalPeachJumpID)], sizeScale: 1.4)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let decodedSpecies = (try? c.decodeIfPresent(SpiderSpecies.self, forKey: .species)) ?? .orbWeaver
        let decodedCustom = Array(((try? c.decodeIfPresent([FailableDecodable<CustomSpiderPreset>].self, forKey: .customSpiders))?
            .compactMap { $0.value } ?? []).prefix(50))
        customSpiders = decodedCustom
        if let decodedSlots = (try? c.decodeIfPresent([FailableDecodable<SpiderSlot>].self, forKey: .activeRoster))?
            .compactMap({ $0.value }) {
            var validSlots = Array(decodedSlots.prefix(3))
            // Nothing readable in a list that did have spiders. An empty list is the user's own choice.
            if validSlots.isEmpty, let raw = try? c.nestedUnkeyedContainer(forKey: .activeRoster), !raw.isAtEnd {
                validSlots = [.builtIn(decodedSpecies)]
            }
            activeRoster = validSlots
            activeSpecies = validSlots.map { $0.resolvedSpecies(in: decodedCustom) }
            species = activeSpecies.first ?? decodedSpecies
        } else if let decodedRoster = (try? c.decodeIfPresent([FailableDecodable<SpiderSpecies>].self, forKey: .activeSpecies))?.compactMap({ $0.value }), !decodedRoster.isEmpty {
            let trimmed = Array(decodedRoster.prefix(3))
            activeSpecies = trimmed
            species = trimmed.first ?? decodedSpecies
            activeRoster = trimmed.map { .builtIn($0) }
        } else {
            species = decodedSpecies
            activeSpecies = [decodedSpecies]
            activeRoster = [.builtIn(decodedSpecies)]
        }
        homeCorner = (try? c.decodeIfPresent(HomeCorner.self, forKey: .homeCorner)) ?? .topRight
        territorySpan = (try? c.decodeIfPresent(TerritorySpan.self, forKey: .territorySpan)) ?? .corner
        displayIndex = max(0, (try? c.decodeIfPresent(Int.self, forKey: .displayIndex)) ?? 0)
        displayID = (try? c.decodeIfPresent(String.self, forKey: .displayID)) ?? nil
        sizeScale = Math2D.clamp((try? c.decodeIfPresent(Double.self, forKey: .sizeScale)) ?? 1.0, min: 0.5, max: 1.5)
        webOpacity = Math2D.clamp((try? c.decodeIfPresent(Double.self, forKey: .webOpacity)) ?? 0.72, min: 0.15, max: 1.0)
        curiosity = Math2D.clamp((try? c.decodeIfPresent(Double.self, forKey: .curiosity)) ?? 0.65, min: 0.0, max: 1.0)
        autoHideFullscreen = (try? c.decodeIfPresent(Bool.self, forKey: .autoHideFullscreen)) ?? true
        autoHideScreenShare = (try? c.decodeIfPresent(Bool.self, forKey: .autoHideScreenShare)) ?? true
        windowEdgeWebbing = (try? c.decodeIfPresent(Bool.self, forKey: .windowEdgeWebbing)) ?? true
        hapticsEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .hapticsEnabled)) ?? false
        soundEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .soundEnabled)) ?? false
        silkTint = (try? c.decodeIfPresent(SilkTint.self, forKey: .silkTint)) ?? .natural
        spiderCount = max(0, min(3, (try? c.decodeIfPresent(Int.self, forKey: .spiderCount)) ?? activeRoster.count))
        ambientBugsEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .ambientBugsEnabled)) ?? true
        ambientBugInterval = Math2D.clamp((try? c.decodeIfPresent(Double.self, forKey: .ambientBugInterval)) ?? Self.usualBugInterval, min: 1.0, max: 600.0)
        bugFrequency = Math2D.clamp((try? c.decodeIfPresent(Double.self, forKey: .bugFrequency)) ?? 1.0, min: 0.1, max: 10.0)
        interactiveDragEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .interactiveDragEnabled)) ?? true
        trackpadGesturesEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .trackpadGesturesEnabled)) ?? true
        stayWhereDropped = (try? c.decodeIfPresent(Bool.self, forKey: .stayWhereDropped)) ?? false
        isHidden = (try? c.decodeIfPresent(Bool.self, forKey: .isHidden)) ?? false
        lowResMode = (try? c.decodeIfPresent(Bool.self, forKey: .lowResMode)) ?? false
        globalShortcutsEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .globalShortcutsEnabled)) ?? false
        secondaryColony = (try? c.decodeIfPresent(SecondaryColonyConfig.self, forKey: .secondaryColony)) ?? nil
    }

    /// Builds a self-contained `SpiderSettings` snapshot for Colony 2, inheriting all global preferences.
    public func settingsForSecondaryColony() -> SpiderSettings? {
        guard let sec = secondaryColony else { return nil }
        let fallbackSpecies = sec.activeRoster.first?.resolvedSpecies(in: customSpiders) ?? sec.species
        return SpiderSettings(
            species: fallbackSpecies,
            customSpiders: customSpiders,
            activeRoster: sec.activeRoster,
            homeCorner: sec.homeCorner,
            territorySpan: sec.territorySpan == .allMonitors ? .corner : sec.territorySpan,
            displayIndex: sec.displayIndex,
            displayID: sec.displayID,
            sizeScale: sizeScale,
            webOpacity: webOpacity,
            curiosity: curiosity,
            autoHideFullscreen: autoHideFullscreen,
            autoHideScreenShare: autoHideScreenShare,
            windowEdgeWebbing: windowEdgeWebbing,
            hapticsEnabled: hapticsEnabled,
            soundEnabled: soundEnabled,
            silkTint: sec.silkTint,
            spiderCount: sec.activeRoster.count,
            ambientBugsEnabled: ambientBugsEnabled,
            ambientBugInterval: ambientBugInterval,
            bugFrequency: bugFrequency,
            interactiveDragEnabled: interactiveDragEnabled,
            trackpadGesturesEnabled: trackpadGesturesEnabled,
            stayWhereDropped: stayWhereDropped,
            isHidden: isHidden,
            lowResMode: lowResMode,
            globalShortcutsEnabled: globalShortcutsEnabled,
            secondaryColony: nil
        )
    }
}

struct FailableDecodable<T: Decodable>: Decodable {
    let value: T?

    init(from decoder: Decoder) throws {
        value = try? T(from: decoder)
    }
}

public enum SilkTint: String, CaseIterable, Identifiable, Codable, Sendable {
    case natural
    case dewdrop
    case cobweb
    case gossamer

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .natural: return "Natural"
        case .dewdrop: return "Dewdrop"
        case .cobweb: return "Cobweb"
        case .gossamer: return "Gossamer"
        }
    }

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        switch raw {
        case "natural": self = .natural
        case "dewdrop", "cyan": self = .dewdrop
        case "cobweb", "crimson": self = .cobweb
        case "gossamer", "golden": self = .gossamer
        default: self = .natural
        }
    }
}

public struct SpiderStats: Equatable, Codable, Sendable {
    public var bugsCaught: Int
    public var strandsSpun: Int
    public var strandsRepaired: Int
    public var venomShots: Int
    public var molts: Int

    public init(bugsCaught: Int = 0, strandsSpun: Int = 0, strandsRepaired: Int = 0, venomShots: Int = 0, molts: Int = 0) {
        self.bugsCaught = bugsCaught
        self.strandsSpun = strandsSpun
        self.strandsRepaired = strandsRepaired
        self.venomShots = venomShots
        self.molts = molts
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        bugsCaught = max(0, (try? c.decodeIfPresent(Int.self, forKey: .bugsCaught)) ?? 0)
        strandsSpun = max(0, (try? c.decodeIfPresent(Int.self, forKey: .strandsSpun)) ?? 0)
        strandsRepaired = max(0, (try? c.decodeIfPresent(Int.self, forKey: .strandsRepaired)) ?? 0)
        venomShots = max(0, (try? c.decodeIfPresent(Int.self, forKey: .venomShots)) ?? 0)
        molts = max(0, (try? c.decodeIfPresent(Int.self, forKey: .molts)) ?? 0)
    }
}
