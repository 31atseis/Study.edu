import CyberCourse
import DesignSystem
import DevConsole
import ProblemEngine
import StudyCore
import SwiftUI

struct StudyCloseButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark").accessibilityLabel("Закрыть")
        }
        .keyboardShortcut(.cancelAction)
    }
}

struct ProblemLab: View {
    let store: StudyStore
    let close: () -> Void
    @State private var templateID = ""
    @State private var difficulty = 2
    @State private var seedInput = ""
    @State private var samples: [Problem] = []
    @State private var selectedID: String?
    @State private var message = ""
    @State private var validating = false
    #if os(macOS)
    @State private var checkingCompiler = false
    @State private var compilerMessage = ""
    #endif
    @State private var generation = UUID()

    private var templates: [any ProblemTemplate] { StudyProblemCatalog.templates }
    private var template: (any ProblemTemplate)? { templates.first { $0.id == templateID } }
    private var selected: Problem? { samples.first { $0.id == selectedID } }
    private var difficulties: [Int] { Array(template?.difficulties ?? 1...5) }

    var body: some View {
        ScrollView {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Лаборатория").font(.title2.bold())
                Spacer()
                Button(action: close) { Image(systemName: "xmark").accessibilityLabel("Закрыть лабораторию") }
            }
            Picker("Шаблон", selection: $templateID) {
                ForEach(templates, id: \.id) { item in
                    Text("\(item.subject.title) · \(item.topic)").tag(item.id)
                }
            }
            Picker("Сложность", selection: $difficulty) {
                ForEach(difficulties, id: \.self) { Text(String($0)).tag($0) }
            }
            HStack {
                TextField("Seed", text: $seedInput).textFieldStyle(RoundedBorderTextFieldStyle())
                Button("Воспроизвести", action: replay).disabled(UInt64(seedInput) == nil)
            }
            HStack {
                Button("20 вариантов", action: sample)
                Button("Найти сломанный seed", action: validate).disabled(validating)
            }
            if !message.isEmpty { Text(message).font(.caption).foregroundColor(.secondary) }
            if !samples.isEmpty {
                Picker("Вариант", selection: $selectedID) {
                    ForEach(samples) { problem in Text(String(problem.seed)).tag(Optional(problem.id)) }
                }
            }
            if let selected {
                #if os(macOS)
                if selected.subject == .c {
                    Button("Сверить вывод через clang") { verifyC(selected) }.disabled(checkingCompiler)
                    if !compilerMessage.isEmpty { Text(compilerMessage).font(.caption) }
                }
                #endif
                MaterialPreview(markdown: ProblemPresentation.statement(selected) + ProblemPresentation.solution(selected))
                    .frame(minHeight: 300)
                Text(selected.fingerprint).font(.caption2).foregroundColor(.secondary).lineLimit(2)
            } else {
                Spacer()
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        }
        #if os(macOS)
        .frame(minWidth: 620, minHeight: 540)
        #endif
        .onAppear { if templateID.isEmpty { templateID = templates.first?.id ?? "" } }
        .onChange(of: templateID) { _ in
            generation = UUID()
            validating = false
            if !difficulties.contains(difficulty) { difficulty = difficulties.first ?? 1 }
            samples = []
            message = ""
        }
        #if os(macOS)
        .onChange(of: selectedID) { _ in compilerMessage = "" }
        #endif
        .onChange(of: difficulty) { _ in
            generation = UUID()
            validating = false
            samples = []
            message = ""
        }
    }

    private func replay() {
        guard let seed = UInt64(seedInput), let problem = template?.generate(seed: seed, difficulty: difficulty) else {
            message = "Этот seed не дал вариант."
            return
        }
        present([problem])
    }

    private func sample() {
        guard let template else { return }
        var variants: [Problem] = []
        var known = Set<String>()
        for _ in 0..<200 where variants.count < 20 {
            if let item = template.generate(seed: ProblemEngine.systemSeed(), difficulty: difficulty),
               known.insert(item.fingerprint).inserted {
                variants.append(item)
            }
        }
        present(variants)
    }

