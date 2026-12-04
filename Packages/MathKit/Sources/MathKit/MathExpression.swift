import Foundation

public indirect enum MathExpression: Equatable {
    public enum Operator: String {
        case add = "+", subtract = "-", multiply = "*", divide = "/", power = "^"
    }

    public enum Function: String {
        case sqrt, sin, cos, exp, ln, abs
    }

    case constant(String)
    case variable
    case negative(MathExpression)
    case operation(Operator, MathExpression, MathExpression)
    case function(Function, MathExpression)

    public func evaluated(at x: Double) -> Double? {
        let value: Double
        switch self {
        case let .constant(number):
            guard let constant = Double(number) else { return nil }
            value = constant
        case .variable:
            value = x
        case let .negative(expression):
            guard let argument = expression.evaluated(at: x) else { return nil }
            value = -argument
        case let .operation(operation, lhs, rhs):
            guard let a = lhs.evaluated(at: x), let b = rhs.evaluated(at: x) else { return nil }
            switch operation {
            case .add: value = a + b
            case .subtract: value = a - b
            case .multiply: value = a * b
            case .divide: value = a / b
            case .power: value = pow(a, b)
            }
        case let .function(function, operand):
            guard let argument = operand.evaluated(at: x) else { return nil }
            switch function {
            case .sqrt: value = sqrt(argument)
            case .sin: value = sin(argument)
            case .cos: value = cos(argument)
            case .exp: value = exp(argument)
            case .ln: value = log(argument)
            case .abs: value = abs(argument)
            }
        }
        return value.isFinite ? value : nil
    }

    public var derivative: MathExpression {
        let zero = Self.constant("0")
        let one = Self.constant("1")
        let two = Self.constant("2")
        switch self {
        case .constant: return zero
        case .variable: return one
        case let .negative(value): return .negative(value.derivative)
        case let .operation(operation, a, b):
            switch operation {
            case .add, .subtract: return .operation(operation, a.derivative, b.derivative)
            case .multiply:
                return .operation(.add, .operation(.multiply, a.derivative, b), .operation(.multiply, a, b.derivative))
            case .divide:
                return .operation(.divide, .operation(.subtract, .operation(.multiply, a.derivative, b),
                    .operation(.multiply, a, b.derivative)), .operation(.power, b, two))
            case .power:
                if case .constant = b {
                    if b == zero { return zero }
                    if b == one { return a.derivative }
                    return .operation(.multiply, .operation(.multiply, b, .operation(.power, a, .operation(.subtract, b, one))),
                                      a.derivative)
                }
                return .operation(.multiply, self, .operation(.add,
                    .operation(.multiply, b.derivative, .function(.ln, a)),
                    .operation(.multiply, b, .operation(.divide, a.derivative, a))))
            }
        case let .function(function, operand):
            let outer: Self
            switch function {
            case .sqrt: outer = .operation(.divide, one, .operation(.multiply, two, self))
            case .sin: outer = .function(.cos, operand)
            case .cos: outer = .negative(.function(.sin, operand))
            case .exp: outer = self
            case .ln: outer = .operation(.divide, one, operand)
            case .abs: outer = .operation(.divide, operand, self)
            }
            return .operation(.multiply, outer, operand.derivative)
        }
    }

    public var latex: String {
        switch self {
        case let .constant(text): return text
        case .variable: return "x"
        case let .negative(value): return "-\\left(\(value.latex)\\right)"
        case let .operation(operation, lhs, rhs):
            switch operation {
            case .divide: return "\\frac{\(lhs.latex)}{\(rhs.latex)}"
            case .power: return "\\left(\(lhs.latex)\\right)^{\(rhs.latex)}"
            default:
                let symbol = operation == .multiply ? "\\cdot " : operation.rawValue
                return "\\left(\(lhs.latex)\(symbol)\(rhs.latex)\\right)"
            }
        case let .function(function, value):
            switch function {
            case .sqrt: return "\\sqrt{\(value.latex)}"
            case .abs: return "\\left|\(value.latex)\\right|"
            default: return "\\\(function.rawValue)\\left(\(value.latex)\\right)"
            }
        }
    }

    var exactValue: Rational? {
        switch self {
        case .variable:
            return nil
        case let .constant(text):
            let pieces = text.split(separator: ".", omittingEmptySubsequences: false)
            guard pieces.count <= 2 else { return nil }
            guard pieces.count == 2 else { return Int(text).flatMap { Rational($0) } }
            let fractional = pieces[1].reversed().drop(while: { $0 == "0" }).reversed()
            guard let n = Int(String(pieces[0]) + String(fractional)),
                  let d = Int("1" + String(repeating: "0", count: fractional.count)) else { return nil }
            return Rational(n, d)
        case let .negative(value):
            guard let value = value.exactValue else { return nil }
            return Rational(0)?.subtracting(value)
        case let .operation(operation, a, b):
            guard let a = a.exactValue, let b = b.exactValue else { return nil }
            switch operation {
            case .add: return a.adding(b)
            case .subtract: return a.subtracting(b)
            case .multiply: return a.multiplying(b)
            case .divide: return a.dividing(by: b)
            case .power: return b.denominator == 1 ? a.raised(to: b.numerator) : nil
            }
        case let .function(.abs, value):
            guard let value = value.exactValue else { return nil }
            return value.numerator >= 0 ? value : Rational(0)?.subtracting(value)
        case let .function(.sqrt, value):
            guard let value = value.exactValue,
                  let numerator = Self.exactRoot(value.numerator),
                  let denominator = Self.exactRoot(value.denominator) else { return nil }
            return Rational(numerator, denominator)
        case .function:
            return nil
        }
    }

    var containsVariable: Bool {
        switch self {
        case .constant: return false
        case .variable: return true
        case let .negative(value), let .function(_, value): return value.containsVariable
        case let .operation(_, a, b): return a.containsVariable || b.containsVariable
        }
    }

    // Add domain boundaries detectable from linear operands to the sample grid.
    var domainBoundaries: [Double] {
        switch self {
        case .constant, .variable: return []
        case let .negative(value): return value.domainBoundaries
        case let .function(function, value):
            let roots = function == .sqrt || function == .ln ? value.linearRoot.map { [$0] } ?? [] : []
            return value.domainBoundaries + roots
        case let .operation(operation, a, b):
            let roots: [Double]
            if operation == .divide { roots = b.linearRoot.map { [$0] } ?? [] }
            else if operation == .power { roots = a.linearRoot.map { [$0] } ?? [] }
            else { roots = [] }
            return a.domainBoundaries + b.domainBoundaries + roots
        }
    }

    private var linearRoot: Double? {
        guard let (slope, constant) = linearCoefficients, slope != 0 else { return nil }
        let root = -constant / slope
        return root.isFinite ? root : nil
    }

    private var linearCoefficients: (Double, Double)? {
        switch self {
        case let .constant(value): return Double(value).map { (0, $0) }
        case .variable: return (1, 0)
        case let .negative(value): return value.linearCoefficients.map { (-$0.0, -$0.1) }
        case let .operation(operation, left, right):
            guard let (a, b) = left.linearCoefficients, let (c, d) = right.linearCoefficients else { return nil }
            switch operation {
            case .add: return (a + c, b + d)
            case .subtract: return (a - c, b - d)
            case .multiply:
                if a == 0 { return (b * c, b * d) }
                if c == 0 { return (a * d, b * d) }
                return nil
            case .divide: return c == 0 && d != 0 ? (a / d, b / d) : nil
            case .power: return nil
            }
        case .function: return nil
        }
    }

    private static func exactRoot(_ number: Int) -> Int? {
        guard number >= 0 else { return nil }
        let estimate = Int(sqrt(Double(number)))
        let (square, overflow) = estimate.multipliedReportingOverflow(by: estimate)
        return overflow || square != number ? nil : estimate
    }
}
