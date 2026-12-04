import Foundation

public enum IeltsSection: String, Codable, CaseIterable, Identifiable {
    case listening = "Listening", reading = "Reading", writing = "Writing", speaking = "Speaking"
    public var id: String { rawValue }
    public var objective: Bool { self == .listening || self == .reading }

    public func minutes(paperListening: Bool = false, speakingMinutes: Int = 14) -> Int {
        switch self {
        case .listening: return paperListening ? 40 : 30
        case .reading, .writing: return 60
        case .speaking: return min(14, max(11, speakingMinutes))
        }
    }
}

public enum IeltsTrack: String, Codable, CaseIterable, Identifiable {
    case academic = "Academic", general = "General Training"
    public var id: String { rawValue }
}

public enum IeltsBands {
    private static let listening = [11, 13, 16, 18, 23, 26, 30, 32, 35, 37, 39]
    private static let academicReading = [4, 6, 8, 10, 13, 15, 19, 23, 27, 30, 33, 35, 37, 39]
    private static let generalReading = [9, 12, 15, 19, 23, 27, 30, 32, 34, 36, 37, 39, 40]

    public struct Row: Identifiable {
        public let minimum: Int
        public let maximum: Int
        public let band: Double
        public var id: Int { minimum }
    }

    public static func rows(section: IeltsSection, track: IeltsTrack) -> [Row] {
        let scores = (0...40).compactMap { raw in
            estimate(raw: raw, section: section, track: track).map { (raw, $0) }
        }
        let grouped = Dictionary(grouping: scores, by: { $0.1 })
        return grouped.compactMap { band, group in
            guard let first = group.first, let last = group.last else { return nil }
            return Row(minimum: first.0, maximum: last.0, band: band)
        }.sorted { $0.minimum > $1.minimum }
    }

    public static func estimate(raw: Int, section: IeltsSection, track: IeltsTrack) -> Double? {
        guard (0...40).contains(raw), section.objective else { return nil }
        let thresholds = section == .listening ? listening : track == .academic ? academicReading : generalReading
        guard let index = thresholds.lastIndex(where: { raw >= $0 }) else { return nil }
        let firstBand = section == .listening ? 4.0 : track == .academic ? 2.5 : 3.0
        return firstBand + Double(index) / 2
    }
}

public struct IeltsQuestion: Codable, Equatable, Identifiable {
    public let id: UUID
    public var prompt: String
    public var acceptedAnswers: [String]

    public init(prompt: String, acceptedAnswers: [String] = []) {
        id = UUID()
        self.prompt = prompt
        self.acceptedAnswers = acceptedAnswers
    }

    public func matches(_ response: String) -> Bool {
        func normalized(_ value: String) -> String {
            value.precomposedStringWithCanonicalMapping.lowercased()
                .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        let input = normalized(response)
        return !input.isEmpty && acceptedAnswers.contains { normalized($0) == input }
    }
}

public struct IeltsSet: Codable, Equatable, Identifiable {
    public let id: UUID
    public var title: String
    public var section: IeltsSection
    public var track: IeltsTrack
    public var material: String
    public var questions: [IeltsQuestion]

    public init(id: UUID = UUID(), title: String = "", section: IeltsSection, track: IeltsTrack,
                material: String = "", questions: [IeltsQuestion] = []) {
        self.id = id
        self.title = title
        self.section = section
        self.track = track
        self.material = material
        self.questions = questions
    }

    public var isValid: Bool {
        let maximum = section.objective ? 40 : section == .writing ? 2 : 3
        return !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            (1...maximum).contains(questions.count) &&
            questions.allSatisfy { !$0.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }
}

public struct IeltsAttempt: Codable, Equatable, Identifiable {
    public let id: UUID
    public let exercise: IeltsSet
    public let deadline: Date
    public private(set) var closed = false
    public private(set) var responses: [UUID: String] = [:]

    public init?(exercise: IeltsSet, minutes: Int, now: Date) {
        guard exercise.isValid, (1...60).contains(minutes) else { return nil }
        id = UUID()
        self.exercise = exercise
        deadline = now.addingTimeInterval(Double(minutes * 60))
    }

    public func finished(at now: Date) -> Bool { closed || now >= deadline }

    public func remaining(at now: Date) -> Int {
        finished(at: now) ? 0 : Int(ceil(deadline.timeIntervalSince(now)))
    }

    public mutating func record(_ response: String, for id: UUID, at now: Date) {
        if !finished(at: now), exercise.questions.contains(where: { $0.id == id }) {
            responses[id] = response
        }
    }

    public mutating func finish() { closed = true }

    public var keyedCount: Int { exercise.questions.filter { !$0.acceptedAnswers.isEmpty }.count }

    public var correct: Int {
        exercise.questions.filter { $0.matches(responses[$0.id] ?? "") }.count
    }

    public var band: Double? {
        guard keyedCount == 40 else { return nil }
        return IeltsBands.estimate(raw: correct, section: exercise.section, track: exercise.track)
    }
}
