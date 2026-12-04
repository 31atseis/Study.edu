import Foundation

public struct ProofPlan: Codable, Equatable, Identifiable {
    public let id: UUID
    public var title: String
    public var steps: [String]
    public let source: ProofSource?
    public var review: ReviewCard

    public init(title: String = "", steps: [String] = [], source: ProofSource? = nil, due: Date = Date()) {
        id = UUID()
        self.title = title
        self.steps = steps
        self.source = source
        review = ReviewCard(due: due)
    }
}

public struct ProofSource: Codable, Equatable {
    public let blockID: UUID
    public let location: String

    public init(blockID: UUID, location: String) {
        self.blockID = blockID
        self.location = location
    }
}

public enum ProofExercise {
    public static func steps(from source: String) -> [String] {
        let lines = source.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        var groups: [String] = []
        var paragraph: [String] = []
        var closing: String?
        for line in lines {
            let text = line.trimmingCharacters(in: .whitespaces)
            if let delimiter = closing {
                paragraph.append(line)
                if text.hasPrefix(delimiter) { closing = nil }
            } else if text.isEmpty {
                append(paragraph, to: &groups)
                paragraph.removeAll()
            } else {
                paragraph.append(line)
                if text.hasPrefix("```") { closing = "```" }
                if text == "$$" { closing = "$$" }
                if text == "\\[" { closing = "\\]" }
            }
        }
        append(paragraph, to: &groups)
        return groups
    }

    private static func append(_ paragraph: [String], to groups: inout [String]) {
        let text = paragraph.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty { groups.append(text) }
    }

    public static func scrambledOrder<T: RandomNumberGenerator>(count: Int, using random: inout T) -> [Int] {
        let natural = Array(0..<max(0, count))
        guard natural.count > 1 else { return natural }
        let shuffled = natural.shuffled(using: &random)
        return shuffled == natural ? Array(shuffled.dropFirst()) + [natural[0]] : shuffled
    }
}

public struct ExamTicket: Codable, Equatable, Identifiable {
    public let id: UUID
    public let prompt: String
    public let reference: String

    public init(id: UUID, prompt: String, reference: String) {
        self.id = id
        self.prompt = prompt
        self.reference = reference
    }
}

public struct ExamSession: Codable, Equatable, Identifiable {
    public let id: UUID
    public let tickets: [ExamTicket]
    public let deadline: Date
    public private(set) var finishedAt: Date?
    public private(set) var responses: [UUID: String] = [:]

    public init?<T: RandomNumberGenerator>(
        tickets: [ExamTicket], count: Int, minutes: Int, at now: Date, using random: inout T
    ) {
        guard count > 0, (1...180).contains(minutes) else { return nil }
        var seen = Set<UUID>()
        let pool = tickets.filter { seen.insert($0.id).inserted }
        guard pool.count >= count else { return nil }
        self.id = UUID()
        self.tickets = Array(pool.shuffled(using: &random).prefix(count))
        self.deadline = now.addingTimeInterval(Double(minutes * 60))
    }

    public func isFinished(at now: Date) -> Bool {
        finishedAt != nil || now >= deadline
    }

    public func remainingSeconds(at now: Date) -> Int {
        isFinished(at: now) ? 0 : Int(ceil(deadline.timeIntervalSince(now)))
    }

    @discardableResult
    public mutating func record(_ response: String, for ticketID: UUID, at now: Date) -> Bool {
        guard !isFinished(at: now), tickets.contains(where: { $0.id == ticketID }) else { return false }
        responses[ticketID] = response
        return true
    }

    public mutating func finish(at now: Date) {
        if finishedAt == nil { finishedAt = min(now, deadline) }
    }
}
