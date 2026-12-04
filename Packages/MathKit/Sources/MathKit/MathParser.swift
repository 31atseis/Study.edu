import Foundation

public enum MathParser {
    public static func expression(_ input: String) -> MathExpression? {
        guard let tokens = Lexer.tokenize(mathText(input)) else { return nil }
        var parser = Parser(tokens: tokens)
        return parser.parse()
    }

    public static func rational(_ input: String) -> Rational? { expression(input)?.exactValue }

    public static func integer(_ input: String) -> Int? {
        guard let value = rational(input), value.denominator == 1 else { return nil }
        return value.numerator
    }

    public static func number(_ input: String) -> Double? {
        if let literal = Double(mathText(input)), literal.isFinite { return literal }
        guard let expression = expression(input), !expression.containsVariable else { return nil }
        return expression.evaluated(at: 0)
    }

    public static func vector(_ input: String) -> [Int]? {
        let input = mathText(input).replacingOccurrences(of: "\\left", with: "").replacingOccurrences(of: "\\right", with: "")
        if input.hasPrefix("\\begin{"), let rows = matrix(input) {
            if rows.count == 1 { return rows.first }
            return rows.allSatisfy { $0.count == 1 } ? rows.flatMap { $0 } : nil
        }
        let row = removeOuterGroup(input)
        return integers(in: row, separators: [",", ";"])
    }

    public static func matrix(_ input: String) -> [[Int]]? {
        let input = mathText(input).replacingOccurrences(of: "\\left", with: "").replacingOccurrences(of: "\\right", with: "")
        let rows: [String]
        if input.hasPrefix("\\begin{"), let end = input.firstIndex(of: "}") {
            let name = String(input[input.index(input.startIndex, offsetBy: 7)..<end])
            guard ["matrix", "pmatrix", "bmatrix", "Bmatrix", "vmatrix", "Vmatrix"].contains(name) else { return nil }
            let closing = "\\end{\(name)}"
            guard input.hasSuffix(closing) else { return nil }
            let body = input[input.index(after: end)..<input.index(input.endIndex, offsetBy: -closing.count)]
            rows = String(body).components(separatedBy: "\\\\")
        } else {
            let content = removeOuterGroup(input)
            guard let grouped = split(content, separators: [","]),
                  let lines = split(content, separators: [";", "\n"]) else { return nil }
            rows = grouped.allSatisfy { removeOuterGroup($0) != $0 } ? grouped : lines
        }

        let parsed = rows.map { integers(in: removeOuterGroup($0), separators: [",", "&"]) }
        guard let columns = parsed.first.flatMap({ $0 })?.count, columns > 0,
              parsed.allSatisfy({ $0?.count == columns }) else { return nil }
        return parsed.compactMap { $0 }
    }

    public static func equivalent(_ candidate: String, to expected: String) -> Bool {
        guard let left = expression(candidate), let right = expression(expected) else { return false }
        if let a = left.exactValue, let b = right.exactValue { return a == b }
        var points = (-16...16).map { Double($0) / 2 }
        points += left.domainBoundaries + right.domainBoundaries
        var state: UInt64 = 0xc41c64a260bb29df
        for radius in [1.0, 5, 20, 200] {
            for _ in 0..<32 {
                state ^= state << 13
                state ^= state >> 7
                state ^= state << 17
                points.append(radius * (2 * Double(state >> 11) / 9_007_199_254_740_992 - 1))
            }
        }
        var compared = 0
        for point in points {
            switch (left.evaluated(at: point), right.evaluated(at: point)) {
            case (nil, nil): continue
            case let (a?, b?):
                guard abs(a - b) <= 1e-8 * max(1, abs(a), abs(b)) else { return false }
                compared += 1
            default:
                return false
            }
        }
        return compared >= 20
    }

    private static let groupEnds: [Character: Character] = ["(": ")", "[": "]", "{": "}"]

    private static func integers(in string: String, separators: Set<Character>) -> [Int]? {
        guard var parts = split(string, separators: separators) else { return nil }
        if parts.count == 1, let first = parts.first {
            if let value = integer(first) { return [value] }
            parts = first.split(whereSeparator: \.isWhitespace).map(String.init)
        }
        let integers = parts.compactMap(integer)
        return !parts.isEmpty && integers.count == parts.count ? integers : nil
    }

    private static func split(_ input: String, separators: Set<Character>) -> [String]? {
        var stack: [Character] = []
        var parts: [String] = []
        var start = input.startIndex
        for index in input.indices {
            let character = input[index]
            if let ending = groupEnds[character] {
                stack.append(ending)
            } else if groupEnds.values.contains(character) {
                guard stack.popLast() == character else { return nil }
            } else if stack.isEmpty, separators.contains(character) {
                parts.append(String(input[start..<index]).trimmingCharacters(in: .whitespacesAndNewlines))
                start = input.index(after: index)
            }
        }
        guard stack.isEmpty else { return nil }
        parts.append(String(input[start...]).trimmingCharacters(in: .whitespacesAndNewlines))
        return parts
    }

    private static func removeOuterGroup(_ input: String) -> String {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = text.first, let ending = groupEnds[first], text.last == ending else { return text }
        let inner = String(text.dropFirst().dropLast())
        return split(inner, separators: []) == nil ? text : inner
    }

