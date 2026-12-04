import Foundation
import MathKit
import ProblemEngine
import Testing

struct MathCatalogAuditTests {
    enum Template: String, CaseIterable {
        case determinant = "linear.det2"
        case system = "linear.solve2"
        case square = "linear.square"
        case trace = "linear.traceProduct"
        case combination = "linear.vectorCombination"
        case derivative = "calculus.derivative"
        case limit = "calculus.limit"
        case integral = "calculus.integral"
        case extremum = "calculus.extremum"
        case series = "calculus.series"
    }

    @Test
    func coversWholeMathCatalog() {
        let ids = MathCatalog.templates.map(\.id)
        #expect(ids.count == Template.allCases.count)
        #expect(Set(ids) == Set(Template.allCases.map(\.rawValue)))
    }

    @Test
    func exhaustedPoolSkipsHistoricalFingerprintsAndPreviousStructure() throws {
        let issued = FiniteTemplate(id: "audit.issued", skeleton: "issued")
        let similar = FiniteTemplate(id: "audit.similar", skeleton: "previous")
        let fresh = FiniteTemplate(id: "audit.fresh", skeleton: "different")
        let previous = try #require(issued.generate(seed: 7, difficulty: 1))
        let attempt = ProblemAttempt(problem: previous, issuedAt: Date(timeIntervalSince1970: 0))
        var draws = 0

        let next = try #require(ProblemEngine.issue(
            templates: [issued, similar, fresh], difficulty: 1, history: [attempt], previousSkeleton: "previous",
            now: Date(timeIntervalSince1970: 10),
            nextSeed: { draws += 1; return 42 }
        ))

        #expect(draws == 101)
        #expect(next.attemptsByTemplate == [issued.id: 50, similar.id: 50, fresh.id: 1])
        #expect(next.problem.templateID == fresh.id)
        #expect(next.problem.fingerprint != previous.fingerprint)
        #expect(next.attempt.fingerprint == next.problem.fingerprint)
        #expect(next.attempt.issuedAt == Date(timeIntervalSince1970: 10))
    }

    private struct FiniteTemplate: ProblemTemplate {
        let id: String
        let skeleton: String
        let subject: ProblemSubject = .calculus
        let topic = "Audit fixture"

        func generate(seed: UInt64, difficulty: Int) -> Problem? {
            Problem(
                templateID: id, subject: subject, topic: topic, seed: seed, difficulty: difficulty,
                statementLaTeX: "2+3", answer: .integer(5), hints: [], solutionSteps: [],
                params: ["a": "2", "b": "3"], skeleton: skeleton
            )
        }
    }

    @Test(arguments: Template.allCases)
    func independentMathOracle(_ kind: Template) throws {
        let template = try #require(MathCatalog.templates.first { $0.id == kind.rawValue })
        #expect(template.difficulties == 1...5)

        var fingerprints: [String: String] = [:]
        var fingerprintsByInput: [String: String] = [:]
        var workloads = [Int: [Double]]()
        var valid = 0

        for index in 0..<1_250 where valid < 1_000 {
            let difficulty = index % 5 + 1
            let seed = UInt64(index) &* 0xD1342543DE82EF95 &+ 0xA0761D6478BD642F
            guard let problem = template.generate(seed: seed, difficulty: difficulty) else { continue }
            valid += 1

            let comment = Comment(rawValue: "\(kind.rawValue), seed \(seed), difficulty \(difficulty), input \(problem.params)")
            try #require(problem.seed == seed && problem.difficulty == difficulty && problem.templateID == kind.rawValue, comment)
            try #require(!problem.statementLaTeX.isEmpty && !problem.fingerprint.isEmpty, comment)
            try #require(problem.hints.count == 3 && Set(problem.hints).count == 3, comment)
            try #require(problem.solutionSteps.count >= 2 && problem.solutionSteps.last?.result == problem.answer, comment)
            try #require(problem.solutionSteps.allSatisfy { !$0.latex.isEmpty }, comment)

            let input = problem.params.keys.sorted().map { key in "\(key)=\(problem.params[key] ?? "")" }.joined(separator: "|")
            let priorInput = fingerprints.updateValue(input, forKey: problem.fingerprint)
            let priorFingerprint = fingerprintsByInput.updateValue(problem.fingerprint, forKey: input)
            try #require(priorInput == nil || priorInput == input, comment)
            try #require(priorFingerprint == nil || priorFingerprint == problem.fingerprint, comment)

            let workload = try verify(kind, problem, comment)
            workloads[difficulty, default: []].append(workload)

            if index < 10 {
                let repeated = try #require(template.generate(seed: seed, difficulty: difficulty), comment)
                #expect(repeated == problem, comment)
            }
        }

        #expect(valid == 1_000)
        #expect((1...5).allSatisfy { workloads[$0, default: []].count >= 190 })
        #expect(fingerprints.count >= 970)
        let easy = try #require(workloads[1])
        let hard = try #require(workloads[5])
        #expect(easy.reduce(0, +) / Double(easy.count) < hard.reduce(0, +) / Double(hard.count))
    }
}

