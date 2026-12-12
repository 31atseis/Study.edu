import DesignSystem
import ProblemEngine
import StudyCore
import SwiftUI

final class BankPracticeDraft: ObservableObject {
    @Published var active: BankQuestion?
    @Published var attempt: BankAttempt?
    @Published var topic = ""
    @Published var difficulty = 0
    @Published var inputs = BankAnswerDrafts()
    @Published var feedback = ""
}

struct ProblemBankView: View {
    static let storageKey = "imported-problem-bank.v1"

    let store: StudyStore
    let subject: Subject
    let close: () -> Void
    var embedded = false
    @State private var byTopic = true
    @State private var questions: [BankQuestion] = []
    @State private var bank = QuestionBank()
    @State private var editing: BankQuestion?
    @StateObject private var draft: BankPracticeDraft

    init(store: StudyStore, subject: Subject, close: @escaping () -> Void,
         embedded: Bool = false, draft: BankPracticeDraft? = nil) {
        self.store = store
        self.subject = subject
        self.close = close
        self.embedded = embedded
        _draft = StateObject(wrappedValue: draft ?? BankPracticeDraft())
    }

    @State private var sourceByQuestion: [UUID: UUID] = [:]
    @State private var sourcePreview: BankSource?

    var body: some View {
        VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) {
            if !embedded {
                HStack {
                    Text("Банк задач").font(StudyTheme.sectionTitle)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button(action: close) { Image(systemName: "xmark").accessibilityLabel("Закрыть банк задач") }
                }
                .studySectionHeader(tint: .amber)
            }
            if let active = draft.active, let attempt = draft.attempt {
                ScrollView(.vertical) { practice(active, attempt: attempt).frame(maxWidth: .infinity, alignment: .leading) }
            } else {
                TopicModePicker(byTopic: $byTopic, alternative: "По одной")
                if byTopic {
                    PhotoShelf(store: store, subjectID: subject.id, purpose: .practice)
                } else {
                    collection.onAppear(perform: load)
                }
            }
            if !draft.feedback.isEmpty {
                Text(draft.feedback).font(.callout).foregroundColor(.secondary)
            }
        }
        .padding(embedded ? 0 : 16)
        #if os(macOS)
        .frame(idealWidth: 620, minHeight: embedded ? 0 : 470)
        #endif
        .onAppear { if draft.active != nil { load() } }
        .sheet(item: $editing) { question in
            BankEditor(question: question, details: details(for: question)) { updated in
                do {
                    try update { $0.setDetails(updated, for: question.id) }
                    editing = nil
                    draft.feedback = ""
                    return nil
                } catch {
                    return error.localizedDescription
                }
            }
        }
        .sheet(item: $sourcePreview) { source in
            BankSourceView(source: source)
        }
    }

    private var collection: some View {
        VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) {
            if questions.isEmpty {
                StudyEmptyState("Банк задач пока пуст",
                                message: "Добавь в материалах блоки типа «Задача».",
                                symbol: "tray", tint: .amber)
            } else {
                Picker("Тема", selection: $draft.topic) {
                    Text("Все темы").tag("")
                    ForEach(Array(Set(questions.map(\.topic))).filter { !$0.isEmpty }.sorted(), id: \.self) {
                        Text($0).tag($0)
                    }
                }
                .pickerStyle(MenuPickerStyle())
                Picker("Сложность", selection: $draft.difficulty) {
                    Text("Любая").tag(0)
                    ForEach(1...5, id: \.self) { Text(String($0)).tag($0) }
                }
                Button("Случайная без повторов", action: draw).buttonStyle(StudyPrimaryAction())
                List(filtered) { item in
                    HStack(alignment: .top) {
                        let previous = bank.status(for: item)
                        Button {
                            if let previous, previous.result == nil {
                                open(item, attempt: previous)
                            } else {
                                start(item)
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                if let previous, previous.result == nil {
                                    Label("Продолжить", systemImage: "play.fill").font(.caption.weight(.semibold))
                                } else {
                                    Text(status(item)).font(.caption).foregroundColor(.secondary)
                                }
                                Text(item.statement).lineLimit(2)
                                Text(item.source).lineLimit(1).truncationMode(.middle).font(.caption).foregroundColor(.secondary)
                                if item.needsReview {
                                    Text("Нужна сверка с исходником").font(.caption).foregroundColor(.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }.buttonStyle(PlainButtonStyle())
                        Button { showSource(for: item) } label: {
                            Image(systemName: "doc.text.magnifyingglass")
                                .frame(minWidth: 32, minHeight: 40)
                                .accessibilityLabel("Показать исходную страницу")
                        }.buttonStyle(BorderlessButtonStyle())
                        Button { editing = item } label: {
                            Image(systemName: "pencil").frame(minWidth: 32, minHeight: 40).accessibilityLabel("Изменить параметры задачи")
                        }.buttonStyle(BorderlessButtonStyle())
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
            Text(item.source).lineLimit(1).truncationMode(.middle).font(.caption).foregroundColor(.secondary)
            Button("Показать исходную страницу") { showSource(for: item) }
                .disabled(sourceByQuestion[item.id] == nil)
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
                    TextField("Ответ", text: $draft.inputs[attempt.id]).textFieldStyle(RoundedBorderTextFieldStyle())
                    Button("Проверить") {
                        guard let verdict = BankAnswerCheck.evaluate(draft.inputs[attempt.id], expected: expected) else { return }
                        switch verdict {
                        case .correct: finish(.solved, attempt: attempt)
                        case let .invalid(reason): draft.feedback = reason
                        case .incorrect: finish(.unsolved, attempt: attempt)
                        }
                    }.disabled(draft.inputs[attempt.id].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            HStack {
                Button("К списку") { draft.active = nil; draft.attempt = nil; draft.feedback = "" }
                Spacer()
                Button("Следующая") { draw() }
            }
        }
    }

    private var filtered: [BankQuestion] {
        questions.filter { (draft.topic.isEmpty || $0.topic == draft.topic) && (draft.difficulty == 0 || details(for: $0).difficulty == draft.difficulty) }
    }

    private func load() {
        do {
            let sources = try store.materialSummaries(subjectID: subject.id)
            var sourceIDs: [UUID: UUID] = [:]
            questions = sources.flatMap { source in
                source.blocks.filter { studyBlockKind($0.kind, text: $0.text, filename: source.filename) == .problem }.map { block in
                    sourceIDs[block.id] = source.id
                    let pages = Set(block.anchors.map(\.page)).sorted().map(String.init).joined(separator: ", ")
                    let location = pages.isEmpty ? source.filename : source.filename + " · стр. " + pages
                    return BankQuestion(id: block.id, statement: block.text, topic: block.topic,
                                        source: location, importedAnswer: block.answer, needsReview: block.needsReview)
                }
            }
            sourceByQuestion = sourceIDs
            bank = try store.feature(Self.storageKey, default: QuestionBank())
        } catch { draft.feedback = error.localizedDescription }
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
                draft.feedback = "По этим фильтрам новых задач больше нет."
                return
            }
            open(next.0, attempt: next.1)
        } catch { draft.feedback = error.localizedDescription }
    }

    private func open(_ item: BankQuestion, attempt: BankAttempt) {
        draft.active = item
        draft.attempt = attempt
        draft.feedback = ""
    }

    private func start(_ item: BankQuestion) {
        do {
            let attempt = try update { $0.issue(item, seed: ProblemEngine.systemSeed(), at: Date()) }
            open(item, attempt: attempt)
        } catch { draft.feedback = error.localizedDescription }
    }

    private func showSource(for item: BankQuestion) {
        do {
            guard let id = sourceByQuestion[item.id], let material = try store.material(id: id),
                  let block = material.blocks.first(where: { $0.id == item.id }) else {
                draft.feedback = "Исходный материал не найден."
                return
            }
            sourcePreview = BankSource(material: material, block: block)
        } catch { draft.feedback = error.localizedDescription }
    }

    private func finish(_ result: BankResult, attempt: BankAttempt) {
        do {
            guard try update({ $0.finish(attemptID: attempt.id, result: result, at: Date()) }) else {
                draft.feedback = "Результат этой задачи уже сохранён."
                return
            }
            draft.inputs[attempt.id] = ""
            draft.attempt = bank.attempts.last { $0.id == attempt.id }
            draft.feedback = statusLabel(result)
        } catch { draft.feedback = error.localizedDescription }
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

private struct BankSource: Identifiable {
    let id = UUID()
    let material: StudyCore.Material
    let block: MaterialBlock
}

private struct BankSourceView: View {
    let source: BankSource
    @Environment(\.presentationMode) private var presentation
    @State private var page: Int

    init(source: BankSource) {
        self.source = source
        _page = State(initialValue: source.block.anchors.first?.page ?? 1)
    }

    var body: some View {
        VStack {
            HStack {
                Text(source.material.filename).font(.headline).lineLimit(1).truncationMode(.middle)
                Spacer()
                Button { presentation.wrappedValue.dismiss() } label: {
                    Image(systemName: "xmark").accessibilityLabel("Закрыть исходный материал")
                }
            }.padding([.horizontal, .top])
            MaterialPageSource(data: source.material.original, kind: source.material.kind, page: $page,
                               pageCount: source.material.pageCount,
                               regions: source.block.anchors.filter { $0.page == page }.compactMap(\.region),
                               warning: nil, focusRegion: true)
        }
        .frame(minWidth: 300, minHeight: 400)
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

struct BlockSourceButton: View {
    let store: StudyStore
    let block: MaterialBlock
    var materialID: UUID? = nil
    var compact = false
    @State private var source: BankSource?
    @State private var unavailable = false

    var body: some View {
        Button(action: open) {
            if compact {
                Image(systemName: "doc.text.magnifyingglass").frame(minWidth: 36, minHeight: 44)
            } else {
                Label("Показать исходную страницу", systemImage: "doc.text.magnifyingglass")
            }
        }
        .buttonStyle(BorderlessButtonStyle())
        .accessibilityLabel("Показать исходную страницу")
        .help("Показать исходную страницу")
        .sheet(item: $source) { BankSourceView(source: $0) }
        .alert(isPresented: $unavailable) { Alert(title: Text("Не удалось открыть оригинал материала")) }
    }

    private func open() {
        do {
            let id = try materialID ?? store.materialSummaries(subjectID: block.subjectID)
                .first(where: { $0.blocks.contains(where: { $0.id == block.id }) })?.id
            guard let id, let material = try store.material(id: id),
                  let current = material.blocks.first(where: { $0.id == block.id }) else {
                unavailable = true
                return
            }
            source = BankSource(material: material, block: current)
        } catch { unavailable = true }
    }
}
