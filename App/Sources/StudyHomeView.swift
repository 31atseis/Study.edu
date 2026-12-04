import CloudKit
import DesignSystem
import DevConsole
import ProblemEngine
import StudyCore
import SwiftUI
import UniformTypeIdentifiers

@MainActor
struct StudyHomeView: View {
    private static let openConsole = Notification.Name("Study.openDeveloperConsole")

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.sizeCategory) private var sizeCategory
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #elseif os(macOS)
    @Environment(\.controlActiveState) private var controlActiveState
    #endif
    @AppStorage("Study.developerConsoleEnabled") private var consoleEnabled = false
    @StateObject private var workspace: SubjectWorkspace
    @State private var activeSheet: Sheet?
    @State private var activeAlert: WorkspaceAlert?
    @State private var showsConsole = false
    @State private var showsLab = false
    @State private var showsPromptSettings = false
    @State private var loadFailure: String?
    @State private var hasLoaded = false

    init(store: StudyStore) {
        _workspace = StateObject(wrappedValue: SubjectWorkspace(store: store))
    }

    var body: some View {
        navigation
            .accentColor(StudyTheme.accent(for: colorScheme))
            .onAppear {
                if !hasLoaded { loadSubjects() }
            }
            .onReceive(NotificationCenter.default.publisher(for: SubjectWorkspace.didChange)) { notice in
                guard let sender = notice.object as? SubjectWorkspace,
                      sender !== workspace, sender.store === workspace.store else { return }
                loadSubjects()
            }
            .onReceive(NotificationCenter.default.publisher(for: Self.openConsole)) { _ in
                #if os(macOS)
                guard controlActiveState == .key else { return }
                #endif
                if activeSheet == nil || activeSheet?.id == Sheet.settings.id {
                    openDeveloperConsole()
                }
            }
            .sheet(item: $activeSheet, onDismiss: {
                showsConsole = false
                showsPromptSettings = false
                showsLab = false
            }, content: sheetContent)
            .alert(item: $activeAlert, content: alertContent)
    }

    @ViewBuilder
    private var navigation: some View {
        #if os(iOS)
        if horizontalSizeClass == .compact {
            navigationColumns.navigationViewStyle(StackNavigationViewStyle())
        } else {
            navigationColumns.navigationViewStyle(DoubleColumnNavigationViewStyle())
        }
        #else
        navigationColumns
        #endif
    }

    private var navigationColumns: some View {
        NavigationView {
            subjectList
            workspacePlaceholder
        }
    }

    private var subjectList: some View {
        List {
            if let loadFailure {
                VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) {
                    Text("Не удалось загрузить предметы").font(.headline)
                    Text(loadFailure).font(.callout).foregroundColor(.secondary)
                    Button("Повторить", action: loadSubjects)
                }
                .padding(.vertical, StudyTheme.rowSpacing)
            } else if !hasLoaded {
                ProgressView("Загрузка предметов")
            } else if workspace.subjects.isEmpty {
                VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) {
                    Text("Предметов пока нет").font(.headline)
                    Button("Создать предмет") { activeSheet = .create }
                }
                .padding(.vertical, StudyTheme.rowSpacing)
            } else {
                ForEach(workspace.subjects) { subject in
                    NavigationLink(destination: subjectDetail(id: subject.id)) {
                        HStack(spacing: StudyTheme.rowSpacing) {
                            StudyBadge(symbol: subject.icon, tint: subject.color.tint)
                            Text(subject.name)
                                .font(.body.weight(.medium))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.vertical, 4)
                    }
                    .contextMenu { subjectMenu(subject) }
                }
            }
        }
        .listStyle(SidebarListStyle())
        .navigationTitle("Предметы")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { activeSheet = .create } label: {
                    Label("Создать предмет", systemImage: "plus")
                }
                .disabled(!hasLoaded || loadFailure != nil)
            }
            ToolbarItem(placement: .automatic) {
                Button { activeSheet = .settings } label: {
                    Label("Настройки", systemImage: "gearshape")
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 222, idealWidth: 255)
        #endif
    }

    @ViewBuilder
    private func subjectMenu(_ subject: Subject) -> some View {
        Button("Редактировать") { activeSheet = .edit(subject) }
        Button("Переместить выше") { move(subject, by: -1) }
            .disabled(!workspace.canMove(subject, by: -1))
        Button("Переместить ниже") { move(subject, by: 1) }
            .disabled(!workspace.canMove(subject, by: 1))
        Divider()
        Button("Удалить…") { activeAlert = .delete(subject) }
    }

    @ViewBuilder
    private func subjectDetail(id: UUID) -> some View {
        if let subject = workspace.subject(withID: id) {
            ScrollView {
                VStack(alignment: .leading, spacing: StudyTheme.cardPadding) {
                    Group {
                        VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) {
                            StudyBadge(symbol: subject.icon, tint: subject.color.tint, size: .large)
                            Text(subject.name)
                                .font(StudyTheme.screenTitle)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityAddTraits(.isHeader)
                        }
                    }
                    .studySectionHeader(tint: subject.color.tint)

                    subjectActivities(subject)

                    Menu {
                        subjectMenu(subject)
                    } label: {
                        Label("Управление предметом", systemImage: "ellipsis.circle")
                            .font(.subheadline.weight(.semibold))
                    }
                }
                .frame(maxWidth: 620)
                .padding(StudyTheme.cardPadding)
                .frame(maxWidth: .infinity)
            }
            .background(StudyTheme.canvas(for: colorScheme).edgesIgnoringSafeArea(.all))
        } else {
            workspacePlaceholder
        }
    }

    private func subjectActivities(_ subject: Subject) -> some View {
        let kind = ProblemSubject.allCases.first { $0.title == subject.name }
        let practice = kind.flatMap { kind in
            StudyProblemCatalog.templates.contains { $0.subject == kind } ? kind : nil
        }
        let hasFeaturedPractice = subject.name == "IELTS" || kind == .cyber || practice != nil

        return VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) {
            if subject.name == "IELTS" {
                StudyActivityTile("Тренировка IELTS", symbol: .audio, tint: .violet, featured: true) {
                    activeSheet = .ielts
                }
            } else if kind == .cyber {
                StudyActivityTile("Курс ИБ · EN/RU", symbol: .security, tint: .teal, featured: true) {
                    activeSheet = .cyberCourse
                }
            } else if let practice {
                StudyActivityTile("Практика", symbol: .practice, tint: subject.color.tint, featured: true) {
                    activeSheet = .practice(practice)
                }
            } else {
                StudyActivityTile("Материалы и база знаний", symbol: .materials, tint: .sky, featured: true) {
                    activeSheet = .materials(subject)
                }
            }

            LazyVGrid(columns: activityColumns,
                      alignment: .leading, spacing: StudyTheme.rowSpacing) {
                if hasFeaturedPractice {
                    StudyActivityTile("Материалы и база знаний", symbol: .materials, tint: .sky) {
                        activeSheet = .materials(subject)
                    }
                }
                if kind == .cyber, let practice {
                    StudyActivityTile("Практика", symbol: .practice, tint: .teal) {
                        activeSheet = .practice(practice)
                    }
                }
                StudyActivityTile("Банк задач", symbol: .bank, tint: .amber) {
                    activeSheet = .problemBank(subject)
                }
                StudyActivityTile("Доказательства", symbol: .proof, tint: .lime) {
                    activeSheet = .preparation(subject)
                }
                StudyActivityTile("Учебный ритм", symbol: .rhythm, tint: .coral) {
                    activeSheet = .rhythm
                }
            }
        }
    }

    private var activityColumns: [GridItem] {
        let size: GridItem.Size = sizeCategory.isAccessibilityCategory ? .flexible() : .adaptive(minimum: 232)
        return [GridItem(size, spacing: StudyTheme.rowSpacing)]
    }

    private var workspacePlaceholder: some View {
        StudyWelcomeView(canCreateSubject: hasLoaded && loadFailure == nil) {
            activeSheet = .create
        }
    }

    @ViewBuilder
    private func sheetContent(_ sheet: Sheet) -> some View {
        switch sheet {
        case .create:
            SubjectEditor(subject: nil) { try workspace.save($0, id: nil) }
        case let .edit(subject):
            SubjectEditor(subject: subject) { try workspace.save($0, id: subject.id) }
        case let .materials(subject):
            MaterialLibraryView(workspace: workspace, subjectID: subject.id) { activeSheet = nil }
            #if os(macOS)
                .frame(minWidth: 620, minHeight: 460)
            #endif
        case let .problemBank(subject):
            ProblemBankView(store: workspace.store, subject: subject) { activeSheet = nil }
        case let .preparation(subject):
            StudyExamCenter(store: workspace.store, subject: subject) { activeSheet = nil }
        case let .practice(kind):
            ProblemPractice(store: workspace.store, close: { activeSheet = nil }, initialSubject: kind)
        case .ielts:
            IeltsView(store: workspace.store) { activeSheet = nil }
        case .cyberCourse:
            CyberCourseView(store: workspace.store) { activeSheet = nil }
        case .rhythm:
            StudyFocusView(store: workspace.store) { activeSheet = nil }
        case .settings:
            settings
        }
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                if showsConsole || showsPromptSettings || showsLab {
                    Button {
                        showsConsole = false
                        showsPromptSettings = false
                        showsLab = false
                    } label: {
                        Label("Настройки", systemImage: "chevron.left")
                    }
                } else {
                    Text("Настройки")
                        .font(StudyTheme.sectionTitle)
                        .accessibilityAddTraits(.isHeader)
                }
                Spacer()
                Button("Готово") { activeSheet = nil }
                    .keyboardShortcut(.cancelAction)
            }
            .studySectionHeader(tint: .violet)
            .padding([.horizontal, .top])
            .padding(.bottom, 8)

            if showsConsole {
                DevConsoleView(store: workspace.store)
            } else if showsLab {
                ProblemLab(store: workspace.store) { showsLab = false }
            } else if showsPromptSettings {
                MaterialPromptSettings()
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) {
                        Button("Шаблон запроса для ChatGPT") { showsPromptSettings = true }
                        Button("Лаборатория") { showsLab = true }
                        StudyBackupControls(store: workspace.store, onRestore: loadSubjects)
                        Toggle("Показывать кнопку консоли разработчика", isOn: $consoleEnabled)
                        if consoleEnabled {
                            Button("Открыть консоль", action: openDeveloperConsole)
                        }
                    }
                    .padding(StudyTheme.cardPadding)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .background(StudyTheme.panel(for: colorScheme))
        #if os(macOS)
        .frame(minWidth: 440, idealWidth: showsConsole ? 660 : 450, minHeight: showsConsole || showsPromptSettings || showsLab ? 420 : 200)
        #endif
    }

    private func alertContent(_ alert: WorkspaceAlert) -> Alert {
        switch alert {
        case let .delete(subject):
            return Alert(
                title: Text("Удалить предмет?"),
                message: Text("«\(subject.name)» будет удалён из списка."),
                primaryButton: .destructive(Text("Удалить")) { delete(subject) },
                secondaryButton: .cancel(Text("Отмена"))
            )
        case let .error(message):
            return Alert(title: Text("Действие не выполнено"), message: Text(message), dismissButton: .default(Text("Закрыть")))
        }
    }

    private func loadSubjects() {
        do {
            try workspace.reload()
            hasLoaded = true
            loadFailure = nil
        } catch {
            loadFailure = error.localizedDescription
        }
    }

    private func move(_ subject: Subject, by offset: Int) {
        do {
            try workspace.move(subject, by: offset)
        } catch {
            activeAlert = .error(error.localizedDescription)
        }
    }

    private func delete(_ subject: Subject) {
        do {
            try workspace.delete(subject)
        } catch {
            activeAlert = .error(error.localizedDescription)
        }
    }

    private func openDeveloperConsole() {
        workspace.logger.record(category: .console, message: "Открыта консоль разработчика")
        showsPromptSettings = false
        showsConsole = true
        activeSheet = .settings
    }

    private enum Sheet: Identifiable {
        case create, settings, rhythm, cyberCourse, ielts, edit(Subject), materials(Subject), practice(ProblemSubject), problemBank(Subject), preparation(Subject)

        var id: String {
            switch self {
            case .create: return "create"
            case .settings: return "settings"
            case .rhythm: return "rhythm"
            case .cyberCourse: return "cyber-course"
            case .ielts: return "ielts"
            case let .practice(kind): return "practice-" + kind.rawValue
            case let .edit(subject): return "edit-\(subject.id)"
            case let .materials(subject): return "materials-\(subject.id)"
            case let .problemBank(subject): return "problem-bank-\(subject.id)"
            case let .preparation(subject): return "preparation-\(subject.id)"
            }
        }
    }

    private enum WorkspaceAlert: Identifiable {
        case delete(Subject), error(String)

        var id: String {
            switch self {
            case let .delete(subject): return subject.id.uuidString
            case let .error(message): return message
            }
        }
    }
}

