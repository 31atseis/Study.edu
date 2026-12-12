import DesignSystem
import DevConsole
import ProblemEngine
import Review
import StudyCore
import SwiftUI

struct ProblemPractice: View {
    private enum Mode: String, CaseIterable {
        case solo = "Сам"
        case guided = "Вместе"
    }

    let store: StudyStore
    let close: () -> Void
    let materialSubject: Subject
    let initialSubject: ProblemSubject?
    private enum PracticeTab: String, CaseIterable {
        case bank = "Задачи", theory = "Теория", exam = "Экзамен", generator = "Тренажёр"

        var symbol: String {
            switch self {
            case .bank: return "list.bullet"
            case .theory: return "book"
            case .exam: return "doc.text"
            case .generator: return "function"
            }
        }
    }

    @StateObject private var bankDraft = BankPracticeDraft()
    @State private var currentTab: PracticeTab = .bank
    @State private var theoryPages = true
    @State private var trainingPages = true
    @Environment(\.sizeCategory) private var sizeCategory
    @Environment(\.colorScheme) private var scheme
    @State private var theory: [MaterialBlock] = []
    @State private var theoryIndex = 0
    @State private var theoryError = ""
    @State private var reveal = false
    @State private var subject = ProblemSubject.calculus
    @State private var difficulty = 2
    @State private var focusMode = false
    @State private var mode = Mode.solo
    @State private var current: Problem?
    @State private var currentAttempt: ProblemAttempt?
    @State private var previousSkeleton: String?
    @State private var input = ""
    @State private var feedback = ""
    @State private var notice = ""
    @State private var checked = false
    @State private var hintsShown = 0
    @State private var slotIndex = 0
    @State private var exams: [ExamGoal] = []
    @State private var showsExamPlan = false
    @State private var examTopic = ""
    @State private var examDate = Date().addingTimeInterval(86_400 * 7)
    @State private var examWeight = 3
    @AppStorage(MaterialPrompt.storageKey) private var promptTemplate = MaterialPrompt.defaultTemplate

    private var templates: [any ProblemTemplate] { StudyProblemCatalog.templates }
    private var available: [any ProblemTemplate] { templates.filter { $0.subject == subject } }

