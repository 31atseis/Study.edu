import Foundation
#if os(macOS)
import Darwin
#endif

public enum CCatalog {
    public static let templates: [any ProblemTemplate] = CExercise.allCases.map { $0 }

    #if os(macOS)
    public struct CompilerVerification: Equatable {
        public let expected: String
        public let output: String
        public var matched: Bool { output == expected }
    }

    /// Compiles a program regenerated from the built-in catalog.
    public static func verifyWithClang(templateID: String, seed: UInt64, difficulty: Int) throws -> CompilerVerification {
        guard let template = CExercise(rawValue: templateID),
              let problem = template.generate(seed: seed, difficulty: difficulty),
              let source = problem.params["source"],
              case let .text(expected, _) = problem.answer else {
            throw CompilerError.unavailableExercise
        }
        let manager = FileManager.default
        let directory = manager.temporaryDirectory.appendingPathComponent("Study-C-\(UUID().uuidString)", isDirectory: true)
        try manager.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? manager.removeItem(at: directory) }

        let sourceFile = directory.appendingPathComponent("exercise.c")
        let binary = directory.appendingPathComponent("exercise")
        try Data(source.utf8).write(to: sourceFile)
        _ = try run(URL(fileURLWithPath: "/usr/bin/clang"), [
            "-std=c17", "-Wall", "-Wextra", "-Werror", "-pedantic-errors",
            sourceFile.path, "-o", binary.path
        ], in: directory, timeout: 15)
        let output = try run(binary, [], in: directory, timeout: 3)
        return CompilerVerification(expected: expected, output: output.trimmingCharacters(in: .newlines))
    }

    private enum CompilerError: LocalizedError {
        case unavailableExercise
        case logUnavailable
        case timeout(String)
        case failed(String, Int32, String)

        var errorDescription: String? {
            switch self {
            case .unavailableExercise: return "Задача C для этой проверки недоступна."
            case .logUnavailable: return "Не удалось создать журнал проверки C."
            case let .timeout(tool): return "Превышено время ожидания: \(tool)."
            case let .failed(tool, code, message): return "\(tool) завершился с кодом \(code). \(message)"
            }
        }
    }

    private static func run(
        _ executable: URL, _ arguments: [String], in directory: URL, timeout: Int
    ) throws -> String {
        let log = directory.appendingPathComponent(UUID().uuidString)
        let errors = directory.appendingPathComponent(UUID().uuidString)
        guard FileManager.default.createFile(atPath: log.path, contents: nil),
              FileManager.default.createFile(atPath: errors.path, contents: nil) else { throw CompilerError.logUnavailable }
        let output = try FileHandle(forWritingTo: log)
        defer { try? output.close() }
        let diagnostics = try FileHandle(forWritingTo: errors)
        defer { try? diagnostics.close() }

        let finished = DispatchSemaphore(value: 0)
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = directory
        process.standardOutput = output
        process.standardError = diagnostics
        process.terminationHandler = { _ in finished.signal() }
        try process.run()
        if finished.wait(timeout: .now() + .seconds(timeout)) == .timedOut {
            if process.isRunning { _ = kill(process.processIdentifier, SIGKILL) }
            _ = finished.wait(timeout: .now() + .seconds(1))
            throw CompilerError.timeout(executable.lastPathComponent)
        }
        guard process.terminationStatus == 0 else {
            let message = try String(contentsOf: errors, encoding: .utf8)
            throw CompilerError.failed(executable.lastPathComponent, process.terminationStatus, message)
        }
        return try String(contentsOf: log, encoding: .utf8)
    }
    #endif
}

private enum CExercise: String, CaseIterable, ProblemTemplate {
    case scopedLoop = "c.scopedLoop"
    case unsignedMasks = "c.unsignedMasks"
    case arrayCursor = "c.arrayCursor"

    var id: String { rawValue }
    var subject: ProblemSubject { .c }
    var topic: String {
        switch self {
        case .scopedLoop: return "Циклы и области видимости"
        case .unsignedMasks: return "Битовые операции и приоритет"
        case .arrayCursor: return "Массивы, строки и указатели"
        }
    }

    var tags: [String] {
        switch self {
        case .scopedLoop: return ["loop", "scope", "arithmetic"]
        case .unsignedMasks: return ["unsigned", "shift", "precedence"]
        case .arrayCursor: return ["array", "pointer", "string"]
        }
    }

    func generate(seed: UInt64, difficulty: Int) -> Problem? {
        guard difficulties.contains(difficulty) else { return nil }
        var random = ProblemRandom(seed: seed)
        switch self {
        case .scopedLoop: return scopedLoop(seed, difficulty, using: &random)
        case .unsignedMasks: return unsignedMasks(seed, difficulty, using: &random)
        case .arrayCursor: return arrayCursor(seed, difficulty, using: &random)
        }
    }

