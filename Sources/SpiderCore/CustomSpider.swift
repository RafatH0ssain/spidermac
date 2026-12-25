import Foundation

public struct RGBColor: Equatable, Hashable, Codable, Sendable {
    public var r: Double
    public var g: Double
    public var b: Double

    public init(r: Double, g: Double, b: Double) {
        self.r = Math2D.clamp(r, min: 0, max: 1)
        self.g = Math2D.clamp(g, min: 0, max: 1)
        self.b = Math2D.clamp(b, min: 0, max: 1)
    }

    public init?(hex: String) {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        guard cleaned.count == 6, let value = UInt32(cleaned, radix: 16) else { return nil }
        self.r = Double((value >> 16) & 0xFF) / 255.0
        self.g = Double((value >> 8) & 0xFF) / 255.0
        self.b = Double(value & 0xFF) / 255.0
    }

    public var hexString: String {
        let ri = Int(round(r * 255.0))
        let gi = Int(round(g * 255.0))
        let bi = Int(round(b * 255.0))
        return String(format: "#%02X%02X%02X", ri, gi, bi)
    }
}

public enum CustomMarking: String, CaseIterable, Identifiable, Codable, Sendable {
    case none
    case hourglass
    case cross
    case chevrons
    case suitEmblem
    case bioSpots
    case sunburst
    case fleur
    case koiScales
    case tigerBrindle
    case keyhole
    case lotus

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .none: return "Clean"
        case .hourglass: return "Hourglass"
        case .cross: return "Cross"
        case .chevrons: return "Chevrons"
        case .suitEmblem: return "Emblem"
        case .bioSpots: return "Bio Spots"
        case .sunburst: return "Sunburst"
        case .fleur: return "Fleur"
        case .koiScales: return "Koi Scales"
        case .tigerBrindle: return "Brindle"
        case .keyhole: return "Keyhole"
        case .lotus: return "Lotus"
        }
    }
}

public enum CustomLegSilhouette: String, CaseIterable, Identifiable, Codable, Sendable {
    case slender
    case stocky
    case calligraphic

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .slender: return "Slender"
        case .stocky: return "Stocky"
        case .calligraphic: return "Brush"
        }
    }
}

public struct CustomSpiderPreset: Equatable, Identifiable, Codable, Sendable {
    public var id: UUID
    public var name: String
    public var behaviorSpecies: SpiderSpecies
    public var bodyColor: RGBColor
    public var abdomenColor: RGBColor
    public var legColor: RGBColor
    public var accentColor: RGBColor
    public var eyeColor: RGBColor
    public var marking: CustomMarking
    public var legSilhouette: CustomLegSilhouette
    /// PNG sprite, scaled to 160 px or less on import.
    public var spritePNGData: Data?
    /// Whether to draw the animated legs under a sprite.
    public var spriteDrawsProceduralLegs: Bool

