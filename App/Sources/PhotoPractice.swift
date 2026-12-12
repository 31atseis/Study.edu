import DesignSystem
import Ingest
import StudyCore
import SwiftUI
import UniformTypeIdentifiers

private typealias Purpose = PhotoSection.Purpose

private struct PhotoRequest: Identifiable {
    let id = UUID()
    let purpose: Purpose
    var target: PhotoSection? = nil
    var page: PhotoPage? = nil
}

private extension Purpose {
    var addLabel: String {
        switch self {
        case .practice: return "Добавить параграф"
        case .theory: return "Добавить тему или лекцию"
        case .training: return "Добавить упражнения"
        case .proof: return "Добавить доказательство"
        case .exam: return "Добавить к экзамену"
        case .ticket: return "Добавить фото в билет"
        }
    }

    var destination: String {
        switch self {
        case .practice: return "В задачи"
        case .theory: return "В теорию"
        case .training: return "В тренажёр"
        case .proof: return "В доказательства"
        case .exam: return "К экзамену"
        case .ticket: return "В билет"
        }
    }

    var showsBooks: Bool { self == .practice || self == .theory || self == .training }

    var related: Purpose? {
        switch self {
        case .training: return .practice
        case .theory: return .proof
        case .exam: return .ticket
        default: return nil
        }
    }
}

// Originals are immutable per material ID. Keep destinations only, never the PDF bytes.
private actor BookIndex {
    static let shared = BookIndex()
    private var cache = [UUID: [BookParagraph]]()

    func chapters(for id: UUID, store: StudyStore) -> [BookParagraph] {
        if let result = cache[id] { return result }
        guard !Task.isCancelled, let file = try? store.material(id: id),
              let result = try? MaterialImporter.paragraphs(data: file.original) else { return [] }
        if cache.count >= 128 { cache.removeAll(keepingCapacity: true) }
        cache[id] = result
        return result
    }
}

private struct BookGroup {
    let sourceID: UUID
    let filename: String
    let items: [PhotoSection]
    let paragraphs: [UUID: BookParagraph]

    init(source: MaterialSummary, chapters: [BookParagraph], purpose: Purpose) {
        sourceID = source.id
        filename = source.filename
        items = chapters.map { chapter in
            let range = chapter.openingRange(for: purpose)
            return PhotoSection(title: chapter.title, purpose: purpose,
                                pages: range.map { PhotoPage(materialID: source.id, page: $0) })
        }
        paragraphs = Dictionary(uniqueKeysWithValues: zip(items.map(\.id), chapters))
    }
}

private enum BookPart: String, CaseIterable {
    case tasks = "Задачи", examples = "Примеры", reference = "Справка", answers = "Ответы"
    func range(in chapter: BookParagraph) -> ClosedRange<Int>? {
        switch self {
        case .tasks: return chapter.tasks
        case .reference: return chapter.reference
        case .examples: return chapter.examples
        case .answers: return chapter.answers
        }
    }
}

private extension ClosedRange where Bound == Int {
    var pageLabel: String {
        lowerBound == upperBound ? String(lowerBound) : "\(lowerBound)–\(upperBound)"
    }
}

private extension BookParagraph {
    func openingPart(for purpose: Purpose) -> BookPart {
        if purpose == .theory, reference != nil { return .reference }
        if purpose == .training, examples != nil { return .examples }
        return .tasks
    }

    func openingRange(for purpose: Purpose) -> ClosedRange<Int> {
        openingPart(for: purpose).range(in: self) ?? tasks
    }

    func caption(for purpose: Purpose) -> String {
        let range = openingRange(for: purpose)
        return "\(openingPart(for: purpose).rawValue) · стр. \(range.pageLabel)"
    }
}

struct TopicModePicker: View {
    @Binding var byTopic: Bool
    let alternative: String

    var body: some View {
        Picker("Режим", selection: $byTopic) {
            Text("По темам").tag(true)
            Text(alternative).tag(false)
        }.labelsHidden().pickerStyle(SegmentedPickerStyle())
    }
}

/// Topic list and a continuous original-page reader. Manual sections and derived topics stay separate.
struct PhotoShelf: View {
    let store: StudyStore
    let subjectID: UUID
    let purpose: PhotoSection.Purpose
    @State private var saved = [PhotoSection]()
    @State private var topics = [PhotoSection]()
    @State private var related = [PhotoSection]()
    @State private var books = [BookGroup]()
    @State private var indexing: Task<Void, Never>?
    @State private var part = BookPart.tasks
    @State private var selected: UUID?
    private var automatic: [PhotoSection] { books.flatMap(\.items) + topics + related }
    private func chapter(_ id: UUID) -> BookParagraph? {
        for book in books {
            if let chapter = book.paragraphs[id] { return chapter }
        }
        return nil
    }

