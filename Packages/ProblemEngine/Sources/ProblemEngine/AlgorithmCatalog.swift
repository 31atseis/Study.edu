import Foundation

public enum AlgorithmCatalog {
    public static let templates: [any ProblemTemplate] = AlgorithmTemplate.allCases.map { $0 }
}

private enum AlgorithmTemplate: String, CaseIterable, ProblemTemplate {
    case sort, bubble, binarySearch, bfs, dfs, dijkstra, stack, queue, heap, bst, hash, asymptotics, master

    var id: String { "algorithms." + rawValue }
    var subject: ProblemSubject { .algorithms }

    var topic: String {
        switch self {
        case .sort: return "Сортировка вставками"
        case .bubble: return "Пузырьковая сортировка"
        case .binarySearch: return "Бинарный поиск"
        case .bfs: return "Обход в ширину"
        case .dfs: return "Обход в глубину"
        case .dijkstra: return "Алгоритм Дейкстры"
        case .stack: return "Стек"
        case .queue: return "Очередь"
        case .heap: return "Куча"
        case .bst: return "Двоичное дерево поиска"
        case .hash: return "Хеш-таблицы"
        case .asymptotics: return "Асимптотика"
        case .master: return "Мастер-теорема"
        }
    }

    var tags: [String] {
        switch self {
        case .sort, .bubble, .binarySearch: return ["sequence"]
        case .bfs, .dfs, .dijkstra: return ["graph"]
        case .stack, .queue, .heap, .bst, .hash: return ["structure"]
        case .asymptotics, .master: return ["complexity"]
        }
    }

    func generate(seed: UInt64, difficulty level: Int) -> Problem? {
        guard difficulties.contains(level) else { return nil }
        var random = ProblemRandom(seed: seed)
        for _ in 0..<32 {
            if let draft = draw(level, random: &random) {
                return Problem(templateID: id, subject: subject, topic: topic, seed: seed, difficulty: level,
                               statementLaTeX: draft.statement, answer: draft.answer, hints: draft.hints,
                               solutionSteps: draft.steps, params: draft.params, skeleton: id + ":" + draft.shape)
            }
        }
        return nil
    }

    private func draw(_ level: Int, random: inout ProblemRandom) -> AlgorithmDraft? {
        switch self {
        case .sort: return insertionSort(level, random: &random)
        case .bubble: return bubbleSort(level, random: &random)
        case .binarySearch: return search(level, random: &random)
        case .bfs, .dfs: return traversal(level, random: &random)
        case .dijkstra: return shortestPaths(level, random: &random)
        case .stack, .queue, .heap: return container(level, random: &random)
        case .bst: return tree(level, random: &random)
        case .hash: return hashTable(level, random: &random)
        case .asymptotics: return complexity(level, random: &random)
        case .master: return recurrence(level, random: &random)
        }
    }

    private func insertionSort(_ level: Int, random: inout ProblemRandom) -> AlgorithmDraft? {
        let input = values(4 + level, random: &random)
        let passes = level + 1
        var state = input
        var steps: [SolutionStep] = []
        for end in 1...passes {
            let item = state[end]
            var position = end
            while position > 0 && state[position - 1] > item {
                state[position] = state[position - 1]
                position -= 1
            }
            state[position] = item
            steps.append(step("Проход " + String(end), .ordered(state)))
        }
        guard state != input else { return nil }
        return AlgorithmDraft(
            statement: "a=" + list(input) + "\\quad\\text{Массив после }" + String(passes) +
                "\\text{ проходов сортировки вставками (первый — вставка второго элемента)?}",
            answer: .ordered(state),
            hints: ["Отсортированный префикс начинается с первого элемента.",
                    "Возьми следующий элемент и сдвинь большие элементы префикса вправо.",
                    "Запиши весь массив после заданного числа вставок."],
            steps: steps, params: ["input": csv(input), "passes": String(passes)], shape: String(passes))
    }

