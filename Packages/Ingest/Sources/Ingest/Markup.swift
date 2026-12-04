import CoreGraphics
import Foundation

public struct RecognizedLine: Sendable {
    public let text: String
    public let confidence: Double?
    /// A page-relative rectangle in 0...1 coordinates with the origin at the top left.
    public let region: CGRect?

    public init(text: String, confidence: Double? = nil, region: CGRect? = nil) {
        self.text = text
        self.confidence = confidence
        self.region = region
    }
}

public enum Markup {
    private static let rules: [(ImportBlockKind, NSRegularExpression)] = [
        (.definition, prefixPattern(#"определение|definition"#)),
        (.theorem, prefixPattern(#"теорема|лемма|следствие|утверждение|предложение|theorem|lemma|corollary|proposition"#)),
        (.proof, prefixPattern(#"доказательство|proof"#)),
        (.problem, prefixPattern(#"задача|упражнение|задание|problem|exercise|question"#)),
        (.example, prefixPattern(#"пример|example"#)),
        (.ticket, prefixPattern(#"билет|экзаменационный\s+билет|ticket|exam\s+ticket"#)),
        (.heading, prefixPattern(#"глава|раздел|тема|параграф|chapter|section|topic|unit|lecture|лекция"#)),
        (.heading, regex(#"^#{1,6}\s+\S"#)),
    ]
    private static let numberedItem = regex(#"^(?:№\s*\d+(?:\.\d+)*[.)]?|\(\d+\)|\d+(?:\.\d+)*[.)]|\d+\.\d+(?:\.\d+)*)(?:\s|$)"#)

    public static func blocks(from lines: [RecognizedLine], numberedItemsAreProblems: Bool = true) -> [ImportedBlock] {
        var result: [ImportedBlock] = []
        var current = PendingBlock()
        for line in lines {
            let text = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else {
                if let block = current.finish() { result.append(block) }
                current = PendingBlock()
                continue
            }

            let range = NSRange(text.startIndex..., in: text)
            let numbered = numberedItem.firstMatch(in: text, range: range) != nil
            let kind = classify(text, numbered: numbered, numberedItemsAreProblems: numberedItemsAreProblems)
            let startsNewBlock = numbered || kind != .text || current.hasGap(before: line.region)
            if startsNewBlock {
                if let block = current.finish() { result.append(block) }
                current = PendingBlock(kind: kind)
            }
            current.append(text: text, region: line.region, confidence: line.confidence)
            if kind == .heading {
                if let block = current.finish() { result.append(block) }
                current = PendingBlock()
            }
        }
        if let block = current.finish() { result.append(block) }
        return result
    }

    private static func classify(_ text: String, numbered: Bool, numberedItemsAreProblems: Bool) -> ImportBlockKind {
        let range = NSRange(text.startIndex..., in: text)
        if let matching = rules.first(where: { $0.1.firstMatch(in: text, range: range) != nil }) {
            return matching.0
        }

        if numbered { return numberedItemsAreProblems ? .problem : .text }

        let letters = text.filter(\.isLetter)
        if text.count <= 100, letters.count >= 4, letters.allSatisfy(\.isUppercase) {
            return .heading
        }
        return .text
    }

    private static func prefixPattern(_ alternatives: String) -> NSRegularExpression {
        regex("^(?:" + alternatives + #")(?=\s|[.:№#–—-]|$)"#)
    }

    private static func regex(_ pattern: String) -> NSRegularExpression {
        // These patterns are fixed and covered by the markup tests.
        try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    }
}

private struct PendingBlock {
    var kind: ImportBlockKind = .text
    var lines: [String] = []
    var region: CGRect?
    var previousRegion: CGRect?
    var confidence: Double?

    mutating func append(text: String, region: CGRect?, confidence: Double?) {
        lines.append(text)

        if let region {
            self.region = self.region.map { $0.union(region) } ?? region
        }
        previousRegion = region

        if let confidence {
            self.confidence = self.confidence.map { min($0, confidence) } ?? confidence
        }
    }

    func hasGap(before nextRegion: CGRect?) -> Bool {
        guard let previousRegion, let nextRegion else { return false }
        let gap = nextRegion.minY - previousRegion.maxY
        let lineHeight = max(previousRegion.height, nextRegion.height)
        return gap > max(0.017, lineHeight * 1.15)
    }

    func finish() -> ImportedBlock? {
        guard !lines.isEmpty else { return nil }
        return ImportedBlock(text: lines.joined(separator: "\n"), kind: kind, confidence: confidence, region: region)
    }
}
