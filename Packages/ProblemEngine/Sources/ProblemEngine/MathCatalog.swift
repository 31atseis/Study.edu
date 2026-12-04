import MathKit

public enum MathCatalog {
    public static let templates: [any ProblemTemplate] = MathTemplate.allCases.map { $0 }
}

private enum MathTemplate: String, CaseIterable, ProblemTemplate {
    case determinant = "linear.det2"
    case solve = "linear.solve2"
    case square = "linear.square"
    case traceProduct = "linear.traceProduct"
    case vectorCombination = "linear.vectorCombination"
    case derivative = "calculus.derivative"
    case limit = "calculus.limit"
    case integral = "calculus.integral"
    case extremum = "calculus.extremum"
    case series = "calculus.series"

    var id: String { rawValue }

    var subject: ProblemSubject {
        switch self {
        case .determinant, .solve, .square, .traceProduct, .vectorCombination: return .linearAlgebra
        case .derivative, .limit, .integral, .extremum, .series: return .calculus
        }
    }

    var topic: String {
        switch self {
        case .determinant: return "Определители"
        case .solve: return "Системы линейных уравнений"
        case .square: return "Степени матриц"
        case .traceProduct: return "След матрицы"
        case .vectorCombination: return "Линейные комбинации"
        case .derivative: return "Производные"
        case .limit: return "Пределы"
        case .integral: return "Определённые интегралы"
        case .extremum: return "Экстремумы"
        case .series: return "Числовые ряды"
        }
    }

    var tags: [String] {
        switch self {
        case .determinant: return ["matrix", "determinant"]
        case .solve: return ["matrix", "determinant", "vector"]
        case .square, .traceProduct: return ["matrix", "multiplication"]
        case .vectorCombination: return ["vector"]
        case .derivative, .extremum: return ["polynomial", "differentiation"]
        case .limit: return ["polynomial", "limit"]
        case .integral: return ["polynomial", "integration"]
        case .series: return ["series", "limit"]
        }
    }

    func generate(seed: UInt64, difficulty: Int) -> Problem? {
        guard difficulties.contains(difficulty) else { return nil }
        var random = ProblemRandom(seed: seed)
        for _ in 0..<32 {
            if let draft = draw(difficulty, random: &random) {
                return Problem(
                    templateID: id, subject: subject, topic: topic, seed: seed, difficulty: difficulty,
                    statementLaTeX: draft.statement, answer: draft.answer, hints: draft.hints,
                    solutionSteps: draft.steps, params: draft.params, skeleton: id + draft.shape,
                    commonErrors: draft.commonErrors
                )
            }
        }
        return nil
    }

    private func draw(_ level: Int, random: inout ProblemRandom) -> Draft? {
        switch self {
        case .determinant: return determinant(level, random: &random)
        case .solve: return solve(level, random: &random)
        case .square: return square(level, random: &random)
        case .traceProduct: return traceProduct(level, random: &random)
        case .vectorCombination: return vectorCombination(level, random: &random)
        case .derivative: return derivative(level, random: &random)
        case .limit: return limit(level, random: &random)
        case .integral: return integral(level, random: &random)
        case .extremum: return extremum(level, random: &random)
        case .series: return series(level, random: &random)
        }
    }

    private func determinant(_ level: Int, random: inout ProblemRandom) -> Draft? {
        let a = Self.values(4, bound: 4 + 2 * level, random: &random)
        guard let matrix = IntegerMatrix(Self.rows(a, width: 2)),
              let value = matrix.determinant, (2...160).contains(abs(value)) else { return nil }
        let ad = a[0] * a[3]
        let bc = a[1] * a[2]
        return Draft(
            statement: "\\det " + Self.matrix(matrix.rows), answer: .integer(value),
            hints: ["У матрицы две диагонали.", "Перемножь числа на каждой диагонали.",
                    "Вычти произведение побочной диагонали из произведения главной."],
            steps: [
                SolutionStep("ad=\(ad),\\quad bc=\(bc)", result: .vector([ad, bc])),
                SolutionStep("\\det A=ad-bc=\(ad)-(\(bc))=\(value)", result: .integer(value))
            ],
            params: ["a": Self.encoded(a)], commonErrors: [String(-value): "Проверь порядок вычитания диагональных произведений."]
        )
    }

