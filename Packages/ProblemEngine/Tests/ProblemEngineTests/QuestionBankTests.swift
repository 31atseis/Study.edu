import Foundation
import ProblemEngine
import Testing

struct QuestionBankTests {
    @Test
    func importedDuplicatesShareHistoryAndRemainExcludedAfterReopening() throws {
        let first = question("Найди\n x")
        let same = question("Найди x", source: "другой файл")
        let second = question("Вычисли значение ряда")
        let now = Date()
        var bank = QuestionBank()
        bank.setDetails(BankDetails(difficulty: 9, answer: "1/2", solution: "Решение"), for: first.id)
        let draw = bank.issue(from: [first, same], seed: 1, at: now)
        let offered = try #require(draw)
        #expect(offered.0.id == first.id)
        let completed = bank.finish(attemptID: offered.1.id, result: .assisted, at: now.addingTimeInterval(31))
        let repeated = bank.finish(attemptID: offered.1.id, result: .solved, at: now)
        #expect(completed)
        #expect(!repeated)
        let bytes = try JSONEncoder().encode(bank)
        var reopened = try JSONDecoder().decode(QuestionBank.self, from: bytes)
        #expect(reopened.details[first.id]?.difficulty == 5)
        #expect(reopened.details[first.id]?.solution == "Решение")
        #expect(reopened.status(for: same)?.seconds == 31)
        #expect(reopened.status(for: same)?.seed == 1)
        #expect(reopened.status(for: same)?.hints == 1)
        let next = reopened.issue(from: [same, second], seed: 1, at: now)
        let exhausted = reopened.issue(from: [first, same, second], seed: 1, at: now)
        #expect(next?.0.id == second.id)
        #expect(exhausted == nil)
    }

    @Test
    func supportsRationalEquivalentAnswersAndOptionalSelfAssessment() {
        #expect(BankAnswerCheck.evaluate("2/4", expected: "1/2") == .correct)
        #expect(BankAnswerCheck.evaluate(" 5 ", expected: "  ") == nil)
        #expect(BankAnswerCheck.evaluate("ABC", expected: "abc")?.isCorrect == false)
    }

    private func question(_ statement: String, source: String = "материал") -> BankQuestion {
        BankQuestion(id: UUID(), statement: statement, topic: "Тема", source: source, importedAnswer: "")
    }
}
