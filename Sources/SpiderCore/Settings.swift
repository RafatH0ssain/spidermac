import Foundation

public enum SpiderSpecies: String, CaseIterable, Identifiable, Codable, Sendable {
    case orbWeaver = "orb_weaver"
    case jumpingSpider = "jumping_spider"
    case inkMinimal = "ink_minimal"
    case radioactiveOrigin = "radioactive_origin"
    case suitSpider = "suit_spider"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .orbWeaver: return "Orb Weaver"
        case .jumpingSpider: return "Jumping Spider"
        case .inkMinimal: return "Ink Minimal"
        case .radioactiveOrigin: return "Radioactive Origin"
        case .suitSpider: return "Suit Spider"
        }
    }

    public var subtitle: String {
        switch self {
        case .orbWeaver: return "Intricate corner web & patient hunter"
        case .jumpingSpider: return "Curious, compact & tracks your cursor"
        case .inkMinimal: return "Clean monochrome silhouette"
        case .radioactiveOrigin: return "Iridescent blue-crimson comic origin"
        case .suitSpider: return "Classic red & blue web-slinger palette"
        }
    }

    public var profile: SpeciesProfile {
        switch self {
        case .orbWeaver:
            return SpeciesProfile(
                bodyRadius: 6.5,
                abdomenLength: 10.5,
                abdomenWidth: 8.2,
                legLengthMultiplier: 1.22,
                spokeCount: 8,
                ringCount: 6,
                webRadius: 235,
                walkSpeed: 105,
                sprintSpeed: 245,
                curiosityBias: 0.55,
                shynessBias: 0.60,
                canHop: false,
                prefersHammock: false
            )
        case .jumpingSpider:
            return SpeciesProfile(
                bodyRadius: 7.5,
                abdomenLength: 8.5,
                abdomenWidth: 7.4,
                legLengthMultiplier: 0.86,
                spokeCount: 5,
                ringCount: 3,
                webRadius: 145,
                walkSpeed: 120,
                sprintSpeed: 290,
                curiosityBias: 0.92,
                shynessBias: 0.30,
                canHop: true,
                prefersHammock: true
            )
        case .inkMinimal:
            return SpeciesProfile(
                bodyRadius: 6.2,
                abdomenLength: 9.2,
                abdomenWidth: 7.2,
                legLengthMultiplier: 1.10,
                spokeCount: 7,
                ringCount: 5,
                webRadius: 205,
                walkSpeed: 110,
                sprintSpeed: 250,
                curiosityBias: 0.62,
                shynessBias: 0.50,
                canHop: false,
                prefersHammock: false
            )
        case .radioactiveOrigin:
            return SpeciesProfile(
                bodyRadius: 6.8,
                abdomenLength: 10.8,
                abdomenWidth: 7.8,
                legLengthMultiplier: 1.24,
                spokeCount: 8,
                ringCount: 6,
                webRadius: 240,
                walkSpeed: 132,
                sprintSpeed: 310,
                curiosityBias: 0.82,
                shynessBias: 0.35,
                canHop: true,
                prefersHammock: false
            )
        case .suitSpider:
            return SpeciesProfile(
                bodyRadius: 7.0,
                abdomenLength: 10.2,
                abdomenWidth: 8.0,
                legLengthMultiplier: 1.15,
                spokeCount: 8,
                ringCount: 6,
                webRadius: 245,
                walkSpeed: 135,
                sprintSpeed: 320,
                curiosityBias: 0.85,
                shynessBias: 0.28,
                canHop: true,
                prefersHammock: false
            )
        }
    }
}

public struct SpeciesProfile: Equatable, Sendable {
    public let bodyRadius: Double
    public let abdomenLength: Double
    public let abdomenWidth: Double
    public let legLengthMultiplier: Double
    public let spokeCount: Int
    public let ringCount: Int
    public let webRadius: Double
    public let walkSpeed: Double
    public let sprintSpeed: Double
    public let curiosityBias: Double
    public let shynessBias: Double
    public let canHop: Bool
    public let prefersHammock: Bool
}

public enum HomeCorner: String, CaseIterable, Identifiable, Codable, Sendable {
    case topRight = "top_right"
    case topLeft = "top_left"
    case bottomRight = "bottom_right"
    case bottomLeft = "bottom_left"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .topRight: return "Top Right"
        case .topLeft: return "Top Left"
        case .bottomRight: return "Bottom Right"
        case .bottomLeft: return "Bottom Left"
        }
    }

    public func cornerPoint(in bounds: Rect2) -> Vec2 {
        switch self {
        case .topRight: return Vec2(x: bounds.maxX, y: bounds.maxY)
        case .topLeft: return Vec2(x: bounds.minX, y: bounds.maxY)
        case .bottomRight: return Vec2(x: bounds.maxX, y: bounds.minY)
        case .bottomLeft: return Vec2(x: bounds.minX, y: bounds.minY)
        }
    }

    /// Unit direction pointing inward diagonally from the corner toward the center of the screen.
    public var inwardDiagonal: Vec2 {
        let inv = 1.0 / sqrt(2.0)
        switch self {
        case .topRight: return Vec2(x: -inv, y: -inv)
        case .topLeft: return Vec2(x: inv, y: -inv)
        case .bottomRight: return Vec2(x: -inv, y: inv)
        case .bottomLeft: return Vec2(x: inv, y: inv)
        }
    }

    /// Angle range (start, end) in radians sweeping from one screen edge to the adjacent edge.
    public var sweepAngles: (start: Double, end: Double) {
        switch self {
        case .topRight: return (.pi, 1.5 * .pi)
        case .topLeft: return (1.5 * .pi, 2.0 * .pi)
        case .bottomRight: return (0.5 * .pi, .pi)
        case .bottomLeft: return (0.0, 0.5 * .pi)
        }
    }
}

public struct SpiderSettings: Equatable, Codable, Sendable {
    public var species: SpiderSpecies
    public var homeCorner: HomeCorner
    public var sizeScale: Double
    public var webOpacity: Double
    public var curiosity: Double
    public var autoHideFullscreen: Bool
    public var ambientBugsEnabled: Bool
    public var bugFrequency: Double
    public var interactiveDragEnabled: Bool
    public var isHidden: Bool
    public var isPaused: Bool

    public init(
        species: SpiderSpecies = .orbWeaver,
        homeCorner: HomeCorner = .topRight,
        sizeScale: Double = 1.0,
        webOpacity: Double = 0.72,
        curiosity: Double = 0.65,
        autoHideFullscreen: Bool = true,
        ambientBugsEnabled: Bool = true,
        bugFrequency: Double = 1.0,
        interactiveDragEnabled: Bool = true,
        isHidden: Bool = false,
        isPaused: Bool = false
    ) {
        self.species = species
        self.homeCorner = homeCorner
        self.sizeScale = sizeScale
        self.webOpacity = webOpacity
        self.curiosity = curiosity
        self.autoHideFullscreen = autoHideFullscreen
        self.ambientBugsEnabled = ambientBugsEnabled
        self.bugFrequency = bugFrequency
        self.interactiveDragEnabled = interactiveDragEnabled
        self.isHidden = isHidden
        self.isPaused = isPaused
    }
}

public struct SpiderStats: Equatable, Codable, Sendable {
    public var bugsCaught: Int
    public var strandsSpun: Int
    public var strandsRepaired: Int

    public init(bugsCaught: Int = 0, strandsSpun: Int = 0, strandsRepaired: Int = 0) {
        self.bugsCaught = bugsCaught
        self.strandsSpun = strandsSpun
        self.strandsRepaired = strandsRepaired
    }
}