    var body: some View {
        GeometryReader { bounds in
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text("Практика").font(StudyTheme.sectionTitle).lineLimit(1).minimumScaleFactor(0.7)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    if currentTab == .generator && !trainingPages {
                        Button { focusMode.toggle() } label: {
                            Label(focusMode ? "Выйти из фокуса" : "Фокус", systemImage: focusMode ? "eye" : "scope")
                                .font(.subheadline).lineLimit(1)
                                .frame(minHeight: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(StudyPressStyle())
                        .keyboardShortcut("f", modifiers: [.command, .shift])
                        .layoutPriority(1)
                    }
                    Button(action: close) {
                        Image(systemName: "xmark").font(.headline)
                            .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(StudyPressStyle()).accessibilityLabel("Закрыть")
                    .keyboardShortcut(.cancelAction).layoutPriority(2)
                }
                practiceTabs(compact: bounds.size.width < 540 || sizeCategory.isAccessibilityCategory)
                switch currentTab {
                case .bank:
                    ProblemBankView(store: store, subject: materialSubject, close: close, embedded: true, draft: bankDraft)
                case .exam:
                    StudyExamCenter(store: store, subject: materialSubject, close: close, embedded: true)
                case .theory:
                    TopicModePicker(byTopic: $theoryPages, alternative: "Карточки")
                    if theoryPages {
                        PhotoShelf(store: store, subjectID: materialSubject.id, purpose: .theory)
                    } else {
                        practiceScroll { theoryContent }
                            .onAppear(perform: loadTheory)
                    }
                case .generator:
                    if initialSubject != nil { TopicModePicker(byTopic: $trainingPages, alternative: "Генератор") }
                    if trainingPages {
                        PhotoShelf(store: store, subjectID: materialSubject.id, purpose: .training)
                    } else {
                        practiceScroll { generatorContent }
                    }
                }
            }
            .padding(.horizontal, bounds.size.width < 540 ? 14 : 24)
            .padding(.vertical, 14)
            .frame(width: bounds.size.width, height: bounds.size.height, alignment: .topLeading)
        }
        .background(StudyTheme.canvas(for: scheme))
        #if os(macOS)
        .frame(minWidth: 420, idealWidth: 740, maxWidth: .infinity, minHeight: 360, idealHeight: 600, maxHeight: .infinity)
        #endif
        .onAppear {
            if let initialSubject { subject = initialSubject }
        }
        .onChange(of: subject) { _ in clear() }
        .onChange(of: difficulty) { _ in clear() }
        .sheet(isPresented: $showsExamPlan) { examPlan }
    }

    private func practiceScroll<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 14, content: content)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 16)
        }
    }

    private func loadTheory() {
        do {
            let cards = try store.materialSummaries(subjectID: materialSubject.id).flatMap { source in
                source.blocks.filter { [.definition, .theorem, .proof].contains(studyBlockKind($0.kind, text: $0.text, filename: source.filename)) }
            }
            if cards != theory {
                theory = cards
                theoryIndex = 0
                reveal = false
            }
            theoryError = ""
        } catch { theoryError = error.localizedDescription }
    }

    private func practiceTabs(compact: Bool) -> some View {
        HStack(spacing: 0) {
            ForEach(PracticeTab.allCases, id: \.self) { item in
                let selected = item == currentTab
                Button { currentTab = item } label: {
                    VStack(spacing: 6) {
                        HStack(spacing: 6) {
                            if !compact || sizeCategory.isAccessibilityCategory { Image(systemName: item.symbol) }
                            if !sizeCategory.isAccessibilityCategory {
                                Text(item.rawValue).font(compact ? .caption : .subheadline)
                                    .lineLimit(1).minimumScaleFactor(0.75)
                            }
                        }
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        Rectangle().fill(selected ? StudyTheme.accent(for: scheme) : Color.primary.opacity(0.12))
                            .frame(height: 2)
                    }
                    .foregroundColor(selected ? .primary : .secondary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PlainButtonStyle())
                .accessibilityLabel(item.rawValue)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    @ViewBuilder private var theoryContent: some View {
        if !theoryError.isEmpty { Text(theoryError) }
        else if theory.indices.contains(theoryIndex) {
            let block = theory[theoryIndex]
            Text("Карточка \(theoryIndex + 1) из \(theory.count)").font(.caption).foregroundColor(.secondary)
            Text(block.kind == .proof ? "Восстановите доказательство" : "Воспроизведите по памяти").font(.headline)
            MaterialPreview(markdown: block.studyPrompt(in: theory)).frame(minHeight: 80)
            BlockSourceButton(store: store, block: block)
            if reveal { MaterialPreview(markdown: block.text).frame(minHeight: 180) }
            Button(reveal ? "Следующая карточка" : "Показать текст источника") {
                if reveal { theoryIndex = (theoryIndex + 1) % theory.count }
                reveal.toggle()
            }.buttonStyle(StudyPrimaryAction())
        } else { Text("В материалах предмета пока нет определений, теорем или доказательств.") }
    }

    @ViewBuilder private var generatorContent: some View {
        if !focusMode {
            VStack(spacing: 0) {
                practiceChoice("Предмет", value: subject.title) {
                    ForEach(ProblemSubject.allCases.filter { kind in templates.contains { $0.subject == kind } }, id: \.self) { kind in
                        Button(kind.title) { subject = kind }
                    }
                }
                Divider()
                practiceChoice("Сложность", value: "\(difficulty) из 5") {
                    ForEach(1...5, id: \.self) { level in
                        Button(String(level)) { difficulty = level }
                    }
                }
                Divider()
                practiceChoice("Режим", value: mode.rawValue) {
                    ForEach(Mode.allCases, id: \.self) { option in
                        Button(option.rawValue) { mode = option }
                    }
                }
            }
        }
        if current == nil {
            Button("Начать практику") { issue() }
                .buttonStyle(StudyPrimaryAction())
        }
        if !focusMode { StudyFocusTimer(store: store) }
        if let current { taskView(current) }
        if !feedback.isEmpty {
            Label(feedback, systemImage: checked ? "checkmark.bubble" : "info.circle")
                .font(.callout).fixedSize(horizontal: false, vertical: true)
        }
        if !notice.isEmpty { Text(notice).font(.caption).foregroundColor(.secondary) }
        if !focusMode {
            Button {
                loadExamPlan()
                showsExamPlan = true
            } label: {
                Label("План экзамена", systemImage: "calendar").frame(minHeight: 44)
            }.buttonStyle(StudyPressStyle())
        }
    }

    private func practiceChoice<Options: View>(_ name: String, value: String,
                                               @ViewBuilder options: () -> Options) -> some View {
        let menu = Menu(content: options) {
            Label(value, systemImage: "chevron.down")
        }
        #if os(macOS)
        .menuStyle(BorderlessButtonMenuStyle(showsMenuIndicator: false))
        #endif
        .accessibilityLabel(name)
        .accessibilityValue(value)
        return Group {
            if sizeCategory.isAccessibilityCategory {
                VStack(alignment: .leading, spacing: 4) {
                    Text(name).foregroundColor(.secondary)
                    menu
                }.frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack {
                    Text(name).foregroundColor(.secondary).frame(minWidth: 86, alignment: .leading)
                    Spacer(minLength: 4)
                    menu.fixedSize(horizontal: false, vertical: true)
                }
            }
        }.frame(minHeight: 44)
    }

    private func taskView(_ problem: Problem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(problem.topic).font(StudyTheme.cardTitle).accessibilityAddTraits(.isHeader)
                Spacer()
                if let currentAttempt {
                    if let seconds = currentAttempt.seconds {
                        Text("\(seconds) с").font(.system(.body, design: .monospaced)).accessibilityLabel("Время решения: \(seconds) секунд")
                    } else {
                        Text(currentAttempt.issuedAt, style: .timer).font(.system(.body, design: .monospaced)).accessibilityLabel("Время решения")
                    }
                }
            }
            #if os(iOS)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 36).onEnded { value in
                if value.translation.width < -60 && abs(value.translation.width) > abs(value.translation.height) {
                    issue()
                }
            })
            .accessibilityAction(named: Text("Следующая задача")) { issue() }
            #endif

            MaterialPreview(markdown: ProblemPresentation.statement(problem) +
                            (mode == .guided ? hintText(problem) : "") +
                            (checked ? ProblemPresentation.solution(problem) : ""))
                .frame(minHeight: 155)
                .clipShape(RoundedRectangle(cornerRadius: StudyTheme.cornerRadius))

            TextField("Ответ", text: $input).textFieldStyle(RoundedBorderTextFieldStyle())
                .disabled(checked)
            StudyActionGroup {
                Button("Проверить") { check(problem) }
                    .buttonStyle(StudyPrimaryAction())
                    #if os(macOS)
                    .keyboardShortcut(.return, modifiers: [.command])
                    #endif
                    .disabled(checked || input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if mode == .guided && !checked && hintsShown < problem.hints.count {
                    Button("Подсказка \(hintsShown + 1)", action: revealHint)
                } else if mode == .guided && !checked {
                    Button("Разбор") { finish(correct: false, note: "Открыт разбор.") }
                }
                Button("Следующая") { issue() }
                    #if os(macOS)
                    .keyboardShortcut(.rightArrow, modifiers: [.command, .option])
                    #endif
            }
            Menu("Действия") {
                Button("Похожая ещё") { issue(similarTo: problem) }
                Button("В повторение") { addReview(problem) }
                Button("Отметить для домашней работы") { flagHomework(problem) }
                Button("Скопировать для ChatGPT") { copyPractice(problem) }
            }
        }
    }

    private func clear() {
        current = nil
        currentAttempt = nil
        checked = false
        hintsShown = 0
        input = ""
        feedback = ""
        notice = ""
    }

    private func issue(similarTo previousProblem: Problem? = nil) {
        do {
            let topic = previousProblem?.topic
            let previous = previousSkeleton
            let relatedTags = Set(available.first { $0.id == previousProblem?.templateID }?.tags ?? [])
            let candidates = available.filter { template in
                topic == nil || template.topic == topic || !relatedTags.isDisjoint(with: template.tags)
            }
            let now = Date()
            let slot = ReviewSlot.at(slotIndex)
            let issued = try updateProgress { state in
                let ranked = state.order(candidates, slot: slot, now: now)
                let order = topic.map { primary in
                    ranked.filter { $0.topic == primary } + ranked.filter { $0.topic != primary }
                } ?? ranked
                let offer = ProblemEngine.issue(templates: order, difficulty: difficulty, history: state.history,
                                                previousSkeleton: previous, now: now)
                if let offer { state.history.append(offer.attempt) }
                return offer
            }
            guard let issued else {
                notice = topic == nil
                    ? "На этой сложности не осталось подходящих новых задач."
                    : "Сходные варианты на этой сложности исчерпаны. Можно выбрать другой уровень."
                return
            }
            clear()
            if topic == nil { slotIndex += 1 }
            current = issued.problem
            currentAttempt = issued.attempt
            if let topic, issued.problem.topic != topic { notice = "Близкая тема: " + issued.problem.topic }
            previousSkeleton = issued.problem.skeleton
            let problem = issued.problem
            StudyLogger(store: store).record(category: .lifecycle, message: "Выдана задача", details: [
                "шаблон": problem.templateID, "seed": String(problem.seed), "fingerprint": problem.fingerprint,
                "выбор": topic == nil ? slot.rawValue : "similar",
                "параметры": problem.params.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: ", "),
                "попытки": issued.attemptsByTemplate.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: ", ")
            ])
        } catch { notice = error.localizedDescription }
    }

    private func check(_ problem: Problem) {
        switch AnswerCheck.evaluate(input, for: problem) {
        case .correct: finish(correct: true, note: "Верно.")
        case let .invalid(reason): feedback = reason
        case let .incorrect(reason): finish(correct: false, note: reason)
        }
    }

    private func finish(correct: Bool, note: String) {
        guard let attempt = currentAttempt, !checked else { return }
        let now = Date()
        do {
            let result = try updateProgress {
                $0.complete(attemptID: attempt.id, correct: correct, hints: hintsShown, at: now)
            }
            guard let result else {
                notice = "Эта попытка уже закрыта. Открой следующую задачу."
                return
            }
            currentAttempt = result
            checked = true
            feedback = note
            notice = ""
            StudyLogger(store: store).record(category: .lifecycle, message: "Ответ проверен", details: [
                "шаблон": attempt.templateID, "seed": String(attempt.seed), "ввод": input, "результат": note
            ])
        } catch { notice = error.localizedDescription }
    }

    private func revealHint() {
        guard let attempt = currentAttempt, let current, hintsShown < current.hints.count else { return }
        let count = hintsShown + 1
        do {
            let recorded = try updateProgress { state in
                guard let index = state.history.firstIndex(where: { $0.id == attempt.id && $0.correct == nil }) else {
                    return false
                }
                state.history[index].hints = count
                return true
            }
            if recorded { hintsShown = count }
        } catch { notice = error.localizedDescription }
    }

    private func hintText(_ problem: Problem) -> String {
        problem.hints.prefix(hintsShown).enumerated().map { index, text in
            "\n\n**Подсказка \(index + 1)**\n" + text
        }.joined()
    }

    private func updateProgress<Result>(_ change: (inout PracticeProgress) throws -> Result) throws -> Result {
        let baseline = try store.feature(PracticeProgress.legacyHistoryKey, default: [ProblemAttempt]())
        return try store.updateFeature(PracticeProgress.key, default: PracticeProgress(history: baseline), change)
    }

    private func addReview(_ problem: Problem) {
        let now = Date()
        do {
            try updateProgress { state in
                var card = state.reviews[problem.templateID] ?? ReviewCard(due: now)
                card.makeDue(at: now)
                state.reviews[problem.templateID] = card
            }
            notice = "Тема добавлена в повторение."
        } catch { notice = error.localizedDescription }
    }

    private func flagHomework(_ problem: Problem) {
        do {
            try updateProgress { _ = $0.homework.insert(problem.templateID) }
            notice = "Тема отмечена для домашней работы."
        } catch { notice = error.localizedDescription }
    }

    private func copyPractice(_ problem: Problem) {
        let answer = input.isEmpty ? "Ответ ещё не добавлен." : input
        let request = MaterialPromptTemplate.render(promptTemplate, values: [
            "subject": problem.subject.title, "topic": problem.topic, "kind": "Задача",
            "text": ProblemPresentation.statement(problem),
            "answer": feedback.isEmpty ? answer : answer + "\nПроверка: " + feedback,
            "solution": ProblemPresentation.solution(problem)
        ])
        notice = MaterialPrompt.write(request) ? "Запрос скопирован." : "Буфер обмена недоступен."
    }

    private func loadExamPlan() {
        do { exams = try store.feature(PracticeProgress.key, default: PracticeProgress()).exams }
        catch { notice = error.localizedDescription }
    }

    private func saveExamPlan(_ change: (inout [ExamGoal]) -> Void) {
        do {
            exams = try updateProgress {
                change(&$0.exams)
                return $0.exams
            }
        } catch { notice = error.localizedDescription }
    }

    private var examPlan: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Темы экзамена").font(.title2.bold())
            Picker("Тема", selection: $examTopic) {
                Text("Выбрать").tag("")
                ForEach(Array(Set(available.map(\.topic))).sorted(), id: \.self) { Text($0).tag($0) }
            }
            DatePicker("Дата", selection: $examDate, in: Calendar.current.startOfDay(for: Date())..., displayedComponents: .date)
            StudyStepControl("Вес: \(examWeight)", value: $examWeight, in: 1...5)
            Button("Добавить") {
                saveExamPlan {
                    $0.removeAll { $0.subject == subject && $0.topic == examTopic }
                    $0.append(ExamGoal(subject: subject, topic: examTopic, date: examDate, weight: examWeight))
                }
            }.disabled(examTopic.isEmpty)
            List(exams.filter { $0.subject == subject }) { goal in
                HStack {
                    Text(goal.topic)
                    Text(goal.date, style: .date)
                    Spacer()
                    Button("Удалить") { saveExamPlan { $0.removeAll { $0.id == goal.id } } }
                }
            }
            Button("Готово") { showsExamPlan = false }
        }
        .padding()
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 340)
        #endif
        .onAppear { examTopic = "" }
    }
}