    private func pages(_ section: PhotoSection) -> [PhotoPage] {
        guard let item = chapter(section.id), let first = section.pages.first,
              let range = part.range(in: item) else { return section.pages }
        return range.map { PhotoPage(materialID: first.materialID, page: $0) }
    }

    @State private var request: PhotoRequest?
    @State private var removal: PhotoPage?
    @State private var notice = ""
    @State private var error = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let section = (saved + automatic).first(where: { $0.id == selected }) {
                HStack {
                    Button { selected = nil } label: { Label("Назад", systemImage: "chevron.left") }
                    Text(section.title).font(.headline).lineLimit(2)
                    Spacer()
                    if saved.contains(where: { $0.id == section.id }) {
                        Button { request = PhotoRequest(purpose: purpose, target: section) } label: {
                            Image(systemName: "plus").frame(width: 36, height: 36)
                        }.accessibilityLabel("Добавить страницы")
                    }
                }.buttonStyle(StudyPressStyle())
                if let item = chapter(section.id) {
                    Picker("Часть параграфа", selection: $part) {
                        ForEach(BookPart.allCases.filter { $0.range(in: item) != nil }, id: \.self) {
                            Text($0.rawValue).tag($0)
                        }
                    }.labelsHidden().pickerStyle(SegmentedPickerStyle())
                }
                ScrollView(.vertical) {
                    PhotoStrip(store: store, pages: pages(section)) { page in
                        Menu {
                            ForEach(Purpose.allCases, id: \.self) { destination in
                                Button(destination.destination) {
                                    request = PhotoRequest(purpose: destination, page: page)
                                }
                            }
                            if saved.contains(where: { $0.id == section.id }) {
                                Button("Убрать из подборки…") { removal = page }
                            }
                        } label: { Label("Выбрать фрагмент", systemImage: "crop") }
                    }
                }.id(section.id.uuidString + part.rawValue)
            } else {
                Button { request = PhotoRequest(purpose: purpose) } label: {
                    Label(purpose.addLabel, systemImage: "plus.circle")
                        .frame(minHeight: 40)
                }.buttonStyle(StudyPressStyle())
                ScrollView(.vertical) {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if saved.isEmpty && automatic.isEmpty && indexing == nil {
                            Text("Выберите PDF или фото. Можно добавить несколько страниц или выделить один пример. Текст останется как в оригинале.")
                                .foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                        rows(saved)
                        if !related.isEmpty {
                            Text(purpose == .exam ? "Из билетов" : purpose == .training ? "Из задач" : "Доказательства")
                                .font(.caption).foregroundColor(.secondary).padding(.top, 12)
                            rows(related)
                        }
                        if indexing != nil { ProgressView("Открываем оглавление…") }
                        ForEach(books, id: \.sourceID) { book in
                            Text(book.filename).lineLimit(1).truncationMode(.middle)
                                .font(.subheadline.weight(.semibold)).foregroundColor(.secondary).padding(.top, 12)
                            rows(book.items)
                        }
                        if !topics.isEmpty {
                            Text("Из материалов").font(.caption).foregroundColor(.secondary).padding(.top, 16)
                            rows(topics)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if !notice.isEmpty {
                Button { notice = "" } label: {
                    Label(notice, systemImage: "checkmark.circle").lineLimit(2)
                }.buttonStyle(StudyPressStyle())
            }
            if !error.isEmpty { Text(error).font(.caption).foregroundColor(.secondary) }
        }
        .onAppear(perform: load)
        .onDisappear { indexing?.cancel() }
        .sheet(item: $request, onDismiss: load) { item in
            PhotoEditor(store: store, subjectID: subjectID, purpose: item.purpose,
                        target: item.target, page: item.page) { added in
                if added.purpose == purpose {
                    selected = added.id
                    notice = ""
                } else {
                    notice = "Добавлено · \(added.purpose.rawValue) · \(added.title)"
                }
            }
        }
        .alert(item: $removal) { page in
            Alert(title: Text("Убрать страницу из подборки?"), message: Text("Исходный файл останется в материалах."),
                  primaryButton: .destructive(Text("Убрать")) {
                      guard let id = selected else { return }
                      do {
                          try store.removePhoto(page, from: id, subjectID: subjectID)
                          load()
                      } catch { self.error = error.localizedDescription }
                  }, secondaryButton: .cancel())
        }
    }

    private func rows(_ sections: [PhotoSection]) -> some View {
        ForEach(sections) { section in
            Button {
                part = chapter(section.id)?.openingPart(for: purpose) ?? .tasks
                selected = section.id
                notice = ""
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(section.title).font(.headline).lineLimit(3)
                        if let chapter = chapter(section.id) {
                            Text(chapter.caption(for: purpose)).font(.caption).foregroundColor(.secondary)
                        } else {
                            Text("Страниц и фрагментов · \(section.pages.count)").font(.caption).foregroundColor(.secondary)
                        }
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundColor(.secondary)
                }.padding(.vertical, 12).contentShape(Rectangle())
            }.buttonStyle(StudyPressStyle())
            Divider()
        }
    }

    private func updateTopics(_ sources: [MaterialSummary]) {
        let previous = topics.first { $0.id == selected }
        topics = PhotoSection.topics(in: sources, purpose: purpose)
        if let previous {
            selected = topics.first { $0.title == previous.title && $0.pages.first == previous.pages.first }?.id
        }
    }

    private func load() {
        do {
            error = ""
            let sections = try store.photoSections(subjectID)
            saved = sections.filter { $0.purpose == purpose }
            related = sections.filter { $0.purpose == purpose.related }
            indexing?.cancel()
            guard purpose != .exam else { return }
            let sources = try store.materialSummaries(subjectID: subjectID)
            if purpose.showsBooks {
                books.removeAll { book in !sources.contains { $0.id == book.sourceID } }
                indexing = Task { @MainActor in
                    for source in sources where source.kind == .pdf && !books.contains(where: { $0.sourceID == source.id }) {
                        guard !Task.isCancelled else { return }
                        let chapters = await BookIndex.shared.chapters(for: source.id, store: store)
                        guard !Task.isCancelled else { return }
                        if !chapters.isEmpty {
                            books.append(BookGroup(source: source, chapters: chapters, purpose: purpose))
                        }
                    }
                    guard !Task.isCancelled else { return }
                    let indexed = Set(books.map(\.sourceID))
                    updateTopics(sources.filter { !indexed.contains($0.id) })
                    indexing = nil
                }
            } else {
                updateTopics(sources)
            }
        } catch { self.error = error.localizedDescription }
    }
}

// One renderer per reader. Keep only the current original and render visible pages serially.
private actor OriginalRenderer {
    private var current: StudyMaterial?

    func render(_ page: PhotoPage, store: StudyStore) throws -> (CGImage, String) {
        try Task.checkCancellation()
        if current?.id != page.materialID { current = try store.material(id: page.materialID) }
        guard let source = current, let kind = ImportKind(rawValue: source.kind.rawValue) else {
            throw StudyStoreError.invalidMaterial
        }
        let image = try MaterialImporter.preview(data: source.original, kind: kind, page: page.page)
        guard let r = page.region else { return (image, source.filename) }
        let w = CGFloat(image.width), h = CGFloat(image.height)
        let rect = CGRect(x: r.x*w, y: r.y*h, width: r.width*w, height: r.height*h)
        guard let crop = image.cropping(to: rect.integral) else { throw StudyStoreError.invalidMaterial }
        return (crop, source.filename)
    }
}

struct PhotoStrip<Actions: View>: View {
    let store: StudyStore
    let pages: [PhotoPage]
    @ViewBuilder let actions: (PhotoPage) -> Actions
    @State private var renderer = OriginalRenderer()

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 20) {
            ForEach(pages) { page in
                OriginalPage(store: store, page: page, renderer: renderer, actions: actions(page))
            }
        }
    }
}

