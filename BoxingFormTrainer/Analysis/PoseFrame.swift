import Foundation

/// A 2D point in image space.
///
/// `y` runs from 0 (top of the frame) to 1 (bottom). `x` is scaled by the
/// frame's aspect ratio (width / height), so distances are the same in both
/// directions and angles are not distorted.
struct Point2: Codable, Equatable, Sendable {
    var x: Double
    var y: Double

    static func - (lhs: Point2, rhs: Point2) -> Point2 {
        Point2(x: lhs.x - rhs.x, y: lhs.y - rhs.y)
    }

    func distance(to other: Point2) -> Double {
        hypot(x - other.x, y - other.y)
    }

    static func midpoint(_ a: Point2, _ b: Point2) -> Point2 {
        Point2(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
    }
}

/// Body joints the analyzer uses.
enum Joint: String, CaseIterable, Codable, CodingKeyRepresentable, Sendable {
    case nose
    case leftShoulder, rightShoulder
    case leftElbow, rightElbow
    case leftWrist, rightWrist
    case leftHip, rightHip
    case leftKnee, rightKnee
    case leftAnkle, rightAnkle
}

/// The joints detected in one camera frame.
struct PoseFrame: Codable, Equatable, Sendable {
    var timestamp: TimeInterval
    /// Joints at or above the detector's confidence threshold. The analyzer uses only these.
    var joints: [Joint: Point2]
    /// Vision's confidence for every joint it found, accepted or not (debug data).
    var confidence: [Joint: Double] = [:]
    /// Joints found below the confidence threshold, which the analyzer ignores (debug data).
    var rejected: [Joint: Point2] = [:]

    subscript(_ joint: Joint) -> Point2? { joints[joint] }
}

/// Body side, used to tell the lead hand from the rear hand.
enum Side: Sendable {
    case left, right

    var opposite: Side { self == .left ? .right : .left }

    var shoulder: Joint { self == .left ? .leftShoulder : .rightShoulder }
    var elbow: Joint { self == .left ? .leftElbow : .rightElbow }
    var wrist: Joint { self == .left ? .leftWrist : .rightWrist }
    var hip: Joint { self == .left ? .leftHip : .rightHip }
    var knee: Joint { self == .left ? .leftKnee : .rightKnee }
    var ankle: Joint { self == .left ? .leftAnkle : .rightAnkle }
}

enum Geometry {
    /// The angle at `vertex` between the rays to `a` and `b`, in degrees.
    static func angle(_ a: Point2, _ vertex: Point2, _ b: Point2) -> Double {
        let v1 = a - vertex
        let v2 = b - vertex
        let length = hypot(v1.x, v1.y) * hypot(v2.x, v2.y)
        guard length > 0 else { return 180 }
        let cosine = max(-1, min(1, (v1.x * v2.x + v1.y * v2.y) / length))
        return acos(cosine) * 180 / .pi
    }
}
