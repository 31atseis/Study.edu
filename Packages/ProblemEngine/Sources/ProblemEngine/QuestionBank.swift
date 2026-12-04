import Foundation
import MathKit

public struct BankQuestion: Identifiable {
    public let id: UUID
    public let statement: String
    public let topic: String
    public let source: String
    public let importedAnswer: String
    public let needsReview: Bool
    public let fingerprint: String

    public init(id: UUID, statement: String, topic: String, source: String, importedAnswer: String, needsReview: Bool = false) {
        self.id = id
        self.statement = statement
        self.topic = topic
        self.source = source
        self.importedAnswer = importedAnswer
        self.needsReview = needsReview
        fingerprint = Problem.makeFingerprint(templateID: "study.imported-problem.v1", params: [:], statement: statement)
    }
}

public struct BankDetails: Codable, Equatable {
    public var difficulty: Int
    public var answer: String?
    public var solution: String

    public init(difficulty: Int = 3, answer: String? = nil, solution: String = "") {
        self.difficulty = difficulty
        self.answer = answer
        self.solution = solution
    }
}

public enum BankResult: String, Codable, Equatable {
    case solved, unsolved, assisted
}

public struct BankAttempt: Identifiable, Codable, Equatable {
    public let id: UUID
    public let questionID: UUID
    public let fingerprint: String
    public let issuedAt: Date
    public let seed: UInt64
    public fileprivate(set) var result: BankResult?
    public fileprivate(set) var seconds: Int?
    public var hints: Int { result == .assisted ? 1 : 0 }
}

public struct QuestionBank: Codable {
    public private(set) var details: [UUID: BankDetails] = [:]
    public private(set) var attempts: [BankAttempt] = []

    public init() {}

    public mutating func setDetails(_ draft: BankDetails, for questionID: UUID) {
        var normalized = draft
        normalized.difficulty = min(5, max(1, normalized.difficulty))
        details[questionID] = normalized
    }

    public mutating func issue(
        from questions: [BankQuestion], seed: UInt64, at now: Date
    ) -> (BankQuestion, BankAttempt)? {
        var used = Set(attempts.map(\.fingerprint))
        let eligible = questions.filter { used.insert($0.fingerprint).inserted }
        guard !eligible.isEmpty else { return nil }

        var random = ProblemRandom(seed: seed)
        let selected = eligible[random.int(0...(eligible.count - 1))]
        let attempt = BankAttempt(
            id: UUID(), questionID: selected.id, fingerprint: selected.fingerprint,
            issuedAt: now, seed: seed, result: nil, seconds: nil
        )
        attempts.append(attempt)
        return (selected, attempt)
    }

    @discardableResult
    public mutating func finish(attemptID: UUID, result: BankResult, at now: Date) -> Bool {
        guard let index = attempts.firstIndex(where: { $0.id == attemptID && $0.result == nil }) else { return false }
        attempts[index].result = result
        attempts[index].seconds = Int(max(0, now.timeIntervalSince(attempts[index].issuedAt)))
        return true
    }

    public func status(for question: BankQuestion) -> BankAttempt? {
        attempts.last { $0.fingerprint == question.fingerprint }
    }
}

public enum BankAnswerCheck {
    public static func evaluate(_ raw: String, expected: String) -> AnswerCheck? {
        let target = expected.trimmingCharacters(in: .whitespacesAndNewlines)
        let input = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !target.isEmpty else { return nil }
        if input == target { return .correct }
        if let fraction = MathParser.rational(target) {
            return AnswerCheck.evaluate(input, answer: .rational(fraction.numerator, fraction.denominator))
        }
        if let rows = MathParser.matrix(target), rows.count > 1 {
            return AnswerCheck.evaluate(input, answer: .matrix(rows))
        }
        if let vector = MathParser.vector(target), vector.count > 1 {
            return AnswerCheck.evaluate(input, answer: .vector(vector))
        }
        if target.contains("x"), MathParser.expression(target) != nil {
            return AnswerCheck.evaluate(input, answer: .expression(target))
        }
        return .incorrect("Ответ не совпал с эталоном.")
    }
}
