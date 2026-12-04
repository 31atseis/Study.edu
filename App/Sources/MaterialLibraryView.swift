import DesignSystem
import DevConsole
import Ingest
import ProblemEngine
import Review
import StudyCore
import SwiftUI
import UniformTypeIdentifiers

// SwiftUI also defines Material as a background style.
typealias StudyMaterial = StudyCore.Material

@MainActor
struct MaterialLibraryView: View {
    private static let didSave = Notification.Name("Study.materialDidSave")

    @ObservedObject var workspace: SubjectWorkspace
    let subjectID: UUID
    let onClose: () -> Void

    @State private var materials: [MaterialSummary] = []
    @State private var filter = LibraryFilter.blocks
    @State private var query = ""
    @State private var activeSheet: LibrarySheet?
    @State private var showsFileImporter = false
    @State private var importing = false
    @State private var alert: LibraryAlert?
    #if os(iOS)
    @State private var pendingCapture: Result<MaterialCaptureAsset, Error>?
    #endif

    init(workspace: SubjectWorkspace, subjectID: UUID, startsWithSources: Bool = false,
         onClose: @escaping () -> Void) {
        self.workspace = workspace
        self.subjectID = subjectID
        self.onClose = onClose
        _filter = State(initialValue: startsWithSources ? .sources : .blocks)
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) {
                HStack {
                    Text(filter == .sources ? "Материалы" : "База знаний")
                        .font(StudyTheme.sectionTitle)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    StudyCloseButton(action: onClose)
                }
                HStack {
                    importMenu
                    if !materials.isEmpty {
                        Spacer()
                        Button("Удалить все материалы…") { alert = .deleteAll }
                    }
                }
            }
            .studySectionHeader(tint: .sky)
            .padding()
            Divider()

            Picker("Раздел базы знаний", selection: $filter) {
                ForEach(LibraryFilter.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(SegmentedPickerStyle())
            .padding()

            if importing {
                ProgressView("Распознаём материал…")
                    .padding(.bottom)
            }

            if !materials.isEmpty {
                TextField(filter == .sources ? "Найти источник" : "Найти тему или фрагмент", text: $query)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                    .padding([.horizontal, .bottom])
            }

            if materials.isEmpty {
                emptyLibrary
            } else {
                libraryContent
            }
        }
        .onAppear(perform: refresh)
        .onReceive(NotificationCenter.default.publisher(for: Self.didSave)) { _ in refresh() }
        .fileImporter(
            isPresented: $showsFileImporter,
            allowedContentTypes: [.image, .pdf] + ["docx", "pptx"].compactMap { UTType(filenameExtension: $0) },
            allowsMultipleSelection: false,
            onCompletion: handleSelectedFile
        )
        .sheet(item: $activeSheet, onDismiss: resumeCapture, content: sheetContent)
        .alert(item: $alert) { item in
            switch item {
            case let .failure(failure):
                return Alert(title: Text(failure.title), message: Text(failure.message), dismissButton: .default(Text("Закрыть")))
            case let .deleteOne(id, name):
                return Alert(title: Text("Удалить материал?"),
                             message: Text("«\(name)» и все его блоки будут удалены из всех предметов. Исходный файл в папке останется."),
                             primaryButton: .destructive(Text("Удалить")) { delete(ids: [id]) },
                             secondaryButton: .cancel())
            case .deleteAll:
                return Alert(title: Text("Удалить все материалы?"),
                             message: Text("Материалы и их блоки будут удалены из всех предметов. Файлы в папках останутся."),
                             primaryButton: .destructive(Text("Удалить все")) { delete(ids: nil) },
                             secondaryButton: .cancel())
            }
        }
    }

    private var importMenu: some View {
        Menu {
            Button { showsFileImporter = true } label: {
                Label("Фото, PDF или DOCX из файлов", systemImage: "folder")
            }
            #if os(iOS)
            Button { activeSheet = .photos } label: {
                Label("Фото из галереи", systemImage: "photo.on.rectangle")
            }
            #if !targetEnvironment(macCatalyst)
            if MaterialCameraPicker.isAvailable {
                Button { activeSheet = .camera } label: { Label("Камера", systemImage: "camera") }
            }
            #endif
            #endif
        } label: {
            Label("Импортировать материал", systemImage: "square.and.arrow.down")
        }
        .disabled(importing)
    }

