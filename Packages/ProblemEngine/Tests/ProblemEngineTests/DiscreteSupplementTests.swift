@testable import ProblemEngine
import Testing

struct DiscreteSupplementTests {
    @Test
    func auditsEachSupplementOver1000Seeds() throws {
        #expect(DiscreteSupplement.templates.count == 7)
        #expect(DiscreteCatalog.templates.count == 15)
        for template in DiscreteSupplement.templates {
            var fingerprints = Set<String>()
            var workload = [Int](repeating: 0, count: 5)
            var distribution = [Int](repeating: 0, count: 5)
            var categories: [String: Int] = [:]
            for seed in 0..<1000 {
                let level = seed % 5 + 1
                let problem = try #require(template.generate(seed: UInt64(seed), difficulty: level))
                let audit = try verify(problem)
                #expect(problem.answer == audit.answer, "Answer \(template.id), seed \(seed)")
                #expect(problem.solutionSteps.map(\.result) == audit.steps.map(Optional.some),
                        "Steps \(template.id), seed \(seed)")
                #expect(problem.hints.count == 3 && !problem.statementLaTeX.isEmpty)
                #expect(problem.subject == .discrete && problem.difficulty == level)
                #expect(problem.solutionSteps.allSatisfy { !$0.latex.isEmpty })
                #expect(audit.nontrivial, "Degenerate \(template.id), seed \(seed)")
                fingerprints.insert(problem.fingerprint)
                workload[level - 1] += audit.workload
                distribution[level - 1] += 1
                if let category = audit.category { categories[category, default: 0] += 1 }
                if seed % 29 == 0 { #expect(template.generate(seed: UInt64(seed), difficulty: level) == problem) }
            }
            #expect(fingerprints.count >= 980, "Fingerprint collisions: \(template.id)")
            #expect(distribution == [200, 200, 200, 200, 200])
            #expect(workload[0] < workload[4], "Workload by level: \(template.id)")
            if template.id == "discrete.eulerTrail" {
                #expect(categories.count == 3)
                #expect(categories.values.allSatisfy { $0 >= 200 })
            } else if template.id == "discrete.hamilton" || template.id == "discrete.sdnf" {
                #expect(categories.count == 2)
                #expect(categories.values.allSatisfy { $0 >= 300 })
            }
        }
    }