    private func bubbleSort(_ level: Int, random: inout ProblemRandom) -> AlgorithmDraft? {
        let input = values(5 + level, random: &random)
        let passes = level + 1
        var state = input
        var steps: [SolutionStep] = []
        for pass in 0..<passes {
            for index in 0..<(state.count - pass - 1) where state[index] > state[index + 1] {
                state.swapAt(index, index + 1)
            }
            steps.append(step("Проход " + String(pass + 1), .ordered(state)))
        }
        guard state != input else { return nil }
        return AlgorithmDraft(
            statement: "a=" + list(input) + "\\quad\\text{Массив после }" + String(passes) +
                "\\text{ проходов пузырька слева направо по неотсортированной части?}",
            answer: .ordered(state),
            hints: ["Сравни соседнюю пару и поменяй элементы, если слева больше.",
                    "Следующую пару сравни уже после возможного обмена.",
                    "По окончании прохода исключи зафиксированный правый элемент."],
            steps: steps, params: ["input": csv(input), "passes": String(passes)], shape: String(passes))
    }

    private func search(_ level: Int, random: inout ProblemRandom) -> AlgorithmDraft? {
        let size = 8 + level * 4
        let cycle = values(size, random: &random).sorted()
        let key = cycle[random.int(0...(size - 1))]
        var lower = 0
        var upper = size - 1
        var indices: [Int] = []
        while lower <= upper {
            let middle = lower + (upper - lower) / 2
            indices.append(middle)
            if cycle[middle] == key { break }
            if cycle[middle] < key { lower = middle + 1 } else { upper = middle - 1 }
        }
        guard indices.count >= 2 else { return nil }
        let answer = Answer.integer(indices.count)
        return AlgorithmDraft(
            statement: "a=" + list(cycle) + ",\\quad x=" + String(key) +
                "\\quad\\text{Сколько элементов проверит бинарный поиск? Середина округляется вниз.}",
            answer: answer,
            hints: ["Границы включительные. Начни с 0 и длины минус 1.",
                    "Сравни цель со средним элементом и исключи просмотренную половину.",
                    "Посчитай каждую проверенную середину, включая попадание."],
            steps: indices.map { step("Проверили индекс", .integer($0)) } + [step("Число проверок", answer)],
            params: ["input": csv(cycle), "key": String(key)], shape: String(size))
    }

    private func traversal(_ level: Int, random: inout ProblemRandom) -> AlgorithmDraft? {
        let size = 5 + level
        let labels = Array(values(size, random: &random))
        var edges = Set<Int>()
        for vertex in 1..<size {
            let parent = random.int(0...(vertex - 1))
            edges.insert(parent * size + vertex)
        }
        while edges.count < size + level {
            let left = random.int(0...(size - 2))
            let right = random.int((left + 1)...(size - 1))
            edges.insert(left * size + right)
        }
        var neighbors = Array(repeating: [Int](), count: size)
        let rows = edges.sorted().map { [$0 / size, $0 % size] }
        for edge in rows {
            neighbors[edge[0]].append(edge[1])
            neighbors[edge[1]].append(edge[0])
        }
        for index in neighbors.indices { neighbors[index].sort { labels[$0] < labels[$1] } }
        let start = random.int(0...(size - 1))
        var order: [Int] = []
        var visited = Set<Int>()
        if self == .dfs {
            func visit(_ vertex: Int) {
                guard visited.insert(vertex).inserted else { return }
                order.append(labels[vertex])
                for other in neighbors[vertex] { visit(other) }
            }
            visit(start)
        } else {
            var queue = [start]
            visited.insert(start)
            var cursor = 0
            while cursor < queue.count {
                let vertex = queue[cursor]
                cursor += 1
                order.append(labels[vertex])
                for other in neighbors[vertex] where visited.insert(other).inserted { queue.append(other) }
            }
        }
        let listed = rows.map { list([$0[0], $0[1]].map { labels[$0] }) }.joined(separator: ",\\;")
        let answer = Answer.ordered(order)
        return AlgorithmDraft(
            statement: "\\text{Порядок " + (self == .dfs ? "DFS" : "BFS") + " от }" + String(labels[start]) +
                "\\text{. Соседи по возрастанию метки. Неориентированные рёбра: }" + listed,
            answer: answer,
            hints: [self == .dfs ? "Уходи глубже сразу после выбора соседа." : "Обрабатывай очередь с начала.",
                    "Перебирай соседей по возрастанию их меток.",
                    "Записывай каждую вершину только при первом посещении."],
            steps: order.indices.map { step("Порядок посещения", .ordered(Array(order[...$0]))) },
            params: ["labels": csv(labels), "edges": rows.map(csv).joined(separator: ";"), "start": String(start)],
            shape: String(size))
    }

