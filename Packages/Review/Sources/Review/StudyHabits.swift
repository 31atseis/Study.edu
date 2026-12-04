import Foundation

public struct StudyHabits: Equatable {
    public let xp: Int
    public let todayXP: Int
    public let streak: Int

    public init(completions: [(Date, Int)], now: Date, calendar: Calendar = .current) {
        let completed = completions.filter { $0.0 <= now && $0.1 > 0 }
        let today = calendar.startOfDay(for: now)
        let dates = Set(completed.map { calendar.startOfDay(for: $0.0) })
        xp = completed.reduce(0) { $0 + $1.1 }
        todayXP = completed.filter { calendar.isDate($0.0, inSameDayAs: today) }.reduce(0) { $0 + $1.1 }
        var cursor = dates.contains(today) ? today : calendar.date(byAdding: .day, value: -1, to: today) ?? today
        var length = 0
        while dates.contains(cursor) {
            length += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: cursor), previous < cursor else { break }
            cursor = previous
        }
        streak = length
    }
}

public struct FocusSession: Codable, Equatable {
    public var deadline: Date?
    public var pausedSeconds: Int?
    public var intervalSeconds: Int?

    public init(deadline: Date? = nil, pausedSeconds: Int? = nil) {
        self.deadline = deadline
        self.pausedSeconds = pausedSeconds
    }

    public func remaining(at now: Date) -> Int {
        if let deadline { return max(0, Int(ceil(deadline.timeIntervalSince(now)))) }
        return max(0, pausedSeconds ?? 0)
    }

    public mutating func pause(at now: Date) {
        let seconds = remaining(at: now)
        guard deadline != nil, seconds > 0 else { return }
        pausedSeconds = seconds
        deadline = nil
    }

    public mutating func start(seconds: Int, at now: Date) {
        if pausedSeconds == nil { intervalSeconds = max(0, seconds) }
        deadline = now.addingTimeInterval(Double(max(0, seconds)))
        pausedSeconds = nil
    }
}