    private func verify(_ problem: Problem) throws -> SupplementAudit {
        let p = problem.params
        switch problem.templateID {
        case "discrete.placements":
            let n = try integer(p, "n")
            let k = try integer(p, "k")
            let restrictions = try values(p, "bans")
            var forbidden = [Int](repeating: 0, count: k)
            for ban in restrictions { forbidden[ban / n] |= 1 << (ban % n) }
            var byFailures = [Int](repeating: 0, count: k + 1)
            let everyone = (1 << n) - 1

            // Enumerate placements directly and classify each by number of violated pairs.
            func place(_ position: Int, available: Int, failures: Int) {
                guard position < k else {
                    byFailures[failures] += 1
                    return
                }
                var candidates = available
                while candidates != 0 {
                    let person = 1 << candidates.trailingZeroBitCount
                    candidates ^= person
                    place(position + 1, available: available ^ person,
                          failures: failures + (person & forbidden[position] == 0 ? 0 : 1))
                }
            }
            place(0, available: everyone, failures: 0)

            let intersections = (0...restrictions.count).map { size in
                byFailures.enumerated().reduce(0) { $0 + $1.element * choose($1.offset, size) }
            }
            let answer = byFailures[0]
            return SupplementAudit(.integer(answer), [.vector(intersections)], workload: k * n * restrictions.count,
                                   nontrivial: (2...100_000).contains(answer) && answer < intersections[0])
        case "discrete.sdnf":
            let n = try integer(p, "n")
            let a = try terms(p, "a")
            let b = try terms(p, "b")
            let universe = Set(0..<(1 << n))
            var termsByLiteral: [Int: Set<Int>] = [:]
            for variable in 1...n {
                let period = 1 << (n - variable)
                let positive = Set(universe.filter { $0 / period % 2 == 1 })
                termsByLiteral[variable] = positive
                termsByLiteral[-variable] = universe.subtracting(positive)
            }
            func evaluate(_ terms: [[Int]]) -> [Int] {
                terms.reduce(into: Set<Int>()) { rows, term in
                    rows.formUnion(term.reduce(universe) { $0.intersection(termsByLiteral[$1, default: []]) })
                }.sorted()
            }
            let left = evaluate(a)
            let right = evaluate(b)
            let equivalent = left == right ? 1 : 0
            return SupplementAudit(.ordered([equivalent] + left), [.ordered(left), .ordered(right)],
                                   workload: n * a.count * (1 << n),
                                   nontrivial: (2...18).contains(left.count) && right.count > 0,
                                   category: String(equivalent))
        case "discrete.gcd":
            let a = try integer(p, "a")
            let b = try integer(p, "b")
            let gcd = try #require((1...b).reversed().first { a.isMultiple(of: $0) && b.isMultiple(of: $0) })
            let steps = problem.solutionSteps.dropLast()
            var (dividend, divisor) = (a, b)
            for step in steps {
                guard case let .integer(remainder)? = step.result, divisor > 0 else {
                    Issue.record("Missing Euclidean step")
                    break
                }
                #expect(remainder >= 0 && remainder < divisor)
                #expect((dividend - remainder).isMultiple(of: divisor))
                (dividend, divisor) = (divisor, remainder)
            }
            #expect(dividend == gcd && divisor == 0)
            return SupplementAudit(.integer(gcd), steps.compactMap(\.result), workload: a + b,
                                   nontrivial: (2...32).contains(gcd) && steps.count >= 2 && a <= 2400)
        case "discrete.eulerFermat":
            let m = try integer(p, "m")
            let a = try integer(p, "a")
            let exponent = try integer(p, "exponent")
            let divisors = (2...m).filter { m.isMultiple(of: $0) }
            let phi = (1..<m).filter { value in !divisors.contains { value.isMultiple(of: $0) } }.count
            let reduced = exponent % phi
            let result = (0..<exponent).reduce(1) { value, _ in value * a % m }
            #expect(divisors.contains { a.isMultiple(of: $0) } == false)
            return SupplementAudit(.vector([phi, result]), [.integer(phi), .integer(reduced)], workload: m,
                                   nontrivial: result > 1 && result < m && reduced > 1 && exponent > phi)
        case "discrete.degrees":
            let graph = try parseGraph(p)
            let degrees = graph.links.dropFirst().map(\.count)
            #expect(degrees.reduce(0, +) == 2 * graph.edges.count)
            return SupplementAudit(.ordered(degrees), degrees.map(Answer.integer), workload: graph.edges.count,
                                   nontrivial: Set(degrees).count >= 2 && (degrees.min() ?? 0) > 0)
        case "discrete.eulerTrail":
            let graph = try parseGraph(p)
            let degrees = graph.links.dropFirst().map(\.count)
            let odd = (1...graph.n).filter { !degrees[$0 - 1].isMultiple(of: 2) }
            #expect(connected(graph.links, start: 1) == graph.n)

            // Construct a trail, accepting it only when every consecutive edge exists
            // and its entire edge multiset equals the input graph.
            func walk(from start: Int) -> Int {
                var links = graph.links
                var stack = [start]
                var trail: [Int] = []
                while let current = stack.last {
                    if let next = links[current].min() {
                        links[current].remove(next)
                        links[next].remove(current)
                        stack.append(next)
                    } else {
                        trail.append(stack.removeLast())
                    }
                }
                var unused = graph.edges
                for (u, v) in zip(trail, trail.dropFirst()) {
                    guard unused.remove(Edge(u, v)) != nil else { return 0 }
                }
                guard unused.isEmpty else { return 0 }
                return trail.first == trail.last ? 1 : 2
            }

            let result = (1...graph.n).lazy.map(walk).first { $0 != 0 } ?? 0
            return SupplementAudit(.integer(result), [.ordered(degrees), .ordered(odd)], workload: graph.edges.count,
                                   nontrivial: graph.edges.count >= graph.n && graph.n >= 8,
                                   category: String(result))
        case "discrete.hamilton":
            let graph = try parseGraph(p)
            let n = graph.n
            let adjacency = graph.links.dropFirst().map { $0.reduce(0) { $0 | (1 << ($1 - 1)) } }
            let all = (1 << n) - 1
            var endings = [Int](repeating: 0, count: all + 1)
            endings[1] = 1
            for mask in 1..<all where endings[mask] != 0 {
                var reachable = endings[mask]
                while reachable != 0 {
                    let vertex = reachable.trailingZeroBitCount
                    reachable ^= 1 << vertex
                    var next = adjacency[vertex] & ~mask
                    while next != 0 {
                        let bit = 1 << next.trailingZeroBitCount
                        next ^= bit
                        endings[mask | bit] |= bit
                    }
                }
            }
            let hasCycle = endings[all] & adjacency[0] != 0
            guard case let .ordered(witness)? = problem.solutionSteps.first?.result else {
                Issue.record("Missing Hamiltonian witness")
                return SupplementAudit(.boolean(hasCycle), [], workload: n, nontrivial: false)
            }
            if hasCycle {
                #expect(witness.count == n + 1 && witness.first == witness.last)
                #expect(Set(witness.dropLast()) == Set(1...n))
                #expect(zip(witness, witness.dropFirst()).allSatisfy { graph.edges.contains(Edge($0, $1)) })
            } else if witness.count == 2 && graph.edges.contains(Edge(witness[0], witness[1])) {
                var links = graph.links
                links[witness[0]].remove(witness[1])
                links[witness[1]].remove(witness[0])
                #expect(connected(links, start: witness[0]) < n)
            } else {
                Issue.record("Expected an edge certifying absence of a Hamiltonian cycle")
            }
            return SupplementAudit(.boolean(hasCycle), [.ordered(witness)], workload: n,
                                   nontrivial: connected(graph.links, start: 1) == n,
                                   category: hasCycle ? "yes" : "no")
        default:
            Issue.record("Unknown template \(problem.templateID)")
            return SupplementAudit(problem.answer, [], workload: 0, nontrivial: false)
        }
    }

