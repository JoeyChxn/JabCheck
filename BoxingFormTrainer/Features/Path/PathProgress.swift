import Foundation

/// XP awarded for rounds.
enum XP {
    static let perRound = 10
    static let lessonBonus = 20

    /// 10 for showing up, up to 10 more for the score, plus a bonus for
    /// passing a new lesson.
    static func forRound(score: Int, passedNewLesson: Bool) -> Int {
        perRound + max(0, min(100, score)) / 10 + (passedNewLesson ? lessonBonus : 0)
    }
}

/// Where the user is on the path, worked out from their saved rounds.
///
/// Rounds are replayed oldest first. A round that passes the current lesson
/// completes it and moves the user on, one lesson per round. Rounds of other
/// drills, or that miss the goals, only earn XP and count for the streak.
struct PathProgress: Equatable, Sendable {
    /// IDs of completed lessons.
    let completed: Set<String>
    /// Index into `lessons` of the next lesson to do; equals the count when
    /// the path is finished.
    let currentIndex: Int
    let totalXP: Int
    /// Days in a row with at least one round, ending today or yesterday.
    let streak: Int
    let trainedToday: Bool

    init(
        sessions: [SessionRecord],
        lessons: [Lesson] = PathCatalog.lessons,
        now: Date = .now,
        calendar: Calendar = .current
    ) {
        var completed = Set<String>()
        var index = 0
        var xp = 0
        for session in sessions.sorted(by: { $0.startedAt < $1.startedAt }) {
            var passedNew = false
            if index < lessons.count, lessons[index].isPassed(by: session) {
                completed.insert(lessons[index].id)
                index += 1
                passedNew = true
            }
            xp += XP.forRound(score: session.score, passedNewLesson: passedNew)
        }
        self.completed = completed
        currentIndex = index
        totalXP = xp

        let days = Set(sessions.map { calendar.startOfDay(for: $0.startedAt) })
        let today = calendar.startOfDay(for: now)
        trainedToday = days.contains(today)
        var day = trainedToday ? today : calendar.date(byAdding: .day, value: -1, to: today)!
        var streak = 0
        while days.contains(day) {
            streak += 1
            day = calendar.date(byAdding: .day, value: -1, to: day)!
        }
        self.streak = streak
    }

    enum LessonState { case completed, current, locked }

    func state(of lesson: Lesson, in lessons: [Lesson] = PathCatalog.lessons) -> LessonState {
        if completed.contains(lesson.id) { return .completed }
        if currentIndex < lessons.count, lessons[currentIndex].id == lesson.id { return .current }
        return .locked
    }
}
