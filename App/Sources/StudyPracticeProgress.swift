import Foundation
import ProblemEngine
import Review

struct PracticeProgress: Codable {
    static let key = "training.v1"
    static let legacyHistoryKey = "problem-history.v1"
    var history: [ProblemAttempt]
    var reviews: [String: ReviewCard] = [:]
    var homework: Set<String> = []
    var exams: [ExamGoal] = []

    init(history: [ProblemAttempt] = []) {
        self.history = history
    }

    func order(_ templates: [any ProblemTemplate], slot: ReviewSlot, now: Date) -> [any ProblemTemplate] {
        let templateByID = Dictionary(uniqueKeysWithValues: templates.map { ($0.id, $0) })
        let topics = Set(templates.map(\.topic))
        let eligibleSubjects = Set(templates.map(\.subject))
        let catalogueIDs = Set(StudyProblemCatalog.templates.filter { eligibleSubjects.contains($0.subject) }.map(\.id))
        let relevant = history.filter { catalogueIDs.contains($0.templateID) }
        let issued = Dictionary(grouping: relevant, by: \.templateID)
        let completed = relevant.filter { $0.correct != nil && topics.contains($0.topic) }
        let byTopic = Dictionary(grouping: completed, by: \.topic)

        func mastery(_ attempts: [ProblemAttempt]) -> Double {
            Mastery.recentAverage(attempts.compactMap { attempt in
                guard let correct = attempt.correct else { return nil }
                return (attempt.issuedAt, Mastery.score(correct: correct, hints: attempt.hints,
                                                       seconds: attempt.seconds ?? 0, difficulty: attempt.difficulty))
            }, at: now)
        }

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let candidates = templates.map { template in
            let attempts = issued[template.id] ?? []
            let weak = mastery(attempts) * 0.6 + mastery(byTopic[template.topic] ?? []) * 0.4
            var priority = homework.contains(template.id) ? 1.0 : 0
            for goal in exams where goal.subject == template.subject && goal.topic == template.topic {
                let deadline = calendar.startOfDay(for: goal.date)
                if deadline >= today {
                    let days = calendar.dateComponents([.day], from: today, to: deadline).day ?? 0
                    priority += Double(goal.weight) / Double(1 + days)
                }
            }
            return ReviewCandidate(id: template.id, mastery: weak, issues: attempts.count,
                                   due: reviews[template.id]?.due, priority: priority)
        }
        return slot.order(candidates, at: now).compactMap { templateByID[$0] }
    }

    mutating func complete(attemptID: UUID, correct: Bool, hints: Int, at now: Date) -> ProblemAttempt? {
        guard let index = history.firstIndex(where: { $0.id == attemptID && $0.correct == nil }) else { return nil }
        history[index].correct = correct
        history[index].seconds = Int(max(0, now.timeIntervalSince(history[index].issuedAt)))
        history[index].hints = hints
        let attempt = history[index]
        var card = reviews[attempt.templateID] ?? ReviewCard(due: now)
        card.record(quality: correct ? (hints == 0 ? 5 : 3) : 1, at: now)
        reviews[attempt.templateID] = card
        if correct { homework.remove(attempt.templateID) }
        return attempt
    }
}

struct ExamGoal: Codable, Identifiable {
    var id = UUID()
    var subject: ProblemSubject
    var topic: String
    var date: Date
    var weight: Int
}
