public enum DiscreteCatalog {
    public static let templates: [any ProblemTemplate] = DiscreteTemplate.allCases.map { $0 as any ProblemTemplate }
        + DiscreteSupplement.templates
}

private enum DiscreteTemplate: String, CaseIterable, ProblemTemplate {
    case combinations = "discrete.combinations"
    case truthRows = "discrete.truthRows"
    case relation = "discrete.relation"
    case inverse = "discrete.inverse"
    case remainders = "discrete.remainders"
    case components = "discrete.components"
    case prufer = "discrete.prufer"
    case recurrence = "discrete.recurrence"

    var id: String { rawValue }
    var subject: ProblemSubject { .discrete }

    var topic: String {
        switch self {
        case .combinations: return "Сочетания и правило произведения"
        case .truthRows: return "Таблицы истинности"
        case .relation: return "Свойства отношений"
        case .inverse: return "Обратный элемент по модулю"
        case .remainders: return "Китайская теорема об остатках"
        case .components: return "Компоненты связности"
        case .prufer: return "Деревья и код Прюфера"
        case .recurrence: return "Рекуррентности"
        }
    }

    var tags: [String] {
        switch self {
        case .combinations: return ["комбинаторика", "сочетания"]
        case .truthRows: return ["логика", "КНФ"]
        case .relation: return ["множества", "отношения"]
        case .inverse, .remainders: return ["теория чисел", "сравнения"]
        case .components, .prufer: return ["графы"]
        case .recurrence: return ["последовательности"]
        }
    }

    func generate(seed: UInt64, difficulty: Int) -> Problem? {
        guard difficulties.contains(difficulty) else { return nil }
        var random = ProblemRandom(seed: seed)
        for _ in 0..<80 {
            if let draft = draw(difficulty, random: &random) {
                return Problem(templateID: id, subject: subject, topic: topic, seed: seed, difficulty: difficulty,
                               statementLaTeX: draft.statement, answer: draft.answer, hints: draft.hints,
                               solutionSteps: draft.steps, params: draft.params, skeleton: id + draft.shape)
            }
        }
        return nil
    }

    private func draw(_ level: Int, random: inout ProblemRandom) -> DiscreteDraft? {
        switch self {
        case .combinations: return combinations(level, random: &random)
        case .truthRows: return truthRows(level, random: &random)
        case .relation: return relation(level, random: &random)
        case .inverse: return inverse(level, random: &random)
        case .remainders: return remainders(level, random: &random)
        case .components: return components(level, random: &random)
        case .prufer: return prufer(level, random: &random)
        case .recurrence: return recurrence(level, random: &random)
        }
    }

    private func combinations(_ level: Int, random: inout ProblemRandom) -> DiscreteDraft? {
        let groups = level < 3 ? 3 : 4
        let counts = (0..<groups).map { _ in random.int(3...(11 + level)) }
        let picks = (0..<groups).map { _ in random.int(1...(level < 4 ? 2 : 3)) }
        let choices = zip(counts, picks).map { n, k in
            (1...k).reduce(1) { count, i in count * (n - i + 1) / i }
        }
        let total = choices.reduce(1, *)
        guard total <= 60_000 else { return nil }
        let terms = zip(counts, picks).map { "\\binom{\($0)}{\($1)}" }.joined(separator: "\\cdot")
        return DiscreteDraft(
            statement: Self.lines([
                "\\text{Размеры различимых групп: }" + Self.tuple(counts),
                "\\text{Из групп нужно взять соответственно: }" + Self.tuple(picks),
                "\\text{Сколько способов выбрать, если порядок не важен?}"
            ]),
            answer: .integer(total),
            hints: ["Порядок выбора внутри каждой группы не важен.",
                    "Для группы размера n и выбора k используй число сочетаний.",
                    "Выборы из разных групп независимы: перемножь числа способов."],
            steps: [
                SolutionStep(terms + ",\\quad \\text{по группам: }" + Self.tuple(choices), result: .vector(choices)),
                SolutionStep(choices.map(String.init).joined(separator: "\\cdot") + "=\(total)", result: .integer(total))
            ],
            params: ["counts": Self.csv(counts), "picks": Self.csv(picks)], shape: ":\(groups)"
        )
    }