    private func solve(_ level: Int, random: inout ProblemRandom) -> Draft? {
        let a = Self.values(4, bound: 2 + level, random: &random)
        let x = Self.signed(3 + level, random: &random)
        let y = Self.signed(4 + level, random: &random)
        guard max(abs(x), abs(y)) > 1,
              let matrix = IntegerMatrix(Self.rows(a, width: 2)),
              let d = matrix.determinant, d != 0, let b = matrix.applied(to: [x, y]),
              let dx = IntegerMatrix([[b[0], a[1]], [b[1], a[3]]])?.determinant,
              let dy = IntegerMatrix([[a[0], b[0]], [a[2], b[1]]])?.determinant else { return nil }
        let answer = Answer.vector([x, y])
        return Draft(
            statement: Self.matrix(matrix.rows) + Self.matrix([["x"], ["y"]]) + "=" + Self.column(b),
            answer: answer,
            hints: ["Система имеет единственное решение, если определитель матрицы отличен от нуля.",
                    "Для числителя по Крамеру замени один столбец на правую часть.",
                    "Раздели каждый из новых определителей на исходный, сохрани порядок x, y."],
            steps: [
                SolutionStep("D=\(d),\\quad D_x=\(dx),\\quad D_y=\(dy)", result: .vector([d, dx, dy])),
                SolutionStep("(x,y)=\\left(\\frac{\(dx)}{\(d)},\\frac{\(dy)}{\(d)}\\right)=(\(x),\(y))", result: answer)
            ],
            params: ["a": Self.encoded(a), "b": Self.encoded(b)]
        )
    }

    private func square(_ level: Int, random: inout ProblemRandom) -> Draft? {
        let n = level < 3 ? 2 : 3
        let a = Self.values(n * n, bound: 2 + level, random: &random)
        guard let matrix = IntegerMatrix(Self.rows(a, width: n)),
              let product = matrix.multiplied(by: matrix), product.rows.contains(where: { $0.contains { abs($0) > 1 } })
        else { return nil }
        let answer = Answer.matrix(product.rows)
        let steps = product.rows.enumerated().map { index, row in
            let sums = (0..<n).map { j in
                (0..<n).map { k in "(\(matrix.rows[index][k]))( \(matrix.rows[k][j]))" }.joined(separator: "+")
            }
            return SolutionStep("(A^2)_{\(index + 1),*}=\\left(" + sums.joined(separator: ",\\;") + "\\right)=" + Self.vector(row),
                                result: .vector(row))
        }
        return Draft(
            statement: "\\left(" + Self.matrix(matrix.rows) + "\\right)^2", answer: answer,
            hints: ["Квадрат матрицы — произведение матрицы на себя.",
                    "Элемент в строке i, столбце j — скалярное произведение строки i и столбца j.",
                    "Посчитай элементы построчно, сохраняя порядок столбцов."],
            steps: steps + [SolutionStep("A^2=" + Self.matrix(product.rows), result: answer)],
            params: ["a": Self.encoded(a), "n": String(n)], shape: ":\(n)"
        )
    }

