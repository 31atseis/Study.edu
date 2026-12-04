@testable import ProblemEngine
import Testing

struct DiscreteCatalogTests {
    @Test
    func auditsEachTemplateOver1000Seeds() throws {
        let supplementalIDs = Set(DiscreteSupplement.templates.map(\.id))
        let templates = DiscreteCatalog.templates.filter { !supplementalIDs.contains($0.id) }
        #expect(templates.count == 8)
        for template in templates {
            var fingerprints = Set<String>()
            var difficulties = [Int](repeating: 0, count: 5)
            var workload = [Int](repeating: 0, count: 5)
            for seed in 0..<1000 {
                let level = seed % 5 + 1
                let problem = try #require(template.generate(seed: UInt64(seed), difficulty: level))
                let audit = try verify(problem)
                #expect(problem.answer == audit.answer, "Answer \(template.id), seed \(seed)")
                #expect(problem.solutionSteps.map(\.result) == audit.steps.map(Optional.some),
                        "Steps \(template.id), seed \(seed)")
                #expect(problem.hints.count == 3)
                #expect(problem.subject == .discrete)
                #expect(problem.difficulty == level)
                #expect(!problem.statementLaTeX.isEmpty)
                #expect(problem.solutionSteps.allSatisfy { !$0.latex.isEmpty })
                #expect(audit.nontrivial, "Degenerate \(template.id), seed \(seed)")
                fingerprints.insert(problem.fingerprint)
                difficulties[level - 1] += 1
                workload[level - 1] += audit.workload
                if seed % 29 == 0 {
                    #expect(template.generate(seed: UInt64(seed), difficulty: level) == problem)
                }
            }
            #expect(fingerprints.count >= 980, "Fingerprint collisions: \(template.id)")
            #expect(difficulties == [200, 200, 200, 200, 200])
            #expect(workload[0] < workload[4], "Workload by level: \(template.id)")
        }
    }

    private func verify(_ problem: Problem) throws -> Audit {
        let p = problem.params
        switch problem.templateID {
        case "discrete.combinations":
            let counts = try values(p, "counts")
            let picks = try values(p, "picks")
            #expect(counts.count == picks.count)
            let ways = zip(counts, picks).map { choose($0, $1) }
            let product = ways.reduce(1, *)
            return Audit(.integer(product), [.vector(ways)], workload: counts.reduce(0, +),
                         nontrivial: (2...60_000).contains(product))
        case "discrete.truthRows":
            let n = try integer(p, "n")
            let clauses = try #require(p["clauses"]).split(separator: ";").map { encoded in
                try encoded.split(separator: ",").map { try #require(Int($0)) }
            }
            let total = 1 << n
            var satisfyingRows = Set(0..<total)
            var excludedByClause: [[Int: Int]] = []
            for clause in clauses {
                let assignments = Dictionary(uniqueKeysWithValues: clause.map { (abs($0), $0 > 0 ? 0 : 1) })
                excludedByClause.append(assignments)
                let matching = Set(assignments.reduce(Array(0..<total)) { rows, condition in
                    let blockSize = 1 << (n - condition.key)
                    return rows.filter { ($0 / blockSize) % 2 == condition.value }
                })
                satisfyingRows.subtract(matching)
            }
            // Inclusion–exclusion counts assignments violating at least one clause.
            var bad = 0
            for selection in 1..<(1 << clauses.count) {
                var forced: [Int: Int] = [:]
                var possible = true
                for index in clauses.indices where selection & (1 << index) != 0 {
                    for (variable, bit) in excludedByClause[index] {
                        if let previous = forced.updateValue(bit, forKey: variable), previous != bit {
                            possible = false
                        }
                    }
                }
                if possible {
                    let included = 1 << (n - forced.count)
                    bad += selection.nonzeroBitCount.isMultiple(of: 2) ? -included : included
                }
            }
            let answer = total - bad
            #expect(satisfyingRows.count == answer)
            return Audit(.integer(answer), [.ordered(satisfyingRows.sorted())], workload: total * clauses.count,
                         nontrivial: (2...(total - 2)).contains(answer))
        case "discrete.relation":
            let n = try values(p, "labels").count
            let matrix = try values(p, "matrix")
            let encodedPairs = Set(matrix.indices.filter { matrix[$0] == 1 })
            let diagonal = Set((0..<n).map { $0 * n + $0 })
            let inverse = Set(encodedPairs.map { ($0 % n) * n + $0 / n })
            let loopsMissing = diagonal.subtracting(encodedPairs).count
            let reverseMissing = encodedPairs.subtracting(inverse).count
            var missingCompositions = 0
            for middle in 0..<n {
                let domains = encodedPairs.filter { $0 % n == middle }.map { $0 / n }
                let targets = encodedPairs.filter { $0 / n == middle }.map { $0 % n }
                for source in domains {
                    let inferred = Set(targets.map { source * n + $0 })
                    missingCompositions += inferred.subtracting(encodedPairs).count
                }
            }
            let violations = [loopsMissing, reverseMissing, missingCompositions]
            let labels = violations.map { $0 == 0 ? 1 : 0 }
            return Audit(.vector(labels), [.vector(violations)], workload: n * n * n,
                         nontrivial: matrix.count == n * n && matrix.contains(0) && matrix.contains(1))
        case "discrete.inverse":
            let a = try integer(p, "a")
            let m = try integer(p, "m")
            let answer = try #require((0..<m).first { (a * $0) % m == 1 })
            let first = try #require(problem.solutionSteps.first?.result)
            guard case let .vector(coefficients) = first, coefficients.count == 2 else {
                Issue.record("Missing Bézout coefficients")
                return Audit(.integer(answer), [], workload: m, nontrivial: false)
            }
            #expect(a * coefficients[0] + m * coefficients[1] == 1)
            #expect((coefficients[0] % m + m) % m == answer)
            return Audit(.integer(answer), [first], workload: m, nontrivial: answer > 1)
        case "discrete.remainders":
            let m = try integer(p, "m")
            let n = try integer(p, "n")
            let a = try integer(p, "a")
            let b = try integer(p, "b")
            let answers = (0..<(m * n)).filter { $0 % m == a && $0 % n == b }
            #expect(answers.count == 1)
            let answer = try #require(answers.first)
            let k = (answer - a) / m
            return Audit(.integer(answer), [.integer(k)], workload: m * n,
                         nontrivial: (2...1000).contains(answer) && k > 1)
        case "discrete.components":
            let n = try integer(p, "n")
            let edges = try graphEdges(p)
            var reachability = (0..<n).map { 1 << $0 }
            for (u, v) in edges {
                reachability[u - 1] |= 1 << (v - 1)
                reachability[v - 1] |= 1 << (u - 1)
            }
            for k in 0..<n {
                for i in 0..<n where reachability[i] & (1 << k) != 0 {
                    reachability[i] |= reachability[k]
                }
            }
            var seen = Set<Int>()
            let sizes = reachability.filter { seen.insert($0).inserted }.map(\.nonzeroBitCount)
            return Audit(.integer(sizes.count), [.ordered(sizes)], workload: n + edges.count,
                         nontrivial: (2...4).contains(sizes.count) && sizes.reduce(0, +) == n && !edges.isEmpty)
        case "discrete.prufer":
            let n = try integer(p, "n")
            let edges = try graphEdges(p)
            var links = [Set<Int>](repeating: [], count: n + 1)
            for (u, v) in edges {
                links[u].insert(v)
                links[v].insert(u)
            }
            var leaves: [Int] = []
            var sequence: [Int] = []
            for _ in 0..<(n - 2) {
                let leaf = try #require((1...n).first { links[$0].count == 1 })
                let adjacent = try #require(links[leaf].first)
                leaves.append(leaf)
                sequence.append(adjacent)
                links[adjacent].remove(leaf)
                links[leaf].remove(adjacent)
            }
            return Audit(.ordered(sequence), [.ordered(leaves)], workload: n,
                         nontrivial: edges.count == n - 1 && Set(sequence).count > 1)
        case "discrete.recurrence":
            let n = try integer(p, "n")
            let a = try integer(p, "a")
            let b = try integer(p, "b")
            let shift = try integer(p, "shift")
            // Shift the sequence by the affine constant, then use a binomial sum
            // for the Fibonacci coefficients of the resulting homogeneous recurrence.
            let expected = (2...n).map { k in fibonacci(k - 1) * (a + shift) + fibonacci(k) * (b + shift) - shift }
            let answer = try #require(expected.last)
            return Audit(.integer(answer), expected.dropLast().map(Answer.integer), workload: n,
                         nontrivial: (2...450).contains(abs(answer)))
        default:
            Issue.record("Unknown template \(problem.templateID)")
            return Audit(problem.answer, [], workload: 0, nontrivial: false)
        }
    }

    private func choose(_ n: Int, _ k: Int) -> Int {
        var row = [1] + Array(repeating: 0, count: k)
        for _ in 0..<n {
            for j in stride(from: k, through: 1, by: -1) { row[j] += row[j - 1] }
        }
        return row[k]
    }

    private func fibonacci(_ n: Int) -> Int {
        guard n > 0 else { return 0 }
        return (0...((n - 1) / 2)).reduce(0) { $0 + choose(n - 1 - $1, $1) }
    }

    private func integer(_ p: [String: String], _ key: String) throws -> Int {
        try #require(p[key].flatMap(Int.init))
    }

    private func values(_ p: [String: String], _ key: String) throws -> [Int] {
        try #require(p[key]).split(separator: ",").map { try #require(Int($0)) }
    }

    private func graphEdges(_ p: [String: String]) throws -> [(Int, Int)] {
        try #require(p["edges"]).split(separator: ",").map { edge in
            let pair = edge.split(separator: "-")
            try #require(pair.count == 2)
            return (try #require(Int(pair[0])), try #require(Int(pair[1])))
        }
    }
}

private struct Audit {
    let answer: Answer
    let steps: [Answer]
    let workload: Int
    let nontrivial: Bool

    init(_ answer: Answer, _ precedingSteps: [Answer], workload: Int, nontrivial: Bool) {
        self.answer = answer
        self.steps = precedingSteps + [answer]
        self.workload = workload
        self.nontrivial = nontrivial
    }
}