private struct StudyArchiveDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    let data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

@MainActor
private struct StudyBackupControls: View {
    let store: StudyStore
    let onRestore: () -> Void

    @State private var document: StudyArchiveDocument?
    @State private var pendingRestore: Data?
    @State private var expectedLocal: Data?
    @State private var showsExport = false
    @State private var showsImport = false
    @State private var confirmsRestore = false
    @State private var status: String?
    @State private var cloudComparison: CloudComparison?
    @State private var cloudBusy = false
    @State private var confirmsPublish = false

    private var recoveryURL: URL {
        get throws {
            try StudyStore.defaultStoreURL().deletingLastPathComponent()
                .appendingPathComponent("BeforeRestore.json")
        }
    }

    var body: some View {
        Group {
            Text("Данные Study").font(.headline).accessibilityAddTraits(.isHeader)
            Button("Экспортировать базу…") {
                perform {
                    document = StudyArchiveDocument(data: try store.exportBackup())
                    showsExport = true
                }
            }
            Button("Восстановить из файла…") { showsImport = true }
            Button("Экспортировать предыдущую базу…") {
                perform {
                    document = StudyArchiveDocument(data: try Data(contentsOf: recoveryURL))
                    showsExport = true
                }
            }
            Divider()
            cloudControls
            if let status {
                Text(status).font(.footnote).foregroundColor(.secondary)
            }
        }
        .disabled(cloudBusy)
        .fileExporter(isPresented: $showsExport, document: document,
                      contentType: .json, defaultFilename: "Study-Backup") { result in
            perform {
                _ = try result.get()
                status = "Архив сохранён."
            }
        }
        .fileImporter(isPresented: $showsImport, allowedContentTypes: [.json]) { result in
            perform {
                let url = try result.get()
                let didAccess = url.startAccessingSecurityScopedResource()
                defer { if didAccess { url.stopAccessingSecurityScopedResource() } }
                expectedLocal = nil
                pendingRestore = try Data(contentsOf: url)
                confirmsRestore = true
            }
        }
        .alert(isPresented: $confirmsRestore) {
            Alert(
                title: Text("Заменить текущую базу?"),
                message: Text("Study сохранит текущую базу перед восстановлением."),
                primaryButton: .destructive(Text("Восстановить")) {
                    perform {
                        guard let data = pendingRestore else { return }
                        pendingRestore = nil
                        defer { expectedLocal = nil; cloudComparison = nil }
                        try store.restoreBackup(data, recoveryURL: recoveryURL, matching: expectedLocal)
                        onRestore()
                        status = "База восстановлена."
                    }
                },
                secondaryButton: .cancel { pendingRestore = nil }
            )
        }
    }

