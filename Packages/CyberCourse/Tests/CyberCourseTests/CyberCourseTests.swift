import CyberCourse
import Foundation
import ProblemEngine
import Testing

struct CyberCourseTests {
    private static let ids = ["base64", "hex", "binary", "url", "caesar", "vigenere", "xor", "substitution",
                              "rsa", "subnet", "logs", "permissions", "digest"]

    @Test
    func allLessonsHavePairedTextAndUniqueCards() {
        let lessons = CyberLessons.items
        #expect(lessons.count == 5)
        let texts = lessons.flatMap { [$0.title] + $0.paragraphs + $0.terms.flatMap { [$0.name, $0.definition] } }
        #expect(texts.allSatisfy { !$0.english.isEmpty && !$0.russian.isEmpty && $0.english != $0.russian })
        let ids = lessons.flatMap(\.terms).map(\.id)
        #expect(Set(ids).count == ids.count)
        #expect(Set(CyberCatalog.templates.map(\.id)) == Set(Self.ids.map { "cyber." + $0 }))
    }

    @Test(arguments: ids)
    func independentCheckForOneThousandSeeds(_ id: String) throws {
        let template = try #require(CyberCatalog.templates.first { $0.id == "cyber." + id })
        var fingerprints = Set<String>()
        var work = Array(repeating: 0.0, count: 5)
        for seed in UInt64(0)..<1000 {
            let level = Int(seed % 5) + 1
            let problem = try #require(template.generate(seed: seed, difficulty: level))
            let comment = Comment(rawValue: "\(id), seed \(seed)")
            let answer = problem.answer.display
            #expect(problem == template.generate(seed: seed, difficulty: level), comment)
            #expect(problem.hints.count == 3 && problem.solutionSteps.count == 2, comment)
            #expect(problem.solutionSteps.last?.result == problem.answer, comment)
            #expect(AnswerCheck.evaluate(answer, for: problem).isCorrect, comment)
            work[level - 1] += try verify(id, problem.params, answer: answer, comment: comment)
            fingerprints.insert(problem.fingerprint)
        }
        #expect(fingerprints.count >= 960)
        #expect(work[4] > work[0])
    }

    private func verify(_ id: String, _ params: [String: String], answer: String, comment: Comment) throws -> Double {
        func value(_ key: String) throws -> String { try #require(params[key], comment) }
        func int(_ key: String) throws -> Int { try #require(Int(try value(key)), comment) }
        func vector(_ key: String, separator: Character = ",") throws -> [Int] {
            try value(key).split(separator: separator).map { try #require(Int($0), comment) }
        }
        let source = try value("source")
        let bytes = Array(answer.utf8)
        switch id {
        case "base64":
            let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/")
            let encoded = Array(source.prefix { $0 != "=" })
            var bits = ""
            for char in encoded {
                let index = try #require(alphabet.firstIndex(of: char), comment)
                let binary = String(index, radix: 2)
                bits += String(repeating: "0", count: 6 - binary.count) + binary
            }
            let remaining = bits.count - bits.count % 8
            let expected = try stride(from: 0, to: remaining, by: 8).map { start in
                try #require(UInt8(String(bits.dropFirst(start).prefix(8)), radix: 2), comment)
            }
            #expect(bytes == expected, comment)
        case "hex", "binary":
            let radix = id == "hex" ? 16 : 2
            let expected = try source.split(separator: " ").map { try #require(UInt8($0, radix: radix), comment) }
            #expect(bytes == expected, comment)
        case "url":
            #expect(source.removingPercentEncoding == answer && source.contains("%"), comment)
        case "caesar", "vigenere", "substitution":
            let expected = try value("cipher")
            let shifts: [Int]
            if id == "caesar" { shifts = [try int("shift")] }
            else if id == "vigenere" { shifts = try value("key").utf8.map { Int($0) - 65 } }
            else { shifts = [] }
            if id == "substitution" {
                let alphabet = Array(try value("alphabet").utf8)
                #expect(Set(alphabet).count == 26, comment)
                #expect(bytes.allSatisfy { (65...90).contains($0) }, comment)
                let reconstructed = bytes.compactMap { byte in alphabet.indices.contains(Int(byte) - 65) ? alphabet[Int(byte) - 65] : nil }
                #expect(String(decoding: reconstructed, as: UTF8.self) == expected, comment)
            } else {
                let encoded = bytes.enumerated().map { UInt8((Int($0.element) - 65 + shifts[$0.offset % shifts.count]) % 26 + 65) }
                #expect(String(decoding: encoded, as: UTF8.self) == expected, comment)
            }
        case "xor":
            let key = Array(try value("key").utf8)
            let cipher = try value("cipher").split(separator: " ").map { try #require(UInt8($0, radix: 16), comment) }
            #expect(cipher.count == bytes.count, comment)
            for (index, pair) in zip(bytes, cipher).enumerated() {
                let mask = key[index % key.count]
                let reconstructed = (0..<8).reduce(0) { result, bit in
                    let total = ((Int(pair.0) >> bit) & 1) + ((Int(mask) >> bit) & 1)
                    return result + ((total % 2) << bit)
                }
                #expect(reconstructed == Int(pair.1), comment)
            }
        case "rsa":
            let n = try int("n")
            let e = try int("e")
            let c = try int("c")
            let m = try #require(Int(answer), comment)
            #expect((2...(n - 2)).contains(m), comment)
            let reproduced = (0..<e).reduce(1) { value, _ in (value * m) % n }
            #expect(reproduced == c, comment)
            let divisors = (2..<n).filter { n % $0 == 0 }
            #expect(divisors.count == 2 && divisors[0] * divisors[1] == n, comment)
            return Double(e + n / 10)
        case "subnet":
            let octets = try vector("octets", separator: ".")
            let prefix = try int("prefix")
            let block = 1 << (32 - prefix)
            let decimal = octets.reduce(0) { $0 * 256 + $1 }
            var network = (decimal / block) * block
            var parts: [String] = []
            for _ in 0..<4 {
                parts.append(String(network % 256))
                network /= 256
            }
            #expect(answer == parts.reversed().joined(separator: "."), comment)
            return Double(32 - prefix)
        case "logs":
            let rows = try vector("rows")
            let limit = try int("limit")
            let alerts = rows.indices.filter { rows[$0] > limit }
            #expect(alerts.count == 1, comment)
            #expect(String((alerts.first ?? -1) + 1) == answer, comment)
            return Double(rows.count)
        case "permissions":
            let values = try vector("values")
            let masks = try vector("masks")
            let parts = zip(values, masks).map { value, mask in
                [4, 2, 1].filter { value / $0 % 2 == 1 && mask / $0 % 2 == 0 }.reduce(0, +)
            }
            #expect(parts.map(String.init).joined(separator: ",") == answer, comment)
            return Double(parts.count)
        case "digest":
            let rows = try value("candidateRows").split(separator: ",")
            let size = try int("bits")
            let possible = rows.indices.filter { rows[$0].count == size / 4 }
            #expect(possible.count == 1 && answer == String((possible.first ?? -1) + 1), comment)
            return Double(rows.count)
        default:
            Issue.record("Шаблон не проверен: \(id)")
        }
        #expect(!answer.isEmpty && bytes.count >= 5, comment)
        return Double(bytes.count)
    }
}
