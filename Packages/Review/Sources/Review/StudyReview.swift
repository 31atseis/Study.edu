import Foundation

public struct ReviewCard: Codable, Equatable {
    public private(set) var due: Date
    public private(set) var repetitions = 0
    public private(set) var interval = 0
    public private(set) var ease = 2.5

    public init(due: Date) { self.due = due }

    public mutating func makeDue(at date: Date) {
        due = min(due, date)
    }

    public mutating func record(quality: Int, at date: Date, calendar: Calendar = .current) {
        let quality = max(0, min(5, quality))
        if quality < 3 {
            repetitions = 0
            interval = 1
        } else {
            switch repetitions {
            case 0: interval = 1
            case 1: interval = 6
            default: interval = min(3_650, Int((Double(interval) * ease).rounded()))
            }
            repetitions += 1
        }
        let gap = Double(5 - quality)
        ease = max(1.3, ease + 0.1 - gap * (0.08 + gap * 0.02))
        due = calendar.date(byAdding: .day, value: interval, to: date) ?? date.addingTimeInterval(Double(interval) * 86_400)
    }
}

public enum ReviewSlot: String, Codable, Hashable {
    case weak, repetition, exploration

    private static let cycle: [Self] = [
        .weak, .repetition, .weak, .exploration, .weak, .repetition, .weak, .weak, .weak, .repetition,
        .weak, .exploration, .weak, .repetition, .weak, .weak, .exploration, .weak, .repetition, .weak
    ]

    public static func at(_ index: Int) -> Self { cycle[max(0, index) % cycle.count] }
}

public enum Mastery {
    public static func score(correct: Bool, hints: Int, seconds: Int, difficulty: Int) -> Double {
        guard correct else { return 0 }
        let expected = Double(30 + max(1, min(5, difficulty)) * 25)
        let pace = max(0.35, min(1, expected / Double(max(1, seconds))))
        return max(0.15, pace - Double(max(0, hints)) * 0.12)
    }

    public static func recentAverage(_ scores: [(Date, Double)], at now: Date) -> Double {
        var sum = 0.75
        var mass = 1.5
        for (date, score) in scores.suffix(100) {
            let age = max(0, now.timeIntervalSince(date) / 86_400)
            let weight = pow(0.5, age / 30)
            sum += weight * score
            mass += weight
        }
        return sum / mass
    }
}

public struct ReviewCandidate {
    public let id: String
    public let mastery: Double
    public let issues: Int
    public let due: Date?
    public let priority: Double

    public init(id: String, mastery: Double, issues: Int, due: Date?, priority: Double = 0) {
        self.id = id
        self.mastery = mastery
        self.issues = issues
        self.due = due
        self.priority = priority
    }
}

public extension ReviewSlot {
    func order(_ candidates: [ReviewCandidate], at now: Date) -> [String] {
        let ranked = candidates.map { candidate in
            var bucket = 0
            let score: Double

            switch self {
            case .weak:
                score = candidate.mastery - candidate.priority
            case .repetition:
                if let due = candidate.due, due <= now {
                    score = due.timeIntervalSince(now) / 86_400 - candidate.priority
                } else {
                    bucket = 1
                    score = candidate.mastery - candidate.priority
                }
            case .exploration:
                score = Double(candidate.issues) - candidate.priority
            }

            return (bucket, score, candidate.id)
        }
        return ranked.sorted { ($0.0, $0.1, $0.2) < ($1.0, $1.1, $1.2) }.map(\.2)
    }
}