    private func choose(_ n: Int, _ k: Int) -> Int {
        guard k <= n else { return 0 }
        if k == 0 { return 1 }
        return (1...k).reduce(1) { result, index in result * (n - index + 1) / index }
    }

    private func integer(_ p: [String: String], _ key: String) throws -> Int {
        try #require(p[key].flatMap(Int.init))
    }

    private func values(_ p: [String: String], _ key: String) throws -> [Int] {
        try #require(p[key]).split(separator: ",").map { try #require(Int($0)) }
    }

    private func terms(_ p: [String: String], _ key: String) throws -> [[Int]] {
        try #require(p[key]).split(separator: ";").map { term in
            try term.split(separator: ",").map { try #require(Int($0)) }
        }
    }

    private func connected(_ links: [Set<Int>], start: Int) -> Int {
        var seen = Set([start])
        var stack = [start]
        while let vertex = stack.popLast() {
            for next in links[vertex] where seen.insert(next).inserted { stack.append(next) }
        }
        return seen.count
    }

    private func parseGraph(_ p: [String: String]) throws -> Graph {
        let n = try integer(p, "n")
        let edges = try #require(p["edges"]).split(separator: ",").map { edge in
            let pair = edge.split(separator: "-")
            try #require(pair.count == 2)
            return Edge(try #require(Int(pair[0])), try #require(Int(pair[1])))
        }
        var links = [Set<Int>](repeating: [], count: n + 1)
        for edge in edges {
            try #require((1...n).contains(edge.a) && (1...n).contains(edge.b) && edge.a < edge.b)
            links[edge.a].insert(edge.b)
            links[edge.b].insert(edge.a)
        }
        #expect(edges.count == Set(edges).count)
        return Graph(n: n, edges: Set(edges), links: links)
    }
}

private struct Edge: Hashable {
    let a: Int
    let b: Int

    init(_ u: Int, _ v: Int) { (a, b) = (min(u, v), max(u, v)) }
}

private struct Graph {
    let n: Int
    let edges: Set<Edge>
    let links: [Set<Int>]
}

private struct SupplementAudit {
    let answer: Answer
    let steps: [Answer]
    let workload: Int
    let nontrivial: Bool
    let category: String?

    init(_ answer: Answer, _ precedingSteps: [Answer], workload: Int, nontrivial: Bool, category: String? = nil) {
        self.answer = answer
        self.steps = precedingSteps + [answer]
        self.workload = workload
        self.nontrivial = nontrivial
        self.category = category
    }
}