    private func present(_ problems: [Problem]) {
        samples = problems
        selectedID = problems.first?.id
        if let item = problems.first {
            seedInput = String(item.seed)
            StudyLogger(store: store).record(category: .lifecycle, message: "Лаборатория: вариант", details: [
                "шаблон": item.templateID, "seed": String(item.seed), "fingerprint": item.fingerprint
            ])
        }
        message = "Уникальных вариантов: \(problems.count)"
    }

    #if os(macOS)
    private func verifyC(_ problem: Problem) {
        checkingCompiler = true
        compilerMessage = "Компиляция и запуск выбранного примера…"
        DispatchQueue.global(qos: .userInitiated).async {
            let message: String
            do {
                let report = try CCatalog.verifyWithClang(templateID: problem.templateID, seed: problem.seed,
                                                          difficulty: problem.difficulty)
                message = report.matched ? "Вывод совпал: " + report.output :
                    "Вывод: " + report.output + ". Ожидалось: " + report.expected
            } catch {
                message = error.localizedDescription
            }
            DispatchQueue.main.async {
                checkingCompiler = false
                if selectedID == problem.id { compilerMessage = message }
            }
        }
    }
    #endif

    private func validate() {
        guard let template else { return }
        let level = difficulty
        let token = UUID()
        generation = token
        validating = true
        message = "Проверка 1000 seed…"
        DispatchQueue.global(qos: .userInitiated).async {
            var fingerprints = Set<String>()
            var invalid = 0
            var duplicates = 0
            var firstInvalid: UInt64?
            for seed in UInt64(0)..<1000 {
                guard let problem = template.generate(seed: seed, difficulty: level),
                      problem.solutionSteps.last?.result == problem.answer,
                      AnswerCheck.evaluate(problem.answer.display, answer: problem.answer).isCorrect else {
                    invalid += 1
                    if firstInvalid == nil { firstInvalid = seed }
                    continue
                }
                if !fingerprints.insert(problem.fingerprint).inserted { duplicates += 1 }
            }
            let badSeed = firstInvalid
            let summary = "Проверено: 1000 · Ошибок: \(invalid) · Повторов: \(duplicates)"
            DispatchQueue.main.async {
                guard generation == token else { return }
                validating = false
                message = summary
                if let badSeed {
                    seedInput = String(badSeed)
                    message += " · Первый сбой: \(badSeed)"
                }
            }
        }
    }
}

enum StudyProblemCatalog {
    static var templates: [any ProblemTemplate] { MathCatalog.templates + DiscreteCatalog.templates + CCatalog.templates + AlgorithmCatalog.templates + CyberCatalog.templates }
}

enum ProblemPresentation {
    static func formula(_ latex: String) -> String { "$$\n" + latex + "\n$$" }

    static func statement(_ problem: Problem) -> String {
        if let source = problem.params["source"], [.c, .algorithms, .cyber].contains(problem.subject) {
            let language = problem.subject == .c ? "c" : "text"
            return problem.statementLaTeX + "\n\n```" + language + "\n" + source + "\n```"
        }
        let questions: [String: String] = [
            "linear.det2": "Вычислите определитель матрицы.",
            "linear.solve2": "Решите систему и укажите значения x и y.",
            "linear.square": "Вычислите квадрат матрицы.",
            "linear.traceProduct": "Найдите след произведения матриц A и B.",
            "linear.vectorCombination": "Найдите указанную линейную комбинацию векторов.",
            "calculus.derivative": "Найдите производную функции.",
            "calculus.limit": "Вычислите предел.",
            "calculus.integral": "Вычислите определённый интеграл.",
            "calculus.extremum": "Найдите координату x точки экстремума функции.",
            "calculus.series": "Найдите сумму бесконечного ряда.",
            "algorithms.bfs": "Запишите порядок обхода графа в ширину.",
            "algorithms.dfs": "Запишите порядок обхода графа в глубину.",
            "algorithms.dijkstra": "Найдите кратчайшие расстояния от начальной вершины до всех вершин."
        ]
        let question = questions[problem.templateID].map { $0 + "\n\n" } ?? ""
        return question + formula(problem.statementLaTeX)
    }

    static func solution(_ problem: Problem) -> String {
        let body = problem.solutionSteps.map { problem.subject == .cyber ? $0.latex : formula($0.latex) }
            .joined(separator: "\n\n")
        return "\n\n**Ответ:** " + problem.answer.display + "\n\n" + body
    }
}
