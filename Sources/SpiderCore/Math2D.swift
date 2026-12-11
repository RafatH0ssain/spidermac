import Foundation

public struct Vec2: Equatable, Hashable, Codable, Sendable {
    public var x: Double
    public var y: Double

    public static let zero = Vec2(x: 0, y: 0)

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public var lengthSquared: Double {
        x * x + y * y
    }

    public var length: Double {
        sqrt(lengthSquared)
    }

    public var normalized: Vec2 {
        let len = length
        guard len > 1e-9 else { return .zero }
        return Vec2(x: x / len, y: y / len)
    }

    public var angle: Double {
        atan2(y, x)
    }

    public func distance(to other: Vec2) -> Double {
        (self - other).length
    }

    public func distanceSquared(to other: Vec2) -> Double {
        (self - other).lengthSquared
    }

    public func dot(_ other: Vec2) -> Double {
        x * other.x + y * other.y
    }

    public func cross(_ other: Vec2) -> Double {
        x * other.y - y * other.x
    }

    public func rotated(by radians: Double) -> Vec2 {
        let c = cos(radians)
        let s = sin(radians)
        return Vec2(x: x * c - y * s, y: x * s + y * c)
    }

    public func perpendicular() -> Vec2 {
        Vec2(x: -y, y: x)
    }

    public static func fromAngle(_ radians: Double, length: Double = 1.0) -> Vec2 {
        Vec2(x: cos(radians) * length, y: sin(radians) * length)
    }

    public static func lerp(_ a: Vec2, _ b: Vec2, t: Double) -> Vec2 {
        let clamped = Math2D.clamp(t, min: 0, max: 1)
        return Vec2(x: a.x + (b.x - a.x) * clamped, y: a.y + (b.y - a.y) * clamped)
    }

    public static func + (lhs: Vec2, rhs: Vec2) -> Vec2 {
        Vec2(x: lhs.x + rhs.x, y: lhs.y + rhs.y)
    }

    public static func - (lhs: Vec2, rhs: Vec2) -> Vec2 {
        Vec2(x: lhs.x - rhs.x, y: lhs.y - rhs.y)
    }

    public static func * (lhs: Vec2, rhs: Double) -> Vec2 {
        Vec2(x: lhs.x * rhs, y: lhs.y * rhs)
    }

    public static func * (lhs: Double, rhs: Vec2) -> Vec2 {
        Vec2(x: lhs * rhs.x, y: lhs * rhs.y)
    }

    public static func / (lhs: Vec2, rhs: Double) -> Vec2 {
        Vec2(x: lhs.x / rhs, y: lhs.y / rhs)
    }

    public static func += (lhs: inout Vec2, rhs: Vec2) {
        lhs.x += rhs.x
        lhs.y += rhs.y
    }

    public static func -= (lhs: inout Vec2, rhs: Vec2) {
        lhs.x -= rhs.x
        lhs.y -= rhs.y
    }

    public static prefix func - (v: Vec2) -> Vec2 {
        Vec2(x: -v.x, y: -v.y)
    }
}

public struct Rect2: Equatable, Codable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var minX: Double { x }
    public var maxX: Double { x + width }
    public var minY: Double { y }
    public var maxY: Double { y + height }
    public var center: Vec2 { Vec2(x: x + width * 0.5, y: y + height * 0.5) }

    public func contains(_ p: Vec2) -> Bool {
        p.x >= minX && p.x <= maxX && p.y >= minY && p.y <= maxY
    }

    public func clamped(_ p: Vec2, inset: Double = 0) -> Vec2 {
        let xInset = Math2D.clamp(inset, min: 0, max: width * 0.5)
        let yInset = Math2D.clamp(inset, min: 0, max: height * 0.5)
        return Vec2(
            x: Math2D.clamp(p.x, min: minX + xInset, max: maxX - xInset),
            y: Math2D.clamp(p.y, min: minY + yInset, max: maxY - yInset)
        )
    }
}

public enum Math2D {
    public static func clamp(_ value: Double, min lo: Double, max hi: Double) -> Double {
        if hi < lo { return lo }
        return Swift.max(lo, Swift.min(hi, value))
    }

    public static func lerp(_ a: Double, _ b: Double, t: Double) -> Double {
        a + (b - a) * clamp(t, min: 0, max: 1)
    }

    public static func smoothstep(_ t: Double) -> Double {
        let c = clamp(t, min: 0, max: 1)
        return c * c * (3 - 2 * c)
    }

    public static func normalizeAngle(_ angle: Double) -> Double {
        var a = angle.truncatingRemainder(dividingBy: 2.0 * .pi)
        if a > .pi { a -= 2.0 * .pi }
        if a < -.pi { a += 2.0 * .pi }
        return a
    }

    public static func lerpAngle(_ from: Double, _ to: Double, t: Double) -> Double {
        let diff = normalizeAngle(to - from)
        return normalizeAngle(from + diff * clamp(t, min: 0, max: 1))
    }

    /// Shortest squared distance from point `p` to line segment `a`-`b` (no `sqrt`, hot-loop friendly).
    public static func pointToSegmentDistanceSquared(point p: Vec2, a: Vec2, b: Vec2) -> (distanceSquared: Double, closest: Vec2, t: Double) {
        let ab = b - a
        let lenSq = ab.lengthSquared
        if lenSq < 1e-9 {
            return (p.distanceSquared(to: a), a, 0)
        }
        let t = clamp((p - a).dot(ab) / lenSq, min: 0, max: 1)
        let closest = a + ab * t
        return (p.distanceSquared(to: closest), closest, t)
    }

    /// Shortest distance from point `p` to line segment `a`-`b`, plus closest point on segment.
    public static func pointToSegmentDistance(point p: Vec2, a: Vec2, b: Vec2) -> (distance: Double, closest: Vec2, t: Double) {
        let res = pointToSegmentDistanceSquared(point: p, a: a, b: b)
        return (sqrt(res.distanceSquared), res.closest, res.t)
    }

    /// Returns true if segments p1-p2 and q1-q2 intersect.
    public static func segmentsIntersect(_ p1: Vec2, _ p2: Vec2, _ q1: Vec2, _ q2: Vec2) -> Bool {
        let r = p2 - p1
        let s = q2 - q1
        let denom = r.cross(s)
        let qp = q1 - p1
        if abs(denom) < 1e-9 {
            guard abs(qp.cross(r)) < 1e-9 else { return false }
            return max(min(p1.x, p2.x), min(q1.x, q2.x)) <= min(max(p1.x, p2.x), max(q1.x, q2.x)) + 1e-9 &&
                max(min(p1.y, p2.y), min(q1.y, q2.y)) <= min(max(p1.y, p2.y), max(q1.y, q2.y)) + 1e-9
        }
        let t = qp.cross(s) / denom
        let u = qp.cross(r) / denom
        return t >= 0 && t <= 1 && u >= 0 && u <= 1
    }
}