    private var emptyLibrary: some View {
        StudyEmptyState(
            filter == .sources ? "Источников пока нет" : "База знаний пока пуста",
            message: "Импортируй PDF или фото, чтобы открыть источник и разметить текст.",
            symbol: "books.vertical.fill"
        )
    }

    @ViewBuilder
    private var libraryContent: some View {
        if filter == .sources {
            let sources = materials.filter { matches($0.filename) }
            if sources.isEmpty {
                StudyEmptyState("Источники не найдены", message: "Попробуй другое название.",
                                symbol: "magnifyingglass", tint: .sky)
            } else {
                List(sources, id: \.id) { material in
                    HStack {
                        Button { open(materialID: material.id) } label: {
                            HStack(spacing: StudyTheme.rowSpacing) {
                                StudyBadge(symbol: material.kind == .image ? "photo.fill" : "doc.text.fill", tint: .violet)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(material.filename).font(.headline)
                                    Text("Страниц: \(material.pageCount) · Блоков: \(material.blocks.count)")
                                        .font(.caption).foregroundColor(.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                            .padding(.vertical, 4)
                        }.buttonStyle(StudyPressStyle())
                        Button { alert = .deleteOne(material.id, material.filename) } label: {
                            Image(systemName: "trash").accessibilityLabel("Удалить \(material.filename)")
                        }.buttonStyle(PlainButtonStyle())
                    }
                }
            }
        } else {
            let groups = Dictionary(grouping: visibleBlocks) { $0.block.topic }
            if groups.isEmpty {
                StudyEmptyState(query.isEmpty ? "Пока нет записей" : "Совпадений нет",
                                message: query.isEmpty ? "Добавь записи в редакторе материала." : "Попробуй другой запрос.",
                                symbol: "text.magnifyingglass")
            } else {
                List {
                    ForEach(groups.keys.sorted(), id: \.self) { topic in
                        Section(header: Text(topic.isEmpty ? "Без темы" : topic)) {
                            ForEach(groups[topic] ?? []) { entry in
                                blockRow(entry)
                            }
                        }
                    }
                }
            }
        }
    }

    private var visibleBlocks: [LibraryBlock] {
        materials.flatMap { material in
            material.blocks.compactMap { block in
                guard block.subjectID == subjectID, filter != .tickets || block.kind == .ticket else { return nil }
                guard matches(block.topic, block.text, material.filename) else { return nil }
                return LibraryBlock(block: block, materialID: material.id, filename: material.filename)
            }
        }
    }

    private func matches(_ values: String...) -> Bool {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return term.isEmpty || values.contains { $0.localizedCaseInsensitiveContains(term) }
    }

    private func blockRow(_ entry: LibraryBlock) -> some View {
        Button { open(materialID: entry.materialID, blockID: entry.id) } label: {
            VStack(alignment: .leading, spacing: 5) {
                Text(entry.block.displayTitle)
                    .font(.headline)
                    .lineLimit(3)
                Text(entry.block.kind == .ticket ? "Билет · \(entry.block.ticketStatus.title)" : entry.block.kind.title)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Text("\(entry.filename) · стр. \(entry.block.anchors.first?.page ?? 1)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                if entry.block.needsReview {
                    Label("Нужна проверка", systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(PlainButtonStyle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func sheetContent(_ sheet: LibrarySheet) -> some View {
        switch sheet {
        case let .review(material, blockID, isNew, warnings):
            MaterialReviewView(
                workspace: workspace, material: material,
                selectedBlockID: blockID, subjectID: subjectID, isNew: isNew, pageWarnings: warnings
            ) {
                NotificationCenter.default.post(name: Self.didSave, object: nil)
            }
        #if os(iOS)
        case .photos:
            MaterialPhotoPicker(onFinish: finishCapture)
        #if !targetEnvironment(macCatalyst)
        case .camera:
            MaterialCameraPicker(onFinish: finishCapture)
        #endif
        #endif
        }
    }

    private func refresh() {
        do {
            materials = try workspace.store.materialSummaries(subjectID: subjectID)
        } catch {
            report(error, title: "Не удалось загрузить базу знаний")
        }
    }

    private func open(materialID: UUID, blockID: UUID? = nil) {
        do {
            guard let material = try workspace.store.material(id: materialID) else {
                throw LibraryError.missingMaterial
            }
            let selectedID = blockID ?? material.blocks.first(where: { $0.subjectID == subjectID })?.id
            activeSheet = .review(material, selectedID, false, [:])
        } catch {
            report(error, title: "Не удалось открыть источник")
        }
    }

    private func handleSelectedFile(_ result: Result<[URL], Error>) {
        switch result {
        case let .success(urls):
            if let url = urls.first {
                beginImport { try MaterialImporter.read(from: url) }
            }
        case let .failure(error):
            if (error as NSError).code != NSUserCancelledError {
                report(error, title: "Не удалось выбрать файл")
            }
        }
    }

    private func beginImport(_ read: @escaping @Sendable () throws -> ImportedDocument) {
        guard !importing else { return }
        importing = true
        workspace.logger.record(category: .importing, message: "Начато распознавание материала")

        Task {
            defer { importing = false }
            do {
                let document = try await Task.detached(priority: .userInitiated, operation: read).value
                guard workspace.subject(withID: subjectID) != nil else { throw LibraryError.missingSubject }
                let blocks = document.pages.flatMap { page in
                    page.blocks.map { block in
                        let region = block.region.map {
                            MaterialRegion(x: $0.minX, y: $0.minY, width: $0.width, height: $0.height)
                        }
                        return MaterialBlock(
                            text: block.text, kind: MaterialBlockKind(rawValue: block.kind.rawValue) ?? .text,
                            confidence: block.confidence, needsReview: block.needsReview,
                            anchors: [MaterialAnchor(page: page.number, region: region)], subjectID: subjectID
                        )
                    }
                }
                var details = ["страниц": String(document.pages.count), "блоков": String(blocks.count),
                               "требуют проверки": String(blocks.filter(\.needsReview).count)]
                let counts = Dictionary(grouping: blocks, by: \.kind).mapValues(\.count)
                for (kind, count) in counts { details[kind.title] = String(count) }
                let confidences = blocks.compactMap(\.confidence)
                if let minConfidence = confidences.min() {
                    details["минимальная уверенность OCR"] = "\(Int((minConfidence * 100).rounded()))%"
                }
                var warnings: [Int: String] = [:]
                for page in document.pages {
                    if let failure = page.ocrFailure { warnings[page.number] = failure }
                }
                details["страниц с ошибкой OCR"] = String(warnings.count)
                workspace.logger.record(category: .importing, message: "Распознавание завершено", details: details)

                let material = StudyMaterial(
                    filename: document.filename, kind: MaterialFileKind(rawValue: document.kind.rawValue) ?? .image,
                    pageCount: document.pages.count, original: document.original, blocks: blocks
                )
                activeSheet = .review(material, nil, true, warnings)
            } catch {
                report(error, title: "Импорт не удался")
            }
        }
    }

    private func delete(ids: Set<UUID>?) {
        do {
            let count = try workspace.store.deleteMaterials(ids: ids) { removed, features in
                let decoder = JSONDecoder()
                let encoder = JSONEncoder()
                if let payload = features[ProblemBankView.storageKey] {
                    var bank = try decoder.decode(QuestionBank.self, from: payload)
                    bank.removeQuestions(withIDs: removed)
                    features[ProblemBankView.storageKey] = try encoder.encode(bank)
                }
                for (key, payload) in features {
                    if key.hasPrefix("proofs.v1.") {
                        var proofs = try decoder.decode([ProofPlan].self, from: payload)
                        proofs.removeAll { $0.source.map { removed.contains($0.blockID) } ?? false }
                        features[key] = try encoder.encode(proofs)
                    } else if key.hasPrefix("exam-practice.v1.") {
                        let exam = try decoder.decode(ExamSession?.self, from: payload)
                        if let exam, exam.tickets.contains(where: { removed.contains($0.id) }) {
                            features[key] = try encoder.encode(Optional<ExamSession>.none)
                        }
                    }
                }
            }
            workspace.logger.record(category: .importing, message: "Материалы удалены", details: ["количество": String(count)])
            NotificationCenter.default.post(name: Self.didSave, object: nil)
            refresh()
        } catch { report(error, title: "Не удалось удалить материалы") }
    }

    private func report(_ error: Error, title: String) {
        workspace.logger.record(
            category: .importing, level: .error, message: title,
            details: ["ошибка": error.localizedDescription]
        )
        alert = .failure(Failure(title: title, message: error.localizedDescription))
    }

    #if os(iOS)
    private func finishCapture(_ result: Result<MaterialCaptureAsset, Error>?) {
        pendingCapture = result
        activeSheet = nil
    }
    #endif

    private func resumeCapture() {
        #if os(iOS)
        guard let result = pendingCapture else { return }
        pendingCapture = nil
        switch result {
        case let .success(asset):
            beginImport { try MaterialImporter.read(data: asset.data, filename: asset.filename) }
        case let .failure(error):
            report(error, title: "Не удалось открыть фотографию")
        }
        #endif
    }

    private enum LibraryFilter: String, CaseIterable, Identifiable {
        case blocks, tickets, sources
        var id: String { rawValue }

        var title: String {
            switch self {
            case .blocks: return "Блоки"
            case .tickets: return "Билеты"
            case .sources: return "Источники"
            }
        }
    }

    private enum LibrarySheet: Identifiable {
        case review(StudyMaterial, UUID?, Bool, [Int: String])
        #if os(iOS)
        case photos
        #if !targetEnvironment(macCatalyst)
        case camera
        #endif
        #endif

        var id: String {
            switch self {
            case let .review(material, _, _, _): return material.id.uuidString
            #if os(iOS)
            case .photos: return "photos"
            #if !targetEnvironment(macCatalyst)
            case .camera: return "camera"
            #endif
            #endif
            }
        }
    }

    private enum LibraryError: LocalizedError {
        case missingMaterial, missingSubject

        var errorDescription: String? {
            switch self {
            case .missingMaterial: return "Источник больше недоступен."
            case .missingSubject: return "Выбранный предмет больше недоступен."
            }
        }
    }

    private enum LibraryAlert: Identifiable {
        case failure(Failure)
        case deleteOne(UUID, String)
        case deleteAll

        var id: String {
            switch self {
            case let .failure(failure): return failure.id.uuidString
            case let .deleteOne(id, _): return id.uuidString
            case .deleteAll: return "delete-all"
            }
        }
    }

    private struct Failure: Identifiable {
        let id = UUID()
        let title: String
        let message: String
    }

    private struct LibraryBlock: Identifiable {
        let block: MaterialBlock
        let materialID: UUID
        let filename: String
        var id: UUID { block.id }
    }
}

extension MaterialBlock {
    var displayTitle: String {
        let firstLine = text.split(whereSeparator: \.isNewline).first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty })
        return firstLine.map { String($0.prefix(160)) } ?? kind.title
    }
}

extension MaterialBlockKind {
    var title: String {
        switch self {
        case .text: return "Текст"
        case .heading: return "Заголовок"
        case .definition: return "Определение"
        case .theorem: return "Теорема"
        case .proof: return "Доказательство"
        case .problem: return "Задача"
        case .example: return "Пример"
        case .ticket: return "Билет"
        }
    }

    var isTicketReference: Bool {
        self == .definition || self == .theorem || self == .proof
    }
}

extension TicketStatus {
    var title: String {
        switch self {
        case .notReady: return "Не готов"
        case .inProgress: return "В работе"
        case .learned: return "Выучен"
        }
    }
}