    private func shortestPaths(_ level: Int, random: inout ProblemRandom) -> AlgorithmDraft? {
        let size = 4 + level
        var weights = Array(repeating: Array(repeating: 0, count: size), count: size)
        var edges: [[Int]] = []
        for vertex in 1..<size {
            let parent = random.int(0...(vertex - 1))
            let weight = random.int(2...19)
            edges.append([parent, vertex, weight])
            weights[parent][vertex] = weight
            weights[vertex][parent] = weight
        }
        while edges.count < size + level {
            let left = random.int(0...(size - 2))
            let right = random.int((left + 1)...(size - 1))
            if weights[left][right] == 0 {
                let weight = random.int(2...19)
                edges.append([left, right, weight])
                weights[left][right] = weight
                weights[right][left] = weight
            }
        }
        let source = random.int(0...(size - 1))
        var distances = Array(repeating: Int.max, count: size)
        distances[source] = 0
        var settled = Set<Int>()
        var steps: [SolutionStep] = []
        for _ in 0..<size {
            guard let next = (0..<size).filter({ !settled.contains($0) }).min(by: { distances[$0] < distances[$1] }) else { return nil }
            settled.insert(next)
            steps.append(step("Зафиксирована вершина и расстояние", .vector([next, distances[next]])))
            for other in 0..<size where weights[next][other] > 0 {
                distances[other] = min(distances[other], distances[next] + weights[next][other])
            }
        }
        let answer = Answer.vector(distances)
        return AlgorithmDraft(
            statement: "\\text{Расстояния от }" + String(source) +
                "\\text{ к вершинам }0,\\dots," + String(size - 1) +
                "\\text{. Тройки: два конца неориентированного ребра и его вес. }" +
                edges.map(list).joined(separator: ",\\;"), answer: answer,
            hints: ["Длина пути до стартовой вершины равна нулю.",
                    "Выбери вершину с минимальным ещё не зафиксированным расстоянием.",
                    "Обнови расстояния до её соседей через новое ребро."],
            steps: steps + [step("Итоговые расстояния", answer)],
            params: ["size": String(size), "start": String(source), "edges": edges.map(csv).joined(separator: ";")],
            shape: String(size))
    }

