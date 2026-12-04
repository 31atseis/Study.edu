enum DiscreteSupplement {
    static let templates: [any ProblemTemplate] = SupplementTemplate.allCases.map { $0 }
}

private enum SupplementTemplate: String, CaseIterable, ProblemTemplate {
    case placements = "discrete.placements"
    case sdnf = "discrete.sdnf"
    case gcd = "discrete.gcd"
    case eulerFermat = "discrete.eulerFermat"
    case degrees = "discrete.degrees"
    case eulerTrail = "discrete.eulerTrail"
    case hamilton = "discrete.hamilton"

    var id: String { rawValue }
    var subject: ProblemSubject { .discrete }

    var topic: String {
        switch self {
        case .placements: return "Размещения и включения-исключения"
        case .sdnf: return "СДНФ и равносильность формул"
        case .gcd: return "Алгоритм Евклида"
        case .eulerFermat: return "Функция Эйлера и малая теорема Ферма"
        case .degrees: return "Степени вершин"
        case .eulerTrail: return "Эйлеровы пути и циклы"
        case .hamilton: return "Гамильтоновы циклы"
        }
    }

    var tags: [String] {
        switch self {
        case .placements: return ["комбинаторика", "размещения"]
        case .sdnf: return ["логика", "СДНФ"]
        case .gcd, .eulerFermat: return ["теория чисел"]
        case .degrees, .eulerTrail, .hamilton: return ["графы"]
        }
    }

    func generate(seed: UInt64, difficulty: Int) -> Problem? {
        guard difficulties.contains(difficulty) else { return nil }
        var random = ProblemRandom(seed: seed)
        for _ in 0..<72 {
            if let draft = draw(difficulty, r: &random) {
                return Problem(templateID: id, subject: subject, topic: topic, seed: seed, difficulty: difficulty,
                               statementLaTeX: draft.statement, answer: draft.answer, hints: draft.hints,
                               solutionSteps: draft.steps, params: draft.params, skeleton: id + draft.shape)
            }
        }
        return nil
    }

    private func draw(_ d: Int, r: inout ProblemRandom) -> SupplementDraft? {
        switch self {
        case .placements: return placements(d, r: &r)
        case .sdnf: return sdnf(d, r: &r)
        case .gcd: return gcd(d, r: &r)
        case .eulerFermat: return eulerFermat(d, r: &r)
        case .degrees: return degrees(d, r: &r)
        case .eulerTrail: return eulerTrail(d, r: &r)
        case .hamilton: return hamilton(d, r: &r)
        }
    }

    private func placements(_ d: Int, r: inout ProblemRandom) -> SupplementDraft? {
        let n = r.int((6 + d)...(11 + d / 2))
        let k = 3 + d / 2
        let bans = Self.shuffled((0..<(k * n)).map { $0 }, r: &r).prefix(2 + d).sorted()
        let restrictions = bans.map { ($0 / n + 1, $0 % n + 1) }
        var includedBySize = [Int](repeating: 0, count: restrictions.count + 1)
        for mask in 0..<(1 << restrictions.count) {
            var slots = Set<Int>()
            var people = Set<Int>()
            var compatible = true
            for i in restrictions.indices where mask & (1 << i) != 0 {
                let (slot, person) = restrictions[i]
                if !slots.insert(slot).inserted || !people.insert(person).inserted {
                    compatible = false
                    break
                }
            }
            if compatible {
                let fixed = slots.count
                includedBySize[fixed] += Self.arrangements(n - fixed, k - fixed)
            }
        }
        let total = includedBySize.enumerated().reduce(0) { $0 + ($1.offset.isMultiple(of: 2) ? $1.element : -$1.element) }
        guard (2...100_000).contains(total) else { return nil }
        let pairs = restrictions.map { "(\($0),\($1))" }
        return SupplementDraft(
            statement: Self.lines([
                "\\text{Выбери }\(k)\\text{ из }\(n)\\text{ кандидатов с номерами от 1.}",
                "\\text{Рассади выбранных на }\(k)\\text{ пронумерованных мест.}",
                "\\text{На месте }i\\text{ нельзя выбирать кандидата }j",
                "\\text{для пар }(i,j):"
            ] + Self.wrap(pairs) + ["\\text{Сколько есть допустимых рассадок?}"]),
            answer: .integer(total),
            hints: ["Сначала посчитай упорядоченные выборы, не проверяя запреты.",
                    "Два запрета могут одновременно нарушиться лишь при разных местах и кандидатах.",
                    "Вычти одиночные нарушения, прибавь попарные совместные нарушения и продолжи."],
            steps: [
                SolutionStep(Self.lines(["\\text{Суммы размеров пересечений по их порядку:}",
                                        Self.tuple(includedBySize)]), result: .vector(includedBySize)),
                SolutionStep("\\text{Чередуем знаки: }" + includedBySize.enumerated().map {
                    ($0.offset == 0 ? "" : $0.offset.isMultiple(of: 2) ? "+" : "-") + String($0.element)
                }.joined() + "=\(total)", result: .integer(total))
            ],
            params: ["n": String(n), "k": String(k), "bans": Self.csv(bans)], shape: ":\(k):\(bans.count)"
        )
    }

