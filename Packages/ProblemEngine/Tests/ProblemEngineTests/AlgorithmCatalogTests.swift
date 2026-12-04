import Foundation
import ProblemEngine
import Testing

struct AlgorithmCatalogTests {
    private static let ids = ["sort", "bubble", "binarySearch", "bfs", "dfs", "dijkstra", "stack", "queue", "heap", "bst", "hash", "asymptotics", "master"]

    @Test
    func coversWholeAlgorithmCatalog() {
        let registered = AlgorithmCatalog.templates.map(\.id)
        #expect(registered.count == Self.ids.count)
        #expect(Set(registered) == Set(Self.ids.map { "algorithms." + $0 }))
    }

    @Test(arguments: ids)
    func independentlyVerifiesEveryTemplate(_ kind: String) throws {
        let template = try #require(AlgorithmCatalog.templates.first { $0.id == "algorithms." + kind })
        var fingerprints = Set<String>()
        var load: [Int: [Double]] = [:]
        for seed in UInt64(0)..<1000 {
            let difficulty = Int(seed % 5) + 1
            let problem = try #require(template.generate(seed: seed, difficulty: difficulty), "seed \(seed)")
            let checks = try oracle(kind, problem.params)
            let comment = Comment(rawValue: "\(kind), seed \(seed), difficulty \(difficulty)")
            #expect(problem == template.generate(seed: seed, difficulty: difficulty), comment)
            #expect(problem.difficulty == difficulty, comment)
            #expect(problem.hints.count == 3, comment)
            #expect(problem.solutionSteps.compactMap(\.result) == checks.1, comment)
            #expect(problem.answer == checks.1.last, comment)
            #expect(AnswerCheck.evaluate(problem.answer.display, for: problem).isCorrect, comment)
            fingerprints.insert(problem.fingerprint)
            load[difficulty, default: []].append(checks.0)
        }
        #expect(fingerprints.count >= 960)
        let easy = try #require(load[1])
        let hard = try #require(load[5])
        #expect(easy.reduce(0, +) / Double(easy.count) < hard.reduce(0, +) / Double(hard.count))
    }

