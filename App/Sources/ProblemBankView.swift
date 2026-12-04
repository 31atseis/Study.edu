import DesignSystem
import ProblemEngine
import StudyCore
import SwiftUI

struct ProblemBankView: View {
    static let storageKey = "imported-problem-bank.v1"

    let store: StudyStore
    let subject: Subject
    let close: () -> Void
    @State private var questions: [BankQuestion] = []
    @State private var bank = QuestionBank()
    @State private var editing: BankQuestion?
    @State private var active: BankQuestion?
    @State private var attempt: BankAttempt?
    @State private var topic = ""
    @State private var difficulty = 0
    @State private var input = ""
    @State private var feedback = ""

    var body: some View {
        VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) {
            HStack {
                Text("Банк задач").font(StudyTheme.sectionTitle)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Готово", action: close)
            }
            .studySectionHeader(tint: .amber)
            if let active, let attempt {
                practice(active, attempt: attempt)
            } else {
                collection
            }
            if !feedback.isEmpty {
                Text(feedback).font(.callout).foregroundColor(.secondary)
            }
        }
        .padding()
        #if os(macOS)
        .frame(minWidth: 620, minHeight: 470)
        #endif
        .onAppear(perform: load)
        .sheet(item: $editing) { question in
            BankEditor(question: question, details: details(for: question)) { updated in
                do {
                    try update { $0.setDetails(updated, for: question.id) }
                    editing = nil
                    feedback = ""
                    return nil
                } catch {
                    return error.localizedDescription
                }
            }
        }
    }

    private var collection: some View {
        VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) {
            if questions.isEmpty {
                StudyEmptyState("Банк задач пока пуст",
                                message: "Добавь в материалах блоки типа «Задача».",
                                symbol: "tray", tint: .amber)
            } else {
                Picker("Тема", selection: $topic) {
                    Text("Все темы").tag("")
                    ForEach(Array(Set(questions.map(\.topic))).filter { !$0.isEmpty }.sorted(), id: \.self) {
                        Text($0).tag($0)
                    }
                }
                Picker("Сложность", selection: $difficulty) {
                    Text("Любая").tag(0)
                    ForEach(1...5, id: \.self) { Text(String($0)).tag($0) }
                }
                Button("Случайная без повторов", action: draw).buttonStyle(StudyPrimaryAction())
                List(filtered) { item in
                    HStack(alignment: .top) {
                        Button { editing = item } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.statement).lineLimit(2)
                                Text(item.source).font(.caption).foregroundColor(.secondary)
                                if item.needsReview {
                                    Text("Нужна сверка с исходником").font(.caption).foregroundColor(.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }.buttonStyle(PlainButtonStyle())
                        if let previous = bank.status(for: item), previous.result == nil {
                            Button("Продолжить") { open(item, attempt: previous) }
                                .buttonStyle(BorderlessButtonStyle())
                        } else {
                            Text(status(item)).font(.caption).foregroundColor(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    private func practice(_ item: BankQuestion, attempt: BankAttempt) -> some View {
        let detail = details(for: item)
        let expected = detail.answer ?? item.importedAnswer
        let needsSelfAssessment = expected.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let solution = detail.solution.trimmingCharacters(in: .whitespacesAndNewlines)
        let reference = needsSelfAssessment ? "" : "\n\n**Ответ:** " + expected
        let review = attempt.result == nil ? "" : reference + (solution.isEmpty ? "" : "\n\n**Решение**\n\n" + solution)

        return VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) {
            Text("Сложность \(detail.difficulty) · \(item.topic.isEmpty ? "Без темы" : item.topic)")
                .font(.headline)
            Text(item.source).font(.caption).foregroundColor(.secondary)
            if item.needsReview {
                Label("Нужна сверка с исходником", systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundColor(.secondary)
            }
            MaterialPreview(markdown: item.statement + review)
                .frame(minHeight: 180)
                .clipShape(RoundedRectangle(cornerRadius: StudyTheme.cornerRadius))
            if attempt.result != nil {
                Label(status(item), systemImage: "info.circle")
                    .font(.subheadline.weight(.semibold))
            }
            if attempt.result == nil {
                if needsSelfAssessment {
                    StudyActionGroup {
                        Button("Решил") { finish(.solved, attempt: attempt) }
                        Button("Не решил") { finish(.unsolved, attempt: attempt) }
                        Button("С подсказкой") { finish(.assisted, attempt: attempt) }
                    }
                } else {
                    TextField("Ответ", text: $input).textFieldStyle(RoundedBorderTextFieldStyle())
                    Button("Проверить") {
                        guard let verdict = BankAnswerCheck.evaluate(input, expected: expected) else { return }
                        switch verdict {
                        case .correct: finish(.solved, attempt: attempt)
                        case let .invalid(reason): feedback = reason
                        case .incorrect: finish(.unsolved, attempt: attempt)
                        }
                    }.disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            HStack {
                Button("К списку") { active = nil; self.attempt = nil; feedback = "" }
                Spacer()
                Button("Следующая") { draw() }
            }
        }
    }

    private var filtered: [BankQuestion] {
        questions.filter { (topic.isEmpty || $0.topic == topic) && (difficulty == 0 || details(for: $0).difficulty == difficulty) }
    }

    private func load() {
        do {
            questions = try store.materialSummaries(subjectID: subject.id).flatMap { source in
                source.blocks.filter { $0.kind == .problem }.map { block in
                    let pages = Set(block.anchors.map(\.page)).sorted().map(String.init).joined(separator: ", ")
                    let location = pages.isEmpty ? source.filename : source.filename + " · стр. " + pages
                    return BankQuestion(id: block.id, statement: block.text, topic: block.topic,
                                        source: location, importedAnswer: block.answer, needsReview: block.needsReview)
                }
            }
            bank = try store.feature(Self.storageKey, default: QuestionBank())
        } catch { feedback = error.localizedDescription }
    }

    private func details(for question: BankQuestion) -> BankDetails {
        bank.details[question.id] ?? BankDetails()
    }

    private func status(_ item: BankQuestion) -> String {
        guard let attempt = bank.status(for: item) else { return "Новая" }
        return attempt.result.map(statusLabel) ?? "Выдана"
    }

    private func statusLabel(_ result: BankResult) -> String {
        switch result {
        case .solved: return "Решена"
        case .unsolved: return "Не решена"
        case .assisted: return "С подсказкой"
        }
    }

    private func draw() {
        do {
            let candidates = filtered
            let now = Date()
            let seed = ProblemEngine.systemSeed()
            guard let next = try update({ $0.issue(from: candidates, seed: seed, at: now) }) else {
                feedback = "По этим фильтрам новых задач больше нет."
                return
            }
            open(next.0, attempt: next.1)
        } catch { feedback = error.localizedDescription }
    }

    private func open(_ item: BankQuestion, attempt: BankAttempt) {
        active = item
        self.attempt = attempt
        input = ""
        feedback = ""
    }

    private func finish(_ result: BankResult, attempt: BankAttempt) {
        do {
            guard try update({ $0.finish(attemptID: attempt.id, result: result, at: Date()) }) else {
                feedback = "Результат этой задачи уже сохранён."
                return
            }
            self.attempt = bank.attempts.last { $0.id == attempt.id }
            feedback = statusLabel(result)
        } catch { feedback = error.localizedDescription }
    }

    @discardableResult
    private func update<Result>(_ change: (inout QuestionBank) -> Result) throws -> Result {
        let outcome = try store.updateFeature(Self.storageKey, default: QuestionBank()) { state in
            let result = change(&state)
            return (result, state)
        }
        bank = outcome.1
        return outcome.0
    }
}

private struct BankEditor: View {
    let question: BankQuestion
    let save: (BankDetails) -> String?
    let savedAnswer: String?
    @State private var difficulty: Int
    @State private var answer: String
    @State private var solution: String
    @State private var failure = ""
    @Environment(\.presentationMode) private var presentation

    init(question: BankQuestion, details: BankDetails, save: @escaping (BankDetails) -> String?) {
        self.question = question
        self.save = save
        savedAnswer = details.answer
        _difficulty = State(initialValue: details.difficulty)
        _answer = State(initialValue: details.answer ?? question.importedAnswer)
        _solution = State(initialValue: details.solution)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) {
            Text("Карточка задачи").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            Text(question.statement).lineLimit(4)
            Text(question.source).font(.caption).foregroundColor(.secondary)
            StudyStepControl("Сложность: \(difficulty)", value: $difficulty, in: 1...5)
            TextField("Ответ, если есть", text: $answer).textFieldStyle(RoundedBorderTextFieldStyle())
            Text("Решение, если есть").font(.headline)
            TextEditor(text: $solution).frame(minHeight: 100).border(Color.secondary.opacity(0.3))
                .accessibilityLabel("Решение")
            if !failure.isEmpty { Text(failure).font(.caption).foregroundColor(.secondary) }
            HStack {
                Button("Отмена") { presentation.wrappedValue.dismiss() }
                Spacer()
                Button("Сохранить") {
                    let original = savedAnswer ?? question.importedAnswer
                    let override = answer == original ? savedAnswer : answer
                    failure = save(BankDetails(difficulty: difficulty, answer: override, solution: solution)) ?? ""
                }
            }
        }
        .padding()
        #if os(macOS)
        .frame(minWidth: 450, minHeight: 310)
        #endif
    }
}