    @ViewBuilder
    private var cloudControls: some View {
        if #available(macOS 12, *),
           let identifier = Bundle.main.object(forInfoDictionaryKey: "StudyCloudContainer") as? String,
           identifier.hasPrefix("iCloud.") {
            Button("Сравнить с iCloud") {
                runCloudOperation {
                    let database = CKContainer(identifier: identifier).privateCloudDatabase
                    let remote = try await Self.fetchSnapshot(from: database)
                    let local = try store.exportBackup()
                    if let remote, remote.archive == local {
                        cloudComparison = nil
                        status = "База совпадает с версией в iCloud."
                    } else {
                        cloudComparison = CloudComparison(database: database, local: local, remote: remote)
                        status = remote == nil ? "В iCloud ещё нет базы." : "Локальная и облачная версии различаются."
                    }
                }
            }
            if let comparison = cloudComparison {
                Button("Отправить локальную базу в iCloud…") { confirmsPublish = true }
                    .alert(isPresented: $confirmsPublish) {
                        Alert(
                            title: Text("Отправить локальную базу в iCloud?"),
                            message: Text("Предыдущая облачная версия останется доступна для экспорта."),
                            primaryButton: .default(Text("Отправить")) {
                                runCloudOperation {
                                    guard try store.exportBackup() == comparison.local else {
                                        throw CloudSyncError.compareAgain
                                    }
                                    try await comparison.publish()
                                    status = "База отправлена в iCloud."
                                }
                            },
                            secondaryButton: .cancel()
                        )
                    }
                if let remote = comparison.remote {
                    Button("Восстановить базу из iCloud…") {
                        pendingRestore = remote.archive
                        expectedLocal = comparison.local
                        confirmsRestore = true
                    }
                }
            }
            Button("Экспортировать предыдущую версию из iCloud…") {
                runCloudOperation {
                    let database = CKContainer(identifier: identifier).privateCloudDatabase
                    let snapshot = try await Self.fetchSnapshot(from: database)
                    guard let archive = snapshot?.previousArchive else {
                        status = "Предыдущей облачной версии пока нет."
                        return
                    }
                    document = StudyArchiveDocument(data: archive)
                    showsExport = true
                }
            }
        } else {
            Text("Локальный режим. Данные хранятся на этом устройстве.")
                .font(.footnote).foregroundColor(.secondary)
        }
    }

