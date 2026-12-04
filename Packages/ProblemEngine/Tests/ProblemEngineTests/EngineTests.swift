import Foundation
import ProblemEngine
import Testing

struct EngineTests {
    @Test
    func persistentFingerprintRejectionAndSkeletonFallback() throws {
        let start = Fixture(id: "first", skeleton: "same")
        let alternate = Fixture(id: "second", skeleton: "different")
        let problem = try #require(start.generate(seed: 3, difficulty: 1))
        let history = [ProblemAttempt(problem: problem, issuedAt: .distantPast)]
        let result = try #require(ProblemEngine.issue(
            templates: [start, alternate], difficulty: 1, history: history,
            previousSkeleton: "same", nextSeed: { 3 }
        ))
        #expect(result.problem.templateID == "second")
        #expect(result.attemptsByTemplate == ["first": 50, "second": 1])
        #expect(ProblemEngine.issue(templates: [start], difficulty: 1, history: history, previousSkeleton: nil, nextSeed: { 3 }) == nil)
    }

    @Test
    func answerTypesAndCommonErrors() {
        #expect(AnswerCheck.evaluate("2/4", answer: .rational(1, 2)) == .correct)
        #expect(AnswerCheck.evaluate("  A  B ", answer: .text("a b", normalize: true)) == .correct)
        #expect(AnswerCheck.evaluate("2,1", answer: .set([1, 2])) == .correct)
        #expect(!AnswerCheck.evaluate("2,1", answer: .ordered([1, 2])).isCorrect)
        #expect(AnswerCheck.evaluate("1.002", answer: .real(1, tolerance: 0.003)).isCorrect)
    }

    private struct Fixture: ProblemTemplate {
        let id: String
        let skeleton: String
        let subject = ProblemSubject.calculus
        let topic = "Предел"

        func generate(seed: UInt64, difficulty: Int) -> Problem? {
            Problem(templateID: id, subject: subject, topic: topic, seed: seed, difficulty: difficulty,
                    statementLaTeX: "Задача \(seed)", answer: .integer(2), hints: ["Подсказка"],
                    solutionSteps: [SolutionStep("Ответ: 2", result: .integer(2))],
                    params: ["seed": String(seed)], skeleton: skeleton)
        }
    }
}
