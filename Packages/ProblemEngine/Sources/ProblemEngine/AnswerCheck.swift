import Foundation
import MathKit

public enum AnswerCheck: Equatable {
    case correct
    case incorrect(String)
    case invalid(String)

    public var isCorrect: Bool { self == .correct }

    public static func evaluate(_ raw: String, for problem: Problem) -> AnswerCheck {
        let input = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let result: AnswerCheck
        if case .text(_, normalize: false) = problem.answer {
            result = evaluate(raw, answer: problem.answer)
        } else {
            result = evaluate(input, answer: problem.answer)
        }
        if case .incorrect = result, let explanation = problem.commonErrors[input] {
            return .incorrect(explanation)
        }
        return result
    }

    public static func evaluate(_ input: String, answer: Answer) -> AnswerCheck {
        func compare<Value: Equatable>(_ actual: Value?, _ expected: Value) -> AnswerCheck {
            guard let actual else { return .invalid("Проверь формат ответа.") }
            return actual == expected ? .correct : .incorrect("Ответ не совпал.")
        }

        switch answer {
        case let .integer(value): return compare(MathParser.integer(input), value)
        case let .rational(n, d):
            guard let target = Rational(n, d) else { return .invalid("Ошибка эталонной дроби.") }
            return compare(MathParser.rational(input), target)
        case let .real(value, tolerance):
            guard let actual = MathParser.number(input), actual.isFinite else { return .invalid("Введи число.") }
            return abs(actual - value) <= tolerance ? .correct : .incorrect("Ответ вне допустимого отклонения.")
        case let .vector(values), let .ordered(values):
            return compare(MathParser.vector(input), values)
        case let .matrix(rows): return compare(MathParser.matrix(input), rows)
        case let .expression(value):
            guard MathParser.expression(input) != nil else { return .invalid("Не удалось разобрать выражение.") }
            return MathParser.equivalent(input, to: value) ? .correct : .incorrect("Выражения различаются.")
        case let .choice(value): return compare(input, value)
        case let .text(value, normalize):
            func normalized(_ text: String) -> String {
                text.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
            }
            return normalize ? compare(normalized(input), normalized(value)) : compare(input, value)
        case let .set(values): return compare(MathParser.vector(input).map(Set.init), Set(values))
        case let .boolean(value):
            let options = ["да": true, "true": true, "1": true, "нет": false, "false": false, "0": false]
            return compare(options[input.lowercased()], value)
        }
    }
}