    private func runCloudOperation(_ operation: @escaping @MainActor () async throws -> Void) {
        cloudBusy = true
        cloudComparison = nil
        Task {
            defer { cloudBusy = false }
            do { try await operation() }
            catch let error as CKError where error.code == .serverRecordChanged {
                status = "Версия в iCloud изменилась. Сравните версии заново."
            } catch {
                status = error.localizedDescription
            }
        }
    }

    private static let cloudRecordID = CKRecord.ID(recordName: "study-database-v1")

    @available(macOS 12, *)
    private static func fetchSnapshot(from database: CKDatabase) async throws -> CloudSnapshot? {
        do {
            let record = try await database.record(for: cloudRecordID)
            guard let archive = try readAsset(record, key: "archive") else {
                throw CloudSyncError.missingArchive
            }
            return CloudSnapshot(record: record, archive: archive,
                                 previousArchive: try readAsset(record, key: "previousArchive"))
        } catch let error as CKError where error.code == .unknownItem {
            return nil
        }
    }

    private static func readAsset(_ record: CKRecord, key: String) throws -> Data? {
        guard let asset = record[key] as? CKAsset else { return nil }
        guard let url = asset.fileURL else { throw CloudSyncError.missingArchive }
        return try Data(contentsOf: url)
    }

    private struct CloudSnapshot {
        let record: CKRecord
        let archive: Data
        let previousArchive: Data?
    }