    public init(
        id: UUID = UUID(),
        name: String = "Midnight Widow",
        behaviorSpecies: SpiderSpecies = .orbWeaver,
        bodyColor: RGBColor = RGBColor(r: 0.08, g: 0.08, b: 0.11),
        abdomenColor: RGBColor = RGBColor(r: 0.06, g: 0.06, b: 0.09),
        legColor: RGBColor = RGBColor(r: 0.12, g: 0.12, b: 0.16),
        accentColor: RGBColor = RGBColor(r: 0.92, g: 0.14, b: 0.22),
        eyeColor: RGBColor = RGBColor(r: 0.96, g: 0.28, b: 0.34),
        marking: CustomMarking = .hourglass,
        legSilhouette: CustomLegSilhouette = .slender,
        spritePNGData: Data? = nil,
        spriteDrawsProceduralLegs: Bool = true
    ) {
        self.id = id
        self.name = name
        self.behaviorSpecies = behaviorSpecies
        self.bodyColor = bodyColor
        self.abdomenColor = abdomenColor
        self.legColor = legColor
        self.accentColor = accentColor
        self.eyeColor = eyeColor
        self.marking = marking
        self.legSilhouette = legSilhouette
        self.spritePNGData = spritePNGData
        self.spriteDrawsProceduralLegs = spriteDrawsProceduralLegs
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // Field by field, so one unreadable value does not cost the user the whole spider.
        id = (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        let rawName = ((try? c.decodeIfPresent(String.self, forKey: .name)) ?? "Custom Spider")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        name = rawName.isEmpty ? "Untitled Spider" : String(rawName.prefix(64))
        behaviorSpecies = (try? c.decodeIfPresent(SpiderSpecies.self, forKey: .behaviorSpecies)) ?? .orbWeaver
        let decodedBody = (try? c.decodeIfPresent(RGBColor.self, forKey: .bodyColor)) ?? RGBColor(r: 0.10, g: 0.10, b: 0.13)
        let decodedAbdomen = (try? c.decodeIfPresent(RGBColor.self, forKey: .abdomenColor)) ?? RGBColor(r: 0.07, g: 0.07, b: 0.10)
        let decodedLeg = (try? c.decodeIfPresent(RGBColor.self, forKey: .legColor)) ?? RGBColor(r: 0.14, g: 0.14, b: 0.18)
        let decodedAccent = (try? c.decodeIfPresent(RGBColor.self, forKey: .accentColor)) ?? RGBColor(r: 0.92, g: 0.14, b: 0.22)
        let decodedEye = (try? c.decodeIfPresent(RGBColor.self, forKey: .eyeColor)) ?? RGBColor(r: 0.96, g: 0.28, b: 0.34)
        bodyColor = RGBColor(r: decodedBody.r, g: decodedBody.g, b: decodedBody.b)
        abdomenColor = RGBColor(r: decodedAbdomen.r, g: decodedAbdomen.g, b: decodedAbdomen.b)
        legColor = RGBColor(r: decodedLeg.r, g: decodedLeg.g, b: decodedLeg.b)
        accentColor = RGBColor(r: decodedAccent.r, g: decodedAccent.g, b: decodedAccent.b)
        eyeColor = RGBColor(r: decodedEye.r, g: decodedEye.g, b: decodedEye.b)
        marking = (try? c.decodeIfPresent(CustomMarking.self, forKey: .marking)) ?? .hourglass
        legSilhouette = (try? c.decodeIfPresent(CustomLegSilhouette.self, forKey: .legSilhouette)) ?? .slender
        if let rawSprite = try? c.decodeIfPresent(Data.self, forKey: .spritePNGData), rawSprite.count <= 512_000 {
            spritePNGData = rawSprite
        } else {
            spritePNGData = nil
        }
        spriteDrawsProceduralLegs = (try? c.decodeIfPresent(Bool.self, forKey: .spriteDrawsProceduralLegs)) ?? true
    }

    public func exportJSON() throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(self)
        return String(decoding: data, as: UTF8.self)
    }