    private func oracle(_ kind: String, _ params: [String: String]) throws -> (Double, [Answer]) {
        func vector(_ key: String) throws -> [Int] {
            let source = try #require(params[key])
            return try source.split(separator: ",").map { part in try #require(Int(part)) }
        }

        func integer(_ key: String) throws -> Int { try #require(params[key].flatMap(Int.init)) }

        func edges() throws -> [[Int]] {
            let source = try #require(params["edges"])
            return try source.split(separator: ";").map { row in
                try row.split(separator: ",").map { value in try #require(Int(value)) }
            }
        }

        switch kind {
        case "sort":
            let input = try vector("input")
            let passes = try integer("passes")
            let states = (1...passes).map { pass -> Answer in
                let prefix = Array(input.prefix(pass + 1))
                let ranked = prefix.indices.sorted {
                    prefix[$0] == prefix[$1] ? $0 < $1 : prefix[$0] < prefix[$1]
                }.map { prefix[$0] }
                return .ordered(ranked + input.dropFirst(pass + 1))
            }
            #expect(states.last != .ordered(input))
            return (Double(passes), states)
        case "bubble":
            let input = try vector("input")
            let passes = try integer("passes")
            var snapshot = input
            let states = try (1...passes).map { pass -> Answer in
                let unaffected = snapshot.suffix(pass - 1)
                let scanned = Array(snapshot.dropLast(pass - 1))
                var carried = try #require(scanned.first)
                var output: [Int] = []
                for item in scanned.dropFirst() {
                    output.append(min(item, carried))
                    carried = max(item, carried)
                }
                snapshot = output + [carried] + unaffected
                return .ordered(snapshot)
            }
            #expect(states.last != .ordered(input))
            return (Double(passes), states)
        case "binarySearch":
            let input = try vector("input")
            let key = try integer("key")
            func halves(_ indices: Range<Int>) -> [Int] {
                guard !indices.isEmpty else { return [] }
                let index = (indices.lowerBound + indices.upperBound - 1) / 2
                if input[index] == key { return [index] }
                return [index] + halves(input[index] > key ? indices.lowerBound..<index : (index + 1)..<indices.upperBound)
            }
            let trace = halves(input.indices)
            #expect(trace.count >= 2 && trace.last.map { input[$0] == key } == true)
            return (Double(input.count), trace.map(Answer.integer) + [.integer(trace.count)])
        case "bfs", "dfs":
            let labels = try vector("labels")
            let start = try integer("start")
            let pairs = try edges()
            var frontier = [start]
            var order: [Int] = []
            while !frontier.isEmpty {
                let next = frontier.removeFirst()
                guard !order.contains(next) else { continue }
                order.append(next)
                let adjacent = pairs.compactMap { edge -> Int? in
                    if edge[0] == next { return edge[1] }
                    if edge[1] == next { return edge[0] }
                    return nil
                }.sorted { labels[$0] < labels[$1] }
                frontier = kind == "bfs" ? frontier + adjacent : adjacent + frontier
            }
            #expect(order.count == labels.count)
            return (Double(labels.count), prefixes(order.map { labels[$0] }))
        case "dijkstra":
            let size = try integer("size")
            let start = try integer("start")
            let graph = try edges()
            var paths = (0..<size).map { row in (0..<size).map { $0 == row ? 0 : 1_000 } }
            for edge in graph {
                paths[edge[0]][edge[1]] = edge[2]
                paths[edge[1]][edge[0]] = edge[2]
            }
            for via in 0..<size {
                for from in 0..<size {
                    for to in 0..<size {
                        paths[from][to] = min(paths[from][to], paths[from][via] + paths[via][to])
                    }
                }
            }
            let result = paths[start]
            #expect(result.allSatisfy { $0 < 200 })
            // Tied vertices can settle in either order. The production tie rule is by the lowest index.
            let order = result.indices.sorted { (result[$0], $0) < (result[$1], $1) }
            return (Double(size), order.map { .vector([$0, result[$0]]) } + [.vector(result)])
        case "stack", "queue", "heap":
            let initial = try vector("start")
            let operations = try vector("operations")
            if kind == "heap" {
                var container = initial
                var bag = Set(initial)
                func rise(_ index: Int, key: Int) {
                    if index > 0 && container[(index - 1) / 2] > key {
                        let parent = (index - 1) / 2
                        container[index] = container[parent]
                        rise(parent, key: key)
                    } else {
                        container[index] = key
                    }
                }
                func sink(_ index: Int, key: Int) {
                    let children = [index * 2 + 1, index * 2 + 2].filter { container.indices.contains($0) }
                    if let child = children.min(by: { container[$0] < container[$1] }), container[child] < key {
                        container[index] = container[child]
                        sink(child, key: key)
                    } else {
                        container[index] = key
                    }
                }
                let states = try operations.map { item -> Answer in
                    if item == 0 {
                        let minimum = try #require(bag.min())
                        bag.remove(minimum)
                        let replacement = container.removeLast()
                        sink(0, key: replacement)
                    } else {
                        bag.insert(item)
                        container.append(item)
                        rise(container.count - 1, key: item)
                    }
                    #expect(container.count == bag.count && Set(container) == bag)
                    #expect(container.indices.dropFirst().allSatisfy { container[($0 - 1) / 2] <= container[$0] })
                    return .ordered(container)
                }
                return (Double(operations.count), states)
            }
            func replay(_ prefix: ArraySlice<Int>) -> Answer {
                var history = initial + prefix
                while let removal = history.firstIndex(of: 0) {
                    let removed: Int
                    switch kind {
                    case "stack": removed = removal - 1
                    case "queue": removed = history.startIndex
                    default: removed = history.startIndex
                    }
                    history.remove(at: removal)
                    history.remove(at: removed)
                }
                return .ordered(history)
            }
            let states = (1...operations.count).map { replay(operations.prefix($0)) }
            if case let .ordered(remaining)? = states.last { #expect(remaining.count >= 3) }
            return (Double(operations.count), states)
        case "bst":
            let input = try vector("input")
            let key = try integer("key")
            func partition(_ entries: [Int]) -> [Int] {
                guard let first = entries.first else { return [] }
                if first == key { return [first] }
                return [first] + partition(entries.dropFirst().filter { key < first ? $0 < first : $0 > first })
            }
            let path = partition(input)
            #expect(path.last == key && path.count >= 3)
            return (Double(input.count), prefixes(path))
        case "hash":
            let input = try vector("input")
            let size = try integer("size")
            var occupants: [Int: Int] = [:]
            let steps = try input.map { key -> Answer in
                let first = key % size
                let ring = Array(first..<size) + Array(0..<first)
                let slot = try #require(ring.first { occupants[$0] == nil })
                occupants[slot] = key
                return .vector([key, slot])
            }
            #expect(steps.contains { row in
                if case let .vector(v) = row { return v[0] % size != v[1] }
                return false
            })
            return (Double(input.count), steps + [.vector((0..<size).map { occupants[$0] ?? 0 })])
        case "asymptotics":
            let powers = try vector("powers")
            let coefficients = try vector("coefficients")
            let source = try #require(params["source"])
            var tracedCoefficients: [Int] = []
            var tracedPowers: [Int] = []
            var nested = 0
            for line in source.split(separator: "\n") {
                if line.hasPrefix("repeat ") {
                    let token = try #require(line.split(separator: " ").dropFirst().first)
                    tracedCoefficients.append(try #require(Int(token)))
                    nested = 0
                } else if line.trimmingCharacters(in: .whitespaces) == "repeat n times:" {
                    nested += 1
                } else if line.trimmingCharacters(in: .whitespaces) == "operation()" {
                    tracedPowers.append(nested)
                }
            }
            #expect(tracedCoefficients == coefficients)
            #expect(tracedPowers == powers)
            let probes = zip(tracedPowers, tracedCoefficients).map { pow(1024, Double($0)) * Double($1) }
            let largest = try #require(probes.indices.max(by: { probes[$0] < probes[$1] }))
            #expect(powers[largest] >= 2)
            return (Double(powers.count), [.vector(powers), .integer(powers[largest])])
        case "master":
            let a = try integer("a")
            let b = try integer("b")
            let c = try integer("exponent")
            let q = try integer("log")
            let recursionPower = Int((log(Double(a)) / log(Double(b))).rounded())
            let root = Double(c) * log(Double(b))
            let perLevel = exp(log(Double(a)) - root)
            let logarithmic = abs(perLevel - 1) < 1e-10 ? q + 1 : perLevel > 1 ? 0 : q
            #expect(max(recursionPower, c) >= 2)
            return (Double(c + q + recursionPower), [.ordered([recursionPower, c]), .ordered([max(recursionPower, c), logarithmic])])
        default:
            throw CocoaError(.coderInvalidValue)
        }
    }

    private func prefixes(_ values: [Int]) -> [Answer] {
        values.indices.map { .ordered(Array(values[...$0])) }
    }
}
