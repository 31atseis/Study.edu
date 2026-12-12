import DesignSystem
import DevConsole
import Ingest
import StudyCore
import SwiftUI

#if os(iOS)
import UIKit
import QuickLook
#elseif os(macOS)
import AppKit
import Quartz
#endif

@MainActor
struct MaterialReviewView: View {
    @ObservedObject private var workspace: SubjectWorkspace
    private let material: StudyMaterial
    private let isNew: Bool
    @State private var initialPlaceholder: MaterialBlock?
    @State private var pageWarnings: [Int: String]
    private let onSave: () -> Void

    @Environment(\.presentationMode) private var presentation
    @Environment(\.colorScheme) private var colorScheme
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif
    @AppStorage(MaterialPrompt.storageKey) private var promptTemplate = MaterialPrompt.defaultTemplate
    @State private var blocks: [MaterialBlock]
    @State private var selectedID: UUID
    @State private var page: Int
    @State private var cursor: Int?
    @State private var panel = ReviewPanel.text
    @State private var inspection: Inspection?
    @State private var references: [MaterialBlock] = []
    @State private var referencesExpanded = false
    @State private var notification: String?
    @State private var request: ReviewAlert?
    @State private var processingPage = false
    @State private var reprocessed = false
    @State private var history = ReviewHistory()
    @State private var pageDraft: PageDraft?