private extension MathCatalogAuditTests {
    func verify(_ kind: Template, _ problem: Problem, _ comment: Comment) throws -> Double {
        switch kind {
        case .determinant: return try determinant(problem, comment)
        case .system: return try system(problem, comment)
        case .square: return try square(problem, comment)
        case .trace: return try trace(problem, comment)
        case .combination: return try combination(problem, comment)
        case .derivative: return try derivative(problem, comment)
        case .limit: return try limit(problem, comment)
        case .integral: return try integral(problem, comment)
        case .extremum: return try extremum(problem, comment)
        case .series: return try series(problem, comment)
        }
    }

    func values(_ key: String, in problem: Problem, count: Int? = nil) throws -> [Int] {
        let value = try #require(problem.params[key])
        let fields = value.split(separator: ",")
        let numbers = fields.compactMap { Int($0) }
        try #require(!numbers.isEmpty && numbers.count == fields.count)
        if let count { try #require(numbers.count == count) }
        return numbers
    }

    func scalar(_ key: String, in problem: Problem) throws -> Int {
        try #require(problem.params[key].flatMap(Int.init))
    }

    func matrix(_ key: String, in problem: Problem, size: Int) throws -> [[Int]] {
        try #require((2...4).contains(size))
        let elements = try values(key, in: problem, count: size * size)
        return stride(from: 0, to: elements.count, by: size).map { Array(elements[$0..<($0 + size)]) }
    }

    func run(_ matrix: [[Int]], on vector: [Int]) -> [Int] {
        var result = Array(repeating: 0, count: matrix.count)
        for column in vector.indices {
            for row in matrix.indices {
                result[row] += matrix[row][column] * vector[column]
            }
        }
        return result
    }

    func basis(index: Int, size: Int) -> [Int] {
        (0..<size).map { $0 == index ? 1 : 0 }
    }

    // Row subtraction preserves determinant. A single pivot is
    // sufficient for the two-dimensional problem family.
    func determinantByElimination(_ rows: [[Int]]) -> Int {
        let swapped = rows[0][0] == 0
        let a = rows[swapped ? 1 : 0].map(Double.init)
        let b = rows[swapped ? 0 : 1].map(Double.init)
        guard a[0] != 0 else { return 0 }
        let pivot = b[1] - (b[0] / a[0]) * a[1]
        return Int((a[0] * pivot).rounded()) * (swapped ? -1 : 1)
    }

    func magnitude(_ values: [Int]) -> Double {
        Double(values.map(abs).max() ?? 0)
    }

    func determinant(_ problem: Problem, _ comment: Comment) throws -> Double {
        let rows = try matrix("a", in: problem, size: 2)
        let result = determinantByElimination(rows)
        try #require((2...999).contains(abs(result)), comment)
        #expect(problem.answer == .integer(result), comment)

        let factors = [rows[0][0] * rows[1][1], rows[0][1] * rows[1][0]]
        try #require(problem.solutionSteps.first?.result == .vector(factors), comment)
        #expect(factors[0] - factors[1] == result, comment)
        return magnitude(rows.flatMap { $0 })
    }

    func system(_ problem: Problem, _ comment: Comment) throws -> Double {
        let rows = try matrix("a", in: problem, size: 2)
        let rhs = try values("b", in: problem, count: 2)
        let swapped = rows[0][0] == 0
        let first = swapped ? 1 : 0
        let second = 1 - first
        let pivot = Double(rows[first][0])
        try #require(pivot != 0, comment)
        let ratio = Double(rows[second][0]) / pivot
        let reducedCoefficient = Double(rows[second][1]) - ratio * Double(rows[first][1])
        try #require(abs(reducedCoefficient) > 1e-10, comment)
        let y = (Double(rhs[second]) - ratio * Double(rhs[first])) / reducedCoefficient
        let x = (Double(rhs[first]) - Double(rows[first][1]) * y) / pivot
        let solution = [Int(x.rounded()), Int(y.rounded())]
        try #require(run(rows, on: solution) == rhs && (2...100).contains(Int(magnitude(solution))), comment)
        #expect(problem.answer == .vector(solution), comment)

        let d = determinantByElimination(rows)
        #expect(problem.solutionSteps.first?.result == .vector([d, d * solution[0], d * solution[1]]), comment)
        return magnitude(rows.flatMap { $0 } + solution)
    }

    func square(_ problem: Problem, _ comment: Comment) throws -> Double {
        let size = try scalar("n", in: problem)
        let rows = try matrix("a", in: problem, size: size)
        let columns = (0..<size).map { index in run(rows, on: run(rows, on: basis(index: index, size: size))) }
        let expected = (0..<size).map { index in columns.map { $0[index] } }
        try #require(expected.contains { $0.contains { abs($0) > 1 } }, comment)
        try #require(magnitude(expected.flatMap { $0 }) <= 600, comment)
        #expect(problem.answer == .matrix(expected), comment)
        #expect(problem.solutionSteps.dropLast().compactMap(\.result) == expected.map(Answer.vector), comment)
        return Double(size) * magnitude(rows.flatMap { $0 })
    }

    func trace(_ problem: Problem, _ comment: Comment) throws -> Double {
        let size = try scalar("n", in: problem)
        let left = try matrix("a", in: problem, size: size)
        let right = try matrix("b", in: problem, size: size)
        var contraction = 0
        for column in 0..<size {
            let lColumn = run(left, on: basis(index: column, size: size))
            contraction += zip(lColumn, right[column]).reduce(0) { $0 + $1.0 * $1.1 }
        }
        let diagonal = (0..<size).map { index in run(left, on: run(right, on: basis(index: index, size: size)))[index] }
        try #require((2...1_800).contains(abs(contraction)), comment)
        #expect(diagonal.reduce(0, +) == contraction, comment)
        #expect(problem.solutionSteps.first?.result == .vector(diagonal), comment)
        #expect(problem.answer == .integer(contraction), comment)
        return Double(size) * magnitude(left.flatMap { $0 } + right.flatMap { $0 })
    }

    func combination(_ problem: Problem, _ comment: Comment) throws -> Double {
        let u = try values("u", in: problem)
        let v = try values("v", in: problem, count: u.count)
        let p = try scalar("p", in: problem)
        let q = try scalar("q", in: problem)

        func translate(_ start: [Int], by vector: [Int], times: Int) -> [Int] {
            var position = start
            for _ in 0..<abs(times) {
                for index in position.indices {
                    position[index] += times < 0 ? -vector[index] : vector[index]
                }
            }
            return position
        }

        let zero = Array(repeating: 0, count: u.count)
        let first = translate(zero, by: u, times: p)
        let second = translate(zero, by: v, times: q)
        let expected = translate(first, by: v, times: q)
        try #require((2...300).contains(Int(magnitude(expected))), comment)
        #expect(problem.answer == .vector(expected), comment)
        #expect(problem.solutionSteps.dropLast().compactMap(\.result) == [.vector(first), .vector(second)], comment)
        return magnitude(u + v) * Double(u.count * (abs(p) + abs(q)))
    }
}

private extension MathCatalogAuditTests {
    func polynomial(_ coefficients: [Int], at point: Double) -> Double {
        coefficients.reversed().reduce(0) { $0 * point + Double($1) }
    }