    private struct CloudComparison {
        let database: CKDatabase
        let local: Data
        let remote: CloudSnapshot?

        @MainActor
        @available(macOS 12, *)
        func publish() async throws {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
            defer { try? FileManager.default.removeItem(at: directory) }

            let record = remote?.record ?? CKRecord(recordType: "StudyDatabase", recordID: StudyBackupControls.cloudRecordID)
            let current = directory.appendingPathComponent("current.json")
            try local.write(to: current)
            record["archive"] = CKAsset(fileURL: current)
            if let remote {
                let previous = directory.appendingPathComponent("previous.json")
                try remote.archive.write(to: previous)
                record["previousArchive"] = CKAsset(fileURL: previous)
            }

            let result = try await database.modifyRecords(saving: [record], deleting: [],
                                                          savePolicy: .ifServerRecordUnchanged)
            guard let saved = result.saveResults[record.recordID] else { throw CloudSyncError.missingArchive }
            _ = try saved.get()
        }
    }

    private enum CloudSyncError: LocalizedError {
        case missingArchive, compareAgain

        var errorDescription: String? {
            switch self {
            case .missingArchive: return "Не удалось получить архив iCloud."
            case .compareAgain: return "Локальная база изменилась. Сравните версии заново."
            }
        }
    }

    private func perform(_ action: () throws -> Void) {
        do { try action() }
        catch { status = error.localizedDescription }
    }
}