    /// Gives the import a new UUID so it cannot overwrite a saved spider.
    public static func importJSON(_ json: String) throws -> CustomSpiderPreset {
        guard let data = json.data(using: .utf8) else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Invalid UTF-8 JSON"))
        }
        // Every field has a default, so without this any JSON object would pass for a spider.
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any], object["behaviorSpecies"] is String else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Not a spider"))
        }
        var preset = try JSONDecoder().decode(CustomSpiderPreset.self, from: data)
        preset.id = UUID()
        if preset.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            preset.name = "Imported Spider"
        }
        return preset
    }

    /// The first "Custom Spider N" that is still free.
    public static func unusedName(among spiders: [CustomSpiderPreset]) -> String {
        let taken = Set(spiders.map(\.name))
        return (1...).lazy.map { "Custom Spider \($0)" }.first { !taken.contains($0) }!
    }

    /// Everything drawn on the body except an image.
    public mutating func takeColors(from other: CustomSpiderPreset) {
        bodyColor = other.bodyColor
        abdomenColor = other.abdomenColor
        legColor = other.legColor
        accentColor = other.accentColor
        eyeColor = other.eyeColor
        marking = other.marking
        legSilhouette = other.legSilhouette
    }

    public static func starterTemplate() -> CustomSpiderPreset {
        CustomSpiderPreset(
            name: "My Spider",
            behaviorSpecies: .radioactiveOrigin,
            bodyColor: RGBColor(r: 0.08, g: 0.14, b: 0.20),
            abdomenColor: RGBColor(r: 0.05, g: 0.10, b: 0.16),
            legColor: RGBColor(r: 0.12, g: 0.20, b: 0.28),
            accentColor: RGBColor(r: 0.28, g: 0.90, b: 1.0),
            eyeColor: RGBColor(r: 0.45, g: 0.94, b: 1.0),
            marking: .bioSpots,
            legSilhouette: .slender
        )
    }

    /// Two extra curated variants per species, shown after the classic one and any the user saved.
    public static let curatedPalettes: [CustomSpiderPreset] = [
        // Black Widow (Free): Classic = Ruby (R1)
        CustomSpiderPreset(
            id: CustomSpiderPreset.crimsonGardenOrbID,
            name: "Sapphire",
            behaviorSpecies: .orbWeaver,
            bodyColor: RGBColor(r: 0.06, g: 0.09, b: 0.18),
            abdomenColor: RGBColor(r: 0.04, g: 0.06, b: 0.14),
            legColor: RGBColor(r: 0.08, g: 0.12, b: 0.22),
            accentColor: RGBColor(r: 0.48, g: 0.82, b: 1.0),
            eyeColor: RGBColor(r: 0.04, g: 0.05, b: 0.08),
            marking: .hourglass,
            legSilhouette: .slender
        ),
        CustomSpiderPreset(
            id: CustomSpiderPreset.silverFrostOrbID,
            name: "Tiger",
            behaviorSpecies: .orbWeaver,
            bodyColor: RGBColor(r: 0.24, g: 0.15, b: 0.08),
            abdomenColor: RGBColor(r: 0.22, g: 0.13, b: 0.06),
            legColor: RGBColor(r: 0.26, g: 0.17, b: 0.09),
            accentColor: RGBColor(r: 0.94, g: 0.76, b: 0.30),
            eyeColor: RGBColor(r: 0.04, g: 0.03, b: 0.02),
            marking: .tigerBrindle,
            legSilhouette: .slender
        ),
        // Jumping Spider (Free): Classic = Midnight (JP1)
        CustomSpiderPreset(
            id: CustomSpiderPreset.regalPeachJumpID,
            name: "Copper",
            behaviorSpecies: .jumpingSpider,
            bodyColor: RGBColor(r: 0.32, g: 0.19, b: 0.12),
            abdomenColor: RGBColor(r: 0.62, g: 0.38, b: 0.22),
            legColor: RGBColor(r: 0.34, g: 0.20, b: 0.13),
            accentColor: RGBColor(r: 0.96, g: 0.84, b: 0.66),
            eyeColor: RGBColor(r: 0.03, g: 0.03, b: 0.04),
            marking: .chevrons,
            legSilhouette: .stocky
        ),
        CustomSpiderPreset(
            id: CustomSpiderPreset.zebraJumpID,
            name: "Ghost",
            behaviorSpecies: .jumpingSpider,
            bodyColor: RGBColor(r: 0.88, g: 0.88, b: 0.90),
            abdomenColor: RGBColor(r: 0.92, g: 0.91, b: 0.88),
            legColor: RGBColor(r: 0.56, g: 0.56, b: 0.58),
            accentColor: RGBColor(r: 0.20, g: 0.22, b: 0.26),
            eyeColor: RGBColor(r: 0.03, g: 0.03, b: 0.04),
            marking: .cross,
            legSilhouette: .stocky
        ),
        // Tarantula (Pro): Classic = Red Knee
        CustomSpiderPreset(
            id: CustomSpiderPreset.skeletonTarantulaID,
            name: "Skeleton",
            behaviorSpecies: .tarantula,
            bodyColor: RGBColor(r: 0.16, g: 0.15, b: 0.14),
            abdomenColor: RGBColor(r: 0.11, g: 0.10, b: 0.10),
            legColor: RGBColor(r: 0.13, g: 0.12, b: 0.11),
            accentColor: RGBColor(r: 0.94, g: 0.89, b: 0.80),
            eyeColor: RGBColor(r: 0.03, g: 0.03, b: 0.04),
            marking: .none,
            legSilhouette: .stocky
        ),
        CustomSpiderPreset(
            id: CustomSpiderPreset.pinkToeTarantulaID,
            name: "Pink Toe",
            behaviorSpecies: .tarantula,
            bodyColor: RGBColor(r: 0.24, g: 0.22, b: 0.27),
            abdomenColor: RGBColor(r: 0.17, g: 0.15, b: 0.19),
            legColor: RGBColor(r: 0.19, g: 0.17, b: 0.22),
            accentColor: RGBColor(r: 1.0, g: 0.58, b: 0.68),
            eyeColor: RGBColor(r: 0.03, g: 0.03, b: 0.04),
            marking: .none,
            legSilhouette: .stocky
        ),
        // Bioluminescent (Pro): Classic = Lagoon (B-A Glacier-Cyan)
        CustomSpiderPreset(
            id: CustomSpiderPreset.abyssalMintBioID,
            name: "Jelly",
            behaviorSpecies: .radioactiveOrigin,
            bodyColor: RGBColor(r: 0.20, g: 0.07, b: 0.14),
            abdomenColor: RGBColor(r: 0.14, g: 0.05, b: 0.10),
            legColor: RGBColor(r: 0.24, g: 0.08, b: 0.16),
            accentColor: RGBColor(r: 1.0, g: 0.30, b: 0.64),
            eyeColor: RGBColor(r: 1.0, g: 0.42, b: 0.72),
            marking: .bioSpots,
            legSilhouette: .slender
        ),
        CustomSpiderPreset(
            id: CustomSpiderPreset.ultravioletBioID,
            name: "Ember",
            behaviorSpecies: .radioactiveOrigin,
            bodyColor: RGBColor(r: 0.14, g: 0.14, b: 0.20),
            abdomenColor: RGBColor(r: 0.10, g: 0.10, b: 0.16),
            legColor: RGBColor(r: 0.18, g: 0.16, b: 0.22),
            accentColor: RGBColor(r: 1.0, g: 0.44, b: 0.22),
            eyeColor: RGBColor(r: 1.0, g: 0.56, b: 0.32),
            marking: .bioSpots,
            legSilhouette: .slender
        ),
        // Origami Spider (Pro): Classic = Lantern
        CustomSpiderPreset(
            id: CustomSpiderPreset.sumiMidnightOrigamiID,
            name: "Shadow",
            behaviorSpecies: .suitSpider,
            bodyColor: RGBColor(r: 0.22, g: 0.24, b: 0.30),
            abdomenColor: RGBColor(r: 0.18, g: 0.20, b: 0.26),
            legColor: RGBColor(r: 0.26, g: 0.28, b: 0.34),
            accentColor: RGBColor(r: 0.80, g: 0.84, b: 0.92),
            eyeColor: RGBColor(r: 0.88, g: 0.90, b: 0.96),
            marking: .suitEmblem,
            legSilhouette: .slender
        ),
        CustomSpiderPreset(
            id: CustomSpiderPreset.gildedCraneOrigamiID,
            name: "Crane",
            behaviorSpecies: .suitSpider,
            bodyColor: RGBColor(r: 0.80, g: 0.62, b: 0.24),
            abdomenColor: RGBColor(r: 0.76, g: 0.58, b: 0.20),
            legColor: RGBColor(r: 0.70, g: 0.52, b: 0.18),
            accentColor: RGBColor(r: 1.0, g: 0.96, b: 0.78),
            eyeColor: RGBColor(r: 0.98, g: 0.90, b: 0.64),
            marking: .suitEmblem,
            legSilhouette: .slender
        ),
        // Robot Spider (Pro): Classic = Stealth
        CustomSpiderPreset(
            id: CustomSpiderPreset.venomCyberBotID,
            name: "Toxic",
            behaviorSpecies: .mossback,
            bodyColor: RGBColor(r: 0.36, g: 0.40, b: 0.43),
            abdomenColor: RGBColor(r: 0.24, g: 0.28, b: 0.30),
            legColor: RGBColor(r: 0.40, g: 0.44, b: 0.47),
            accentColor: RGBColor(r: 0.62, g: 0.96, b: 0.06),
            eyeColor: RGBColor(r: 0.74, g: 1.0, b: 0.14),
            marking: .bioSpots,
            legSilhouette: .slender
        ),
        CustomSpiderPreset(
            id: CustomSpiderPreset.phantomWarpBotID,
            name: "Warp",
            behaviorSpecies: .mossback,
            bodyColor: RGBColor(r: 0.30, g: 0.18, b: 0.54),
            abdomenColor: RGBColor(r: 0.40, g: 0.25, b: 0.70),
            legColor: RGBColor(r: 0.34, g: 0.21, b: 0.60),
            accentColor: RGBColor(r: 0.66, g: 0.45, b: 0.98),
            eyeColor: RGBColor(r: 0.30, g: 0.94, b: 1.0),
            marking: .bioSpots,
            legSilhouette: .slender
        )
    ]

    public static let crimsonGardenOrbID = UUID(uuidString: "10000000-0000-0000-0000-000000000101")!
    public static let silverFrostOrbID = UUID(uuidString: "10000000-0000-0000-0000-000000000102")!
    public static let regalPeachJumpID = UUID(uuidString: "10000000-0000-0000-0000-000000000201")!
    public static let zebraJumpID = UUID(uuidString: "10000000-0000-0000-0000-000000000202")!
    public static let skeletonTarantulaID = UUID(uuidString: "10000000-0000-0000-0000-000000000301")!
    public static let pinkToeTarantulaID = UUID(uuidString: "10000000-0000-0000-0000-000000000302")!
    public static let abyssalMintBioID = UUID(uuidString: "10000000-0000-0000-0000-000000000401")!
    public static let ultravioletBioID = UUID(uuidString: "10000000-0000-0000-0000-000000000402")!
    public static let sumiMidnightOrigamiID = UUID(uuidString: "10000000-0000-0000-0000-000000000501")!
    public static let gildedCraneOrigamiID = UUID(uuidString: "10000000-0000-0000-0000-000000000502")!
    public static let venomCyberBotID = UUID(uuidString: "10000000-0000-0000-0000-000000000601")!
    public static let phantomWarpBotID = UUID(uuidString: "10000000-0000-0000-0000-000000000602")!

    // Backward-compatible aliases for existing code/tests
    public static let symbioteSuitID = sumiMidnightOrigamiID
    public static let stealthCrimsonSuitID = gildedCraneOrigamiID
    public static let caveBlockyID = venomCyberBotID
    public static let enderBlockyID = phantomWarpBotID

    /// Returns 0 for classic built-in, 1 for first curated variant, 2 for second curated variant, or nil for user-created Spider Studio presets.
    public static func curatedVariantIndex(for preset: CustomSpiderPreset?) -> Int? {
        guard let id = preset?.id else { return 0 }
        switch id {
        case crimsonGardenOrbID, regalPeachJumpID, skeletonTarantulaID, abyssalMintBioID, sumiMidnightOrigamiID, venomCyberBotID:
            return 1
        case silverFrostOrbID, zebraJumpID, pinkToeTarantulaID, ultravioletBioID, gildedCraneOrigamiID, phantomWarpBotID:
            return 2
        default:
            return nil
        }
    }

    public static func resolve(id: UUID, in userPresets: [CustomSpiderPreset]) -> CustomSpiderPreset? {
        userPresets.first(where: { $0.id == id }) ?? curatedPalettes.first(where: { $0.id == id })
    }

    public static func curatedAlternates(for species: SpiderSpecies) -> [CustomSpiderPreset] {
        curatedPalettes.filter { $0.behaviorSpecies == species }
    }
}

/// One spider on screen, built-in or custom.
public enum SpiderSlot: Equatable, Hashable, Codable, Sendable {
    case builtIn(SpiderSpecies)
    case custom(UUID)

    public func resolvedSpecies(in customSpiders: [CustomSpiderPreset]) -> SpiderSpecies {
        switch self {
        case .builtIn(let sp):
            return sp
        case .custom(let id):
            return CustomSpiderPreset.resolve(id: id, in: customSpiders)?.behaviorSpecies ?? .orbWeaver
        }
    }

    public func resolvedCustom(in customSpiders: [CustomSpiderPreset]) -> CustomSpiderPreset? {
        guard case .custom(let id) = self else { return nil }
        return CustomSpiderPreset.resolve(id: id, in: customSpiders)
    }
}