    private func traceProduct(_ level: Int, random: inout ProblemRandom) -> Draft? {
        let n = level <= 2 ? 2 : level == 3 ? 3 : 4
        let a = Self.values(n * n, bound: 2 + level, random: &random)
        let b = Self.values(n * n, bound: 2 + level, random: &random)
        guard let lhs = IntegerMatrix(Self.rows(a, width: n)), let rhs = IntegerMatrix(Self.rows(b, width: n)),
              let product = lhs.multiplied(by: rhs) else { return nil }
        let diagonal = (0..<n).map { product.rows[$0][$0] }
        let value = diagonal.reduce(0, +)
        guard (2...250).contains(abs(value)) else { return nil }
        return Draft(
            statement: "\\operatorname{tr}(AB),\\qquad A=" + Self.matrix(lhs.rows) + ",\\ B=" + Self.matrix(rhs.rows),
            answer: .integer(value),
            hints: ["След зависит только от главной диагонали.",
                    "Для i-го диагонального элемента перемножь i-ю строку A и i-й столбец B.",
                    "Сложи все вычисленные диагональные элементы."],
            steps: [
                SolutionStep("(AB)_{ii}=\\sum_{k=1}^{\(n)} A_{ik}B_{ki},\\quad \\operatorname{diag}(AB)=" + Self.vector(diagonal),
                             result: .vector(diagonal)),
                SolutionStep("\\operatorname{tr}(AB)=\(Self.sum(diagonal))=\(value)", result: .integer(value))
            ],
            params: ["a": Self.encoded(a), "b": Self.encoded(b), "n": String(n)], shape: ":\(n)"
        )
    }

    private func vectorCombination(_ level: Int, random: inout ProblemRandom) -> Draft? {
        let n = level <= 2 ? 2 : level <= 4 ? 3 : 4
        let u = Self.values(n, bound: 3 + level, random: &random)
        let v = Self.values(n, bound: 3 + level, random: &random)
        let p = Self.signed(3 + level, random: &random)
        let q = Self.signed(3 + level, random: &random)
        let alpha = u.map { p * $0 }
        let beta = v.map { q * $0 }
        let total = zip(alpha, beta).map(+)
        guard alpha.contains(where: { $0 != 0 }), beta.contains(where: { $0 != 0 }),
              total.contains(where: { abs($0) > 1 }) else { return nil }
        let answer = Answer.vector(total)
        return Draft(
            statement: "pu+qv,\\quad p=\(p),\\ q=\(q),\\ u=\(Self.vector(u)),\\ v=\(Self.vector(v))", answer: answer,
            hints: ["Умножение на число действует покоординатно.", "Вычисли отдельно pu и qv.",
                    "Сложи координаты с одинаковым номером."],
            steps: [
                SolutionStep("pu=" + Self.vector(alpha), result: .vector(alpha)),
                SolutionStep("qv=" + Self.vector(beta), result: .vector(beta)),
                SolutionStep("pu+qv=" + Self.vector(total), result: answer)
            ],
            params: ["u": Self.encoded(u), "v": Self.encoded(v), "p": String(p), "q": String(q)], shape: ":\(n)"
        )
    }

    private func derivative(_ level: Int, random: inout ProblemRandom) -> Draft? {
        let degree = [2, 3, 3, 4, 5][level - 1]
        let coefficients = Self.values(degree, bound: 5 + level, random: &random) + [Self.signed(5 + level, random: &random)]
        guard let differentiated = MathExpression.polynomial(coefficients).derivative.polynomialCoefficients else { return nil }
        let answer = Answer.expression(Self.polynomial(differentiated))
        return Draft(
            statement: "\\frac{d}{dx}\\left(" + Self.polynomial(coefficients) + "\\right)", answer: answer,
            hints: ["Дифференцируй слагаемые по отдельности.", "Для x^n умножь на n и снизь степень на 1.",
                    "Производная постоянного слагаемого равна нулю."],
            steps: [
                SolutionStep("(a_k x^k)'= k a_k x^{k-1},\\quad (b_0,\\ldots,b_{\(degree - 1)})=" + Self.vector(differentiated),
                             result: .vector(differentiated)),
                SolutionStep("f'(x)=" + Self.polynomial(differentiated), result: answer)
            ],
            params: ["coefficients": Self.encoded(coefficients)], shape: ":\(degree)"
        )
    }