    private func scopedLoop(_ seed: UInt64, _ difficulty: Int, using random: inout ProblemRandom) -> Problem? {
        let iterations = difficulty + 2
        let initial = random.int(-(3 * difficulty + 6)...(3 * difficulty + 6))
        let outer = random.int(3...13)
        let offset = random.int(1...(4 + difficulty))
        let multiplier = random.int(2...(difficulty + 3))

        var total = initial
        var totals: [Int] = []
        for i in 0..<iterations {
            let adjustment = i + offset
            total += i.isMultiple(of: 2) ? adjustment * multiplier : -adjustment
            totals.append(total)
        }
        let program = CProgram(
            declarations: ["int total = \(initial);", "int adjustment = \(outer);"],
            operations: [
                "for (int i = 0; i < \(iterations); ++i) {",
                "    int adjustment = i + \(offset);",
                "    total += i % 2 == 0 ? adjustment * \(multiplier) : -adjustment;",
                "}"
            ],
            print: #"printf("%d %d\n", total, adjustment);"#
        )
        return problem(seed, difficulty, program: program, output: "\(total) \(outer)", params: [
            "iterations": String(iterations), "initial": String(initial), "outer": String(outer),
            "offset": String(offset), "multiplier": String(multiplier)
        ], hints: [
            "Переменная внутри блока цикла скрывает внешнюю с тем же именем.",
            "Посчитай поправку отдельно для чётного и нечётного номера итерации.",
            "Сохраняй новое значение total после каждой итерации. В printf видна внешняя adjustment."
        ], steps: [
            SolutionStep("Значения $\\texttt{total}$ после каждой итерации: $\(list(totals))$.", result: .vector(totals)),
            SolutionStep("Внешняя $\\texttt{adjustment}$ остаётся равной $\(outer)$.", result: .integer(outer))
        ])
    }

    private func unsignedMasks(_ seed: UInt64, _ difficulty: Int, using random: inout ProblemRandom) -> Problem? {
        let width = difficulty + 6
        let mask = (1 << width) - 1
        let input = random.int(2...mask)
        let key = random.int(2...mask)
        let left = random.int(1...min(5, difficulty + 1))
        let right = random.int(1...min(5, difficulty + 1))

        let shifted = (input << left) & mask
        let keySlice = key >> right
        let result = shifted ^ keySlice
        guard max(shifted, result) > 1 else { return nil }
        let program = CProgram(
            declarations: ["unsigned input = \(input)u;", "unsigned key = \(key)u;"],
            operations: [
                "unsigned shifted = (input << \(left)) & \(mask)u;",
                "unsigned mixed = shifted ^ key >> \(right);"
            ],
            print: #"printf("%u %u\n", shifted, mixed);"#
        )
        return problem(seed, difficulty, program: program, output: "\(shifted) \(result)", params: [
            "width": String(width), "input": String(input), "key": String(key),
            "left": String(left), "right": String(right)
        ], hints: [
            "Сдвиг влево умножает исходное число на степень двойки в данном диапазоне.",
            "Маска оставляет заданное число младших битов.",
            "Сдвиг вправо выполняется до XOR. Сравни биты двух чисел попарно."
        ], steps: [
            SolutionStep("После сдвига и маски получаем $\(shifted)$.", result: .integer(shifted)),
            SolutionStep("Сдвиг правого операнда даёт $\(keySlice)$. Затем выполняем XOR.", result: .integer(keySlice))
        ])
    }

    private func arrayCursor(_ seed: UInt64, _ difficulty: Int, using random: inout ProblemRandom) -> Problem? {
        let size = difficulty + 2
        let values = (0..<size).map { _ in random.int(-(difficulty + 5)...(difficulty + 8)) }
        let letters = Array("abcdefghijklmnopqrstuvwxyz")
        let labels = String((0..<size).map { _ in letters[random.int(0...(letters.count - 1))] })
        let offset = random.int(0...(size - 2))
        let delta = random.int(2...(difficulty + 6))
        var changed = values
        changed[offset] += delta
        let label = labels[labels.index(labels.startIndex, offsetBy: offset)]
        let program = CProgram(
            declarations: ["int values[] = {\(list(values))};", "char labels[] = \"\(labels)\";"],
            operations: ["int *cursor = values + \(offset);", "*cursor += \(delta);"],
            print: #"printf("%c %d %d\n", labels[\#(offset)], values[\#(offset)], *(cursor + 1));"#
        )
        return problem(seed, difficulty, program: program, output: "\(label) \(changed[offset]) \(changed[offset + 1])", params: [
            "values": list(values), "labels": labels, "offset": String(offset), "delta": String(delta)
        ], hints: [
            "Сложение указателя с целым смещает его на элементы массива.",
            "Разыменование слева от += меняет сам элемент массива.",
            "Следующий элемент не изменяется. Символ берётся из строки с тем же индексом."
        ], steps: [
            SolutionStep("Указатель выбирает индекс $\(offset)$ и исходное значение $\(values[offset])$.",
                         result: .vector([offset, values[offset]])),
            SolutionStep("После записи массив равен $[\(list(changed))]$.", result: .vector(changed))
        ])
    }

    private func list(_ values: [Int]) -> String { values.map(String.init).joined(separator: ", ") }

    private func problem(
        _ seed: UInt64, _ difficulty: Int, program: CProgram, output: String,
        params: [String: String], hints: [String], steps: [SolutionStep]
    ) -> Problem? {
        let source = program.source
        guard program.hasAllowedSyntax(source) else { return nil }
        let answer = Answer.text(output, normalize: false)
        return Problem(
            templateID: id, subject: subject, topic: topic, seed: seed, difficulty: difficulty,
            statementLaTeX: "Что выведет эта программа? Введи одну строку вывода.",
            answer: answer, hints: hints,
            solutionSteps: steps + [SolutionStep("Строка вывода: `\(output)`.", result: answer)],
            params: params.merging(["source": source]) { _, new in new }, skeleton: id
        )
    }
}

private struct CProgram {
    let declarations: [String]
    let operations: [String]
    let print: String

    var source: String {
        let body = (declarations + operations + [print, "return 0;"]).map { "    " + $0 }
        return (["#include <stdio.h>", "", "int main(void) {"] + body + ["}", ""]).joined(separator: "\n")
    }

    func hasAllowedSyntax(_ source: String) -> Bool {
        let forbidden = ["gets(", "scanf(", "malloc(", "realloc(", "free(", "memcpy(", "strcpy(",
                         "volatile", "asm(", "goto ", "while (", "++ *", "*++"]
        return !forbidden.contains { source.contains($0) }
    }
}