    func integerPolynomial(_ coefficients: [Int], at point: Int) -> Int {
        coefficients.reversed().reduce(0) { $0 * point + $1 }
    }

    // Central seven-point differences are exact in exact arithmetic for
    // the polynomial degrees used by these problems.
    func slope(_ coefficients: [Int], at point: Double) -> Double {
        let h = 1.0 / 16
        func difference(_ offset: Double) -> Double {
            polynomial(coefficients, at: point + offset * h) - polynomial(coefficients, at: point - offset * h)
        }
        return (difference(3) - 9 * difference(2) + 45 * difference(1)) / (60 * h)
    }

    func close(_ value: Double, _ expected: Double) -> Bool {
        value.isFinite && abs(value - expected) <= 1e-8 * max(1, abs(expected))
    }

    func derivative(_ problem: Problem, _ comment: Comment) throws -> Double {
        let coefficients = try values("coefficients", in: problem)
        try #require((3...6).contains(coefficients.count) && coefficients.last != 0, comment)
        guard case let .expression(source) = problem.answer,
              case let .vector(derivative)? = problem.solutionSteps.first?.result else {
            Issue.record(comment)
            return 0
        }

        let expression = try #require(MathParser.expression(source), comment)
        try #require(derivative.count == coefficients.count - 1, comment)
        try #require((2...250).contains(Int(magnitude(derivative))), comment)
        for index in -5...5 {
            let input = Double(index) / 4
            let expected = slope(coefficients, at: input)
            let proposed = try #require(expression.evaluated(at: input), comment)
            try #require(close(proposed, expected), comment)
            try #require(close(polynomial(derivative, at: input), expected), comment)
        }
        return Double(coefficients.count) * magnitude(coefficients)
    }