    private func truthRows(_ level: Int, random: inout ProblemRandom) -> DiscreteDraft? {
        let n = 4 + (level - 1) / 2
        let clauseCount = 3 + level / 2
        var clauses: [[Int]] = []
        for _ in 0..<20 where clauses.count < clauseCount {
            let variables = Self.shuffled(Array(1...n), random: &random).prefix(2 + (level + 1) / 4).sorted()
            let clause = variables.map { random.int(0...1) == 1 ? $0 : -$0 }
            if !clauses.contains(clause) { clauses.append(clause) }
        }
        guard clauses.count == clauseCount else { return nil }
        clauses.sort { $0.lexicographicallyPrecedes($1) }
        let passing = (0..<(1 << n)).filter { row in
            clauses.allSatisfy { clause in
                clause.contains { literal in
                    let bit = row & (1 << (n - abs(literal))) != 0
                    return bit == (literal > 0)
                }
            }
        }
        guard (2...((1 << n) - 2)).contains(passing.count) else { return nil }
        let latex = clauses.map { clause in
            "(" + clause.map { ($0 < 0 ? "\\neg " : "") + "x_{\(abs($0))}" }.joined(separator: "\\lor ") + ")"
        }
        let formula = stride(from: 0, to: latex.count, by: 2).map { start in
            latex[start..<min(start + 2, latex.count)].joined(separator: "\\land ")
        }.joined(separator: "\\\\{}\\land ")
        return DiscreteDraft(
            statement: Self.lines([
                "\\text{Сколько наборов }(x_1,\\ldots,x_{\(n)})\\text{ удовлетворяют формуле?}",
                formula
            ]),
            answer: .integer(passing.count),
            hints: ["Дизъюнкция ложна, когда все её литералы ложны.",
                    "Пронумеруй наборы от 0, используя x₁ как старший бит.",
                    "Оставь только наборы, на которых истинны все дизъюнкции."],
            steps: [
                SolutionStep(Self.lines(["\\text{Номера подходящих наборов:}", Self.tuple(passing)]),
                             result: .ordered(passing)),
                SolutionStep("\\text{Число наборов: }" + String(passing.count), result: .integer(passing.count))
            ],
            params: ["n": String(n), "clauses": clauses.map(Self.csv).joined(separator: ";")],
            shape: ":\(n):\(clauseCount)"
        )
    }

