import Foundation

public enum MaterialFileKind: String, Codable {
    case pdf, image
}

public enum MaterialBlockKind: String, CaseIterable, Codable, Identifiable {
    case text, heading, definition, theorem, proof, problem, example, ticket
    public var id: String { rawValue }
}

public enum TicketStatus: String, CaseIterable, Codable, Identifiable {
    case notReady, inProgress, learned
    public var id: String { rawValue }
}

public struct MaterialRegion: Codable, Equatable {
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

public struct MaterialAnchor: Codable, Equatable {
    public let page: Int
    public let region: MaterialRegion?

    public init(page: Int, region: MaterialRegion?) {
        self.page = page
        self.region = region
    }
}

public struct MaterialBlock: Identifiable, Codable, Equatable {
    public var id: UUID
    public var text: String
    public var kind: MaterialBlockKind
    public var confidence: Double?
    public var needsReview: Bool
    public var anchors: [MaterialAnchor]
    public var subjectID: UUID
    public var topic: String
    public var answer: String
    public var ticketStatus: TicketStatus
    public var relatedBlockIDs: [UUID]

    public init(
        id: UUID = UUID(), text: String, kind: MaterialBlockKind, confidence: Double? = nil,
        needsReview: Bool = false, anchors: [MaterialAnchor], subjectID: UUID, topic: String = "",
        answer: String = "", ticketStatus: TicketStatus = .notReady, relatedBlockIDs: [UUID] = []
    ) {
        self.id = id
        self.text = text
        self.kind = kind
        self.confidence = confidence
        self.needsReview = needsReview
        self.anchors = anchors
        self.subjectID = subjectID
        self.topic = topic
        self.answer = answer
        self.ticketStatus = ticketStatus
        self.relatedBlockIDs = relatedBlockIDs
    }
}

public struct Material: Identifiable, Equatable {
    public var id: UUID
    public var filename: String
    public var kind: MaterialFileKind
    public var pageCount: Int
    public var original: Data
    public var blocks: [MaterialBlock]
    public internal(set) var revision: Int64 = 0

    public init(
        id: UUID = UUID(), filename: String, kind: MaterialFileKind,
        pageCount: Int, original: Data, blocks: [MaterialBlock]
    ) {
        self.id = id
        self.filename = filename
        self.kind = kind
        self.pageCount = pageCount
        self.original = original
        self.blocks = blocks
    }
}

public struct MaterialSummary: Identifiable, Equatable {
    public let id: UUID
    public let filename: String
    public let kind: MaterialFileKind
    public let pageCount: Int
    public let blocks: [MaterialBlock]
}
