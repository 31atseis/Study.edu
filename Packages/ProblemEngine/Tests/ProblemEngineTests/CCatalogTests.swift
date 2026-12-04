import Foundation
import ProblemEngine
import Testing

struct CCatalogTests {
    private static let ids = ["c.scopedLoop", "c.unsignedMasks", "c.arrayCursor"]

    @Test
    func auditsWholeCatalog() {
        #expect(CCatalog.templates.map(\.id).sorted() == Self.ids.sorted())
    }

    @Test(arguments: CCatalogTests.ids)
    func independentOutputAndTraceForOneThousandSeeds(_ id: String) throws {
        let template = try #require(CCatalog.templates.first { $0.id == id })
        #expect(template.subject == .c)
        #expect(template.difficulties == 1...5)

        var valid = 0
        var fingerprints = Set<String>()
        var counts = Array(repeating: 0, count: 5)
        for index in 0..<1_100 where valid < 1_000 {
            let difficulty = index % 5 + 1
            let seed = UInt64(index) &* 0xD1342543DE82EF95 &+ 0x25B09A3B
            guard let problem = template.generate(seed: seed, difficulty: difficulty) else { continue }
            let context: Comment = "\(id), seed \(seed), difficulty \(difficulty)"

            let source = try #require(problem.params["source"], context)
            try #require(source.hasPrefix("#include <stdio.h>\n") && source.contains("int main(void)"), context)
            try #require(source.contains("return 0;") && source.contains("printf("), context)
            try #require(!problem.statementLaTeX.isEmpty && problem.hints.count == 3, context)
            try #require(problem.solutionSteps.count == 3 && problem.skeleton == id, context)
            try #require(problem.difficulty == difficulty && problem.seed == seed, context)

            switch id {
            case "c.scopedLoop": try verifyLoop(problem, context)
            case "c.unsignedMasks": try verifyBits(problem, context)
            case "c.arrayCursor": try verifyArray(problem, context)
            default: Issue.record(context)
            }

            try #require(problem.solutionSteps.last?.result == problem.answer, context)
            try #require(AnswerCheck.evaluate(problem.answer.display, for: problem).isCorrect, context)
            if index < 5 { #expect(template.generate(seed: seed, difficulty: difficulty) == problem, context) }
            fingerprints.insert(problem.fingerprint)
            counts[difficulty - 1] += 1
            valid += 1
        }
        #expect(valid == 1_000)
        #expect(fingerprints.count >= 970)
        #expect(counts.allSatisfy { $0 >= 195 })
    }

    #if os(macOS)
    @Test
    func compilerAgreesOnEachDifficultyOfEachTemplate() throws {
        for template in CCatalog.templates {
            for difficulty in 1...5 {
                let seed = UInt64(133 + difficulty)
                let result = try CCatalog.verifyWithClang(templateID: template.id, seed: seed, difficulty: difficulty)
                #expect(result.matched, "\(template.id), seed \(seed), expected \(result.expected), got \(result.output)")
            }
        }
        #expect(throws: (any Error).self) {
            try CCatalog.verifyWithClang(templateID: "unsupported", seed: 0, difficulty: 1)
        }
    }
    #endif

    private func parameter(_ key: String, _ problem: Problem) throws -> Int {
        try #require(problem.params[key].flatMap(Int.init))
    }

    private func verifyLoop(_ problem: Problem, _ context: Comment) throws {
        let iterations = try parameter("iterations", problem)
        let initial = try parameter("initial", problem)
        let outer = try parameter("outer", problem)
        let offset = try parameter("offset", problem)
        let multiplier = try parameter("multiplier", problem)
        try #require(iterations == problem.difficulty + 2 && (3...7).contains(iterations), context)
        try #require((3...13).contains(outer) && (2...8).contains(multiplier), context)

        // Sums of successive integers with even and odd indices are
        // e(e−1) and o², respectively. No iterative trace is used here.
        let totals = (1...iterations).map { count in
            let evens = (count + 1) / 2
            let odds = count / 2
            return initial + multiplier * evens * (evens - 1 + offset) - odds * (odds + offset)
        }
        let total = try #require(totals.last, context)
        try #require(abs(total) <= 500, context)
        #expect(problem.answer == .text("\(total) \(outer)", normalize: false), context)
        #expect(problem.solutionSteps[0].result == .vector(totals), context)
        #expect(problem.solutionSteps[1].result == .integer(outer), context)
    }

    private func verifyBits(_ problem: Problem, _ context: Comment) throws {
        let width = try parameter("width", problem)
        let input = try parameter("input", problem)
        let key = try parameter("key", problem)
        let left = try parameter("left", problem)
        let right = try parameter("right", problem)
        try #require(width == problem.difficulty + 6 && (7...11).contains(width), context)
        try #require((1...5).contains(left) && (1...5).contains(right), context)

        func power(_ exponent: Int) -> Int { (0..<exponent).reduce(1) { product, _ in product * 2 } }

        let multiplied = input * power(left)
        try #require(multiplied <= 65_535, context)
        let shifted = multiplied % power(width)
        let keySlice = key / power(right)
        var composed = 0
        for bit in 0..<width {
            let position = power(bit)
            let lhsDigit = shifted / position % 2
            let rhsDigit = keySlice / position % 2
            if lhsDigit != rhsDigit { composed += position }
        }

        try #require(max(shifted, composed) > 1 && composed < power(width), context)
        #expect(problem.answer == .text("\(shifted) \(composed)", normalize: false), context)
        #expect(problem.solutionSteps[0].result == .integer(shifted), context)
        #expect(problem.solutionSteps[1].result == .integer(keySlice), context)
    }

    private func verifyArray(_ problem: Problem, _ context: Comment) throws {
        let sourceValues = try #require(problem.params["values"], context)
        let tokens = sourceValues.components(separatedBy: ", ")
        let values = tokens.compactMap(Int.init)
        let labels = Array(try #require(problem.params["labels"], context))
        let offset = try parameter("offset", problem)
        let delta = try parameter("delta", problem)
        try #require(values.count == tokens.count && values.count == problem.difficulty + 2, context)
        try #require(labels.count == values.count && offset >= 0 && offset + 1 < values.count, context)
        try #require(delta >= 2 && labels.allSatisfy(\.isASCII), context)

        let changed = values.enumerated().map { index, value in value + (index == offset ? delta : 0) }
        let label = labels[offset]
        let answer = "\(label) \(changed[offset]) \(values[offset + 1])"
        #expect(problem.answer == .text(answer, normalize: false), context)
        #expect(!AnswerCheck.evaluate(answer.uppercased(), for: problem).isCorrect, context)
        #expect(problem.solutionSteps[0].result == .vector([offset, values[offset]]), context)
        #expect(problem.solutionSteps[1].result == .vector(changed), context)
    }
}
