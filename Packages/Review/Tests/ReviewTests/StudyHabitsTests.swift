import Foundation
import Review
import Testing

struct StudyHabitsTests {
    @Test
    func usesCalendarDaysAndKeepsYesterdayStreak() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let now = Date(timeIntervalSinceReferenceDate: 400_000)
        let score = StudyHabits(completions: [(now.addingTimeInterval(-86_400), 10),
                                              (now.addingTimeInterval(-172_800), 5)], now: now, calendar: calendar)
        #expect(score.streak == 2)
        #expect(score.todayXP == 0)
        #expect(score.xp == 15)
    }

    @Test
    func countdownTracksWallClockAndSupportsPause() {
        let now = Date(timeIntervalSinceReferenceDate: 0)
        var timer = FocusSession()
        timer.start(seconds: 100, at: now)
        timer.pause(at: now.addingTimeInterval(30))
        #expect(timer.remaining(at: now.addingTimeInterval(90)) == 70)
        timer.start(seconds: 70, at: now)
        #expect(timer.remaining(at: now.addingTimeInterval(100)) == 0)
    }

    @Test
    func reopenedTimerUsesOriginalDeadlineAndCannotPauseAfterExpiry() throws {
        let start = Date(timeIntervalSinceReferenceDate: 25)
        var timer = FocusSession()
        timer.start(seconds: 120, at: start)
        let bytes = try JSONEncoder().encode(timer)
        var reopened = try JSONDecoder().decode(FocusSession.self, from: bytes)
        let halfway = start.addingTimeInterval(60)
        #expect(reopened.remaining(at: halfway) == 60)
        let ended = start.addingTimeInterval(150)
        reopened.pause(at: ended)
        #expect(reopened == timer)
        #expect(reopened.remaining(at: ended) == 0)
    }

    @Test
    func todayAddsToStreakAndFutureRecordsDoNotAdvanceIt() {
        let now = Date(timeIntervalSinceReferenceDate: 400_000)
        let metrics = StudyHabits(completions: [(now, 10), (now.addingTimeInterval(-86_400), 5),
                                                (now.addingTimeInterval(5), 10)], now: now)
        #expect(metrics.streak == 2)
        #expect(metrics.todayXP == 10)
        #expect(metrics.xp == 15)
    }
}