    private func relation(_ level: Int, random: inout ProblemRandom) -> DiscreteDraft? {
        let n = 3 + level
        let labels = Self.shuffled(Array(1...(24 + 4 * level)), random: &random).prefix(n).sorted()
        let reflexive = random.int(0...1) == 1
        let symmetric = random.int(0...1) == 1
        let transitive = random.int(0...1) == 1
        var pairs = (0..<n).map { _ in (0..<n).map { _ in random.int(0...1) } }
        if transitive && symmetric {
            let groups = (0..<n).map { i in i == 0 ? -1 : random.int(0...(n / 2)) }
            pairs = groups.map { group in groups.map { $0 == group ? 1 : 0 } }
        } else if transitive {
            for i in 0..<n {
                for j in 0..<i { pairs[i][j] = 0 }
            }
            for k in 0..<n {
                for i in 0..<k where pairs[i][k] == 1 {
                    for j in (k + 1)..<n where pairs[k][j] == 1 { pairs[i][j] = 1 }
                }
            }
        } else if symmetric {
            for i in 0..<n { for j in 0..<i { pairs[i][j] = pairs[j][i] } }
        }
        if reflexive {
            for i in 0..<n { pairs[i][i] = 1 }
        } else {
            pairs[0][0] = 0
        }

        let flattened = pairs.flatMap { $0 }
        guard flattened.contains(0), flattened.contains(1) else { return nil }
        let loopsMissing = (0..<n).filter { pairs[$0][$0] == 0 }.count
        var reverseMissing = 0
        var compositionMissing = 0
        for i in 0..<n {
            for j in 0..<n where pairs[i][j] == 1 {
                if pairs[j][i] == 0 { reverseMissing += 1 }
                for k in 0..<n where pairs[j][k] == 1 && pairs[i][k] == 0 { compositionMissing += 1 }
            }
        }
        let violations = [loopsMissing, reverseMissing, compositionMissing]
        let truth = violations.map { $0 == 0 ? 1 : 0 }
        let matrix = "\\begin{pmatrix}" + pairs.map { $0.map(String.init).joined(separator: "&") }
            .joined(separator: "\\\\") + "\\end{pmatrix}"
        return DiscreteDraft(
            statement: Self.lines([
                "S=\\{" + Self.csv(labels) + "\\},\\quad R=" + matrix,
                "\\text{Строки и столбцы идут в порядке элементов }S.",
                "\\text{Ответ: 0 или 1 для рефлексивности,}",
                "\\text{симметричности и транзитивности по порядку.}"
            ]),
            answer: .vector(truth),
            hints: ["Для рефлексивности проверь всю главную диагональ.",
                    "Для симметричности сравни попарно элементы по разные стороны диагонали.",
                    "Транзитивность нарушается, если путь из двух рёбер есть, а прямого ребра нет."],
            steps: [
                SolutionStep(Self.lines(["\\text{Пропущенные петли, обратные рёбра,}",
                                        "\\text{нарушенные композиции: }" + Self.tuple(violations)]),
                             result: .vector(violations)),
                SolutionStep("\\text{Ставим 1 там, где нарушений нет: }" + Self.tuple(truth), result: .vector(truth))
            ],
            params: ["labels": Self.csv(labels), "matrix": Self.csv(flattened)],
            shape: ":\(n)"
        )
    }

    private func inverse(_ level: Int, random: inout ProblemRandom) -> DiscreteDraft? {
        let modulus = random.int((12 + 6 * level)...(180 + 100 * level))
        let a = random.int(2...(modulus - 2))
        guard let coefficients = Self.bezout(a, modulus) else { return nil }
        let x = Self.residue(coefficients.a, modulo: modulus)
        return DiscreteDraft(
            statement: Self.lines(["\(a)x\\equiv 1\\pmod{\(modulus)}",
                                   "\\text{Найди }x\\text{ среди }0,\\ldots,\(modulus - 1)."]),
            answer: .integer(x),
            hints: ["Обратный элемент существует при НОД, равном единице.",
                    "Расширенный алгоритм Евклида даёт коэффициенты равенства Безу.",
                    "Приведи коэффициент при числе слева к неотрицательному остатку."],
            steps: [
                SolutionStep("\(a)\\cdot(\(coefficients.a))+\(modulus)\\cdot(\(coefficients.b))=1",
                             result: .vector([coefficients.a, coefficients.b])),
                SolutionStep("x\\equiv \(coefficients.a)\\equiv \(x)\\pmod{\(modulus)}", result: .integer(x))
            ],
            params: ["a": String(a), "m": String(modulus)]
        )
    }

    private func remainders(_ level: Int, random: inout ProblemRandom) -> DiscreteDraft? {
        let m = random.int((4 + level)...(16 + 3 * level))
        let n = random.int((m + 1)...(23 + 5 * level))
        guard let coefficients = Self.bezout(m, n) else { return nil }
        let a = random.int(1...(m - 1))
        let b = random.int(1...(n - 1))
        let k = Self.residue((b - a) * coefficients.a, modulo: n)
        let x = a + k * m
        guard k > 1, (2...1000).contains(x) else { return nil }
        return DiscreteDraft(
            statement: Self.lines(["x\\equiv \(a)\\pmod{\(m)},\\quad x\\equiv \(b)\\pmod{\(n)}",
                                   "\\text{Найди }x\\text{ среди }0,\\ldots,\(m * n - 1)."]),
            answer: .integer(x),
            hints: ["Запиши x как остаток из первого сравнения плюс кратное первого модуля.",
                    "Подставь выражение во второе сравнение и найди обратный к первому модулю.",
                    "Подставь найденный неотрицательный остаток обратно в выражение для x."],
            steps: [
                SolutionStep("x=\(a)+\(m)k,\\quad \(m)k\\equiv \(b - a)\\pmod{\(n)},\\quad k\\equiv \(k)\\pmod{\(n)}",
                             result: .integer(k)),
                SolutionStep("x=\(a)+\(m)\\cdot\(k)=\(x)", result: .integer(x))
            ],
            params: ["m": String(m), "n": String(n), "a": String(a), "b": String(b)]
        )
    }