    func limit(_ problem: Problem, _ comment: Comment) throws -> Double {
        let coefficients = try values("coefficients", in: problem, count: 4)
        let point = try scalar("point", in: problem)
        try #require(integerPolynomial(coefficients, at: point) == 0, comment)
        let inferred = slope(coefficients, at: Double(point))
        let expected = Int(inferred.rounded())
        try #require(close(inferred, Double(expected)) && (2...100_000).contains(abs(expected)), comment)
        #expect(problem.answer == .integer(expected), comment)

        guard case let .vector(quotient)? = problem.solutionSteps.first?.result else {
            Issue.record(comment)
            return 0
        }
        try #require(quotient.count == 3, comment)
        var expanded = Array(repeating: 0, count: coefficients.count)
        for (power, coefficient) in quotient.enumerated() {
            expanded[power] -= point * coefficient
            expanded[power + 1] += coefficient
        }
        #expect(expanded == coefficients, comment)
        #expect(integerPolynomial(quotient, at: point) == expected, comment)
        return magnitude(coefficients) + Double(abs(point))
    }

    func integral(_ problem: Problem, _ comment: Comment) throws -> Double {
        let coefficients = try values("coefficients", in: problem)
        let lower = try scalar("lower", in: problem)
        let upper = try scalar("upper", in: problem)
        try #require(lower < upper && coefficients.count <= 6, comment)

        // Three-point Gauss–Legendre quadrature integrates these polynomial
        // degrees exactly without constructing or using their antiderivative.
        let midpoint = Double(upper + lower) / 2
        let halfWidth = Double(upper - lower) / 2
        let offset = halfWidth * sqrt(3.0 / 5)
        let outside = polynomial(coefficients, at: midpoint - offset)
            + polynomial(coefficients, at: midpoint + offset)
        let inferred = halfWidth * (5 * outside + 8 * polynomial(coefficients, at: midpoint)) / 9
        let expected = Int(inferred.rounded())
        try #require(close(inferred, Double(expected)) && (2...250_000).contains(abs(expected)), comment)
        #expect(problem.answer == .integer(expected), comment)

        guard case let .vector(anti)? = problem.solutionSteps.first?.result else {
            Issue.record(comment)
            return 0
        }
        try #require(anti.count == coefficients.count + 1 && anti[0] == 0, comment)
        for index in -4...4 {
            let input = Double(index) / 4
            try #require(close(slope(anti, at: input), polynomial(coefficients, at: input)), comment)
        }
        let ends = [integerPolynomial(anti, at: upper), integerPolynomial(anti, at: lower)]
        try #require(problem.solutionSteps.count >= 3, comment)
        #expect(problem.solutionSteps[1].result == .vector(ends), comment)
        #expect(ends[0] - ends[1] == expected, comment)
        return Double(coefficients.count) * magnitude(coefficients) + Double(upper - lower)
    }

