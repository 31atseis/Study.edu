import CloudKit
import DesignSystem
import DevConsole
import ProblemEngine
import StudyCore
import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import UIKit
#endif

@MainActor
struct StudyHomeView: View {
    private static let openConsole = Notification.Name("Study.openDeveloperConsole")

    @Environment(\.colorScheme) private var colorScheme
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
    @State private var subjectQuery = ""
    @State private var measuredSubject: UUID?
    @State private var sourceCount: Int?
    @State private var blockCount: Int?
    @State private var problemCount: Int?
    @State private var attempts: [ProblemAttempt] = []
    @State private var selectedSubject: UUID?
    @State private var hoveredSubject: UUID?
    @State private var keyboardSubject: UUID?
    #if os(iOS)
    @State private var scrollSubject: UUID?
    #endif
    @Namespace private var subjectMotion
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var headlineSize: CGFloat = 56

    private struct RecordedPractice {
        let subject: ProblemSubject
        let attempt: ProblemAttempt
    }

    init(store: StudyStore) {
        _workspace = StateObject(wrappedValue: SubjectWorkspace(store: store))
    }

    var body: some View {
        navigation
            .accentColor(StudyTheme.accent(for: colorScheme))
            .onAppear {
                if !hasLoaded { loadSubjects() }
                refreshActivity()
            }
            .onReceive(NotificationCenter.default.publisher(for: SubjectWorkspace.didChange)) { notice in
                guard let sender = notice.object as? SubjectWorkspace,
                      sender !== workspace, sender.store === workspace.store else { return }
                loadSubjects()
                refreshActivity()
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
                if let measuredSubject { measureSubject(measuredSubject) }
                refreshActivity()
            }) { sheet in
                sheetContent(sheet)
                    .studyChrome()
            }
            .alert(item: $activeAlert, content: alertContent)
    }

    @ViewBuilder
    private var navigation: some View {
        #if os(iOS)
        if horizontalSizeClass == .compact {
            NavigationView { mobileDashboard }.navigationViewStyle(StackNavigationViewStyle())
        } else {
            navigationColumns.navigationViewStyle(DoubleColumnNavigationViewStyle())
        }
        #else
        GeometryReader { geometry in
            let sidebarWidth = min(268, max(152, geometry.size.width * 0.34))
            HSplitView {
                subjectList
                    .frame(minWidth: 144, idealWidth: sidebarWidth, maxWidth: sidebarWidth)
                ZStack {
                    if let selectedSubject, workspace.subject(withID: selectedSubject) != nil {
                        subjectDetail(id: selectedSubject)
                            .id(selectedSubject)
                            .transition(detailTransition)
                    } else {
                        workspacePlaceholder.transition(detailTransition)
                    }
                }
                .clipped()
            }
        }
        .frame(minWidth: 450)
        .toolbar { workspaceToolbar }
        #endif
    }

    private var navigationColumns: some View {
        NavigationView {
            subjectList
            workspacePlaceholder
        }
    }

    private var matchingSubjects: [Subject] {
        let query = subjectQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        return query.isEmpty ? workspace.subjects : workspace.subjects.filter {
            $0.name.localizedCaseInsensitiveContains(query)
        }
    }

    private var subjectList: some View {
        List {
            if !workspace.subjects.isEmpty {
                #if os(macOS)
                Button { selectSubject(nil) } label: { Label("Обзор", systemImage: "square.grid.2x2") }
                    .buttonStyle(PlainButtonStyle())
                    .accessibilityAddTraits(selectedSubject == nil ? .isSelected : [])
                #endif
                subjectSearch
                Button { activeSheet = .rhythm } label: {
                    Label("Учебный план", systemImage: "chart.bar")
                }
                .buttonStyle(PlainButtonStyle())
            }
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
                if matchingSubjects.isEmpty {
                    Text("Совпадений нет").font(.subheadline).foregroundColor(.secondary)
                }
                ForEach(matchingSubjects) { subject in
                    subjectLink(subject)
                        .contextMenu { subjectMenu(subject) }
                }
            }
        }
        .listStyle(SidebarListStyle())
        .navigationTitle("Предметы")
        #if os(iOS)
        .toolbar { workspaceToolbar }
        #endif
    }

    private var detailTransition: AnyTransition {
        reduceMotion ? .identity : .offset(x: 24).combined(with: .opacity)
    }

    private func selectSubject(_ id: UUID?) {
        guard id != selectedSubject else { return }
        withAnimation(reduceMotion ? nil : StudyMotion.navigation) { selectedSubject = id }
    }

    @ViewBuilder
    private func subjectLink(_ subject: Subject, prominent: Bool = false) -> some View {
        #if os(macOS)
        Button { selectSubject(subject.id) } label: { subjectLabel(subject, prominent: prominent) }
            .buttonStyle(StudyPressStyle())
            .accessibilityAddTraits(selectedSubject == subject.id ? .isSelected : [])
            .onHover { inside in
                if inside || hoveredSubject == subject.id {
                    withAnimation(reduceMotion ? nil : StudyMotion.interaction) {
                        hoveredSubject = inside ? subject.id : nil
                    }
                }
            }
            .focusable { focused in
                if focused || keyboardSubject == subject.id {
                    withAnimation(reduceMotion ? nil : StudyMotion.interaction) {
                        keyboardSubject = focused ? subject.id : nil
                    }
                }
            }
        #else
        NavigationLink(destination: subjectDetail(id: subject.id)) { subjectLabel(subject, prominent: prominent) }
            .buttonStyle(StudyPressStyle())
            .simultaneousGesture(TapGesture().onEnded {
                UISelectionFeedbackGenerator().selectionChanged()
            })
            .background(
                GeometryReader { proxy in
                    Color.clear.preference(key: SubjectScrollPosition.self,
                                          value: prominent ? [subject.id: proxy.frame(in: .named("study-subjects")).midY] : [:])
                }
            )
        #endif
    }

    private func subjectLabel(_ subject: Subject, prominent: Bool) -> some View {
        #if os(iOS)
        let active = prominent ? scrollSubject : selectedSubject
        #else
        let active = hoveredSubject ?? keyboardSubject ?? selectedSubject
        #endif
        let emphasized = active == subject.id
        return HStack(spacing: 12) {
            ZStack {
                Color.clear
                if prominent || selectedSubject != subject.id {
                    if prominent {
                        Image(systemName: subject.icon)
                            .font(.system(size: emphasized ? 24 : 16, weight: .medium))
                            .foregroundColor(StudyTheme.accent(for: .dark))
                            .accessibilityHidden(true)
                    } else {
                        subjectMark(subject, size: emphasized ? 20 : 15)
                    }
                }
            }
            .frame(width: emphasized ? 32 : 24, height: emphasized ? 32 : 24)
            VStack(alignment: .leading, spacing: 4) {
                Text(subject.name)
                    .font(prominent ? .system(emphasized ? .title2 : .headline).weight(.bold)
                          : .body.weight(emphasized ? .bold : .medium))
                    .fixedSize(horizontal: false, vertical: true)
                if emphasized && prominent {
                    let kind = ProblemSubject.allCases.first { $0.title == subject.name }
                    let count = StudyProblemCatalog.templates.filter { $0.subject == kind }.count
                    if count > 0 {
                        Text("Шаблонов практики: \(count)").font(.caption).foregroundColor(StudyTheme.muted)
                    }
                }
            }
            Spacer(minLength: 0)
            if emphasized {
                Image(systemName: "arrow.up.right").font(.caption).foregroundColor(StudyTheme.accent(for: .dark))
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, emphasized ? 13 : active == nil ? 8 : 5)
        .foregroundColor(StudyTheme.ink)
        .opacity(active == nil || emphasized ? 1 : 0.77)
        .contentShape(Rectangle())
    }

    #if os(iOS)
    private struct SubjectScrollPosition: PreferenceKey {
        static var defaultValue: [UUID: CGFloat] { [:] }

        static func reduce(value: inout [UUID: CGFloat], nextValue: () -> [UUID: CGFloat]) {
            value.merge(nextValue(), uniquingKeysWith: { _, latest in latest })
        }
    }
    #endif

    @ViewBuilder
    private func subjectMark(_ subject: Subject, size: CGFloat) -> some View {
        let mark = Image(systemName: subject.icon)
            .font(.system(size: size, weight: .light))
            .foregroundColor(StudyTheme.accent(for: colorScheme))
            .accessibilityHidden(true)
        #if os(macOS)
        if reduceMotion { mark } else { mark.matchedGeometryEffect(id: subject.id, in: subjectMotion) }
        #else
        mark
        #endif
    }

    @ToolbarContentBuilder
    private var workspaceToolbar: some ToolbarContent {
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

    private var subjectSearch: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundColor(.secondary).accessibilityHidden(true)
            TextField("Найти предмет", text: $subjectQuery).textFieldStyle(PlainTextFieldStyle())
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12).fill(StudyTheme.panel(for: colorScheme)))
    }

    #if os(iOS)
    private var mobileDashboard: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) {
                dashboardEditorial
                if let loadFailure {
                    StudyEmptyState("Не удалось загрузить предметы", message: loadFailure,
                                    symbol: "exclamationmark.triangle")
                    Button("Повторить", action: loadSubjects)
                } else if !hasLoaded {
                    ProgressView("Загрузка предметов").frame(maxWidth: .infinity).padding()
                } else if workspace.subjects.isEmpty {
                    StudyEmptyState("Предметов пока нет", message: "Добавь первый предмет, чтобы начать.",
                                    symbol: "books.vertical")
                    Button("Создать предмет") { activeSheet = .create }.buttonStyle(StudyPrimaryAction())
                } else {
                    subjectSearch
                    if matchingSubjects.isEmpty {
                        StudyEmptyState("Совпадений нет", message: "Попробуй другое название.",
                                        symbol: "magnifyingglass")
                    }
                    ForEach(matchingSubjects) { subject in
                        subjectLink(subject, prominent: true)
                            .padding(.vertical, 5)
                            .overlay(Divider(), alignment: .bottom)
                        .contextMenu { subjectMenu(subject) }
                    }
                }
            }
            .padding(16)
        }
        .coordinateSpace(name: "study-subjects")
        .onPreferenceChange(SubjectScrollPosition.self) { positions in
            let focus: CGFloat = 240
            let nearest = positions.filter { (80...420).contains($0.value) }
                .min { abs($0.value - focus) < abs($1.value - focus) }
            let previous = scrollSubject.flatMap { positions[$0] }
            if let nearest, let previous, abs(previous - focus) < abs(nearest.value - focus) + 22 { return }
            if scrollSubject != nearest?.key {
                withAnimation(reduceMotion ? nil : StudyMotion.interaction) { scrollSubject = nearest?.key }
            }
        }
        .background(StudyTheme.canvas(for: colorScheme).overlay(StudyAtmosphere(tint: .violet)))
        .navigationTitle("Предметы")
        .toolbar { workspaceToolbar }
    }
    #endif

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
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: StudyTheme.cardPadding) {
                    subjectHeading(subject).studyEntrance(0)

                    subjectActivities(subject)
                }
                .frame(maxWidth: 820)
                .padding(StudyTheme.cardPadding)
                .frame(maxWidth: .infinity)
            }
            .background(
                StudyTheme.canvas(for: colorScheme)
                    .overlay(StudyAtmosphere(tint: subject.color.tint))
                    .edgesIgnoringSafeArea(.all)
            )
            .onAppear { measureSubject(subject.id) }
        } else {
            StudyEmptyState("Предмет недоступен", message: "Вернись к списку и выбери другой предмет.",
                            symbol: "books.vertical")
        }
    }

    private func subjectHeading(_ subject: Subject) -> some View {
        let kind = ProblemSubject.allCases.first { $0.title == subject.name }
        let history = recorded.filter { $0.subject == kind }

        return VStack(alignment: .leading, spacing: 19) {
            HStack {
                Spacer(minLength: 0)
                subjectMark(subject, size: 50)
                subjectOptions(subject)
            }
            Text(subject.name)
                .font(.system(size: headlineSize, weight: .black, design: .default))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if kind != nil {
                StudyProgressOrbit(completed: history.count, correct: history.filter { $0.attempt.correct == true }.count,
                                   tint: subject.color.tint)
            }
        }
        .padding(.top, 8)
    }

    private func subjectOptions(_ subject: Subject) -> some View {
        Menu {
            subjectMenu(subject)
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(StudyTheme.accent(for: colorScheme))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        #if os(macOS)
        .menuStyle(BorderlessButtonMenuStyle(showsMenuIndicator: false))
        .fixedSize()
        #else
        .buttonStyle(PlainButtonStyle())
        #endif
        .accessibilityLabel("Управление предметом")
    }

    private func subjectActivities(_ subject: Subject) -> some View {
        let kind = ProblemSubject.allCases.first { $0.title == subject.name }
        let templates = StudyProblemCatalog.templates.filter { $0.subject == kind }
        let sources = measuredSubject == subject.id ? sourceCount.map { "Источников: \($0)" } : nil
        let blocks = measuredSubject == subject.id ? blockCount.map { "Блоков: \($0)" } : nil
        let problems = measuredSubject == subject.id ? problemCount.map { "Задач: \($0)" } : nil
        let hasFeaturedPractice = subject.name == "IELTS" || kind == .cyber || !templates.isEmpty

        return VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) {
            if subject.name == "IELTS" {
                StudyActivityTile("Тренировка IELTS", description: "Четыре части экзамена и таймер",
                                  symbol: .audio, tint: .violet, featured: true) { activeSheet = .ielts }
            } else if kind == .cyber {
                StudyActivityTile("Курс ИБ", description: "Уроки и словарь на русском и английском",
                                  symbol: .security, tint: .teal, featured: true) { activeSheet = .cyberCourse }
            } else if let kind, !templates.isEmpty {
                StudyActivityTile("Практика", description: "Решай самостоятельно или с подсказками",
                                  detail: "Шаблонов: \(templates.count)", symbol: .practice,
                                  tint: subject.color.tint, featured: true) { activeSheet = .practice(kind) }
            } else {
                StudyActivityTile("Материалы", description: "Читай источники и добавляй PDF или фото",
                                  detail: sources, symbol: .materials, tint: .sky, featured: true) {
                    activeSheet = .materials(subject, sources: true)
                }
            }

            VStack(alignment: .leading, spacing: 0) {
                if hasFeaturedPractice {
                    StudyActivityTile("Материалы", description: "PDF, фотографии и исходники",
                                      detail: sources, symbol: .materials, tint: .sky) {
                        activeSheet = .materials(subject, sources: true)
                    }
                }
                StudyActivityTile("База знаний", description: "Конспекты и определения по темам",
                                  detail: blocks, symbol: .materials, tint: .teal) {
                    activeSheet = .materials(subject, sources: false)
                }
                if kind == .cyber, !templates.isEmpty {
                    StudyActivityTile("Практика", description: "Учебные задачи по информационной безопасности",
                                      symbol: .practice, tint: .teal) { activeSheet = .practice(.cyber) }
                }
                StudyActivityTile("Банк задач", description: "Задачи из материалов и история решений",
                                  detail: problems, symbol: .bank, tint: .amber) {
                    activeSheet = .problemBank(subject)
                }
                StudyActivityTile("Доказательства", description: "Теоремы, билеты и тренировка по шагам",
                                  symbol: .proof, tint: .lime) { activeSheet = .preparation(subject) }
            }
            .studyEntrance(2)
            StudyActivityTile("Учебный план", description: "Дневная цель, прогресс по темам и таймер",
                              symbol: .rhythm, tint: .coral) { activeSheet = .rhythm }
        }
        .studyEntrance(1)
    }

    private func measureSubject(_ id: UUID) {
        let materials = try? workspace.store.materialSummaries(subjectID: id)
        sourceCount = materials?.count
        blockCount = materials?.reduce(0) { $0 + $1.blocks.count }
        problemCount = materials?.reduce(0) { $0 + $1.blocks.filter { $0.kind == .problem }.count }
        measuredSubject = id
    }

    private var recorded: [RecordedPractice] {
        let subjects = Dictionary(uniqueKeysWithValues: StudyProblemCatalog.templates.map { ($0.id, $0.subject) })
        return attempts.compactMap { attempt in
            guard attempt.correct != nil, let subject = subjects[attempt.templateID] else { return nil }
            return RecordedPractice(subject: subject, attempt: attempt)
        }
    }

    private func refreshActivity() {
        do {
            let legacy = try workspace.store.feature(PracticeProgress.legacyHistoryKey, default: [ProblemAttempt]())
            let progress = try workspace.store.feature(PracticeProgress.key, default: PracticeProgress(history: legacy))
            attempts = progress.history.sorted { $0.issuedAt > $1.issuedAt }
        } catch { attempts = [] }
    }

    private var dashboardEditorial: some View {
        let history = recorded
        return VStack(alignment: .leading, spacing: 24) {
            Text("Время учиться.")
                .font(.system(size: headlineSize, weight: .black, design: .default))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .studyEntrance(0)

            StudyProgressOrbit(completed: history.count,
                               correct: history.filter { $0.attempt.correct == true }.count, tint: .violet)
                .studyEntrance(1)

            if let recent = history.first {
                StudyActivityTile("Продолжить практику", description: recent.subject.title,
                                  symbol: .practice, tint: .violet, featured: true) {
                    activeSheet = .practice(recent.subject)
                }
                .studyEntrance(2)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Последняя активность").font(.headline).accessibilityAddTraits(.isHeader)
                        .padding(.bottom, 8)
                    ForEach(Array(history.prefix(3)), id: \.attempt.id) { item in
                        HStack(alignment: .top, spacing: 12) {
                            Circle().fill(StudyTheme.accent(for: colorScheme))
                                .frame(width: 6, height: 6).padding(.top, 5).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.attempt.topic).font(.subheadline.weight(.semibold))
                                Text(item.subject.title).font(.caption).foregroundColor(.secondary)
                            }
                            Spacer(minLength: 6)
                            Text(item.attempt.issuedAt, style: .date).font(.caption).foregroundColor(.secondary)
                        }
                        .padding(.vertical, 8)
                        Divider()
                    }
                }
                .studyEntrance(3)
            }
            StudyActivityTile("Учебный план", description: "Дневная цель и движение по темам",
                              symbol: .rhythm, tint: .coral) { activeSheet = .rhythm }
                .studyEntrance(4)
        }
    }

    private var workspacePlaceholder: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
                dashboardEditorial
                if !workspace.subjects.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Предметы").font(StudyTheme.sectionTitle).accessibilityAddTraits(.isHeader)
                            .padding(.bottom, 8)
                        ForEach(workspace.subjects) { subject in
                            subjectLink(subject, prominent: true)
                                .padding(.vertical, 5)
                                .overlay(Divider(), alignment: .bottom)
                                .contextMenu { subjectMenu(subject) }
                        }
                    }
                    .studyEntrance(5)
                }
                if hasLoaded && loadFailure == nil && workspace.subjects.isEmpty {
                    Button("Создать предмет") { activeSheet = .create }.buttonStyle(StudyPrimaryAction())
                }
            }
            .frame(maxWidth: 760)
            .padding(StudyTheme.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(StudyTheme.canvas(for: colorScheme).overlay(StudyAtmosphere(tint: .violet)))
    }

    @ViewBuilder
    private func sheetContent(_ sheet: Sheet) -> some View {
        switch sheet {
        case .create:
            SubjectEditor(subject: nil) { try workspace.save($0, id: nil) }
        case let .edit(subject):
            SubjectEditor(subject: subject) { try workspace.save($0, id: subject.id) }
        case let .materials(subject, sources):
            MaterialLibraryView(workspace: workspace, subjectID: subject.id, startsWithSources: sources) { activeSheet = nil }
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
                ScrollView(showsIndicators: false) {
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
            if selectedSubject == subject.id { selectSubject(nil) }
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
        case create, settings, rhythm, cyberCourse, ielts, edit(Subject), materials(Subject, sources: Bool), practice(ProblemSubject), problemBank(Subject), preparation(Subject)

        var id: String {
            switch self {
            case .create: return "create"
            case .settings: return "settings"
            case .rhythm: return "rhythm"
            case .cyberCourse: return "cyber-course"
            case .ielts: return "ielts"
            case let .practice(kind): return "practice-" + kind.rawValue
            case let .edit(subject): return "edit-\(subject.id)"
            case let .materials(subject, sources): return "materials-\(subject.id)-\(sources)"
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
