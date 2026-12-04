import CryptoKit
import Foundation

public enum ProblemSubject: String, Codable, CaseIterable {
    case linearAlgebra, calculus, discrete, c, algorithms, cyber

    public var title: String {
        switch self {
        case .linearAlgebra: return "Линейная алгебра"
        case .calculus: return "Математический анализ"
        case .discrete: return "Дискретная математика"
        case .c: return "Язык C"
        case .algorithms: return "Алгоритмы и структуры данных"
        case .cyber: return "Информационная безопасность и CTF"
        }
    }
}

public enum Answer: Codable, Equatable {
    case integer(Int)
    case rational(Int, Int)
    case real(Double, tolerance: Double)
    case vector([Int])
    case matrix([[Int]])
    case expression(String)
    case choice(String)
    case text(String, normalize: Bool)
    case set([Int])
    case ordered([Int])
    case boolean(Bool)

    public var display: String {
        switch self {
        case let .integer(value): return String(value)
        case let .rational(n, d): return d == 1 ? String(n) : "\(n)/\(d)"
        case let .real(value, _): return String(value)
        case let .vector(values), let .ordered(values), let .set(values):
            return values.map(String.init).joined(separator: ", ")
        case let .matrix(rows): return rows.map { $0.map(String.init).joined(separator: ", ") }.joined(separator: "; ")
        case let .expression(value), let .choice(value), let .text(value, _): return value
        case let .boolean(value): return value ? "да" : "нет"
        }
    }

    public var answerType: String {
        switch self {
        case .integer: return "integer"
        case .rational: return "rational"
        case .real: return "realWithTolerance"
        case .vector: return "vector"
        case .matrix: return "matrix"
        case .expression: return "expression"
        case .choice: return "choiceSingle"
        case .text: return "string"
        case .set: return "set"
        case .ordered: return "orderedList"
        case .boolean: return "boolean"
        }
    }
}

public struct SolutionStep: Codable, Equatable {
    public let latex: String
    public let result: Answer?

    public init(_ latex: String, result: Answer? = nil) {
        self.latex = latex
        self.result = result
    }
}

public struct Problem: Identifiable, Codable, Equatable {
    public let templateID: String
    public let subject: ProblemSubject
    public let topic: String
    public let seed: UInt64
    public let difficulty: Int
    public let statementLaTeX: String
    public let answer: Answer
    public let hints: [String]
    public let solutionSteps: [SolutionStep]
    public let params: [String: String]
    public let skeleton: String
    public let commonErrors: [String: String]
    public let fingerprint: String
    public var id: String { fingerprint }
    public var answerType: String { answer.answerType }

    public init(
        templateID: String, subject: ProblemSubject, topic: String, seed: UInt64, difficulty: Int,
        statementLaTeX: String, answer: Answer, hints: [String], solutionSteps: [SolutionStep],
        params: [String: String], skeleton: String, commonErrors: [String: String] = [:]
    ) {
        self.templateID = templateID
        self.subject = subject
        self.topic = topic
        self.seed = seed
        self.difficulty = difficulty
        self.statementLaTeX = statementLaTeX
        self.answer = answer
        self.hints = hints
        self.solutionSteps = solutionSteps
        self.params = params
        self.skeleton = skeleton
        self.commonErrors = commonErrors
        fingerprint = Self.makeFingerprint(templateID: templateID, params: params, statement: statementLaTeX)
    }

    static func makeFingerprint(templateID: String, params: [String: String], statement: String) -> String {
        func normalized(_ text: String) -> String {
            text.precomposedStringWithCanonicalMapping.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        let fields = [templateID] + params.keys.sorted().flatMap { [$0, normalized(params[$0] ?? "")] } + [normalized(statement)]
        let canonical = fields.map { "\($0.utf8.count):\($0)" }.joined()
        return SHA256.hash(data: Data(canonical.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

public protocol ProblemTemplate {
    var id: String { get }
    var subject: ProblemSubject { get }
    var topic: String { get }
    var tags: [String] { get }
    var difficulties: ClosedRange<Int> { get }
    func generate(seed: UInt64, difficulty: Int) -> Problem?
}

public extension ProblemTemplate {
    var tags: [String] { [] }
    var difficulties: ClosedRange<Int> { 1...5 }
}

public struct ProblemRandom {
    private var state: UInt64

    public init(seed: UInt64) { state = seed }

    public mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58476D1CE4E5B9
        value = (value ^ (value >> 27)) &* 0x94D049BB133111EB
        return value ^ (value >> 31)
    }

    public mutating func int(_ range: ClosedRange<Int>) -> Int {
        let lower = UInt64(truncatingIfNeeded: range.lowerBound)
        let upper = UInt64(truncatingIfNeeded: range.upperBound)
        let width = upper &- lower &+ 1
        guard width > 0 else { return Int(truncatingIfNeeded: next()) }
        let threshold = (0 &- width) % width
        var draw = next()
        while draw < threshold { draw = next() }
        return Int(truncatingIfNeeded: lower &+ draw % width)
    }
}

extension ProblemRandom: RandomNumberGenerator {}
