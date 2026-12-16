import Foundation

public enum WeavePhase: Equatable, Sendable {
    case movingToStart
    case spinningToEnd
    case pause(Double)
}

public enum PeekPhase: Equatable, Sendable {
    case dartingOut
    case hidden
    case peekingBack
}

public enum WallClimbPhase: Equatable, Sendable {
    case walking
    case climbing
    case pausing(Double)
    case falling
    case landing(Double)
    case returning
}

public enum WindowPatrolPhase: Equatable, Sendable {
    case descending(anchor: Vec2, landing: Vec2)
    case walking(targetX: Double, y: Double, minX: Double, maxX: Double, passesLeft: Int)
    case pausing(timer: Double, minX: Double, maxX: Double, y: Double, passesLeft: Int)
    case returning(anchor: Vec2)
}

public struct SpiderDisplayPose: Equatable, Sendable {
    public var position: Vec2
    public var heading: Double
    public var abdomenAngle: Double
    public var lookTarget: Vec2
    public var hopOffset: Double
    public var legs: [SpiderLeg]
    public var headTilt: Double
    public var eyeSquint: Double
    public var fangSpread: Double
    public var palpActivity: Double
    public var palpPhase: Double
}

public enum SpiderActivity: Equatable, Sendable {
    case weaving(strandId: Int, isRepair: Bool, phase: WeavePhase)
    case perched
    case grooming(timer: Double)
    case waving(timer: Double)
    case menuBarPeeking(edgePos: Vec2, timer: Double, emerging: Bool)
    case peeking(edgePos: Vec2, timer: Double, phase: PeekPhase)
    case roaming(target: Vec2)
    case silkPatrol(target: Vec2)
    case leaping(start: Vec2, target: Vec2, progress: Double, duration: Double, arcHeight: Double)
    case investigating(target: Vec2, timer: Double)
    case stalking(target: Vec2, hopCooldown: Double)
    case fleeing(timer: Double)
    case hunting(bugId: Int, wrapProgress: Double)
    case pouncing(bugId: Int, start: Vec2, target: Vec2, progress: Double, duration: Double, arcHeight: Double, hitCount: Int)
    /// `carry` is the time left to haul the prey home before eating it on the spot.
    case feeding(bugId: Int, carry: Double, progress: Double)
    case chomping(timer: Double)
    case wallClimbing(edge: Vec2, top: Vec2, returnPoint: Vec2, phase: WallClimbPhase)
    case rappelling(anchor: Vec2, targetY: Double, returning: Bool)
    case windowPatrol(phase: WindowPatrolPhase)
    case webZipping(target: Vec2)
    case pendulumSwing(anchor: Vec2, ropeLength: Double, timer: Double)
    case dangling(anchor: Vec2)
    /// A breather between the jumps and web pulls that take it home. `legs` counts them.
    case homing(rest: Double, legs: Int)
    case sleeping
}

public struct VenomProjectile: Equatable, Sendable {
    public var position: Vec2
    public var velocity: Vec2
    public var target: Vec2
    public var life: Double
}

public struct VenomSplatter: Equatable, Sendable {
    public var position: Vec2
    public let radius: Double
    public var life: Double
    public let maxLife: Double
}

public struct InkRipple: Equatable, Sendable {
    public var position: Vec2
    public var radius: Double
    public let maxRadius: Double
    public var life: Double
    public let maxLife: Double

    public init(position: Vec2, radius: Double, maxRadius: Double, life: Double, maxLife: Double) {
        self.position = position
        self.radius = radius
        self.maxRadius = maxRadius
        self.life = life
        self.maxLife = maxLife
    }
}

public struct EnderParticle: Equatable, Sendable {
    public var position: Vec2
    public var velocity: Vec2
    public let size: Double
    public let shade: Int
    public var life: Double
    public let maxLife: Double
}

public enum SuitVariant: Equatable, Sendable {
    case classic
    case symbiote
    case stealth
}

public struct IsotopeMote: Equatable, Sendable {
    public var position: Vec2
    public var velocity: Vec2
    public let radius: Double
    public var life: Double
    public let maxLife: Double
}