    func extremum(_ problem: Problem, _ comment: Comment) throws -> Double {
        let coefficients = try values("coefficients", in: problem, count: 3)
        let left = integerPolynomial(coefficients, at: -1)
        let middle = integerPolynomial(coefficients, at: 0)
        let right = integerPolynomial(coefficients, at: 1)
        let secondDifference = left + right - 2 * middle
        try #require(secondDifference != 0, comment)

        // Sample symmetry determines the centre; no symbolic derivative or
        // answer-building code participates in the reference calculation.
        let expected = Double(left - right) / (2 * Double(secondDifference))
        guard case let .rational(numerator, denominator) = problem.answer else {
            Issue.record(comment)
            return 0
        }
        try #require((1...100).contains(denominator) && abs(numerator) <= 200, comment)
        #expect(gcd(numerator, denominator) == 1, comment)
        #expect(close(Double(numerator) / Double(denominator), expected), comment)
        #expect(problem.solutionSteps.first?.result == .vector([secondDifference, (right - left) / 2]), comment)
        return magnitude(coefficients)
    }

    func series(_ problem: Problem, _ comment: Comment) throws -> Double {
        let first = try scalar("first", in: problem)
        let p = try scalar("p", in: problem)
        let q = try scalar("q", in: problem)
        try #require(q > 0 && abs(p) < q && p != 0 && first != 0, comment)
        let ratio = Double(p) / Double(q)
        var total = 0.0
        var term = Double(first)
        for _ in 0..<4_096 {
            total += term
            term *= ratio
            if abs(term) < 1e-10 * (1 - abs(ratio)) { break }
        }
        try #require(abs(term) / (1 - abs(ratio)) < 1e-7, comment)

        guard case let .rational(numerator, denominator) = problem.answer,
              case let .rational(dividend, divisor)? = problem.solutionSteps.first?.result else {
            Issue.record(comment)
            return 0
        }
        try #require((1...120).contains(denominator) && abs(numerator) <= 5_000 && divisor > 0, comment)
        #expect(gcd(numerator, denominator) == 1, comment)
        #expect(close(Double(numerator) / Double(denominator), total), comment)
        #expect(dividend * q == (q - p) * divisor, comment)
        #expect(dividend * numerator == first * denominator * divisor, comment)
        return Double(abs(first) + abs(p) + q)
    }

    func gcd(_ first: Int, _ second: Int) -> Int {
        var a = abs(first)
        var b = abs(second)
        while b != 0 { (a, b) = (b, a % b) }
        return a
    }
}