private struct OriginalPage<Actions: View>: View {
    let store: StudyStore
    let page: PhotoPage
    let renderer: OriginalRenderer
    let actions: Actions
    @State private var image: CGImage?
    @State private var filename = ""
    @State private var error = ""
    @State private var work: Task<Void, Never>?
    @State private var ratio = CGFloat(1)
    private struct ZoomPage: Identifiable {
        let id = UUID()
        let image: CGImage
    }
    @State private var zoom: ZoomPage?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(filename).lineLimit(1).truncationMode(.middle)
                Text("стр. \(page.page)").fixedSize()
                Spacer()
                actions
            }.font(.caption)
            if let image {
                Button { zoom = ZoomPage(image: image) } label: {
                    Image(decorative: image, scale: 1).resizable().scaledToFit().background(Color.white)
                }.buttonStyle(PlainButtonStyle()).accessibilityLabel("Увеличить страницу \(page.page)")
            } else if error.isEmpty {
                Rectangle().fill(Color.clear).aspectRatio(ratio, contentMode: .fit).overlay(ProgressView())
            } else { Text(error).foregroundColor(.secondary) }
        }
        .onAppear {
            work?.cancel()
            work = Task { @MainActor in
                do {
                    let (result, name) = try await renderer.render(page, store: store)
                    guard !Task.isCancelled else { return }
                    filename = name
                    ratio = CGFloat(result.width) / CGFloat(result.height)
                    image = result
                    error = ""
                } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
            }
        }
        .onDisappear { work?.cancel(); image = nil }
        .sheet(item: $zoom) { snapshot in
            PhotoZoom(image: snapshot.image)
        }
    }
}