    private func sdnf(_ d: Int, r: inout ProblemRandom) -> SupplementDraft? {
        let n = 4 + (d - 1) / 2
        let termCount = 3 + d / 2
        let width = n == 4 ? 2 : d == 5 ? 4 : 3
        var a: [[Int]] = []
        for _ in 0..<32 where a.count < termCount {
            let literals = Self.shuffled(Array(1...n), r: &r).prefix(width).sorted()
            let term = literals.map { r.int(0...1) == 1 ? $0 : -$0 }
            if !a.contains(term) { a.append(term) }
        }
        guard a.count == termCount else { return nil }
        a.sort { $0.lexicographicallyPrecedes($1) }
        var b = a
        let mutate = r.int(0...1) == 1
        if mutate {
            let i = r.int(0...(termCount - 1))
            let j = r.int(0...(width - 1))
            b[i][j] = -b[i][j]
            b.sort { $0.lexicographicallyPrecedes($1) }
        }

        func rows(_ terms: [[Int]]) -> [Int] {
            (0..<(1 << n)).filter { row in
                terms.contains { term in
                    term.allSatisfy { literal in
                        (row & (1 << (n - abs(literal))) != 0) == (literal > 0)
                    }
                }
            }
        }

        let left = rows(a)
        let right = rows(b)
        let equivalent = left == right
        guard equivalent != mutate, (2...18).contains(left.count), !right.isEmpty else { return nil }
        let answer = [equivalent ? 1 : 0] + left
        let aLatex = a.map { "(" + $0.map(Self.literal).joined(separator: "\\land ") + ")" }
        let bLatex = b.map { "(" + $0.map { Self.literal(-$0) }.joined(separator: "\\lor ") + ")" }
        let explanation = left == right ? "A\\equiv B" : "A\\not\\equiv B"
        return SupplementDraft(
            statement: Self.lines([
                "A=" + Self.joinFormula(aLatex, by: "\\lor "),
                "B=\\neg C,\\quad C=" + Self.joinFormula(bLatex, by: "\\land "),
                "\\text{Переменные: }x_1,\\ldots,x_{\(n)}.",
                "\\text{В ответе сначала 1, если }A\\equiv B,\\text{ иначе 0.}",
                "\\text{Затем номера минтермов СДНФ }A\\text{ по возрастанию.}",
                "\\text{Нумеруй от 0, } x_1\\text{ — старший бит.}"
            ]),
            answer: .ordered(answer),
            hints: ["Каждая истинная строка формулы задаёт ровно один минтерм СДНФ.",
                    "Для B можно сначала перенести отрицание через скобки по законам де Моргана.",
                    "Формулы равносильны, когда их значения совпадают во всех строках."],
            steps: [
                SolutionStep(Self.lines(["\\text{Истинные строки }A:", Self.tuple(left)]), result: .ordered(left)),
                SolutionStep(Self.lines(["\\text{Истинные строки }B:", Self.tuple(right)]), result: .ordered(right)),
                SolutionStep(Self.lines([explanation, "\\text{Ответ: }" + Self.tuple(answer)]), result: .ordered(answer))
            ],
            params: ["n": String(n), "a": a.map(Self.csv).joined(separator: ";"),
                     "b": b.map(Self.csv).joined(separator: ";")], shape: ":\(n):\(termCount):\(width)"
        )
    }