    private func container(_ level: Int, random: inout ProblemRandom) -> AlgorithmDraft? {
        let input = values(4 + level, random: &random)
        let removed = level / 2 + 1
        var state = Array(input.prefix(3))
        var steps: [SolutionStep] = []
        if self == .heap { state = state.sorted() }
        var sequence: [Int] = []
        for (index, item) in input.dropFirst(3).enumerated() {
            state.append(item)
            if self == .heap {
                var child = state.count - 1
                while child > 0 {
                    let parent = (child - 1) / 2
                    guard state[child] < state[parent] else { break }
                    state.swapAt(child, parent)
                    child = parent
                }
            }
            sequence.append(item)
            steps.append(step("После добавления", .ordered(state)))
            if index < removed {
                switch self {
                case .stack:
                    state.removeLast()
                case .queue:
                    state.removeFirst()
                default:
                    state.swapAt(0, state.count - 1)
                    state.removeLast()
                    var parent = 0
                    while parent * 2 + 1 < state.count {
                        let left = parent * 2 + 1
                        let right = left + 1
                        let child = right < state.count && state[right] < state[left] ? right : left
                        guard state[child] < state[parent] else { break }
                        state.swapAt(child, parent)
                        parent = child
                    }
                }
                sequence.append(0)
                steps.append(step("После извлечения", .ordered(state)))
            }
        }
        let answer = Answer.ordered(state)
        let kind: String
        switch self {
        case .stack: kind = "стек (от дна к вершине)"
        case .queue: kind = "очередь (от головы к хвосту)"
        default: kind = "min-куча (запиши её массив по уровням слева направо)"
        }
        let start = self == .heap ? Array(input.prefix(3)).sorted() : Array(input.prefix(3))
        return AlgorithmDraft(
            statement: "\\text{Итог: " + kind + ". Начало: }" + list(start) +
                "\\quad\\text{Операции: положительное число — добавить, 0 — извлечь. }" + list(sequence),
            answer: answer,
            hints: [self == .heap ? "При извлечении убирай текущий минимум." : self == .stack ? "Последний вошёл, первый вышел." : "Первый вошёл, первый вышел.",
                    self == .heap ? "При вставке поднимай ключ, при извлечении опускай перенесённый с конца ключ к меньшему ребёнку." :
                        "Пройди операции строго слева направо.",
                    "Запиши только оставшиеся элементы в указанном порядке."],
            steps: steps, params: ["start": csv(start), "operations": csv(sequence)], shape: String(input.count))
    }

    private func tree(_ level: Int, random: inout ProblemRandom) -> AlgorithmDraft? {
        let input = values(5 + level, random: &random)
        let root = input[0]
        var left: [Int: Int] = [:]
        var right: [Int: Int] = [:]
        for key in input.dropFirst() {
            var current = root
            while true {
                if key < current {
                    if let child = left[current] { current = child } else { left[current] = key; break }
                } else {
                    if let child = right[current] { current = child } else { right[current] = key; break }
                }
            }
        }
        let key = input[random.int(2...(input.count - 1))]
        var path = [root]
        while let last = path.last, last != key {
            guard let child = key < last ? left[last] : right[last] else { return nil }
            path.append(child)
        }
        guard path.count > 2 else { return nil }
        let answer = Answer.ordered(path)
        return AlgorithmDraft(
            statement: "\\text{Вставь в пустое BST по порядку }" + list(input) +
                "\\quad\\text{Путь поиска ключа }" + String(key) + "\\text{ от корня?}",
            answer: answer, hints: ["Первый ключ — корень.", "Меньший ключ идёт влево, больший — вправо.",
                                     "Запиши вершины пути от корня до искомой."],
            steps: path.indices.map { step("Путь поиска", .ordered(Array(path[...$0]))) },
            params: ["input": csv(input), "key": String(key)], shape: String(input.count))
    }

    private func hashTable(_ level: Int, random: inout ProblemRandom) -> AlgorithmDraft? {
        let size = 6 + level * 2
        let input = values(4 + level, random: &random)
        var slots = Array(repeating: 0, count: size)
        var steps: [SolutionStep] = []
        var collision = false
        for key in input {
            var index = key % size
            if slots[index] != 0 { collision = true }
            while slots[index] != 0 { index = (index + 1) % size }
            slots[index] = key
            steps.append(step("Ключ и занятый индекс", .vector([key, index])))
        }
        guard collision else { return nil }
        let answer = Answer.vector(slots)
        return AlgorithmDraft(
            statement: "\\text{Таблица размера }" + String(size) + ",\\quad h(k)=k\\bmod " + String(size) +
                "\\text{. Вставь линейным пробированием: }" + list(input) + "\\text{. Пустая ячейка — 0.}",
            answer: answer, hints: ["Вычисли стартовый индекс по остатку.", "На коллизии переходи на соседнюю ячейку.",
                                     "Из последней ячейки переходи в начало. Запиши всю таблицу."],
            steps: steps + [step("Содержимое таблицы", answer)],
            params: ["input": csv(input), "size": String(size)], shape: String(size))
    }