    private static func mathText(_ input: String) -> String {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("$$"), text.hasSuffix("$$"), text.count >= 4 {
            return String(text.dropFirst(2).dropLast(2))
        }
        if text.hasPrefix("$"), text.hasSuffix("$"), text.count >= 2 {
            return String(text.dropFirst().dropLast())
        }
        if (text.hasPrefix("\\(") && text.hasSuffix("\\)")) ||
            (text.hasPrefix("\\[") && text.hasSuffix("\\]")) {
            return String(text.dropFirst(2).dropLast(2))
        }
        return text
    }
}

private enum MathToken: Equatable {
    case number(String), variable, operation(MathExpression.Operator)
    case opening(Character), closing(Character), fraction, function(MathExpression.Function)
}

private enum Lexer {
    static func tokenize(_ input: String) -> [MathToken]? {
        let characters = Array(input)
        guard characters.count <= 4_096 else { return nil }
        var index = 0
        var tokens: [MathToken] = []

        while index < characters.count {
            let character = characters[index]
            index += 1
            if character.isWhitespace { continue }
            if character == "\\" {
                let start = index
                while index < characters.count, characters[index].isLetter { index += 1 }
                if index == start, index < characters.count, [",", ";", "!", ":"].contains(characters[index]) {
                    index += 1
                    continue
                }
                let command = String(characters[start..<index])
                switch command {
                case "left", "right", "quad", "qquad": continue
                case "frac", "dfrac", "tfrac": tokens.append(.fraction)
                case "cdot", "times": tokens.append(.operation(.multiply))
                case "div": tokens.append(.operation(.divide))
                default:
                    guard let function = MathExpression.Function(rawValue: command) else { return nil }
                    tokens.append(.function(function))
                }
            } else if "0123456789.".contains(character) {
                let start = index - 1
                while index < characters.count, "0123456789.".contains(characters[index]) { index += 1 }
                var number = String(characters[start..<index])
                if number == "." { return nil }
                if number.first == "." { number = "0" + number }
                guard let value = Double(number), value.isFinite else { return nil }
                tokens.append(.number(number))
            } else if character.isLetter {
                let start = index - 1
                while index < characters.count, characters[index].isLetter { index += 1 }
                let name = String(characters[start..<index])
                if name == "x" { tokens.append(.variable) }
                else if let function = MathExpression.Function(rawValue: name) { tokens.append(.function(function)) }
                else { return nil }
            } else {
                switch character {
                case "(", "[", "{": tokens.append(.opening(character))
                case ")", "]", "}": tokens.append(.closing(character))
                case "−": tokens.append(.operation(.subtract))
                case "·", "×", "⋅": tokens.append(.operation(.multiply))
                case "÷": tokens.append(.operation(.divide))
                default:
                    guard let op = MathExpression.Operator(rawValue: String(character)) else { return nil }
                    tokens.append(.operation(op))
                }
            }
            guard tokens.count <= 512 else { return nil }
        }
        return tokens
    }
}

private struct Parser {
    let tokens: [MathToken]
    var offset = 0
    var depth = 0

    var current: MathToken? { offset < tokens.count ? tokens[offset] : nil }

    mutating func parse() -> MathExpression? {
        guard let result = sum(), current == nil else { return nil }
        return result
    }

    mutating func sum() -> MathExpression? {
        guard var result = product() else { return nil }
        while case let .operation(op) = current, op == .add || op == .subtract {
            offset += 1
            guard let value = product() else { return nil }
            result = .operation(op, result, value)
        }
        return result
    }

    mutating func product() -> MathExpression? {
        guard var result = unary() else { return nil }
        while let token = current {
            switch token {
            case let .operation(op) where op == .multiply || op == .divide:
                offset += 1
                guard let value = unary() else { return nil }
                result = .operation(op, result, value)
            case .variable, .opening, .fraction, .function:
                guard let value = unary() else { return nil }
                result = .operation(.multiply, result, value)
            default:
                return result
            }
        }
        return result
    }

    mutating func unary() -> MathExpression? {
        guard depth < 64 else { return nil }
        depth += 1
        defer { depth -= 1 }

        if current == .operation(.add) || current == .operation(.subtract) {
            let negative = current == .operation(.subtract)
            offset += 1
            guard let value = unary() else { return nil }
            return negative ? .negative(value) : value
        }

        guard let result = atom() else { return nil }
        guard current == .operation(.power) else { return result }
        offset += 1
        guard let exponent = unary() else { return nil }
        return .operation(.power, result, exponent)
    }

    mutating func atom() -> MathExpression? {
        switch current {
        case let .number(text):
            offset += 1
            return .constant(text)
        case .variable:
            offset += 1
            return .variable
        case .opening:
            return group()
        case .fraction:
            offset += 1
            guard let numerator = group(), let denominator = group() else { return nil }
            return .operation(.divide, numerator, denominator)
        case let .function(function):
            offset += 1
            guard let value = group() else { return nil }
            return .function(function, value)
        default:
            return nil
        }
    }

    mutating func group() -> MathExpression? {
        guard case let .opening(opening) = current else { return nil }
        let ending: Character = opening == "(" ? ")" : opening == "[" ? "]" : "}"
        offset += 1
        guard let value = sum(), current == .closing(ending) else { return nil }
        offset += 1
        return value
    }
}