    private func limit(_ level: Int, random: inout ProblemRandom) -> Draft? {
        let point = Self.signed(2 + level / 2, random: &random)
        let a = Self.signed(3 + level, random: &random)
        let b = Self.signed(7 + level, random: &random)
        let value = Self.signed(18 + 5 * level, random: &random)
        guard abs(value) > 1 else { return nil }
        let c = value - point * (a * point + b)
        let quotient = [c, b, a]
        let numerator = [-point * c, c - point * b, b - point * a, a]
        let divisor = Self.polynomial([-point, 1])
        return Draft(
            statement: "\\lim_{x\\to \(point)}\\frac{\(Self.polynomial(numerator))}{\(divisor)}",
            answer: .integer(value),
            hints: ["При подстановке получается неопределённость 0/0.",
                    "Раздели числитель на линейный знаменатель без остатка.",
                    "Подставь предельное значение в полученный многочлен."],
            steps: [
                SolutionStep("P(x)=(\(divisor))( \(Self.polynomial(quotient)))", result: .vector(quotient)),
                SolutionStep("\\lim_{x\\to \(point)}\\frac{P(x)}{\(divisor)}=Q(\(point))=\(value)", result: .integer(value))
            ],
            params: ["coefficients": Self.encoded(numerator), "point": String(point)]
        )
    }

    private func integral(_ level: Int, random: inout ProblemRandom) -> Draft? {
        let degree = [3, 3, 4, 4, 5][level - 1]
        let lower = random.int((-2 - level / 3)...1)
        let upper = random.int((lower + 1)...(2 + level / 2))
        let middle = (1..<degree).map { exponent in Self.signed(exponent <= 2 ? 5 + level : 3, random: &random) }
        let antiderivative = [0] + middle + [Self.signed(2 + level / 2, random: &random)]
        let coefficients = antiderivative.enumerated().dropFirst().map { $0.offset * $0.element }
        let atUpper = Self.evaluate(antiderivative, at: upper)
        let atLower = Self.evaluate(antiderivative, at: lower)
        let value = atUpper - atLower
        guard (2...240).contains(abs(value)), abs(atUpper) <= 400, abs(atLower) <= 400 else { return nil }
        return Draft(
            statement: "\\int_{\(lower)}^{\(upper)} \\left(" + Self.polynomial(coefficients) + "\\right)\\,dx",
            answer: .integer(value),
            hints: ["Найди первообразную каждого слагаемого.", "Для x^k увеличь степень на 1 и раздели на новую степень.",
                    "Вычти значение первообразной на нижнем пределе из значения на верхнем."],
            steps: [
                SolutionStep("F(x)=" + Self.polynomial(antiderivative), result: .vector(antiderivative)),
                SolutionStep("F(\(upper))=\(atUpper),\\quad F(\(lower))=\(atLower)", result: .vector([atUpper, atLower])),
                SolutionStep("F(\(upper))-F(\(lower))=\(atUpper)-(\(atLower))=\(value)", result: .integer(value))
            ],
            params: ["coefficients": Self.encoded(coefficients), "lower": String(lower), "upper": String(upper)],
            shape: ":\(degree)"
        )
    }

    private func extremum(_ level: Int, random: inout ProblemRandom) -> Draft? {
        let a = Self.signed(3 + level, random: &random)
        let b = Self.signed(8 + 4 * level, random: &random)
        let c = Self.signed(24 + 6 * level, random: &random)
        guard let value = Rational(-b, 2 * a), abs(value.numerator) != value.denominator else { return nil }
        let answer = Answer.rational(value.numerator, value.denominator)
        let coefficients = [c, b, a]
        let extremumType = a > 0 ? "\\min" : "\\max"
        return Draft(
            statement: "x_{\(extremumType)}\\quad\\text{для}\\quad f(x)=" + Self.polynomial(coefficients),
            answer: answer,
            hints: ["Квадратичная функция имеет одну вершину.", "Её производная линейна и равна нулю в вершине.",
                    "Реши уравнение ax+b=0 для коэффициентов производной."],
            steps: [
                SolutionStep("f'(x)=" + Self.polynomial([b, 2 * a]) + "=0", result: .vector([2 * a, b])),
                SolutionStep("x_{\(extremumType)}=\\frac{\(-b)}{\(2 * a)}=" + Self.fraction(value), result: answer)
            ],
            params: ["coefficients": Self.encoded(coefficients)]
        )
    }

