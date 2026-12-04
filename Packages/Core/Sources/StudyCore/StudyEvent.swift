import Foundation

public struct StudyEvent: Identifiable, Codable, Equatable {
    public let id: UUID
    public let timestamp: Date
    public let category: String
    public let level: String
    public let message: String
    public let details: [String: String]

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        category: String,
        level: String,
        message: String,
        details: [String: String] = [:]
    ) {
        self.id = id
        self.timestamp = timestamp
        self.category = category
        self.level = level
        self.message = message
        self.details = details
    }
}

public protocol StudyEventStore {
    func appendEvent(_ event: StudyEvent) throws
    func events() throws -> [StudyEvent]
}
