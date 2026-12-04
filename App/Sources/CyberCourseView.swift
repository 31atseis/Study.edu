import CyberCourse
import DesignSystem
import StudyCore
import SwiftUI

struct CyberCourseView: View {
    private enum Section: String, CaseIterable {
        case lesson = "Урок", glossary = "Словарь", cards = "Карточки"
    }

    let store: StudyStore
    let close: () -> Void
    @State private var section = Section.lesson
    @State private var lessonID = CyberLessons.items.first?.id ?? ""
    @State private var translated: Set<Int> = []
    @State private var known: Set<String> = []
    @State private var position = 0
    @State private var onlyNew = true
    @State private var revealed = false
    @State private var failure = ""
    @AppStorage("Study.cyberCourseRussian") private var russian = false

    private let knownKey = "cyber-vocabulary.v1"
    private var lesson: CyberLesson? { CyberLessons.items.first { $0.id == lessonID } }
    private var terms: [CyberTerm] { CyberLessons.items.flatMap(\.terms) }

    var body: some View {
        VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) {
            HStack {
                Text("ИБ и CTF").font(StudyTheme.sectionTitle).accessibilityAddTraits(.isHeader)
                    .studySectionHeader(tint: .teal)
                Spacer()
                Button("Готово", action: close)
            }
            Picker("Язык", selection: $russian) {
                Text("EN").tag(false)
                Text("RU").tag(true)
            }.pickerStyle(SegmentedPickerStyle())
            Picker("Раздел", selection: $section) {
                ForEach(Section.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(SegmentedPickerStyle())
            switch section {
            case .lesson: lessonView
            case .glossary: glossary
            case .cards: cards
            }
            if !failure.isEmpty { Text(failure).font(.caption).foregroundColor(.secondary) }
        }
        .padding()
        #if os(macOS)
        .frame(minWidth: 620, minHeight: 520)
        #endif
        .onAppear {
            do { known = try store.feature(knownKey, default: Set<String>()) }
            catch { failure = error.localizedDescription }
        }
        .onChange(of: lessonID) { _ in translated.removeAll() }
        .onChange(of: russian) { _ in translated.removeAll(); revealed = false }
    }

    private var lessonView: some View {
        VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) {
            Picker("Урок", selection: $lessonID) {
                ForEach(CyberLessons.items) { Text($0.title.text(russian: russian)).tag($0.id) }
            }
            if let lesson {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) {
                        ForEach(Array(lesson.paragraphs.enumerated()), id: \.offset) { index, paragraph in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(paragraph.text(russian: russian)).frame(maxWidth: .infinity, alignment: .leading)
                                if translated.contains(index) {
                                    Text(paragraph.text(russian: !russian)).foregroundColor(.secondary)
                                }
                                Button(translated.contains(index) ? "Скрыть перевод" : "Перевод абзаца") {
                                    if !translated.insert(index).inserted { translated.remove(index) }
                                }
                            }.padding(.bottom, 8)
                        }
                        Text("Оригинальные учебные материалы Study").font(.caption).foregroundColor(.secondary)
                    }
                }
            }
        }
    }

    private var glossary: some View {
        List(terms) { term in
            VStack(alignment: .leading, spacing: 6) {
                Text(term.name.text(russian: russian)).font(.headline)
                Text(term.name.text(russian: !russian)).font(.subheadline).foregroundColor(.secondary)
                Text(term.definition.text(russian: russian))
            }
            .padding(.vertical, 4)
        }
    }

    private var visibleTerms: [CyberTerm] {
        onlyNew ? terms.filter { !known.contains($0.id) } : terms
    }

    private var cards: some View {
        VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) {
            Toggle("Только новые слова", isOn: $onlyNew)
            if let item = visibleTerms.isEmpty ? nil : visibleTerms[position % visibleTerms.count] {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) {
                        StudyCard(tint: .teal) {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(item.name.text(russian: russian)).font(StudyTheme.cardTitle)
                                if revealed {
                                    Text(item.name.text(russian: !russian)).font(.headline)
                                    Text(item.definition.text(russian: russian))
                                }
                            }
                        }
                        if revealed {
                            Button(known.contains(item.id) ? "Вернуть в обучение" : "Отметить выученным") {
                                save(item)
                            }
                        } else {
                            Button("Показать перевод") { revealed = true }.buttonStyle(StudyPrimaryAction())
                        }
                        Button("Следующая карточка") {
                            let count = visibleTerms.count
                            if count > 0 { position = (position + 1) % count }
                            revealed = false
                        }
                    }
                }
            } else {
                Text("Новых карточек больше нет. Выученные можно повторить.").foregroundColor(.secondary)
                Spacer()
            }
            Text("Выучено \(known.count) из \(terms.count)").font(.caption)
        }
        .onChange(of: onlyNew) { _ in
            position = 0
            revealed = false
        }
    }

    private func save(_ item: CyberTerm) {
        do {
            known = try store.updateFeature(knownKey, default: Set<String>()) { terms in
                if !terms.insert(item.id).inserted { terms.remove(item.id) }
                return terms
            }
            revealed = false
            failure = ""
        } catch { failure = error.localizedDescription }
    }
}
