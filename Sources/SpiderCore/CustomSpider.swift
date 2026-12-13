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

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .none: return "Clean"
        case .hourglass: return "Hourglass"
        case .cross: return "Cross"
        case .chevrons: return "Chevrons"
        case .suitEmblem: return "Emblem"
        case .bioSpots: return "Bio Spots"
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
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Custom Spider"
        behaviorSpecies = try c.decodeIfPresent(SpiderSpecies.self, forKey: .behaviorSpecies) ?? .orbWeaver
        let decodedBody = try c.decodeIfPresent(RGBColor.self, forKey: .bodyColor) ?? RGBColor(r: 0.10, g: 0.10, b: 0.13)
        let decodedAbdomen = try c.decodeIfPresent(RGBColor.self, forKey: .abdomenColor) ?? RGBColor(r: 0.07, g: 0.07, b: 0.10)
        let decodedLeg = try c.decodeIfPresent(RGBColor.self, forKey: .legColor) ?? RGBColor(r: 0.14, g: 0.14, b: 0.18)
        let decodedAccent = try c.decodeIfPresent(RGBColor.self, forKey: .accentColor) ?? RGBColor(r: 0.92, g: 0.14, b: 0.22)
        let decodedEye = try c.decodeIfPresent(RGBColor.self, forKey: .eyeColor) ?? RGBColor(r: 0.96, g: 0.28, b: 0.34)
        bodyColor = RGBColor(r: decodedBody.r, g: decodedBody.g, b: decodedBody.b)
        abdomenColor = RGBColor(r: decodedAbdomen.r, g: decodedAbdomen.g, b: decodedAbdomen.b)
        legColor = RGBColor(r: decodedLeg.r, g: decodedLeg.g, b: decodedLeg.b)
        accentColor = RGBColor(r: decodedAccent.r, g: decodedAccent.g, b: decodedAccent.b)
        eyeColor = RGBColor(r: decodedEye.r, g: decodedEye.g, b: decodedEye.b)
        marking = try c.decodeIfPresent(CustomMarking.self, forKey: .marking) ?? .hourglass
        legSilhouette = try c.decodeIfPresent(CustomLegSilhouette.self, forKey: .legSilhouette) ?? .slender
        spritePNGData = try c.decodeIfPresent(Data.self, forKey: .spritePNGData)
        spriteDrawsProceduralLegs = try c.decodeIfPresent(Bool.self, forKey: .spriteDrawsProceduralLegs) ?? true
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
        var preset = try JSONDecoder().decode(CustomSpiderPreset.self, from: data)
        preset.id = UUID()
        if preset.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            preset.name = "Imported Spider"
        }
        return preset
    }

    public static func starterTemplate() -> CustomSpiderPreset {
        CustomSpiderPreset(
            name: "Crimson Widow",
            behaviorSpecies: .radioactiveOrigin,
            bodyColor: RGBColor(r: 0.07, g: 0.07, b: 0.10),
            abdomenColor: RGBColor(r: 0.05, g: 0.05, b: 0.08),
            legColor: RGBColor(r: 0.11, g: 0.11, b: 0.15),
            accentColor: RGBColor(r: 0.94, g: 0.14, b: 0.20),
            eyeColor: RGBColor(r: 1.0, g: 0.28, b: 0.34),
            marking: .hourglass,
            legSilhouette: .slender
        )
    }

    /// Two extra palettes per species, shown after the classic one and any the user saved.
    public static let curatedPalettes: [CustomSpiderPreset] = [
        CustomSpiderPreset(
            id: UUID(uuidString: "10000000-0000-0000-0000-000000000101")!,
            name: "Obsidian Widow",
            behaviorSpecies: .orbWeaver,
            bodyColor: RGBColor(r: 0.05, g: 0.05, b: 0.07),
            abdomenColor: RGBColor(r: 0.04, g: 0.04, b: 0.06),
            legColor: RGBColor(r: 0.08, g: 0.08, b: 0.10),
            accentColor: RGBColor(r: 0.94, g: 0.12, b: 0.18),
            eyeColor: RGBColor(r: 0.98, g: 0.24, b: 0.28),
            marking: .hourglass,
            legSilhouette: .slender
        ),
        CustomSpiderPreset(
            id: UUID(uuidString: "10000000-0000-0000-0000-000000000102")!,
            name: "Gilded Weaver",
            behaviorSpecies: .orbWeaver,
            bodyColor: RGBColor(r: 0.16, g: 0.12, b: 0.08),
            abdomenColor: RGBColor(r: 0.12, g: 0.09, b: 0.06),
            legColor: RGBColor(r: 0.22, g: 0.16, b: 0.09),
            accentColor: RGBColor(r: 0.98, g: 0.78, b: 0.26),
            eyeColor: RGBColor(r: 1.0, g: 0.85, b: 0.42),
            marking: .chevrons,
            legSilhouette: .slender
        ),
        CustomSpiderPreset(
            id: UUID(uuidString: "10000000-0000-0000-0000-000000000201")!,
            name: "Regal Peach",
            behaviorSpecies: .jumpingSpider,
            bodyColor: RGBColor(r: 0.24, g: 0.16, b: 0.13),
            abdomenColor: RGBColor(r: 0.78, g: 0.44, b: 0.32),
            legColor: RGBColor(r: 0.26, g: 0.18, b: 0.14),
            accentColor: RGBColor(r: 0.96, g: 0.90, b: 0.80),
            eyeColor: RGBColor(r: 0.03, g: 0.03, b: 0.04),
            marking: .chevrons,
            legSilhouette: .stocky
        ),
        CustomSpiderPreset(
            id: UUID(uuidString: "10000000-0000-0000-0000-000000000202")!,
            name: "Zebra",
            behaviorSpecies: .jumpingSpider,
            bodyColor: RGBColor(r: 0.22, g: 0.22, b: 0.24),
            abdomenColor: RGBColor(r: 0.18, g: 0.18, b: 0.20),
            legColor: RGBColor(r: 0.26, g: 0.26, b: 0.28),
            accentColor: RGBColor(r: 0.95, g: 0.95, b: 0.94),
            eyeColor: RGBColor(r: 0.03, g: 0.03, b: 0.04),
            marking: .chevrons,
            legSilhouette: .stocky
        ),
        CustomSpiderPreset(
            id: UUID(uuidString: "10000000-0000-0000-0000-000000000301")!,
            name: "Vermilion Seal",
            behaviorSpecies: .inkMinimal,
            bodyColor: RGBColor(r: 0.08, g: 0.08, b: 0.10),
            abdomenColor: RGBColor(r: 0.08, g: 0.08, b: 0.10),
            legColor: RGBColor(r: 0.10, g: 0.10, b: 0.12),
            accentColor: RGBColor(r: 0.88, g: 0.18, b: 0.14),
            eyeColor: RGBColor(r: 0.92, g: 0.22, b: 0.18),
            marking: .cross,
            legSilhouette: .calligraphic
        ),
        CustomSpiderPreset(
            id: UUID(uuidString: "10000000-0000-0000-0000-000000000302")!,
            name: "Indigo Wash",
            behaviorSpecies: .inkMinimal,
            bodyColor: RGBColor(r: 0.12, g: 0.18, b: 0.36),
            abdomenColor: RGBColor(r: 0.10, g: 0.15, b: 0.32),
            legColor: RGBColor(r: 0.14, g: 0.22, b: 0.42),
            accentColor: RGBColor(r: 0.62, g: 0.78, b: 0.98),
            eyeColor: RGBColor(r: 0.78, g: 0.90, b: 1.0),
            marking: .none,
            legSilhouette: .calligraphic
        ),
        CustomSpiderPreset(
            id: UUID(uuidString: "10000000-0000-0000-0000-000000000401")!,
            name: "Toxic Venom",
            behaviorSpecies: .radioactiveOrigin,
            bodyColor: RGBColor(r: 0.06, g: 0.09, b: 0.08),
            abdomenColor: RGBColor(r: 0.05, g: 0.07, b: 0.06),
            legColor: RGBColor(r: 0.08, g: 0.14, b: 0.11),
            accentColor: RGBColor(r: 0.24, g: 0.96, b: 0.46),
            eyeColor: RGBColor(r: 0.44, g: 1.0, b: 0.58),
            marking: .bioSpots,
            legSilhouette: .slender
        ),
        CustomSpiderPreset(
            id: UUID(uuidString: "10000000-0000-0000-0000-000000000402")!,
            name: "Ultraviolet Lab",
            behaviorSpecies: .radioactiveOrigin,
            bodyColor: RGBColor(r: 0.14, g: 0.06, b: 0.26),
            abdomenColor: RGBColor(r: 0.10, g: 0.04, b: 0.20),
            legColor: RGBColor(r: 0.18, g: 0.08, b: 0.34),
            accentColor: RGBColor(r: 0.86, g: 0.24, b: 0.98),
            eyeColor: RGBColor(r: 0.45, g: 0.94, b: 1.0),
            marking: .hourglass,
            legSilhouette: .slender
        ),
        CustomSpiderPreset(
            id: CustomSpiderPreset.symbioteSuitID,
            name: "Symbiote Black",
            behaviorSpecies: .suitSpider,
            bodyColor: RGBColor(r: 0.06, g: 0.06, b: 0.08),
            abdomenColor: RGBColor(r: 0.05, g: 0.05, b: 0.07),
            legColor: RGBColor(r: 0.08, g: 0.08, b: 0.11),
            accentColor: RGBColor(r: 0.96, g: 0.97, b: 1.0),
            eyeColor: RGBColor(r: 0.98, g: 0.99, b: 1.0),
            marking: .suitEmblem,
            legSilhouette: .slender
        ),
        CustomSpiderPreset(
            id: CustomSpiderPreset.stealthCrimsonSuitID,
            name: "Stealth Crimson",
            behaviorSpecies: .suitSpider,
            bodyColor: RGBColor(r: 0.07, g: 0.07, b: 0.09),
            abdomenColor: RGBColor(r: 0.06, g: 0.06, b: 0.08),
            legColor: RGBColor(r: 0.10, g: 0.10, b: 0.13),
            accentColor: RGBColor(r: 0.92, g: 0.12, b: 0.18),
            eyeColor: RGBColor(r: 0.96, g: 0.18, b: 0.22),
            marking: .suitEmblem,
            legSilhouette: .slender
        ),
        CustomSpiderPreset(
            id: CustomSpiderPreset.caveBlockyID,
            name: "Cave",
            behaviorSpecies: .mossback,
            bodyColor: RGBColor(r: 0.11, g: 0.33, b: 0.39),
            abdomenColor: RGBColor(r: 0.09, g: 0.27, b: 0.33),
            legColor: RGBColor(r: 0.10, g: 0.29, b: 0.35),
            accentColor: RGBColor(r: 0.16, g: 0.18, b: 0.20),
            eyeColor: RGBColor(r: 0.96, g: 0.16, b: 0.14),
            marking: .bioSpots,
            legSilhouette: .stocky
        ),
        CustomSpiderPreset(
            id: CustomSpiderPreset.enderBlockyID,
            name: "Ender",
            behaviorSpecies: .mossback,
            bodyColor: RGBColor(r: 0.15, g: 0.13, b: 0.20),
            abdomenColor: RGBColor(r: 0.13, g: 0.11, b: 0.18),
            legColor: RGBColor(r: 0.13, g: 0.11, b: 0.18),
            accentColor: RGBColor(r: 0.68, g: 0.22, b: 0.88),
            eyeColor: RGBColor(r: 0.90, g: 0.32, b: 1.0),
            marking: .bioSpots,
            legSilhouette: .stocky
        )
    ]

    public static let symbioteSuitID = UUID(uuidString: "10000000-0000-0000-0000-000000000501")!
    public static let stealthCrimsonSuitID = UUID(uuidString: "10000000-0000-0000-0000-000000000502")!
    public static let caveBlockyID = UUID(uuidString: "10000000-0000-0000-0000-000000000601")!
    public static let enderBlockyID = UUID(uuidString: "10000000-0000-0000-0000-000000000602")!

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