    private func gcd(_ d: Int, r: inout ProblemRandom) -> SupplementDraft? {
        let factor = r.int(2...(12 + 4 * d))
        let first = factor * r.int(3...(55 + 10 * d))
        let second = factor * r.int(3...(55 + 10 * d))
        let a = max(first, second)
        let b = min(first, second)
        guard a != b, a <= 2400 else { return nil }
        var (large, small) = (a, b)
        var steps: [SolutionStep] = []
        while small != 0 {
            let quotient = large / small
            let remainder = large % small
            steps.append(SolutionStep("\(large)=\(small)\\cdot\(quotient)+\(remainder)", result: .integer(remainder)))
            (large, small) = (small, remainder)
        }
        guard steps.count >= 2, large == factor else { return nil }
        let answer = Answer.integer(large)
        steps.append(SolutionStep("\\gcd(\(a),\(b))=\(large)", result: answer))
        return SupplementDraft(
            statement: "\\text{Найди }\\gcd(\(a),\(b)).",
            answer: answer,
            hints: ["НОД не меняется при переходе от пары a, b к паре b и остаток.",
                    "На каждом шаге дели большее число на меньшее с остатком.",
                    "Как только остаток станет нулём, последним ненулевым числом будет НОД."],
            steps: steps, params: ["a": String(a), "b": String(b)]
        )
    }

    private func eulerFermat(_ d: Int, r: inout ProblemRandom) -> SupplementDraft? {
        let primes = [3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37, 41, 43, 47, 53, 59, 61, 67, 71, 73, 79, 83, 89, 97]
        let prime = d < 3
        let p = prime ? primes[r.int(4...(13 + 4 * d))] : primes[r.int(0...(2 + d))]
        let q = prime ? 1 : primes[r.int(1...(4 + d))]
        guard p != q else { return nil }
        let m = p * q
        let a = r.int(2...(m - 2))
        guard a % p != 0, prime || a % q != 0 else { return nil }
        let phi = prime ? p - 1 : (p - 1) * (q - 1)
        let remainder = r.int(2...min(phi - 1, 4 + 2 * d))
        let exponent = r.int(2...(7 + 4 * d)) * phi + remainder
        let reduced = Self.modularPower(a, remainder, modulus: m)
        guard reduced > 1, remainder != exponent else { return nil }
        let answer = Answer.vector([phi, reduced])
        let formula = prime ? "\\varphi(\(m))=\(m)-1=\(phi)" :
            "\\varphi(\(m))=(\(p)-1)(\(q)-1)=\(phi)"
        return SupplementDraft(
            statement: Self.lines([
                "m=\(m),\\quad a=\(a),\\quad k=\(exponent)",
                "\\text{Запиши }(\\varphi(m),\\ a^k\\bmod m)\\text{,}",
                "\\text{выбрав неотрицательный остаток.}"
            ]),
            answer: answer,
            hints: ["Найди простые множители модуля и вычисли φ(m).",
                    "Для простого модуля используй малую теорему Ферма, иначе теорему Эйлера.",
                    "Сократи показатель по найденному периоду и вычисли остаток, сокращая после каждого умножения."],
            steps: [
                SolutionStep(formula, result: .integer(phi)),
                SolutionStep("k\\equiv \(remainder)\\pmod{\(phi)},\\quad a^k\\equiv a^{\(remainder)}\\pmod{\(m)}",
                             result: .integer(remainder)),
                SolutionStep("a^{\(remainder)}\\equiv \(reduced)\\pmod{\(m)},\\quad " + Self.tuple([phi, reduced]), result: answer)
            ],
            params: ["a": String(a), "m": String(m), "exponent": String(exponent)], shape: prime ? ":prime" : ":composite"
        )
    }

    private func degrees(_ d: Int, r: inout ProblemRandom) -> SupplementDraft? {
        let n = 6 + d
        let vertices = Self.shuffled(Array(1...n), r: &r)
        var graph = Set<SupplementEdge>()
        for i in vertices.indices.dropFirst() {
            graph.insert(SupplementEdge(vertices[i], vertices[r.int(0...(i - 1))]))
        }
        Self.addRandomEdges(2 + d, to: &graph, vertices: vertices, r: &r)
        let vector = Self.degrees(n, edges: graph)
        guard Set(vector).count >= 2 else { return nil }
        var rows: [SolutionStep] = []
        for vertex in 1...n {
            let neighbors = graph.compactMap { edge -> Int? in
                edge.left == vertex ? edge.right : edge.right == vertex ? edge.left : nil
            }.sorted()
            rows.append(SolutionStep("N(\(vertex))=\\{" + Self.csv(neighbors) + "\\},\\quad d(\(vertex))=\(neighbors.count)",
                                     result: .integer(neighbors.count)))
        }
        let answer = Answer.ordered(vector)
        rows.append(SolutionStep("\\left(d(1),\\ldots,d(\(n))\\right)=" + Self.tuple(vector), result: answer))
        return SupplementDraft(
            statement: Self.graph(n, graph, lines: ["\\text{Запиши степени вершин по возрастанию номера.}"]),
            answer: answer,
            hints: ["Степень вершины равна количеству рёбер с её участием.",
                    "Для каждой вершины составь список её соседей.",
                    "Для проверки сумма степеней должна быть вдвое больше числа рёбер."],
            steps: rows, params: Self.graphParams(n, graph), shape: ":\(n)"
        )
    }

