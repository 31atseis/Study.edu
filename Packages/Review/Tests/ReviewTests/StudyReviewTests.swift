import Foundation
import Review
import Testing

struct StudyReviewTests {
    @Test
    func exactSessionMix() {
        let counts = Dictionary(grouping: (0..<40).map(ReviewSlot.at), by: { $0 }).mapValues(\.count)
        #expect(counts == [.weak: 24, .repetition: 10, .exploration: 6])
    }

    @Test
    func sm2SchedulesAndRestarts() {
        let first = Date(timeIntervalSinceReferenceDate: 0)
        var card = ReviewCard(due: first)
        card.record(quality: 5, at: first)
        #expect(card.interval == 1)
        card.record(quality: 5, at: card.due)
        #expect(card.interval == 6)
        card.makeDue(at: first)
        #expect(card.due == first)
        #expect(card.repetitions == 2)
        card.record(quality: 1, at: card.due)
        #expect(card.interval == 1)
        #expect(card.repetitions == 0)
    }

    @Test
    func weakRecentAttemptOutweighsOldSuccess() {
        let now = Date()
        let old = now.addingTimeInterval(-86_400 * 90)
        #expect(Mastery.recentAverage([(old, 1), (now, 0)], at: now) < 0.5)
        #expect(Mastery.score(correct: true, hints: 0, seconds: 15, difficulty: 2) >
                Mastery.score(correct: true, hints: 2, seconds: 120, difficulty: 2))
    }

    @Test
    func ranksWeakDueAndNewTemplatesAndBreaksTiesDeterministically() {
        let now = Date()
        let candidates = [
            ReviewCandidate(id: "familiar", mastery: 0.9, issues: 8, due: now.addingTimeInterval(-86_400)),
            ReviewCandidate(id: "weak", mastery: 0.2, issues: 3, due: now.addingTimeInterval(86_400)),
            ReviewCandidate(id: "newB", mastery: 0.5, issues: 0, due: nil),
            ReviewCandidate(id: "newA", mastery: 0.5, issues: 0, due: nil)
        ]
        #expect(ReviewSlot.weak.order(candidates, at: now) == ["weak", "newA", "newB", "familiar"])
        #expect(ReviewSlot.repetition.order(candidates, at: now) == ["familiar", "weak", "newA", "newB"])
        #expect(ReviewSlot.exploration.order(candidates, at: now) == ["newA", "newB", "weak", "familiar"])
    }

    @Test
    func fallsBackToWeakTopicsWhenNoReviewIsDueAndAccountsForExamPriority() {
        let now = Date()
        let candidates = [
            ReviewCandidate(id: "weak", mastery: 0.25, issues: 2, due: nil),
            ReviewCandidate(id: "exam", mastery: 0.7, issues: 5, due: now.addingTimeInterval(600), priority: 1)
        ]
        #expect(ReviewSlot.repetition.order(candidates, at: now) == ["exam", "weak"])
    }
}