private struct PhotoZoom: View {
    let image: CGImage
    @State private var factor = CGFloat(1.5)
    @Environment(\.presentationMode) private var presentation
    var body: some View {
        VStack {
            HStack {
                Button("−") { factor = max(1, factor - 0.5) }
                Text("\(Int(factor * 100)) %")
                Button("+") { factor = min(5, factor + 0.5) }
                Spacer()
                StudyCloseButton { presentation.wrappedValue.dismiss() }
            }
            GeometryReader { bounds in
                ScrollView([.vertical, .horizontal]) {
                    Image(decorative: image, scale: 1).resizable().scaledToFit()
                        .frame(width: bounds.size.width * factor).background(Color.white)
                }
            }
        }.padding()
        #if os(macOS)
        .frame(minWidth: 420, idealWidth: 830, minHeight: 380, idealHeight: 740)
        #endif
    }
}

struct PhotoEditor: View {
    let store: StudyStore
    let subjectID: UUID
    let initialPage: PhotoPage?
    let initialURL: URL?
    let onSave: (PhotoSection) -> Void
    @Environment(\.presentationMode) private var presentation
    @Environment(\.colorScheme) private var scheme
    @State private var purpose: PhotoSection.Purpose
    @State private var targetID: UUID?
    @State private var options = [PhotoSection]()
    @State private var sources = [MaterialSummary]()
    @State private var title = ""
    @State private var source: StudyMaterial?
    @State private var fresh = false
    @State private var chapters = [BookParagraph]()
    @State private var wholeBook = false
    private var importingBook: Bool {
        fresh && purpose.showsBooks && target == nil && wholeBook && !chapters.isEmpty
    }
    @State private var numbers = "1"
    @State private var previewNumber = 1
    @State private var image: CGImage?
    @State private var crop: CGRect?
    @State private var showingCrop = false
    @State private var files = false
    @State private var showsDrive = false
    @State private var openedInitialFile = false
    @State private var busy = false
    @State private var previewTask: Task<Void, Never>?
    @State private var failure = ""
    #if os(iOS)
    @State private var photos = false
    #endif

    init(store: StudyStore, subjectID: UUID, purpose: PhotoSection.Purpose = .practice,
         target: PhotoSection? = nil, page: PhotoPage? = nil, initialURL: URL? = nil,
         onSave: @escaping (PhotoSection) -> Void = { _ in }) {
        self.store = store
        self.subjectID = subjectID
        self.initialPage = page
        self.initialURL = initialURL
        self.onSave = onSave
        _purpose = State(initialValue: purpose)
        _targetID = State(initialValue: target?.id)
    }

