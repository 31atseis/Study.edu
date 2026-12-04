import Foundation
import CoreGraphics

public enum ImportKind: String, Sendable {
    case pdf, image
}

public enum ImportBlockKind: String, CaseIterable, Identifiable, Sendable {
    case text, heading, definition, theorem, proof, problem, example, ticket

    public var id: String { rawValue }
}

public struct ImportedDocument: Sendable {
    public let original: Data
    public let filename: String
    public let kind: ImportKind
    public let pages: [ImportedPage]

    public init(original: Data, filename: String, kind: ImportKind, pages: [ImportedPage]) {
        self.original = original
        self.filename = filename
        self.kind = kind
        self.pages = pages
    }
}

public struct ImportedPage: Identifiable, Sendable {
    /// The page number starts at 1.
    public let number: Int
    public let blocks: [ImportedBlock]
    /// An OCR failure leaves the page available for manual review.
    public let ocrFailure: String?

    public var id: Int { number }

    public init(number: Int, blocks: [ImportedBlock], ocrFailure: String? = nil) {
        self.number = number
        self.blocks = blocks
        self.ocrFailure = ocrFailure
    }
}

public struct ImportedBlock: Identifiable, Sendable {
    public let id: UUID
    public let text: String
    public let kind: ImportBlockKind
    /// The lowest Vision confidence in this block, or nil for extracted PDF text.
    public let confidence: Double?
    /// A page-relative rectangle in 0...1 coordinates with the origin at the top left.
    public let region: CGRect?

    public var needsReview: Bool {
        (confidence.map { $0 < 0.65 } ?? false)
            || text.unicodeScalars.contains { $0.properties.generalCategory == .privateUse || $0.value == 0xFFFD }
    }

    public init(
        id: UUID = UUID(),
        text: String,
        kind: ImportBlockKind,
        confidence: Double? = nil,
        region: CGRect? = nil
    ) {
        self.id = id
        self.text = text
        self.kind = kind
        self.confidence = confidence
        self.region = region
    }
}