    init(
        workspace: SubjectWorkspace, material: StudyMaterial, selectedBlockID: UUID?,
        subjectID: UUID, isNew: Bool, pageWarnings: [Int: String] = [:], onSave: @escaping () -> Void
    ) {
        self.workspace = workspace
        self.material = material
        self.isNew = isNew
        _pageWarnings = State(initialValue: pageWarnings)
        self.onSave = onSave
        let blocks = material.blocks.isEmpty
            ? [Self.manualBlock(onPage: 1, subjectID: subjectID)] : material.blocks
        _initialPlaceholder = State(initialValue: material.blocks.isEmpty ? blocks.first : nil)
        let selection = blocks.first { $0.id == selectedBlockID } ?? blocks[0]
        _panel = State(initialValue: material.blocks.isEmpty ? .source : .text)
        _blocks = State(initialValue: blocks)
        _selectedID = State(initialValue: selection.id)
        _page = State(initialValue: selection.anchors.first?.page ?? 1)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if isCompact {
                Picker("Область ревью", selection: $panel) {
                    Text("Текст").tag(ReviewPanel.text)
                    Text("Источник").tag(ReviewPanel.source)
                }
                .pickerStyle(SegmentedPickerStyle())
                .padding([.horizontal, .top])
                if panel == .text { editor } else { source }
            } else {
                HStack(spacing: 0) {
                    source.frame(maxWidth: .infinity, maxHeight: .infinity)
                    Divider()
                    editor.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            Divider()
            footer
        }
        .background(StudyTheme.panel(for: colorScheme))
        .alert(item: $request, content: makeAlert)
        .sheet(item: $pageDraft) { draft in
            VStack(alignment: .leading, spacing: 12) {
                Text("Повторное распознавание · стр. \(draft.page)").font(.headline)
                if draft.isPrintedDraft {
                    Label("Резервное чтение русского печатного текста. Часть строк пропущена, буквы и цифры могут быть неверны. Сверьте каждую строку с оригиналом.", systemImage: "exclamationmark.triangle")
                        .font(.callout)
                } else {
                    Text(draft.targetID == nil ? "На этой странице нет выбранного блока для замены. Можно добавить текст отдельно." : "Сравните предложение с выбранным блоком. Изменения сохранятся после нажатия «Сохранить».")
                        .font(.caption).foregroundColor(.secondary)
                }
                if let original = blocks.first(where: { $0.id == draft.targetID }) {
                    Text("Выбранный блок").font(.caption.weight(.semibold))
                    Text(original.text).lineLimit(4).frame(maxWidth: .infinity, alignment: .leading)
                }
                List(draft.blocks) { block in
                    VStack(alignment: .leading, spacing: 8) {
                        if let scan = draft.scan, let region = block.anchors.first?.region {
                            scannedLine(scan, region: region)
                        }
                        Text(block.text).frame(maxWidth: .infinity, alignment: .leading)
                        HStack {
                            Button("Добавить отдельно") {
                                var added = block
                                let known = Set(blocks.map(\.id))
                                added.relatedBlockIDs.removeAll { !known.contains($0) }
                                if isNew && material.blocks.isEmpty && blocks.count == 1 && blocks[0].text.isEmpty
                                    && blocks[0] == initialPlaceholder {
                                    checkpoint(0)
                                    blocks[0] = added
                                } else {
                                    let last = blocks.lastIndex { $0.anchors.contains { $0.page <= draft.page } }
                                    let index = (last ?? -1) + 1
                                    checkpoint(index, removing: 0)
                                    blocks.insert(added, at: index)
                                }
                                reprocessed = true
                                selectedID = block.id
                                page = draft.page
                                pageDraft?.blocks.removeAll { $0.id == block.id }
                            }
                            if !draft.isPrintedDraft {
                                Button("Обновить выбранный текст") {
                                    guard let index = blocks.firstIndex(where: { $0.id == draft.targetID }) else { return }
                                    var replacement = blocks[index]
                                    guard replacement.acceptRecognition(block, on: draft.page) else { return }
                                    checkpoint(index)
                                    blocks[index] = replacement
                                    reprocessed = true
                                    selectedID = blocks[index].id
                                    page = draft.page
                                    pageDraft = nil
                                }.disabled(draft.targetID == nil)
                            }
                        }.buttonStyle(StudyPressStyle())
                    }.padding(.vertical, 4)
                }
                Button("Готово") { pageDraft = nil }
            }
            .padding()
            .frame(minWidth: 300, minHeight: 300)
        }
        #if os(iOS)
        .interactiveDismissDisabled(true)
        #elseif os(macOS)
        .frame(minWidth: 740, idealWidth: 1000, minHeight: 520, idealHeight: 710)
        #endif
    }

    private var isCompact: Bool {
        #if os(iOS)
        return horizontalSizeClass == .compact
        #else
        return false
        #endif
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(isNew ? "Ревью материала" : "Источник и блоки")
                .font(StudyTheme.sectionTitle)
                .accessibilityAddTraits(.isHeader)
            HStack {
                Text(material.filename).font(.subheadline).foregroundColor(.secondary)
                    .lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 4)
                Button { restore(redo: false) } label: {
                    Image(systemName: "arrow.uturn.backward").frame(minWidth: 32, minHeight: 36)
                }.accessibilityLabel("Отменить действие").disabled(!history.canUndo || processingPage)
                Button { restore(redo: true) } label: {
                    Image(systemName: "arrow.uturn.forward").frame(minWidth: 32, minHeight: 36)
                }.accessibilityLabel("Повторить действие").disabled(!history.canRedo || processingPage)
            }
            if !pageWarnings.isEmpty {
                Label("Страниц с ошибкой OCR: \(pageWarnings.count). Повторите распознавание в меню блока или добавьте текст вручную.",
                      systemImage: "exclamationmark.triangle")
                    .font(.caption)
            }
        }
        .studySectionHeader(tint: .sky)
        .padding([.horizontal, .top])
        .padding(.bottom, 8)
    }

    private var source: some View {
        MaterialPageSource(
            data: material.original, kind: material.kind, page: Binding(get: { page }, set: { showPage($0) }), pageCount: material.pageCount,
            regions: selected?.anchors.filter { $0.page == page }.compactMap(\.region) ?? [],
            warning: pageWarnings[page]
        )
    }

    private var editor: some View {
        VStack(spacing: 0) {
            blockNavigator
            Divider()
            if let selected, selected.anchors.contains(where: { $0.page == page }) {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        if let confidence = selected.confidence {
                            Text("Уверенность OCR: \(Int((confidence * 100).rounded()))%")
                                .font(.subheadline).foregroundColor(.secondary)
                        }
                        if selected.needsReview {
                            VStack(alignment: .leading, spacing: 8) {
                                Label("Нужна проверка", systemImage: "exclamationmark.triangle.fill")
                                    .font(.headline)
                                Button("Подтвердить текст") {
                                    editSelected { $0.needsReview = false }
                                }
                                .disabled(selected.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            }
                            .padding(10)
                            .background(StudyTheme.canvas(for: colorScheme))
                            .cornerRadius(10)
                        }
                        sourceAnchors(selected)
                        blockDetails(selected)
                        markup(selected)
                        if selected.kind == .problem || selected.kind == .ticket {
                            answerEditor(selected)
                        }
                        if selected.kind == .ticket {
                            ticketLinks(selected)
                        }
                        Button { copy(selected) } label: {
                            Label("Скопировать для ChatGPT", systemImage: "doc.on.doc")
                        }
                        .disabled(selected.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .id(selected.id)
            } else {
                VStack(spacing: 12) {
                    Text("Страница \(page)").font(.headline)
                    if pageWarnings[page] != nil {
                        Button(processingPage ? "Распознаём страницу…" : "Распознать страницу заново", action: reprocessPage)
                            .disabled(processingPage)
                    }
                    Text(pageWarnings[page] ?? "На этой странице нет распознанных блоков.")
                        .foregroundColor(.secondary)
                    Button("Добавить текст вручную", action: addBlock)
                }
                .multilineTextAlignment(.center)
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private var blockNavigator: some View {
        let index = selectedIndex ?? 0
        return VStack(alignment: .leading, spacing: 8) {
            Text("Страница \(page) из \(material.pageCount) · Блоков: \(blocks.count)")
                .font(.subheadline.weight(.semibold))
            HStack {
                Button { selectBlock(at: index - 1) } label: {
                    Image(systemName: "chevron.left").accessibilityLabel("Предыдущий блок")
                }
                .disabled(index == 0)

                Picker("Блок", selection: Binding(get: { selectedID }, set: { select($0) })) {
                    ForEach(Array(blocks.enumerated()), id: \.element.id) { index, block in
                        Text("\(index + 1). \(block.displayTitle)").tag(block.id)
                    }
                }
                .labelsHidden()
                .accessibilityLabel("Блок, \(index + 1) из \(blocks.count)")

                Button { selectBlock(at: index + 1) } label: {
                    Image(systemName: "chevron.right").accessibilityLabel("Следующий блок")
                }
                .disabled(index == blocks.count - 1)
            }

            Menu {
                Button(processingPage ? "Распознаём страницу…" : "Распознать страницу заново", action: reprocessPage)
                    .disabled(processingPage)
                Button("Добавить блок со страницы \(page)", action: addBlock)
                Button("Разделить у курсора", action: split)
                    .disabled(splitParts == nil)
                Button("Объединить со следующим блоком") { request = .merge }
                    .disabled(neighbor == nil)
                Button("Убрать блок…") { request = .remove }
                    .disabled(blocks.count <= 1)
            } label: {
                Label("Действия с блоком", systemImage: "ellipsis.circle")
            }
        }
        .padding()
    }

    private func sourceAnchors(_ block: MaterialBlock) -> some View {
        let pages = Array(Set(block.anchors.map(\.page))).sorted()
        return VStack(alignment: .leading, spacing: 5) {
            ForEach(pages, id: \.self) { sourcePage in
                Button {
                    page = sourcePage
                    panel = .source
                } label: {
                    Label("Источник · стр. \(sourcePage)", systemImage: "link")
                }
            }
        }
    }

    private func blockDetails(_ block: MaterialBlock) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Тип", selection: binding(\.kind, of: block)) {
                Section(header: Text("Задачи и упражнения")) { Text("Задача или упражнение").tag(MaterialBlockKind.problem) }
                Section(header: Text("Экзамен")) { Text("Билет или экзаменационный вопрос").tag(MaterialBlockKind.ticket) }
                Section(header: Text("Теория")) {
                    ForEach(MaterialBlockKind.allCases.filter { $0 != .problem && $0 != .ticket }) { kind in Text(kind.title).tag(kind) }
                }
            }
            Picker("Предмет", selection: binding(\.subjectID, of: block)) {
                ForEach(workspace.subjects) { subject in Text(subject.name).tag(subject.id) }
            }
            VStack(alignment: .leading, spacing: 5) {
                Text("Тема").font(.subheadline.weight(.semibold))
                TextField("Например, Сходимость рядов", text: binding(\.topic, of: block))
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                    .accessibilityLabel("Тема блока")
            }
        }
    }

    private func markup(_ block: MaterialBlock) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(block.kind == .ticket ? "Вопрос билета" : "Текст Markdown и LaTeX")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            MaterialMarkupEditor(text: binding(\.text, of: block), cursor: $cursor)
                .frame(height: 175)
                .border(Color.secondary.opacity(0.35))
            Menu("Вставить из буфера") {
                Button("Markdown и готовые формулы") { paste(asFormula: false) }
                Button("LaTeX без ограничителей") { paste(asFormula: true) }
            }
            Text("Для формул используй $…$ в строке или $$…$$ отдельным блоком.")
                .font(.caption).foregroundColor(.secondary)
            Text("Предпросмотр").font(.subheadline.weight(.semibold))
            MaterialPreview(markdown: block.text)
                .frame(height: 190)
        }
    }

    private func answerEditor(_ block: MaterialBlock) -> some View {
        let label = block.kind == .ticket ? "Мои заметки" : "Мой ответ"
        return VStack(alignment: .leading, spacing: 8) {
            Text(label).font(.headline).accessibilityAddTraits(.isHeader)
            TextEditor(text: binding(\.answer, of: block))
                .frame(minHeight: 100)
                .border(Color.secondary.opacity(0.35))
                .accessibilityLabel(label)
            if block.kind == .ticket {
                Picker("Статус", selection: binding(\.ticketStatus, of: block)) {
                    Text(TicketStatus.notReady.title).tag(TicketStatus.notReady)
                    Text(TicketStatus.inProgress.title).tag(TicketStatus.inProgress)
                    Text(TicketStatus.learned.title).tag(TicketStatus.learned)
                }
            }
        }
    }

    private func ticketLinks(_ ticket: MaterialBlock) -> some View {
        let available = (blocks + references).filter {
            $0.id != ticket.id && $0.subjectID == ticket.subjectID && $0.kind.isTicketReference
        }
        let unavailable = ticket.relatedBlockIDs.filter { id in !available.contains { $0.id == id } }
        let ordered = available.sorted { $0.displayTitle.localizedStandardCompare($1.displayTitle) == .orderedAscending }

        return VStack(alignment: .leading, spacing: 8) {
            Button {
                referencesExpanded.toggle()
            } label: {
                Label("Связанные материалы", systemImage: referencesExpanded ? "chevron.down" : "chevron.right")
                    .frame(minHeight: 44)
            }
            .buttonStyle(StudyPressStyle())
            .accessibilityValue(referencesExpanded ? "Развёрнуто" : "Свёрнуто")
            if referencesExpanded {
            LazyVStack(alignment: .leading, spacing: 8) {
                if ordered.isEmpty && unavailable.isEmpty {
                    Text("Нет определений, теорем или доказательств для связи.")
                        .font(.callout).foregroundColor(.secondary)
                }
                ForEach(ordered) { related in
                    let isLinked = ticket.relatedBlockIDs.contains(related.id)
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Toggle(isOn: Binding(get: { isLinked }, set: { link(related.id, enabled: $0) })) {
                            Text(related.displayTitle).font(.callout).lineLimit(2)
                        }
                        if isLinked {
                            Button { inspection = Inspection(block: related) } label: {
                                Image(systemName: "eye").accessibilityLabel("Открыть связанный блок")
                            }
                        }
                    }
                }
                ForEach(unavailable, id: \.self) { id in
                    Button("Убрать недоступную связь") { link(id, enabled: false) }
                }
            }
            .padding(.top, 8)
        }
        }
        .onChange(of: referencesExpanded) { expanded in
            if expanded { loadReferences(subjectID: ticket.subjectID) }
        }
        .onChange(of: ticket.subjectID) { subjectID in
            references = []
            inspection = nil
            if referencesExpanded { loadReferences(subjectID: subjectID) }
        }
        .sheet(item: $inspection) { inspection in
            VStack(alignment: .leading, spacing: 14) {
                Text(inspection.block.kind.title).font(.headline)
                MaterialPreview(markdown: inspection.block.text)
                Button("Готово") { self.inspection = nil }.keyboardShortcut(.cancelAction)
            }
            .padding()
            #if os(macOS)
            .frame(width: 520, height: 360)
            #endif
        }
    }

    private var footer: some View {
        let pending = blocks.filter(\.needsReview).count
        return VStack(alignment: .leading, spacing: 8) {
            if let notification {
                Text(notification).font(.callout).foregroundColor(.primary)
            }
            if let saveRequirement {
                Text(saveRequirement).font(.caption).foregroundColor(.secondary)
            }
            if pending > 0 {
                Label("Требуют проверки: \(pending).", systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundColor(.secondary)
            }
            HStack {
                Button("Закрыть", action: close).keyboardShortcut(.cancelAction)
                Spacer()
                if isNew && material.blocks.isEmpty && blocks.count == 1 && blocks[0].text.isEmpty {
                    Button("Сохранить оригинал") {
                        checkpoint(0)
                        blocks[0].text = material.filename
                        blocks[0].needsReview = true
                        save()
                    }
                } else {
                    Button(pending > 0 ? "Сохранить с пометками" : "Сохранить", action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(saveRequirement != nil || (!isNew && blocks == material.blocks))
                }
            }
        }
        .padding()
    }

    private var saveRequirement: String? {
        if blocks.contains(where: { $0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
            if isNew && material.blocks.isEmpty && blocks.count == 1 && blocks[0].text.isEmpty {
                return "Можно сохранить файл под его именем и вернуться к распознаванию позже."
            }
            return "Заполни или убери пустые блоки."
        }
        return nil
    }

    private var selectedIndex: Int? { blocks.firstIndex { $0.id == selectedID } }
    private var selected: MaterialBlock? { selectedIndex.map { blocks[$0] } }
    private var neighbor: MaterialBlock? { selectedIndex.flatMap { blocks.indices.contains($0 + 1) ? blocks[$0 + 1] : nil } }

    private var splitParts: (String, String)? {
        guard let cursor, let text = selected?.text, cursor > 0, cursor < text.utf16.count,
              let splitRange = Range(NSRange(location: cursor, length: 0), in: text) else { return nil }
        let before = String(text[..<splitRange.lowerBound])
        let after = String(text[splitRange.lowerBound...])
        guard !before.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !after.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return (before, after)
    }

    private func checkpoint(_ index: Int, removing: Int = 1, adding: Int = 1, group: String? = nil) {
        history.record(blocks, range: index..<(index + removing), replacingWith: adding,
                       selected: selectedID, page: page, group: group)
    }

    private func restore(redo: Bool) {
        let selection = redo ? history.redo(&blocks, selected: selectedID, page: page)
                             : history.undo(&blocks, selected: selectedID, page: page)
        guard let selection else { return }
        select(selection.id, followPage: false)
        page = selection.page
    }

    private func binding<Value: Equatable>(_ path: WritableKeyPath<MaterialBlock, Value>, of snapshot: MaterialBlock) -> Binding<Value> {
        Binding {
            blocks.first { $0.id == snapshot.id }?[keyPath: path] ?? snapshot[keyPath: path]
        } set: { value in
            guard let index = blocks.firstIndex(where: { $0.id == snapshot.id }) else { return }
            guard blocks[index][keyPath: path] != value else { return }
            let key: AnyKeyPath = path
            let typing = key == \MaterialBlock.text || key == \MaterialBlock.topic || key == \MaterialBlock.answer
            checkpoint(index, group: typing ? String(describing: key) : nil)
            blocks[index][keyPath: path] = value
        }
    }

    private func editSelected(_ apply: (inout MaterialBlock) -> Void) {
        guard let index = selectedIndex else { return }
        checkpoint(index)
        apply(&blocks[index])
    }

    private func selectBlock(at index: Int) {
        guard blocks.indices.contains(index) else { return }
        select(blocks[index].id)
    }

    private func showPage(_ number: Int) {
        page = number
        if selected?.anchors.contains(where: { $0.page == number }) == true { return }
        if let first = blocks.first(where: { $0.anchors.contains(where: { $0.page == number }) }) {
            select(first.id, followPage: false)
        }
    }

    private func select(_ id: UUID, followPage: Bool = true) {
        selectedID = id
        if followPage, let page = selected?.anchors.first?.page { self.page = page }
        cursor = nil
        notification = nil
        referencesExpanded = false
        references = []
        if followPage { panel = .text }
    }

    private static func manualBlock(onPage page: Int, subjectID: UUID, topic: String = "") -> MaterialBlock {
        MaterialBlock(text: "", kind: .text, anchors: [MaterialAnchor(page: page, region: nil)], subjectID: subjectID, topic: topic)
    }

    private func addBlock() {
        guard let selected else { return }
        let block = Self.manualBlock(onPage: page, subjectID: selected.subjectID, topic: selected.topic)
        let index = (selectedIndex ?? (blocks.count - 1)) + 1
        checkpoint(index, removing: 0)
        blocks.insert(block, at: index)
        select(block.id)
    }

    private func split() {
        guard let (before, after) = splitParts, let index = selectedIndex else { return }
        let block = blocks[index]
        checkpoint(index, adding: 2)
        blocks[index].text = before
        let second = MaterialBlock(
            text: after, kind: block.kind, confidence: block.confidence, needsReview: block.needsReview,
            anchors: block.anchors, subjectID: block.subjectID, topic: block.topic
        )
        blocks.insert(second, at: index + 1)
        select(second.id)
    }

    private func merge() {
        guard let index = selectedIndex, let kept = selected, let removed = neighbor else { return }
        guard kept.subjectID == removed.subjectID else {
            notification = "Назначь соседним блокам один предмет, чтобы объединить их."
            return
        }
        guard let combined = kept.mergingForReview(removed) else {
            notification = "У соседнего блока есть ответ, статус или связь с другим блоком."
            return
        }
        guard hasNoIncomingReferences(removed) else { return }
        checkpoint(index, removing: 2)
        blocks[index] = combined
        blocks.remove(at: index + 1)
        cursor = nil
        notification = nil
    }

    private func remove() {
        guard blocks.count > 1, let index = selectedIndex, let removed = selected, canConsume(removed) else { return }
        checkpoint(index, adding: 0)
        blocks.remove(at: index)
        selectBlock(at: min(index, blocks.count - 1))
    }

    private func canConsume(_ block: MaterialBlock) -> Bool {
        guard block.answer.isEmpty, block.ticketStatus == .notReady, block.relatedBlockIDs.isEmpty else {
            notification = "У блока есть заметки, статус или связи. Сначала перенеси эти данные."
            return false
        }
        return hasNoIncomingReferences(block)
    }

    private func hasNoIncomingReferences(_ block: MaterialBlock) -> Bool {
        do {
            let saved = try workspace.store.materialSummaries(subjectID: block.subjectID)
                .filter { $0.id != material.id }.flatMap(\.blocks)
            guard !(blocks + saved).contains(where: { $0.relatedBlockIDs.contains(block.id) }) else {
                notification = "На этот блок есть ссылка. Сначала проверь связь в исходном блоке."
                return false
            }
            return true
        } catch {
            showError(error, operation: "Не удалось проверить связи блока")
            return false
        }
    }

    private func link(_ id: UUID, enabled: Bool) {
        editSelected { block in
            if enabled && !block.relatedBlockIDs.contains(id) {
                block.relatedBlockIDs.append(id)
            } else if !enabled {
                block.relatedBlockIDs.removeAll { $0 == id }
            }
        }
    }

    private func loadReferences(subjectID: UUID) {
        do {
            references = try workspace.store.materialSummaries(subjectID: subjectID)
                .filter { $0.id != material.id }.flatMap(\.blocks)
        } catch {
            showError(error, operation: "Не удалось открыть связанные материалы")
        }
    }

    private func copy(_ block: MaterialBlock) {
        guard let subject = workspace.subject(withID: block.subjectID) else { return }
        notification = MaterialPrompt.copy(block: block, subject: subject, template: promptTemplate)
            ? "Запрос скопирован." : "Не удалось скопировать запрос."
    }

    private func paste(asFormula: Bool) {
        #if os(iOS)
        let clipboard = UIPasteboard.general.string
        #else
        let clipboard = NSPasteboard.general.string(forType: .string)
        #endif
        guard let clipboard, !clipboard.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            notification = "В буфере обмена нет текста."
            return
        }
        let insertion = asFormula ? "\n\n$$\n" + clipboard.trimmingCharacters(in: .whitespacesAndNewlines) + "\n$$\n\n" : clipboard
        editSelected { block in
            if let cursor, cursor <= block.text.utf16.count,
               let at = Range(NSRange(location: cursor, length: 0), in: block.text)?.lowerBound {
                block.text.insert(contentsOf: insertion, at: at)
            } else {
                block.text += block.text.isEmpty || asFormula ? insertion : "\n\n" + insertion
            }
        }
        cursor = nil
        notification = nil
    }

    @ViewBuilder private func scannedLine(_ scan: CGImage, region: MaterialRegion) -> some View {
        let bounds = CGRect(x: 0, y: 0, width: scan.width, height: scan.height)
        let area = CGRect(x: region.x * bounds.width, y: region.y * bounds.height,
                          width: region.width * bounds.width, height: region.height * bounds.height)
        let crop = area.insetBy(dx: -6, dy: -3).integral.intersection(bounds)
        if !crop.isEmpty, let line = scan.cropping(to: crop) {
            ScrollView(.horizontal, showsIndicators: true) {
                Image(decorative: line, scale: 1)
                    .resizable().scaledToFit().frame(height: 32)
            }
            .background(Color.white)
            .accessibilityLabel("Строка в оригинале")
        }
    }

    private struct PageDraft: Identifiable {
        let id = UUID()
        let page: Int
        let targetID: UUID?
        let scan: CGImage?
        var isPrintedDraft: Bool { scan != nil }
        var blocks: [MaterialBlock]
    }

    private func reprocessPage() {
        guard let current = selected else { return }
        let number = page
        let subjectID = current.subjectID
        let topic = current.topic
        let data = material.original
        let kind = ImportKind(rawValue: material.kind.rawValue) ?? .image
        let filename = material.filename
        let isLecture = MaterialImporter.isLectureFilename(filename)
        processingPage = true
        Task {
            defer { processingPage = false }
            do {
                let (result, scan) = try await Task.detached(priority: .userInitiated) {
                    let result = try MaterialImporter.readPage(data: data, kind: kind, page: number, filename: filename,
                                                  numberedItemsAreProblems: !isLecture)
                    let scan = result.isPrintedDraft
                        ? try MaterialImporter.preview(data: data, kind: kind, page: number) : nil
                    return (result, scan)
                }.value
                pageWarnings[number] = result.ocrFailure
                if let failure = result.ocrFailure, !result.isPrintedDraft {
                    notification = failure
                    return
                }
                var proposed = result.blocks.map { block in
                    let region = block.region.map {
                        MaterialRegion(x: $0.minX, y: $0.minY, width: $0.width, height: $0.height)
                    }
                    return MaterialBlock(text: block.text,
                                         kind: result.isPrintedDraft ? .text : studyBlockKind(MaterialBlockKind(rawValue: block.kind.rawValue) ?? .text, text: block.text, filename: material.filename),
                                         confidence: block.confidence, needsReview: block.needsReview,
                                         anchors: [MaterialAnchor(page: number, region: region)],
                                         subjectID: subjectID, topic: topic)
                }
                MaterialBlock.linkImportedProofs(&proposed)
                if proposed.isEmpty {
                    notification = "На странице не найдено текста."
                } else {
                    let samePage = !current.anchors.isEmpty && current.anchors.allSatisfy { $0.page == number }
                    let unchanged = blocks.contains(current)
                    let canReplace = !result.isPrintedDraft && samePage && unchanged
                    pageDraft = PageDraft(page: number, targetID: canReplace ? current.id : nil,
                                          scan: scan, blocks: proposed)
                }
            } catch {
                showError(error, operation: "Не удалось распознать страницу")
            }
        }
    }

    private func save() {
        guard saveRequirement == nil else { return }
        do {
            var updated = material
            updated.blocks = blocks
            try workspace.store.saveMaterial(updated, reprocessed: reprocessed)
            workspace.logger.record(category: .importing, message: isNew ? "Материал сохранён" : "Материал обновлён",
                                    details: ["страниц": String(material.pageCount), "блоков": String(blocks.count)])
            onSave()
            presentation.wrappedValue.dismiss()
        } catch {
            showError(error, operation: "Не удалось сохранить материал")
        }
    }

    private func close() {
        if isNew || blocks != material.blocks {
            request = .leave
        } else {
            presentation.wrappedValue.dismiss()
        }
    }

    private func showError(_ error: Error, operation: String) {
        workspace.logger.record(category: .importing, level: .error, message: operation,
                                details: ["ошибка": error.localizedDescription])
        notification = operation + ". " + error.localizedDescription
    }

    private func makeAlert(_ request: ReviewAlert) -> Alert {
        switch request {
        case .leave:
            return Alert(title: Text("Закрыть без сохранения?"),
                         primaryButton: .destructive(Text("Закрыть")) { presentation.wrappedValue.dismiss() },
                         secondaryButton: .cancel(Text("Продолжить ревью")))
        case .remove:
            return Alert(title: Text("Убрать выбранный блок?"), message: Text("До сохранения блок можно вернуть стрелкой отмены. Исходный файл останется в материале."),
                         primaryButton: .destructive(Text("Убрать"), action: remove), secondaryButton: .cancel(Text("Отмена")))
        case .merge:
            return Alert(title: Text("Объединить два блока?"), message: Text("Тип и тема останутся от выбранного блока. Обе привязки к источнику сохранятся."),
                         primaryButton: .default(Text("Объединить"), action: merge), secondaryButton: .cancel(Text("Отмена")))
        }
    }

    private enum ReviewPanel { case source, text }
    private enum ReviewAlert: String, Identifiable {
        case leave, remove, merge
        var id: String { rawValue }
    }
    private struct Inspection: Identifiable {
        let block: MaterialBlock
        var id: UUID { block.id }
    }
}

@MainActor
struct MaterialPageSource: View {
    let data: Data
    let kind: MaterialFileKind
    @Binding var page: Int
    let pageCount: Int
    let regions: [MaterialRegion]
    let warning: String?

    @Environment(\.colorScheme) private var colorScheme
    @State private var preview: CGImage?
    @State private var contentViewport: CGRect?
    @State private var originalPresentation: PresentationFile?
    @State private var presentationFailure = false
    @State private var failure: String?
    @State private var request: Task<Void, Never>?
    @State private var zoom = SourceZoom.width

    private enum SourceZoom: String, CaseIterable {
        case selection = "Область блока"
        case page = "Страница"
        case width = "По ширине"
        case content = "По содержимому"
        case enlarged = "Увеличить"
    }

    init(data: Data, kind: MaterialFileKind, page: Binding<Int>, pageCount: Int,
         regions: [MaterialRegion], warning: String?, focusRegion: Bool = false) {
        _zoom = State(initialValue: focusRegion && !regions.isEmpty ? .selection : .width)
        self.data = data
        self.kind = kind
        self._page = page
        self.pageCount = pageCount
        self.regions = regions
        self.warning = warning
    }

    private var selectionViewport: CGRect {
        let page = CGRect(x: 0, y: 0, width: 1, height: 1)
        let bounds = regions.reduce(CGRect.null) { area, r in
            area.union(CGRect(x: r.x, y: r.y, width: r.width, height: r.height))
        }.insetBy(dx: -0.035, dy: -0.035).intersection(page)
        return bounds.isEmpty ? page : bounds
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Button { page -= 1 } label: {
                    Image(systemName: "chevron.left").accessibilityLabel("Предыдущая страница")
                }.disabled(page <= 1)
                Text("Страница \(page) из \(pageCount)").font(.subheadline.weight(.semibold))
                Button { page += 1 } label: {
                    Image(systemName: "chevron.right").accessibilityLabel("Следующая страница")
                }.disabled(page >= pageCount)
                Spacer()
                Menu {
                    ForEach(SourceZoom.allCases, id: \.self) { mode in
                        Button { zoom = mode } label: {
                            if zoom == mode { Label(mode.rawValue, systemImage: "checkmark") }
                            else { Text(mode.rawValue) }
                        }
                    }
                } label: {
                    Image(systemName: "magnifyingglass").accessibilityLabel("Масштаб страницы")
                }.disabled(preview == nil)
            }
            if kind == .pptx {
                HStack {
                    Text("Текст слайда. Для оформления откройте оригинал.")
                        .font(.caption).foregroundColor(.secondary)
                    Spacer()
                    Button("Открыть презентацию") { openPresentation() }
                }
            }
            if let warning {
                Label(warning, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if let preview {
                GeometryReader { geometry in
                    let viewport = zoom == .selection ? selectionViewport : zoom == .content ? (contentViewport ?? CGRect(x: 0, y: 0, width: 1, height: 1)) : CGRect(x: 0, y: 0, width: 1, height: 1)
                    let ratio = CGFloat(preview.width) * viewport.width / (CGFloat(preview.height) * viewport.height)
                    let available = max(1, geometry.size.width)
                    let width = zoom == .page ? min(available, max(1, geometry.size.height) * ratio)
                        : available * (zoom == .enlarged ? 1.7 : 1)
                    let height = width / ratio
                    ScrollView([.horizontal, .vertical], showsIndicators: false) {
                        render(preview, width: width / viewport.width, height: height / viewport.height)
                            .offset(x: -viewport.minX * width / viewport.width,
                                    y: -viewport.minY * height / viewport.height)
                            .frame(width: width, height: height, alignment: .topLeading)
                            .clipped()
                            .frame(minWidth: geometry.size.width, alignment: .topLeading)
                    }
                }
            } else if let failure {
                VStack(spacing: 8) {
                    Text(failure)
                    Button("Повторить", action: loadPage)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ProgressView("Открываем страницу…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding()
        .background(StudyTheme.canvas(for: colorScheme))
        .onAppear(perform: loadPage)
        .onChange(of: page) { _ in loadPage() }
        .onDisappear { request?.cancel() }
        .sheet(item: $originalPresentation) { file in
            VStack {
                HStack {
                    Spacer()
                    Button("Закрыть") { originalPresentation = nil }
                }.padding()
                OriginalPresentationView(url: file.url)
            }
            .frame(minWidth: 300, minHeight: 400)
            .onDisappear { try? FileManager.default.removeItem(at: file.url.deletingLastPathComponent()) }
        }
        .alert(isPresented: $presentationFailure) {
            Alert(title: Text("Не удалось открыть оригинал презентации"), dismissButton: .default(Text("OK")))
        }
    }

    private func openPresentation() {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                    attributes: [.posixPermissions: 0o700])
            let url = directory.appendingPathComponent("presentation.pptx")
            try data.write(to: url, options: .atomic)
            originalPresentation = PresentationFile(url: url)
        } catch {
            try? FileManager.default.removeItem(at: directory)
            presentationFailure = true
        }
    }

    private func render(_ image: CGImage, width: CGFloat, height: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            Image(decorative: image, scale: 1).resizable().frame(width: width, height: height)
            ForEach(Array(regions.enumerated()), id: \.offset) { _, region in
                Rectangle()
                    .fill(Color.yellow.opacity(0.25))
                    .overlay(Rectangle().strokeBorder(Color.orange, lineWidth: 2))
                    .frame(width: region.width * width, height: region.height * height)
                    .offset(x: region.x * width, y: region.y * height)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(regions.isEmpty ? "Исходная страница" : "Исходная страница с отмеченной областью блока")
    }

    private func loadPage() {
        request?.cancel()
        preview = nil
        contentViewport = nil
        failure = nil
        let number = page
        let kind = ImportKind(rawValue: self.kind.rawValue) ?? .image
        let bytes = data
        request = Task {
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    let image = try MaterialImporter.preview(data: bytes, kind: kind, page: number)
                    return (image, MaterialImporter.contentViewport(in: image))
                }.value
                if !Task.isCancelled { preview = result.0; contentViewport = result.1 }
            } catch {
                if !Task.isCancelled { failure = error.localizedDescription }
            }
        }
    }
}

private struct PresentationFile: Identifiable {
    let url: URL
    var id: URL { url }
}

#if os(macOS)
private struct OriginalPresentationView: NSViewRepresentable {
    let url: URL
    func makeNSView(context: Context) -> QLPreviewView {
        let view = QLPreviewView(frame: .zero, style: .normal)!
        view.previewItem = url as NSURL
        return view
    }
    func updateNSView(_ view: QLPreviewView, context: Context) { view.previewItem = url as NSURL }
}
#else
private struct OriginalPresentationView: UIViewControllerRepresentable {
    let url: URL
    func makeCoordinator() -> Coordinator { Coordinator(url: url) }
    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return controller
    }
    func updateUIViewController(_ controller: QLPreviewController, context: Context) {}
    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        let url: URL
        init(url: URL) { self.url = url }
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem { url as NSURL }
    }
}
#endif