    private var target: PhotoSection? { options.first { $0.id == targetID && $0.purpose == purpose } }
    private var selected: [Int] {
        guard let source else { return [] }
        return (try? PhotoSection.numbers(numbers, count: source.pageCount)) ?? []
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Страницы и фото").font(StudyTheme.sectionTitle).lineLimit(1).minimumScaleFactor(0.65)
                Spacer()
                StudyCloseButton { presentation.wrappedValue.dismiss() }
            }
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 12) {
                    Picker("Куда добавить", selection: $purpose) {
                        ForEach(PhotoSection.Purpose.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(MenuPickerStyle())
                    .onChange(of: purpose) { _ in targetID = nil }
                    if options.contains(where: { $0.purpose == purpose }) {
                        Picker("Добавить в", selection: $targetID) {
                            Text(purpose == .ticket ? "Новый билет" : "Новая подборка").tag(UUID?.none)
                            ForEach(options.filter { $0.purpose == purpose }) { item in
                                Text(String(item.title.prefix(72))).tag(Optional(item.id))
                            }
                        }.pickerStyle(MenuPickerStyle()).lineLimit(1)
                    }
                    if fresh && purpose.showsBooks && target == nil && !chapters.isEmpty {
                        Toggle("Все параграфы из оглавления · \(chapters.count)", isOn: $wholeBook)
                    }
                    if target == nil && !importingBook {
                        TextField(purpose == .ticket ? "Название билета" : "Тема или название",
                                  text: $title).textFieldStyle(RoundedBorderTextFieldStyle())
                    }
                    Divider()
                    Menu {
                        Button("Из Google Диска") { showsDrive = true }
                        Button("PDF или фото из файлов") { files = true }
                        #if os(iOS)
                        Button("Фото из галереи") { photos = true }
                        #endif
                        ForEach(sources) { item in
                            Button(item.filename) { open(item.id) }
                        }
                    } label: {
                        Label(source == nil ? "Выбрать PDF или фото" : "Другой источник", systemImage: "photo.on.rectangle")
                    }
                    #if os(macOS)
                    .menuStyle(BorderlessButtonMenuStyle(showsMenuIndicator: false))
                    #endif
                    .disabled(busy)
                    if showsDrive {
                        DriveFileActions(multiple: false) { result in
                            switch result {
                            case let .success(urls):
                                if let url = urls.first { selectFile(url) }
                            case let .failure(error): failure = error.localizedDescription
                            }
                        }
                        Button("Скрыть Google Диск") { showsDrive = false }
                    }
                    if let source {
                        Text(source.filename).font(.subheadline).lineLimit(2).truncationMode(.middle)
                        if importingBook {
                            ForEach(chapters.indices, id: \.self) { i in
                                let chapter = chapters[i]
                                Text(chapter.title).font(.headline)
                                Text(chapter.caption(for: purpose))
                                    .font(.caption).foregroundColor(.secondary)
                            }
                        } else if source.pageCount > 1 {
                            if !chapters.isEmpty {
                                Menu("Выбрать параграф из оглавления") {
                                    ForEach(chapters.indices, id: \.self) { i in
                                        let chapter = chapters[i]
                                        Menu(chapter.title) {
                                            ForEach(BookPart.allCases, id: \.self) { part in
                                                if let range = part.range(in: chapter) {
                                                    Button("\(part.rawValue) · \(range.pageLabel)") {
                                                        numbers = range.pageLabel
                                                        if title.isEmpty || chapters.contains(where: { $0.title == title }) {
                                                            title = chapter.title
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                                #if os(macOS)
                                .menuStyle(BorderlessButtonMenuStyle(showsMenuIndicator: true))
                                #endif
                            }
                            Text("Страницы PDF · всего \(source.pageCount)").font(.caption).foregroundColor(.secondary)
                            TextField("Например, 104–108, 112", text: $numbers)
                                .textFieldStyle(RoundedBorderTextFieldStyle())
                                .onChange(of: numbers) { _ in
                                    crop = nil
                                    if let first = selected.first { preview(first) }
                                }
                            if selected.isEmpty {
                                Text("Проверьте номера и диапазон страниц.").foregroundColor(.secondary)
                            } else if selected.count > 1 {
                                HStack {
                                    Button("Назад") { move(-1) }.disabled(previewNumber == selected.first)
                                    Text("Страница \(previewNumber)")
                                    Button("Далее") { move(1) }.disabled(previewNumber == selected.last)
                                }
                            }
                        }
                        if !importingBook && !selected.isEmpty {
                            if let image {
                                if selected.count == 1 {
                                    HStack {
                                        Button { showingCrop = true } label: {
                                            Label(crop == nil ? "Выделить фрагмент" : "Изменить рамку", systemImage: "crop")
                                        }
                                        Spacer()
                                        if crop != nil { Button("Вся страница") { crop = nil } }
                                    }.buttonStyle(StudyPressStyle())
                                }
                                Image(decorative: previewImage(image), scale: 1)
                                    .resizable().scaledToFit().background(Color.white)
                            } else if failure.isEmpty { ProgressView() }
                        }
                    } else if busy { ProgressView() }
                    else { Text("Можно выбрать уже загруженный материал. Сохраняются исходные страницы и формулы.").foregroundColor(.secondary) }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            if !failure.isEmpty { Text(failure).font(.caption).foregroundColor(.secondary) }
            Button(importingBook ? "Добавить сборник" : crop != nil ? "Добавить фрагмент" : "Добавить страницы · \(selected.count)", action: save)
                .buttonStyle(StudyPrimaryAction())
                .disabled(busy || (!importingBook && (image == nil || selected.isEmpty
                          || (target == nil && title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))))
        }
        .padding()
        .background(StudyTheme.canvas(for: scheme))
        #if os(macOS)
        .frame(minWidth: 420, idealWidth: 720, minHeight: 420, idealHeight: 720)
        #endif
        .onAppear(perform: load)
        .sheet(isPresented: $showingCrop) {
            if let image {
                PhotoCropEditor(image: image, selection: crop) { crop = $0 }
            }
        }
        .fileImporter(isPresented: $files, allowedContentTypes: [.image, .pdf]) { result in
            do { selectFile(try result.get()) }
            catch { failure = error.localizedDescription }
        }
        #if os(iOS)
        .sheet(isPresented: $photos) {
            MaterialPhotoPicker { result in
                photos = false
                guard let result else { return }
                importOriginal {
                    let asset = try result.get()
                    return try MaterialImporter.original(data: asset.data, filename: asset.filename)
                }
            }
        }
        #endif
    }

    private func previewImage(_ image: CGImage) -> CGImage {
        guard let crop else { return image }
        let scaled = crop.applying(CGAffineTransform(scaleX: CGFloat(image.width), y: CGFloat(image.height)))
        return image.cropping(to: scaled.integral) ?? image
    }

    private func load() {
        do {
            sources = try store.materialSummaries(subjectID: subjectID)
            options = try store.photoSections(subjectID)
            for file in sources {
                for block in file.blocks where studyBlockKind(block.kind, text: block.text, filename: file.filename) == .ticket
                    && !options.contains(where: { $0.id == block.id }) {
                    options.append(PhotoSection(id: block.id, title: block.text, purpose: .ticket, pages: []))
                }
            }
            if source == nil, let page = initialPage { open(page.materialID, page: page) }
            if !openedInitialFile, let initialURL {
                openedInitialFile = true
                selectFile(initialURL, wholeSource: true)
            }
        } catch { failure = error.localizedDescription }
    }

    private func open(_ id: UUID, page: PhotoPage? = nil) {
        do {
            guard let item = try store.material(id: id) else { throw StudyStoreError.invalidMaterial }
            configure(item, new: false, page: page)
        } catch { failure = error.localizedDescription }
    }

    private func selectFile(_ url: URL, wholeSource: Bool = false) {
        showsDrive = false
        importOriginal(wholeSource: wholeSource) { try MaterialImporter.original(from: url) }
    }

    private func importOriginal(wholeSource: Bool = false, _ read: @escaping @Sendable () throws -> ImportedDocument) {
        guard !busy else { return }
        busy = true
        failure = ""
        previewTask?.cancel()
        image = nil
        source = nil
        chapters = []
        Task { @MainActor in
            defer { busy = false }
            do {
                let file = try await Task.detached(priority: .userInitiated, operation: read).value
                guard let kind = MaterialFileKind(rawValue: file.kind.rawValue) else { throw StudyStoreError.invalidMaterial }
                let block = MaterialBlock(text: "Источник · " + file.filename, kind: .text, anchors: [.init(page: 1, region: nil)], subjectID: subjectID)
                configure(StudyMaterial(filename: file.filename, kind: kind, pageCount: file.pages.count,
                                        original: file.original, blocks: [block]), new: true, page: nil, wholeSource: wholeSource)
            } catch { failure = error.localizedDescription }
        }
    }

    private func configure(_ item: StudyMaterial, new: Bool, page: PhotoPage?, wholeSource: Bool = false) {
        source = item
        fresh = new
        chapters = []
        wholeBook = false
        let first = page?.page ?? 1
        let initialNumbers = wholeSource ? (1...item.pageCount).pageLabel : String(first)
        if wholeSource { title = (item.filename as NSString).deletingPathExtension }
        let initialTitle = title
        if item.kind == .pdf {
            Task { @MainActor in
                let list = await Task.detached(priority: .userInitiated) {
                    (try? MaterialImporter.paragraphs(data: item.original)) ?? []
                }.value
                guard source?.id == item.id else { return }
                chapters = list
                wholeBook = new && (wholeSource || initialTitle.isEmpty) && title == initialTitle
                    && purpose.showsBooks && target == nil && numbers == initialNumbers && crop == nil
            }
        }
        numbers = initialNumbers
        crop = page?.region.map { CGRect(x: $0.x, y: $0.y, width: $0.width, height: $0.height) }
        preview(first)
    }

    private func move(_ step: Int) {
        let list = selected
        guard let i = list.firstIndex(of: previewNumber), list.indices.contains(i+step) else { return }
        preview(list[i+step])
    }

    private func preview(_ n: Int) {
        previewTask?.cancel()
        image = nil
        failure = ""
        previewNumber = n
        guard let source, let kind = ImportKind(rawValue: source.kind.rawValue) else { return }
        previewTask = Task { @MainActor in
            do {
                try await Task.sleep(nanoseconds: 150_000_000)
                let result = try await Task.detached(priority: .userInitiated) {
                    try MaterialImporter.preview(data: source.original, kind: kind, page: n)
                }.value
                if !Task.isCancelled { image = result }
            } catch { if !Task.isCancelled { failure = error.localizedDescription } }
        }
    }

    private func save() {
        guard let source else { return }
        if importingBook {
            do {
                try store.saveMaterial(source)
                NotificationCenter.default.post(name: Notification.Name("Study.materialDidSave"), object: nil)
                presentation.wrappedValue.dismiss()
            } catch { failure = error.localizedDescription }
            return
        }
        guard !selected.isEmpty else { return }
        let region = (selected.count == 1 ? crop : nil).map { MaterialRegion(x: $0.minX, y: $0.minY, width: $0.width, height: $0.height) }
        let pages = selected.map { PhotoPage(materialID: source.id, page: $0, region: region) }
        let item = PhotoSection(id: target?.id ?? UUID(), title: target?.title ?? title, purpose: purpose, pages: pages)
        do {
            if fresh { try store.saveMaterial(source, photos: item) }
            else { try store.appendPhotos(item, subjectID: subjectID) }
            onSave(item)
            presentation.wrappedValue.dismiss()
        } catch { failure = error.localizedDescription }
    }
}

struct PhotoCropEditor: View {
    let image: CGImage
    let apply: (CGRect) -> Void
    @State private var crop: CGRect?
    @Environment(\.presentationMode) private var presentation
    @Environment(\.colorScheme) private var scheme

    init(image: CGImage, selection: CGRect?, apply: @escaping (CGRect) -> Void) {
        self.image = image
        self.apply = apply
        _crop = State(initialValue: selection)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button("Отмена") { presentation.wrappedValue.dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Выбрать") {
                    if let crop { apply(crop); presentation.wrappedValue.dismiss() }
                }.buttonStyle(StudyPrimaryAction()).disabled(crop == nil)
            }
            Text("Обведите нужную часть страницы.").font(.callout)
            let photo = Image(decorative: image, scale: 1).resizable().scaledToFit().background(Color.white)
            photo.overlay(GeometryReader { proxy in
                let size = proxy.size
                ZStack(alignment: .topLeading) {
                    Color.clear
                    if let crop {
                        Rectangle().fill(Color.orange.opacity(0.15)).overlay(Rectangle().stroke(Color.orange, lineWidth: 2))
                            .frame(width: size.width * crop.width, height: size.height * crop.height)
                            .offset(x: size.width * crop.minX, y: size.height * crop.minY)
                    }
                }.contentShape(Rectangle()).gesture(DragGesture(minimumDistance: 1).onChanged { value in
                    guard size.width > 0, size.height > 0 else { return }
                    let a = value.startLocation, b = value.location
                    let box = CGRect(x: min(a.x,b.x)/size.width, y: min(a.y,b.y)/size.height,
                                     width: abs(a.x-b.x)/size.width, height: abs(a.y-b.y)/size.height)
                        .intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
                    crop = box.width * size.width >= 6 && box.height * size.height >= 6 ? box : nil
                })
            })
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }.padding().background(StudyTheme.canvas(for: scheme))
        #if os(macOS)
        .frame(minWidth: 420, idealWidth: 760, minHeight: 420, idealHeight: 820)
        #endif
    }
}
