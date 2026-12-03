import SwiftUI

/// A group of lessons on the path, all for one drill.
struct PathUnit: Identifiable, Hashable, Sendable {
    let id: Int
    let title: String
    let subtitle: String
    let drill: Drill
    let lessons: [Lesson]

    var color: Color {
        switch id {
        case 1: .orange
        case 2: .red
        default: .blue
        }
    }
}

/// One stop on the path: a round of a drill with goals to pass.
struct Lesson: Identifiable, Hashable, Sendable {
    let id: String
    let unitId: Int
    let title: String
    let drill: Drill
    /// Lowest round score that passes.
    let minScore: Int
    /// Fewest punches thrown, for punch drills.
    let minPunches: Int?
    /// At most this many of one mistake.
    let faultLimit: FaultLimit?
    /// The last lesson of a unit.
    var isCheckpoint = false

    struct FaultLimit: Hashable, Sendable {
        let fault: FaultCode
        let max: Int
    }

    struct Goal: Identifiable, Hashable {
        let text: String
        let met: Bool
        var id: String { text }
    }

    var unit: PathUnit { PathCatalog.units.first { $0.id == unitId }! }

    /// The goals, each marked met or not for a finished round.
    func goals(score: Int, punchCount: Int, faults: [FaultCount]) -> [Goal] {
        var goals = [Goal(text: "Score \(minScore) or more", met: score >= minScore)]
        if let minPunches {
            goals.append(Goal(text: "Throw at least \(minPunches) punches", met: punchCount >= minPunches))
        }
        if let faultLimit {
            let count = faults.first { $0.code == faultLimit.fault }?.count ?? 0
            let text = faultLimit.max == 0
                ? "No \"\(faultLimit.fault.title.lowercased())\""
                : "\"\(faultLimit.fault.title)\" \(faultLimit.max) times or fewer"
            goals.append(Goal(text: text, met: count <= faultLimit.max))
        }
        return goals
    }

    /// The goals with nothing filled in yet, for showing before a round.
    var goalDescriptions: [String] {
        goals(score: 0, punchCount: 0, faults: []).map(\.text)
    }

    func isPassed(score: Int, punchCount: Int, faults: [FaultCount]) -> Bool {
        goals(score: score, punchCount: punchCount, faults: faults).allSatisfy(\.met)
    }

    func isPassed(by session: SessionRecord) -> Bool {
        session.drill == drill
            && isPassed(score: session.score, punchCount: session.punchCount, faults: session.faults)
    }

    func isPassed(by summary: SessionSummary) -> Bool {
        summary.drill == drill
            && isPassed(score: summary.score, punchCount: summary.punchCount, faults: summary.faults)
    }
}

/// Every unit and lesson, in path order. Thresholds are first guesses: tune
/// them once you've played through.
enum PathCatalog {
    static let units: [PathUnit] = [
        PathUnit(
            id: 1, title: "Stance & Guard", subtitle: "Build the base everything else sits on",
            drill: .stanceGuard,
            lessons: [
                Lesson(id: "stance-1", unitId: 1, title: "First stance", drill: .stanceGuard,
                       minScore: 50, minPunches: nil, faultLimit: nil),
                Lesson(id: "stance-2", unitId: 1, title: "Hands up", drill: .stanceGuard,
                       minScore: 65, minPunches: nil, faultLimit: .init(fault: .handsLow, max: 2)),
                Lesson(id: "stance-3", unitId: 1, title: "Solid base", drill: .stanceGuard,
                       minScore: 80, minPunches: nil, faultLimit: .init(fault: .lockedKnees, max: 1),
                       isCheckpoint: true),
            ]
        ),
        PathUnit(
            id: 2, title: "The Jab", subtitle: "Your most important punch",
            drill: .jab,
            lessons: [
                Lesson(id: "jab-1", unitId: 2, title: "First jabs", drill: .jab,
                       minScore: 50, minPunches: 10, faultLimit: nil),
                Lesson(id: "jab-2", unitId: 2, title: "Snap it back", drill: .jab,
                       minScore: 65, minPunches: 20, faultLimit: .init(fault: .slowRetraction, max: 3)),
                Lesson(id: "jab-3", unitId: 2, title: "Guard stays home", drill: .jab,
                       minScore: 75, minPunches: 25, faultLimit: .init(fault: .rearHandDrop, max: 2)),
                Lesson(id: "jab-4", unitId: 2, title: "Jab checkpoint", drill: .jab,
                       minScore: 85, minPunches: 30, faultLimit: nil, isCheckpoint: true),
            ]
        ),
        PathUnit(
            id: 3, title: "The 1-2", subtitle: "Jab, then the cross",
            drill: .oneTwo,
            lessons: [
                Lesson(id: "onetwo-1", unitId: 3, title: "First 1-2s", drill: .oneTwo,
                       minScore: 50, minPunches: 10, faultLimit: nil),
                Lesson(id: "onetwo-2", unitId: 3, title: "Full reach", drill: .oneTwo,
                       minScore: 65, minPunches: 20, faultLimit: .init(fault: .noFullExtension, max: 3)),
                Lesson(id: "onetwo-3", unitId: 3, title: "Stay balanced", drill: .oneTwo,
                       minScore: 75, minPunches: 25, faultLimit: .init(fault: .overreaching, max: 2)),
                Lesson(id: "onetwo-4", unitId: 3, title: "1-2 checkpoint", drill: .oneTwo,
                       minScore: 85, minPunches: 30, faultLimit: nil, isCheckpoint: true),
            ]
        ),
    ]

    static let lessons: [Lesson] = units.flatMap(\.lessons)
}