    private func components(_ level: Int, random: inout ProblemRandom) -> DiscreteDraft? {
        let n = 6 + level
        let count = random.int(2...(level < 3 ? 3 : 4))
        let vertices = Self.shuffled(Array(1...n), random: &random)
        var groups = vertices.prefix(count).map { [$0] }
        for vertex in vertices.dropFirst(count) { groups[random.int(0...(count - 1))].append(vertex) }
        var edges = Set<DiscreteEdge>()
        for group in groups {
            for j in group.indices.dropFirst() {
                let parent = random.int(0...(j - 1))
                edges.insert(DiscreteEdge(group[parent], group[j]))
                for i in 0..<j where random.int(0...9) < level {
                    edges.insert(DiscreteEdge(group[i], group[j]))
                }
            }
        }
        let sortedGroups = groups.map { $0.sorted() }.sorted { $0[0] < $1[0] }
        return DiscreteDraft(
            statement: Self.graph(n: n, edges: edges, question: "Сколько компонент связности у графа?"),
            answer: .integer(count),
            hints: ["Связность учитывает путь, даже если прямого ребра нет.",
                    "Начни с любой вершины и отметь всех достижимых из неё.",
                    "Повтори для непосещённых вершин. Изолированная вершина образует компоненту."],
            steps: [
                SolutionStep(Self.lines(["\\text{Компоненты:}", sortedGroups.map { "\\{" + Self.csv($0) + "\\}" }
                    .joined(separator: ",\\;")]), result: .ordered(sortedGroups.map(\.count))),
                SolutionStep("\\text{Число компонент: }" + String(count), result: .integer(count))
            ],
            params: ["n": String(n), "edges": Self.edgeParameters(edges)], shape: ":\(n)"
        )
    }

    private func prufer(_ level: Int, random: inout ProblemRandom) -> DiscreteDraft? {
        let n = 6 + level
        let code = (0..<(n - 2)).map { _ in random.int(1...n) }
        var degrees = Array(repeating: 1, count: n + 1)
        for vertex in code { degrees[vertex] += 1 }
        var removed: [Int] = []
        var edges = Set<DiscreteEdge>()
        for vertex in code {
            guard let leaf = (1...n).first(where: { degrees[$0] == 1 }) else { return nil }
            edges.insert(DiscreteEdge(leaf, vertex))
            degrees[leaf] = 0
            degrees[vertex] -= 1
            removed.append(leaf)
        }
        let last = (1...n).filter { degrees[$0] == 1 }
        guard last.count == 2, Set(code).count > 1 else { return nil }
        edges.insert(DiscreteEdge(last[0], last[1]))
        let neighbors = zip(removed, code).map { "\($0)\\mapsto \($1)" }
        return DiscreteDraft(
            statement: Self.graph(n: n, edges: edges, question: "Запиши код Прюфера дерева по порядку."),
            answer: .ordered(code),
            hints: ["На каждом шаге выбери лист с наименьшим номером.",
                    "Добавь в код соседа листа, затем удали лист и его ребро.",
                    "Остановись, когда останутся две вершины."],
            steps: [
                SolutionStep(Self.lines(["\\text{Удалённый лист и его сосед:}", neighbors.joined(separator: ",\\;")]),
                             result: .ordered(removed)),
                SolutionStep("\\text{Код: }" + Self.tuple(code), result: .ordered(code))
            ],
            params: ["n": String(n), "edges": Self.edgeParameters(edges)], shape: ":\(n)"
        )
    }

