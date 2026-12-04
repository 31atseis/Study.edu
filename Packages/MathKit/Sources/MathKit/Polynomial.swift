public extension MathExpression {
    static func polynomial(_ coefficients: [Int]) -> MathExpression {
        let terms = coefficients.enumerated().filter { $0.element != 0 }.map { degree, value -> MathExpression in
            if degree == 0 { return .constant(String(value)) }
            let power: MathExpression = degree == 1 ? .variable : .operation(.power, .variable, .constant(String(degree)))
            if value == 1 { return power }
            return .operation(.multiply, .constant(String(value)), power)
        }
        guard let first = terms.first else { return .constant("0") }
        return terms.dropFirst().reduce(first) { .operation(.add, $0, $1) }
    }

    var polynomialCoefficients: [Int]? { coefficientVector() }

    private func coefficientVector() -> [Int]? {
        if let constant = exactValue {
            return constant.denominator == 1 ? [constant.numerator] : nil
        }
        switch self {
        case .variable:
            return [0, 1]
        case let .negative(value):
            guard let coefficients = value.coefficientVector() else { return nil }
            return Self.add([], coefficients, subtract: true)
        case let .operation(.power, base, exponent):
            guard let power = exponent.exactValue, power.denominator == 1, (0...32).contains(power.numerator),
                  let coefficients = base.coefficientVector() else { return nil }
            var result = [1]
            for _ in 0..<power.numerator {
                guard let next = Self.multiply(result, coefficients) else { return nil }
                result = next
            }
            return result
        case let .operation(op, first, second):
            guard let lhs = first.coefficientVector(), let rhs = second.coefficientVector() else { return nil }
            switch op {
            case .add: return Self.add(lhs, rhs)
            case .subtract: return Self.add(lhs, rhs, subtract: true)
            case .multiply: return Self.multiply(lhs, rhs)
            case .divide, .power: return nil
            }
        default:
            return nil
        }
    }

    private static func add(_ a: [Int], _ b: [Int], subtract: Bool = false) -> [Int]? {
        var result: [Int] = []
        for i in 0..<max(a.count, b.count) {
            let first = i < a.count ? a[i] : 0
            let second = i < b.count ? b[i] : 0
            let (sum, overflow) = subtract ? first.subtractingReportingOverflow(second) : first.addingReportingOverflow(second)
            guard !overflow else { return nil }
            result.append(sum)
        }
        return normalized(result)
    }

    private static func multiply(_ a: [Int], _ b: [Int]) -> [Int]? {
        guard a.count + b.count <= 129 else { return nil }
        var result = [Int](repeating: 0, count: a.count + b.count - 1)
        for (i, first) in a.enumerated() {
            for (j, second) in b.enumerated() {
                let (product, productOverflow) = first.multipliedReportingOverflow(by: second)
                let (value, addOverflow) = result[i + j].addingReportingOverflow(product)
                guard !productOverflow, !addOverflow else { return nil }
                result[i + j] = value
            }
        }
        return normalized(result)
    }

    private static func normalized(_ coefficients: [Int]) -> [Int] {
        let trimmed = coefficients.reversed().drop(while: { $0 == 0 }).reversed()
        return trimmed.isEmpty ? [0] : Array(trimmed)
    }
}