    private func complexity(_ level: Int, random: inout ProblemRandom) -> AlgorithmDraft? {
        let powers = (0..<(level + 3)).map { _ in random.int(1...(2 + level)) }
        let coefficients = values(powers.count, random: &random)
        let dominant = powers.max() ?? 1
        guard dominant > 1, Set(powers).count > 1 else { return nil }
        let source = zip(coefficients, powers).map { count, power in
            var lines = ["repeat " + String(count) + " times:"]
            for depth in 1...power {
                lines.append(String(repeating: "  ", count: depth) + "repeat n times:")
            }
            lines.append(String(repeating: "  ", count: power + 1) + "operation()")
            return lines.joined(separator: "\n")
        }.joined(separator: "\n")
        let answer = Answer.integer(dominant)
        return AlgorithmDraft(
            statement: "Найди показатель k в $\\Theta(n^k)$ для этого кода. Одна operation() стоит $\\Theta(1)$.",
            answer: answer, hints: ["Коэффициенты положительные.", "При больших n сравни степени.",
                                     "Коэффициент перед ведущей степенью не меняет класс роста."],
            steps: [step("Степени слагаемых", .vector(powers)), step("Наибольшая степень", answer)],
            params: ["powers": csv(powers), "coefficients": csv(coefficients), "source": source], shape: String(powers.count))
    }

    private func recurrence(_ level: Int, random: inout ProblemRandom) -> AlgorithmDraft? {
        let base = random.int(2...4)
        let subproblemPower = random.int(1...(2 + level))
        let workPower = random.int(1...(2 + level))
        let workCoefficient = random.int(2...65)
        let logPower = random.int(0...(1 + level))
        let cases = Array(repeating: base, count: subproblemPower).reduce(1, *)
        let winningPower = max(subproblemPower, workPower)
        guard winningPower > 1 else { return nil }
        let winningLog = subproblemPower > workPower ? 0 : subproblemPower == workPower ? logPower + 1 : logPower
        let answer = Answer.ordered([winningPower, winningLog])
        return AlgorithmDraft(
            statement: "T(n)=" + String(cases) + "T(n/" + String(base) + ")+" + String(workCoefficient) +
                "n^{" + String(workPower) + "}\\log^{" + String(logPower) + "}n,\\quad T(1)=1,\\quad n=" +
                String(base) + "^j" +
                "\\quad\\text{Найди }(p,q)\\text{ в }\\Theta(n^p\\log^q n).",
            answer: answer,
            hints: ["Сравни показатель работы вне рекурсии с логарифмом числа подзадач.",
                    "Если показатели равны, суммирование по уровням повышает степень логарифма на единицу.",
                    "Запиши показатели n и логарифма в этом порядке."],
            steps: [step("Рекурсия и вне её: степени", .ordered([subproblemPower, workPower])), step("Показатели", answer)],
            params: ["a": String(cases), "b": String(base), "exponent": String(workPower),
                     "coefficient": String(workCoefficient), "log": String(logPower)], shape: String(level))
    }
}

private struct AlgorithmDraft {
    let statement: String
    let answer: Answer
    let hints: [String]
    let steps: [SolutionStep]
    let params: [String: String]
    let shape: String
}

private func values(_ count: Int, random: inout ProblemRandom) -> [Int] {
    var used = Set<Int>()
    var values: [Int] = []
    while values.count < count {
        let candidate = random.int(1...79)
        if used.insert(candidate).inserted { values.append(candidate) }
    }
    return values
}

private func csv(_ values: [Int]) -> String { values.map(String.init).joined(separator: ",") }
private func list(_ values: [Int]) -> String { "(" + csv(values) + ")" }
private func step(_ label: String, _ result: Answer) -> SolutionStep {
    SolutionStep("\\text{" + label + ": }" + result.display, result: result)
}