    private func recurrence(_ level: Int, random: inout ProblemRandom) -> DiscreteDraft? {
        let n = random.int((4 + level / 2)...(5 + level / 2))
        let a = random.int((-8 - level)...(8 + level))
        let b = random.int((-11 - level)...(11 + level))
        let shift = random.int((-7 - level)...(7 + level))
        guard shift != 0, a != b else { return nil }
        var sequence = [a, b]
        for i in 2...n { sequence.append(sequence[i - 1] + sequence[i - 2] + shift) }
        let value = sequence[n]
        guard (2...450).contains(abs(value)) else { return nil }
        let shiftLaTeX = shift > 0 ? "+\(shift)" : String(shift)
        let steps = (2...n).map { i in
            SolutionStep("a_{\(i)}=(\(sequence[i - 1]))+(\(sequence[i - 2]))\(shiftLaTeX)=\(sequence[i])",
                         result: .integer(sequence[i]))
        }
        return DiscreteDraft(
            statement: Self.lines([
                "a_0=\(a),\\quad a_1=\(b),\\quad a_{k+2}=a_{k+1}+a_k" + shiftLaTeX,
                "\\text{Найди }a_{\(n)}."
            ]),
            answer: .integer(value),
            hints: ["Каждый новый член зависит от двух предыдущих.", "Начни с a₂ и обновляй пару предыдущих членов.",
                    "Учитывай постоянное слагаемое на каждом переходе."],
            steps: steps,
            params: ["a": String(a), "b": String(b), "shift": String(shift), "n": String(n)],
            shape: ""
        )
    }

    private static func bezout(_ a: Int, _ b: Int) -> (a: Int, b: Int)? {
        var (r0, r1) = (a, b)
        var (s0, s1) = (1, 0)
        var (t0, t1) = (0, 1)
        while r1 != 0 {
            let (q, r) = (r0 / r1, r0 % r1)
            (r0, r1) = (r1, r)
            (s0, s1) = (s1, s0 - q * s1)
            (t0, t1) = (t1, t0 - q * t1)
        }
        return r0 == 1 ? (s0, t0) : nil
    }

    private static func residue(_ n: Int, modulo m: Int) -> Int { (n % m + m) % m }

    private static func graph(n: Int, edges: Set<DiscreteEdge>, question: String) -> String {
        let pairs = sortedEdges(edges).map { "\\{\($0.a),\($0.b)\\}" }
        let groups = stride(from: 0, to: pairs.count, by: 5).map { start in
            pairs[start..<min(start + 5, pairs.count)].joined(separator: ",\\;")
        }
        return lines(["V=\\{1,\\ldots,\(n)\\}", "\\text{Неориентированные рёбра:}"] + groups +
                     ["\\text{" + question + "}"])
    }

    private static func edgeParameters(_ edges: Set<DiscreteEdge>) -> String {
        sortedEdges(edges).map { "\($0.a)-\($0.b)" }.joined(separator: ",")
    }

    private static func sortedEdges(_ edges: Set<DiscreteEdge>) -> [DiscreteEdge] {
        edges.sorted { ($0.a, $0.b) < ($1.a, $1.b) }
    }

    private static func shuffled(_ input: [Int], random: inout ProblemRandom) -> [Int] {
        var values = input
        for index in values.indices.dropFirst().reversed() {
            values.swapAt(index, random.int(0...index))
        }
        return values
    }

    private static func csv(_ values: [Int]) -> String { values.map(String.init).joined(separator: ",") }
    private static func tuple(_ values: [Int]) -> String { "\\left(" + csv(values) + "\\right)" }
    private static func lines(_ text: [String]) -> String {
        "\\begin{gathered}" + text.joined(separator: "\\\\") + "\\end{gathered}"
    }
}

private struct DiscreteEdge: Hashable {
    let a: Int
    let b: Int

    init(_ u: Int, _ v: Int) {
        (a, b) = (min(u, v), max(u, v))
    }
}

private struct DiscreteDraft {
    let statement: String
    let answer: Answer
    let hints: [String]
    let steps: [SolutionStep]
    let params: [String: String]
    var shape = ""
}
