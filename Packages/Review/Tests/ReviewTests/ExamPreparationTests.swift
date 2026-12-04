import Foundation
import Review
import Testing

struct ExamPreparationTests {
    @Test
    func importedProofKeepsMultilineFormulasAndCodeTogether() {
        let source = "Идея\r\n\r\n$$\r\nx + y\r\n\r\n= z\r\n$$\r\n\r\n```\r\nf(x)\r\n\r\ng(x)\r\n```\r\n\r\nВывод"
        #expect(ProofExercise.steps(from: source) == ["Идея", "$$\nx + y\n\n= z\n$$", "```\nf(x)\n\ng(x)\n```", "Вывод"])
        var random = FixtureRandom(seed: 10)
        let order = ProofExercise.scrambledOrder(count: 4, using: &random)
        #expect(order.sorted() == [0, 1, 2, 3])
        #expect(order != [0, 1, 2, 3])
    }

    @Test
    func proofRetainsSourceAndReviewDateAfterReopening() throws {
        let now = Date(timeIntervalSinceReferenceDate: 25)
        let source = ProofSource(blockID: UUID(), location: "Конспект · стр. 4")
        var proof = ProofPlan(title: "Теорема", steps: ["Идея", "Аргумент", "Вывод"], source: source, due: now)
        proof.review.record(quality: 4, at: now)
        let restored = try JSONDecoder().decode(ProofPlan.self, from: JSONEncoder().encode(proof))
        #expect(restored == proof)
        #expect(restored.source == source)
        #expect(restored.review.due > now)
    }

    @Test
    func randomizedExamKeepsDistinctTicketsAndPreservesSeparateAnswers() throws {
        let now = Date(timeIntervalSinceReferenceDate: 25)
        let first = ExamTicket(id: UUID(), prompt: "Вопрос А", reference: "Эталон А")
        let second = ExamTicket(id: UUID(), prompt: "Вопрос Б", reference: "Эталон Б")
        var random = FixtureRandom(seed: 42)
        let created = ExamSession(tickets: [first, second, first], count: 2, minutes: 5, at: now, using: &random)
        var exam = try #require(created)
        let unavailable = ExamSession(tickets: [first, second, first], count: 3, minutes: 5, at: now, using: &random)
        #expect(unavailable == nil)
        #expect(Set(exam.tickets.map(\.id)) == [first.id, second.id])
        let firstSaved = exam.record("Ответ А", for: first.id, at: now)
        let secondSaved = exam.record("Ответ Б", for: second.id, at: now)
        #expect(firstSaved && secondSaved)
        let reopened = try JSONDecoder().decode(ExamSession.self, from: JSONEncoder().encode(exam))
        #expect(reopened.responses == [first.id: "Ответ А", second.id: "Ответ Б"])
        #expect(reopened.remainingSeconds(at: now.addingTimeInterval(250)) == 50)
    }

    @Test
    func deadlineAndEarlyFinishBothFreezeResponses() throws {
        let now = Date(timeIntervalSinceReferenceDate: 25)
        let ticket = ExamTicket(id: UUID(), prompt: "Вопрос", reference: "")
        var random = FixtureRandom(seed: 6)
        let created = ExamSession(tickets: [ticket], count: 1, minutes: 5, at: now, using: &random)
        var exam = try #require(created)
        let lateAnswerAccepted = exam.record("Опоздал", for: ticket.id, at: exam.deadline)
        #expect(!lateAnswerAccepted)
        #expect(exam.isFinished(at: exam.deadline))
        let submittedAt = now.addingTimeInterval(40)
        exam.finish(at: submittedAt)
        exam.finish(at: now.addingTimeInterval(60))
        let afterSubmissionAccepted = exam.record("Опоздал", for: ticket.id, at: now.addingTimeInterval(50))
        #expect(!afterSubmissionAccepted)
        #expect(exam.finishedAt == submittedAt)
    }

    private struct FixtureRandom: RandomNumberGenerator {
        var seed: UInt64

        mutating func next() -> UInt64 {
            seed = seed &* 2_862_933_555_777_941_757 &+ 3_037_000_493
            return seed
        }
    }
}