    private func eulerTrail(_ d: Int, r: inout ProblemRandom) -> SupplementDraft? {
        let n = 7 + d
        let vertices = Self.shuffled(Array(1...n), r: &r)
        var graph = Self.cycle(vertices)
        for _ in 0..<(1 + d / 3) {
            let triangle = Array(Self.shuffled(vertices, r: &r).prefix(3))
            let edges = Self.cycle(triangle)
            if graph.isDisjoint(with: edges) { graph.formUnion(edges) }
        }
        let extra = r.int(0...2)
        var available = vertices
        for _ in 0..<extra {
            let edges = Self.missingEdges(among: available, from: graph)
            guard !edges.isEmpty else { return nil }
            let edge = edges[r.int(0...(edges.count - 1))]
            graph.insert(edge)
            available.removeAll { $0 == edge.left || $0 == edge.right }
        }
        let vector = Self.degrees(n, edges: graph)
        let odd = (1...n).filter { !vector[$0 - 1].isMultiple(of: 2) }
        let answer = Answer.integer(odd.isEmpty ? 1 : odd.count == 2 ? 2 : 0)
        return SupplementDraft(
            statement: Self.graph(n, graph, lines: [
                "\\text{Ответ 1 — есть эйлеров цикл, 2 — только открытый}",
                "\\text{эйлеров путь, 0 — нет ни пути, ни цикла.}"
            ]),
            answer: answer,
            hints: ["Эйлеров обход проходит каждое ребро ровно один раз.",
                    "Убедись, что все вершины графа лежат в одной компоненте.",
                    "В связном графе проверь число вершин нечётной степени."],
            steps: [
                SolutionStep("\\text{Степени по порядку: }" + Self.tuple(vector), result: .ordered(vector)),
                SolutionStep("\\text{Нечётных степеней }" + String(odd.count) + ":\\quad \\{" + Self.csv(odd) + "\\}",
                             result: .ordered(odd)),
                SolutionStep("\\text{Граф связен; классификация: }" + answer.display, result: answer)
            ],
            params: Self.graphParams(n, graph), shape: ":\(n)"
        )
    }

    private func hamilton(_ d: Int, r: inout ProblemRandom) -> SupplementDraft? {
        let n = 6 + d
        let vertices = Self.shuffled(Array(1...n), r: &r)
        let present = r.int(0...1) == 0
        var graph: Set<SupplementEdge>
        let explanation: SolutionStep
        if present {
            graph = Self.cycle(vertices)
            Self.addRandomEdges(1 + d, to: &graph, vertices: vertices, r: &r)
            let cycle = vertices + [vertices[0]]
            explanation = SolutionStep(Self.lines(["\\text{Подходящий цикл:}", cycle.map(String.init).joined(separator: "\\to ")]),
                                       result: .ordered(cycle))
        } else {
            let split = r.int(3...(n - 3))
            let left = Array(vertices.prefix(split))
            let right = Array(vertices.dropFirst(split))
            graph = Self.cycle(left).union(Self.cycle(right))
            Self.addRandomEdges(d / 2, to: &graph, vertices: left, r: &r)
            Self.addRandomEdges(d / 2, to: &graph, vertices: right, r: &r)
            let bridge = SupplementEdge(left[r.int(0...(left.count - 1))], right[r.int(0...(right.count - 1))])
            graph.insert(bridge)
            explanation = SolutionStep(Self.lines([
                "\\text{Единственное ребро между }\\{" + Self.csv(left.sorted()) + "\\}",
                "\\text{и }\\{" + Self.csv(right.sorted()) + "\\}\\text{ — мост }\\{" + "\(bridge.left),\(bridge.right)\\}.",
                "\\text{Цикл не может пересечь такой разрез ровно один раз.}"
            ]), result: .ordered([bridge.left, bridge.right]))
        }
        let answer = Answer.boolean(present)
        return SupplementDraft(
            statement: Self.graph(n, graph, lines: ["\\text{Есть ли гамильтонов цикл? Ответь «да» или «нет».}"]),
            answer: answer,
            hints: ["Гамильтонов цикл должен пройти каждую вершину ровно один раз и вернуться в начало.",
                    "Попробуй выписать циклический порядок, сверяя каждое ребро.",
                    "При отсутствии варианта поищи мост. Он делает такой цикл невозможным."],
            steps: [
                explanation,
                SolutionStep(present ? "\\text{Да, такой цикл существует.}" : "\\text{Нет, такого цикла нет.}",
                             result: answer)
            ],
            params: Self.graphParams(n, graph), shape: ":\(n)"
        )
    }

