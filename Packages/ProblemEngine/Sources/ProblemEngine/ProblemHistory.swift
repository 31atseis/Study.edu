import Foundation

public struct ProblemAttempt: Codable, Equatable, Identifiable {
    public let id: UUID
    public let fingerprint: String
    public let templateID: String
    public let topic: String
    public let skeleton: String
    public let seed: UInt64
    public let difficulty: Int
    public let issuedAt: Date
    public var correct: Bool?
    public var seconds: Int?
    public var hints: Int

    public init(problem: Problem, issuedAt: Date) {
        id = UUID()
        fingerprint = problem.fingerprint
        templateID = problem.templateID
        topic = problem.topic
        skeleton = problem.skeleton
        seed = problem.seed
        difficulty = problem.difficulty
        self.issuedAt = issuedAt
        hints = 0
    }
}

public struct ProblemIssue {
    public let problem: Problem
    public let attempt: ProblemAttempt
    public let attemptsByTemplate: [String: Int]
}

public enum ProblemEngine {
    public static func issue(
        templates: [any ProblemTemplate], difficulty: Int, history: [ProblemAttempt],
        previousSkeleton: String?, now: Date = Date(), nextSeed: () -> UInt64 = systemSeed
    ) -> ProblemIssue? {
        let issued = Set(history.map(\.fingerprint))
        var counts: [String: Int] = [:]
        for template in templates where template.difficulties.contains(difficulty) {
            for attempt in 1...50 {
                counts[template.id] = attempt
                let seed = nextSeed()
                guard let problem = template.generate(seed: seed, difficulty: difficulty),
                      problem.skeleton != previousSkeleton, !issued.contains(problem.fingerprint) else { continue }
                return ProblemIssue(problem: problem, attempt: ProblemAttempt(problem: problem, issuedAt: now), attemptsByTemplate: counts)
            }
        }
        return nil
    }

    public static func systemSeed() -> UInt64 {
        var random = SystemRandomNumberGenerator()
        return random.next()
    }
}
