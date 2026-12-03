import XCTest
@testable import BoxingFormTrainer

final class PathProgressTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    /// Noon on 2026-12-02 UTC.
    private let now = Date(timeIntervalSince1970: 1_796_212_800)

    private func session(
        _ drill: Drill, score: Int, punches: Int = 40, faults: [FaultCount] = [], daysAgo: Int = 0, minute: Int = 0
    ) -> SessionRecord {
        let start = calendar.date(byAdding: .day, value: -daysAgo, to: now)!.addingTimeInterval(Double(minute) * 60)
        return SessionRecord(
            sessionId: UUID().uuidString, drill: drill, startedAt: start, durationSeconds: 60,
            punchCount: punches, score: score, faults: faults, metrics: [:], coaching: nil
        )
    }

    private func progress(_ sessions: [SessionRecord]) -> PathProgress {
        PathProgress(sessions: sessions, now: now, calendar: calendar)
    }

    func testNoSessionsStartsAtFirstLesson() {
        let p = progress([])
        XCTAssertEqual(p.currentIndex, 0)
        XCTAssertEqual(p.totalXP, 0)
        XCTAssertEqual(p.streak, 0)
        XCTAssertEqual(p.state(of: PathCatalog.lessons[0]), .current)
        XCTAssertEqual(p.state(of: PathCatalog.lessons[1]), .locked)
    }

    func testPassingRoundCompletesOneLessonOnly() {
        // A score of 95 would pass stance-1, -2 and -3, but one round moves one step.
        let p = progress([session(.stanceGuard, score: 95)])
        XCTAssertEqual(p.completed, ["stance-1"])
        XCTAssertEqual(p.currentIndex, 1)
        XCTAssertEqual(p.totalXP, 10 + 9 + 20)
    }

    func testFailedRoundAndWrongDrillDoNotAdvance() {
        let p = progress([
            session(.stanceGuard, score: 40, minute: 0),
            session(.jab, score: 99, minute: 1),
        ])
        XCTAssertEqual(p.currentIndex, 0)
        XCTAssertEqual(p.totalXP, (10 + 4) + (10 + 9))
    }

    func testRoundsReplayOldestFirst() {
        let p = progress([
            session(.stanceGuard, score: 70, minute: 2),
            session(.stanceGuard, score: 60, minute: 1),
        ])
        // 60 passes stance-1; 70 with no hands-low passes stance-2.
        XCTAssertEqual(p.completed, ["stance-1", "stance-2"])
    }

    func testFaultLimitBlocksPass() {
        let lesson = PathCatalog.lessons.first { $0.id == "stance-2" }!
        XCTAssertFalse(lesson.isPassed(score: 90, punchCount: 0, faults: [FaultCount(code: .handsLow, count: 3)]))
        XCTAssertTrue(lesson.isPassed(score: 90, punchCount: 0, faults: [FaultCount(code: .handsLow, count: 2)]))
    }

    func testPunchMinimumBlocksPass() {
        let lesson = PathCatalog.lessons.first { $0.id == "jab-1" }!
        XCTAssertFalse(lesson.isPassed(score: 90, punchCount: 9, faults: []))
        XCTAssertTrue(lesson.isPassed(score: 90, punchCount: 10, faults: []))
    }

    func testStreakCountsConsecutiveDaysIncludingToday() {
        let p = progress([
            session(.jab, score: 50, daysAgo: 0),
            session(.jab, score: 50, daysAgo: 1),
            session(.jab, score: 50, daysAgo: 2),
            session(.jab, score: 50, daysAgo: 4),
        ])
        XCTAssertEqual(p.streak, 3)
        XCTAssertTrue(p.trainedToday)
    }

    func testStreakSurvivesUntilEndOfToday() {
        let p = progress([session(.jab, score: 50, daysAgo: 1), session(.jab, score: 50, daysAgo: 2)])
        XCTAssertEqual(p.streak, 2)
        XCTAssertFalse(p.trainedToday)
    }

    func testStreakBreaksAfterMissedDay() {
        XCTAssertEqual(progress([session(.jab, score: 50, daysAgo: 2)]).streak, 0)
    }

    func testLessonIdsAreUnique() {
        let ids = PathCatalog.lessons.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
    }
}
