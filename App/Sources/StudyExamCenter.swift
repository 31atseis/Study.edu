import DesignSystem
import Review
import StudyCore
import SwiftUI

struct StudyExamCenter: View {
    private enum Section: String, CaseIterable {
        case proofs = "Доказательства"
        case tickets = "Билеты"
        case exam = "Экзамен"
    }

    private enum Overlay: Identifiable {
        case edit(ProofPlan), train(ProofPlan), ticket(PreparationBlock)

        var id: String {
            switch self {
            case let .edit(proof): return "edit-" + proof.id.uuidString
            case let .train(proof): return "train-" + proof.id.uuidString
            case let .ticket(row): return "ticket-" + row.id.uuidString
            }
        }
    }

    let store: StudyStore
    let subject: Subject
    let close: () -> Void
    @State private var section = Section.proofs
    @State private var proofs: [ProofPlan] = []
    @State private var blocks: [PreparationBlock] = []
    @State private var overlay: Overlay?
    @State private var failure = ""

    private var proofKey: String { "proofs.v1." + subject.id.uuidString }
    private var tickets: [PreparationBlock] { blocks.filter { $0.block.kind == .ticket } }
    private var proofSources: [PreparationBlock] {
        blocks.filter { $0.block.kind == .proof || $0.block.kind == .theorem }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) {
            HStack {
                Text(section.rawValue).font(StudyTheme.sectionTitle).accessibilityAddTraits(.isHeader)
                Spacer()
                StudyCloseButton(action: close)
            }
            .studySectionHeader(tint: .violet)
            Picker("Раздел", selection: $section) {
                ForEach(Section.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(SegmentedPickerStyle())

            switch section {
            case .proofs: proofList
            case .tickets: ticketList
            case .exam:
                ExamVariantView(store: store, subjectID: subject.id, tickets: tickets.map(examTicket))
            }
            if !failure.isEmpty { Text(failure).font(.caption).foregroundColor(.secondary) }
        }
        .padding()
        #if os(macOS)
        .frame(minWidth: 670, minHeight: 525)
        #endif
        .onAppear(perform: load)
        .sheet(item: $overlay, content: presented)
    }

    private var proofList: some View {
        VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) {
            HStack {
                Button("Добавить") { overlay = .edit(ProofPlan()) }
                Menu("Из материалов") {
                    ForEach(proofSources) { source in
                        Button(source.title) {
                            overlay = .edit(ProofPlan(
                                title: source.title,
                                steps: ProofExercise.steps(from: source.block.text),
                                source: ProofSource(blockID: source.id, location: source.location)
                            ))
                        }
                    }
                }
                .disabled(proofSources.isEmpty)
            }
            if proofs.isEmpty {
                StudyEmptyState("Доказательств пока нет",
                                message: "Добавь доказательство вручную или возьми его из материалов предмета.",
                                symbol: "checkmark.seal", tint: .lime)
            } else {
                List(proofs.sorted { $0.review.due < $1.review.due }) { proof in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(proof.title).font(.headline)
                        if let source = proof.source {
                            Text(source.location).font(.caption).foregroundColor(.secondary)
                        }
                        if proof.review.due <= Date() {
                            Label("Пора повторить", systemImage: "clock").font(.caption.weight(.semibold))
                        } else {
                            HStack(spacing: 4) {
                                Text("Повторение")
                                Text(proof.review.due, style: .date)
                            }.font(.caption).foregroundColor(.secondary)
                        }
                        HStack {
                            Button("Тренировать") { overlay = .train(proof) }
                            Button("Править") { overlay = .edit(proof) }
                        }.buttonStyle(BorderlessButtonStyle())
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    private var ticketList: some View {
        Group {
            if tickets.isEmpty {
                Text("Добавь в материалах блоки типа «Билет».").foregroundColor(.secondary)
                Spacer()
            } else {
                List(tickets) { ticket in
                    Button { overlay = .ticket(ticket) } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(ticket.title).font(.headline)
                            Text(ticket.block.ticketStatus.title + " · " + ticket.location)
                                .font(.caption).foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
        }
    }

    @ViewBuilder
    private func presented(_ item: Overlay) -> some View {
        switch item {
        case let .edit(proof):
            ProofEditor(proof: proof, save: save)
        case let .train(proof):
            ProofTrainingView(proof: proof) { quality in try rate(proof, quality: quality) }
        case let .ticket(row):
            PreparationTicketView(row: row, subject: subject, references: references(to: row)) { status in
                try updateTicket(row, status: status)
            }
        }
    }

    private func load() {
        do {
            proofs = try store.feature(proofKey, default: [ProofPlan]())
            try loadMaterials()
            failure = ""
        } catch { failure = error.localizedDescription }
    }

    private func loadMaterials() throws {
        blocks = try store.materialSummaries(subjectID: subject.id).flatMap { source in
            source.blocks.map { PreparationBlock(block: $0, materialID: source.id, filename: source.filename) }
        }
    }

    private func save(_ proof: ProofPlan) throws {
        proofs = try store.updateFeature(proofKey, default: [ProofPlan]()) { records in
            if let index = records.firstIndex(where: { $0.id == proof.id }) {
                records[index].title = proof.title
                records[index].steps = proof.steps
            } else {
                records.append(proof)
            }
            return records
        }
        overlay = nil
    }

    private func rate(_ proof: ProofPlan, quality: Int) throws {
        proofs = try store.updateFeature(proofKey, default: [ProofPlan]()) { records in
            guard let index = records.firstIndex(where: { $0.id == proof.id && $0.steps == proof.steps }) else {
                throw PreparationError.proofChanged
            }
            records[index].review.record(quality: quality, at: Date())
            return records
        }
        overlay = nil
    }

    private func updateTicket(_ row: PreparationBlock, status: TicketStatus) throws {
        guard var material = try store.material(id: row.materialID),
              let index = material.blocks.firstIndex(where: {
                  $0.id == row.id && $0.subjectID == subject.id && $0.kind == .ticket
              }) else {
            throw PreparationError.ticketChanged
        }
        material.blocks[index].ticketStatus = status
        try store.saveMaterial(material)
        try loadMaterials()
    }

    private func references(to row: PreparationBlock) -> [PreparationBlock] {
        let byID = Dictionary(uniqueKeysWithValues: blocks.map { ($0.id, $0) })
        return row.block.relatedBlockIDs.compactMap { byID[$0] }
    }

    private func examTicket(_ row: PreparationBlock) -> ExamTicket {
        let notes = row.block.answer.trimmingCharacters(in: .whitespacesAndNewlines)
        let ref = references(to: row).map { "**" + $0.location + "**\n\n" + $0.block.text }
        let reference = ([notes] + ref).filter { !$0.isEmpty }.joined(separator: "\n\n")
        return ExamTicket(id: row.id, prompt: row.block.text + "\n\n_Источник: " + row.location + "_", reference: reference)
    }
}

private enum PreparationError: LocalizedError {
    case proofChanged, ticketChanged, examChanged

    var errorDescription: String? {
        switch self {
        case .proofChanged: return "Доказательство изменилось. Открой тренировку заново."
        case .ticketChanged: return "Билет изменился. Открой список заново."
        case .examChanged: return "Попытка изменилась в другом окне. Открой раздел заново."
        }
    }
}

private struct PreparationBlock: Identifiable {
    let block: MaterialBlock
    let materialID: UUID
    let filename: String

    var id: UUID { block.id }
    var title: String {
        block.text.split(whereSeparator: \.isNewline).first.map { String($0.prefix(85)) } ?? filename
    }
    var location: String {
        let pages = Set(block.anchors.map(\.page)).sorted().map(String.init).joined(separator: ", ")
        return pages.isEmpty ? filename : filename + " · стр. " + pages
    }
}

private struct PreparationTicketView: View {
    let row: PreparationBlock
    let subject: Subject
    let references: [PreparationBlock]
    let saveStatus: (TicketStatus) throws -> Void
    @State private var status: TicketStatus
    @State private var feedback = ""
    @AppStorage(MaterialPrompt.storageKey) private var promptTemplate = MaterialPrompt.defaultTemplate
    @Environment(\.presentationMode) private var presentation

    init(row: PreparationBlock, subject: Subject, references: [PreparationBlock], saveStatus: @escaping (TicketStatus) throws -> Void) {
        self.row = row
        self.subject = subject
        self.references = references
        self.saveStatus = saveStatus
        _status = State(initialValue: row.block.ticketStatus)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) {
            HStack {
                Text("Билет").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Готово") { presentation.wrappedValue.dismiss() }
            }
            Picker("Статус", selection: Binding(get: { status }, set: changeStatus)) {
                ForEach(TicketStatus.allCases) { Text($0.title).tag($0) }
            }
            if row.block.needsReview {
                Label("Нужна сверка с исходником", systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundColor(.secondary)
            }
            MaterialPreview(markdown: bodyMarkdown).frame(minHeight: 260)
            Button("Скопировать для ChatGPT") {
                feedback = MaterialPrompt.copy(block: row.block, subject: subject, template: promptTemplate)
                    ? "Запрос скопирован." : "Буфер обмена недоступен."
            }
            if !feedback.isEmpty { Text(feedback).font(.caption).foregroundColor(.secondary) }
        }
        .padding()
        #if os(macOS)
        .frame(minWidth: 570, minHeight: 450)
        #endif
    }

    private var bodyMarkdown: String {
        let notes = row.block.answer.isEmpty ? "Заметок пока нет." : row.block.answer
        let heading = "**Вопрос**\n\n" + row.block.text + "\n\n_Источник: " + row.location + "_"
        let linked = references.map { "**" + $0.location + "**\n\n" + $0.block.text }.joined(separator: "\n\n")
        return heading + "\n\n**Мои заметки**\n\n" + notes +
            (linked.isEmpty ? "" : "\n\n**Связанные материалы**\n\n" + linked)
    }

    private func changeStatus(_ value: TicketStatus) {
        do {
            try saveStatus(value)
            status = value
            feedback = ""
        } catch { feedback = error.localizedDescription }
    }
}

private struct ExamVariantView: View {
    let store: StudyStore
    let subjectID: UUID
    let tickets: [ExamTicket]
    @Environment(\.scenePhase) private var scenePhase
    @State private var session: ExamSession?
    @State private var selectedID: UUID?
    @State private var minutes = 30
    @State private var count = 2
    @State private var now = Date()
    @State private var failure = ""
    @State private var confirmsFinish = false

    private var selectedCount: Int { min(max(1, count), max(1, tickets.count)) }
    private var key: String { "exam-practice.v1." + subjectID.uuidString }
    private var selected: ExamTicket? {
        session?.tickets.first { $0.id == selectedID } ?? session?.tickets.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) {
            if let session, let selected {
                attemptView(session, ticket: selected)
            } else if tickets.isEmpty {
                Text("Для экзамена нужен хотя бы один блок типа «Билет».").foregroundColor(.secondary)
                Spacer()
            } else {
                StudyStepControl("Билетов в варианте: \(selectedCount)",
                        value: Binding(get: { selectedCount }, set: { count = $0 }), in: 1...tickets.count)
                StudyStepControl("Минут на вариант: \(minutes)", value: $minutes, in: 5...180, step: 5)
                Button("Начать случайный вариант", action: start)
                Spacer()
            }
            if !failure.isEmpty { Text(failure).font(.caption).foregroundColor(.secondary) }
        }
        .onAppear(perform: load)
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { now = $0 }
        .onChange(of: scenePhase) { phase in if phase == .active { load() } }
        .alert(isPresented: $confirmsFinish) {
            Alert(title: Text("Завершить экзамен?"),
                  message: Text("Ответы будут зафиксированы, и откроются материалы для сверки."),
                  primaryButton: .default(Text("Завершить"), action: finish),
                  secondaryButton: .cancel(Text("Продолжить")))
        }
    }

    private func attemptView(_ session: ExamSession, ticket: ExamTicket) -> some View {
        let finished = session.isFinished(at: now)
        let seconds = session.remainingSeconds(at: now)
        let emptyReference = "В билете пока нет заметок или связанных материалов."
        let reference = ticket.reference.isEmpty ? emptyReference : ticket.reference
        let answer = session.responses[ticket.id] ?? ""
        return VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) {
            HStack {
                Picker("Билет", selection: $selectedID) {
                    ForEach(Array(session.tickets.enumerated()), id: \.element.id) { index, item in
                        Text(String(index + 1)).tag(Optional(item.id))
                    }
                }
                Spacer()
                Text(finished ? "Завершён" : String(format: "%02d:%02d", seconds / 60, seconds % 60))
                    .font(.system(.body, design: .monospaced))
                    .accessibilityLabel(finished ? "Экзамен завершён" : "Осталось \(seconds) секунд")
            }

            MaterialPreview(markdown: ticket.prompt + (finished ? "\n\n**Мой ответ**\n\n" +
                (answer.isEmpty ? "Без ответа." : answer) + "\n\n**Материалы для сверки**\n\n" + reference : ""))
                .frame(minHeight: 160)
            if finished {
                Button("Новый вариант") { change(session) { _ in nil } }
            } else {
                TextEditor(text: Binding(get: {
                    self.session?.responses[ticket.id] ?? ""
                }, set: { text in
                    change(session) { current in
                        var updated = current
                        updated.record(text, for: ticket.id, at: Date())
                        return updated
                    }
                }))
                .frame(minHeight: 100).border(Color.secondary.opacity(0.3))
                .accessibilityLabel("Мой ответ на билет")
                Button("Завершить экзамен") { confirmsFinish = true }
            }
        }
    }

    private func load() {
        now = Date()
        count = selectedCount
        do {
            let restored = try store.feature(key, default: Optional<ExamSession>.none)
            session = restored
            if restored?.tickets.contains(where: { $0.id == selectedID }) != true {
                selectedID = restored?.tickets.first?.id
            }
            failure = ""
        } catch { failure = error.localizedDescription }
    }

    private func start() {
        var random = SystemRandomNumberGenerator()
        let startedAt = Date()
        guard let started = ExamSession(tickets: tickets, count: selectedCount, minutes: minutes, at: startedAt, using: &random) else { return }
        do {
            let stored: ExamSession = try store.updateFeature(key, default: Optional<ExamSession>.none) { current in
                if let current { return current }
                current = started
                return started
            }
            now = startedAt
            session = stored
            selectedID = stored.tickets.first?.id
            failure = ""
        } catch { failure = error.localizedDescription }
    }

    private func finish() {
        guard let session else { return }
        change(session) { current in
            var updated = current
            updated.finish(at: Date())
            return updated
        }
    }

    private func change(_ expected: ExamSession, update: (ExamSession) -> ExamSession?) {
        do {
            let saved = try store.updateFeature(key, default: Optional<ExamSession>.none) { current in
                guard let existing = current, existing.id == expected.id else { throw PreparationError.examChanged }
                current = update(existing)
                return current
            }
            session = saved
            now = Date()
            failure = ""
        } catch { failure = error.localizedDescription }
    }
}