    private func series(_ level: Int, random: inout ProblemRandom) -> Draft? {
        let q = random.int((4 + level)...(22 + 3 * level))
        let p = Self.signed(q - 1, random: &random)
        let first = Self.signed(25 + 4 * level, random: &random)
        guard let ratio = Rational(p, q), ratio.denominator == q,
              let complement = Rational(q - p, q), let total = Rational(first * q, q - p),
              total.numerator.magnitude <= 650, abs(total.doubleValue) <= 100, abs(total.doubleValue) > 1 else { return nil }
        let answer = Answer.rational(total.numerator, total.denominator)
        return Draft(
            statement: "\\sum_{k=0}^{\\infty} (\(first))\\left(" + Self.fraction(ratio) + "\\right)^k",
            answer: answer,
            hints: ["Это бесконечная геометрическая прогрессия.",
                    "Проверь, что модуль знаменателя прогрессии меньше единицы.",
                    "Раздели первый член на разность между единицей и знаменателем прогрессии."],
            steps: [
                SolutionStep("|r|<1,\\quad 1-r=" + Self.fraction(complement),
                             result: .rational(complement.numerator, complement.denominator)),
                SolutionStep("S=\\frac{a_1}{1-r}=\\frac{\(first * q)}{\(q - p)}=" + Self.fraction(total), result: answer)
            ],
            params: ["first": String(first), "p": String(p), "q": String(q)]
        )
    }

    private static func signed(_ bound: Int, random: inout ProblemRandom) -> Int {
        let magnitude = random.int(1...bound)
        return random.int(0...1) == 0 ? magnitude : -magnitude
    }

    private static func values(_ count: Int, bound: Int, random: inout ProblemRandom) -> [Int] {
        (0..<count).map { _ in random.int(-bound...bound) }
    }

    private static func rows(_ values: [Int], width: Int) -> [[Int]] {
        stride(from: 0, to: values.count, by: width).map { Array(values[$0..<($0 + width)]) }
    }

    private static func encoded(_ values: [Int]) -> String { values.map(String.init).joined(separator: ",") }
    private static func vector(_ values: [Int]) -> String { "\\left(" + encoded(values) + "\\right)" }
    private static func column(_ values: [Int]) -> String { matrix(values.map { [$0] }) }
    private static func matrix(_ rows: [[Int]]) -> String { matrix(rows.map { $0.map(String.init) }) }

    private static func matrix(_ rows: [[String]]) -> String {
        "\\begin{pmatrix}" + rows.map { $0.joined(separator: "&") }.joined(separator: "\\\\") + "\\end{pmatrix}"
    }

    private static func polynomial(_ coefficients: [Int]) -> String {
        var terms: [String] = []
        for (degree, coefficient) in coefficients.enumerated().reversed() where coefficient != 0 {
            let sign = coefficient < 0 ? "-" : terms.isEmpty ? "" : "+"
            let magnitude = coefficient.magnitude
            let number = degree == 0 || magnitude != 1 ? String(magnitude) : ""
            let variable = degree == 0 ? "" : degree == 1 ? "x" : "x^{\(degree)}"
            terms.append(sign + number + variable)
        }
        return terms.isEmpty ? "0" : terms.joined()
    }

    private static func evaluate(_ coefficients: [Int], at x: Int) -> Int {
        coefficients.reversed().reduce(0) { $0 * x + $1 }
    }

    private static func sum(_ values: [Int]) -> String { values.map { "(\($0))" }.joined(separator: "+") }

    private static func fraction(_ value: Rational) -> String {
        if value.denominator == 1 { return String(value.numerator) }
        return "\\frac{\(value.numerator)}{\(value.denominator)}"
    }
}

private struct Draft {
    let statement: String
    let answer: Answer
    let hints: [String]
    let steps: [SolutionStep]
    let params: [String: String]
    var shape = ""
    var commonErrors: [String: String] = [:]
}