    private static func arrangements(_ n: Int, _ k: Int) -> Int {
        (0..<k).reduce(1) { $0 * (n - $1) }
    }

    private static func modularPower(_ value: Int, _ exponent: Int, modulus: Int) -> Int {
        var result = 1
        var factor = value
        var power = exponent
        while power > 0 {
            if !power.isMultiple(of: 2) { result = result * factor % modulus }
            factor = factor * factor % modulus
            power /= 2
        }
        return result
    }

    private static func literal(_ literal: Int) -> String {
        (literal < 0 ? "\\neg " : "") + "x_{\(abs(literal))}"
    }

    private static func joinFormula(_ terms: [String], by symbol: String) -> String {
        wrap(terms, perLine: 2, separator: symbol).joined(separator: "\\\\{}" + symbol)
    }

    private static func graph(_ n: Int, _ edges: Set<SupplementEdge>, lines question: [String]) -> String {
        let pairs = edges.sorted().map { "\\{\($0.left),\($0.right)\\}" }
        return lines(["V=\\{1,\\ldots,\(n)\\},\\quad\\text{неориентированные рёбра:}"] + wrap(pairs) + question)
    }

    private static func graphParams(_ n: Int, _ graph: Set<SupplementEdge>) -> [String: String] {
        ["n": String(n), "edges": graph.sorted().map { "\($0.left)-\($0.right)" }.joined(separator: ",")]
    }

    private static func cycle(_ vertices: [Int]) -> Set<SupplementEdge> {
        Set(vertices.indices.map { SupplementEdge(vertices[$0], vertices[($0 + 1) % vertices.count]) })
    }

    private static func missingEdges(among vertices: [Int], from graph: Set<SupplementEdge>) -> [SupplementEdge] {
        vertices.indices.flatMap { i in
            vertices.indices.dropFirst(i + 1).map { SupplementEdge(vertices[i], vertices[$0]) }
        }.filter { !graph.contains($0) }
    }

    private static func addRandomEdges(_ count: Int, to graph: inout Set<SupplementEdge>, vertices: [Int], r: inout ProblemRandom) {
        var possible = missingEdges(among: vertices, from: graph)
        for _ in 0..<min(count, possible.count) {
            graph.insert(possible.remove(at: r.int(0...(possible.count - 1))))
        }
    }

    private static func degrees(_ n: Int, edges: Set<SupplementEdge>) -> [Int] {
        var result = [Int](repeating: 0, count: n)
        for edge in edges {
            result[edge.left - 1] += 1
            result[edge.right - 1] += 1
        }
        return result
    }

    private static func shuffled(_ input: [Int], r: inout ProblemRandom) -> [Int] {
        var values = input
        for i in values.indices.dropFirst().reversed() { values.swapAt(i, r.int(0...i)) }
        return values
    }

    private static func csv(_ values: [Int]) -> String { values.map(String.init).joined(separator: ",") }
    private static func tuple(_ values: [Int]) -> String { "\\left(" + csv(values) + "\\right)" }

    private static func wrap(_ items: [String], perLine: Int = 5, separator: String = ",\\;") -> [String] {
        stride(from: 0, to: items.count, by: perLine).map { i in
            items[i..<min(i + perLine, items.count)].joined(separator: separator)
        }
    }

    private static func lines(_ rows: [String]) -> String {
        "\\begin{gathered}" + rows.joined(separator: "\\\\") + "\\end{gathered}"
    }
}

private struct SupplementEdge: Hashable, Comparable {
    let left: Int
    let right: Int

    init(_ a: Int, _ b: Int) {
        (left, right) = (min(a, b), max(a, b))
    }

    static func < (lhs: Self, rhs: Self) -> Bool { (lhs.left, lhs.right) < (rhs.left, rhs.right) }
}

private struct SupplementDraft {
    let statement: String
    let answer: Answer
    let hints: [String]
    let steps: [SolutionStep]
    let params: [String: String]
    var shape = ""
}
