import DesignSystem
import Review
import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

struct ProofEditor: View {
    private let save: (ProofPlan) throws -> Void
    @Environment(\.presentationMode) private var presentation
    @State private var draft: ProofPlan
    @State private var failure = ""

    init(proof: ProofPlan, save: @escaping (ProofPlan) throws -> Void) {
        self.save = save
        var initial = proof
        while initial.steps.count < 3 { initial.steps.append("") }
        _draft = State(initialValue: initial)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) {
            Text("Доказательство").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            if let source = draft.source {
                Text(source.location).font(.caption).foregroundColor(.secondary)
            }
            TextField("Название или формулировка теоремы", text: $draft.title)
                .textFieldStyle(RoundedBorderTextFieldStyle())
            Button("Вставить доказательство", action: paste)
                .disabled(draft.steps.contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) {
                    ForEach(draft.steps.indices, id: \.self) { index in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(role(index)).font(.headline)
                                Spacer()
                                if draft.steps.count > 3 && index > 0 && index < draft.steps.count - 1 {
                                    Button("Убрать") { draft.steps.remove(at: index) }
                                        .disabled(!draft.steps[index].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                                }
                            }
                            TextEditor(text: stepBinding(at: index))
                                .frame(minHeight: 75)
                                .border(Color.secondary.opacity(0.3))
                                .accessibilityLabel(role(index))
                        }
                    }
                    Button("Добавить ключевой шаг") { draft.steps.insert("", at: draft.steps.count - 1) }
                }
            }
            if !failure.isEmpty { Text(failure).font(.caption).foregroundColor(.secondary) }
            HStack {
                Button("Отмена") { presentation.wrappedValue.dismiss() }
                Spacer()
                Button("Сохранить", action: commit).disabled(!canSave)
            }
        }
        .padding()
        #if os(macOS)
        .frame(minWidth: 520, minHeight: 460)
        #endif
    }

    private var canSave: Bool {
        !draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            draft.steps.allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    private func role(_ index: Int) -> String {
        if index == 0 { return "Идея" }
        if index == draft.steps.count - 1 { return "Вывод" }
        return "Ключевой шаг \(index)"
    }

    private func stepBinding(at index: Int) -> Binding<String> {
        Binding(get: {
            draft.steps.indices.contains(index) ? draft.steps[index] : ""
        }, set: { value in
            if draft.steps.indices.contains(index) { draft.steps[index] = value }
        })
    }

    private func paste() {
        #if os(macOS)
        let text = NSPasteboard.general.string(forType: .string)
        #else
        let text = UIPasteboard.general.string
        #endif
        guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            failure = "В буфере обмена нет текста."
            return
        }
        let steps = ProofExercise.steps(from: text)
        draft.steps = steps + Array(repeating: "", count: max(0, 3 - steps.count))
        failure = ""
    }

    private func commit() {
        var proof = draft
        proof.title = proof.title.trimmingCharacters(in: .whitespacesAndNewlines)
        proof.steps = proof.steps.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        do { try save(proof) } catch { failure = error.localizedDescription }
    }
}

struct ProofTrainingView: View {
    private enum Mode: String, CaseIterable {
        case missing = "Пропуск"
        case order = "Порядок"
        case recall = "По памяти"
    }

    let proof: ProofPlan
    let rate: (Int) throws -> Void
    @Environment(\.presentationMode) private var presentation
    @State private var mode = Mode.missing
    @State private var hidden = 0
    @State private var shuffled: [Int] = []
    @State private var ordering: [Int] = []
    @State private var response = ""
    @State private var revealed = false
    @State private var failure = ""

    var body: some View {
        VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) {
            HStack {
                Text(proof.title).font(StudyTheme.sectionTitle).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Закрыть") { presentation.wrappedValue.dismiss() }
            }
            .studySectionHeader(tint: .lime)
            Picker("Тренировка", selection: $mode) {
                ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(SegmentedPickerStyle())

            if revealed {
                MaterialPreview(markdown: reviewedMarkdown).frame(minHeight: 210)
                    .clipShape(RoundedRectangle(cornerRadius: StudyTheme.cornerRadius))
                StudyActionGroup {
                    Button("Не вспомнил") { saveGrade(1) }
                    Button("С подсказкой") { saveGrade(3) }
                    Button("Вспомнил") { saveGrade(5) }
                }
            } else {
                switch mode {
                case .missing:
                    MaterialPreview(markdown: gapMarkdown).frame(minHeight: 145)
                    responseEditor
                case .order: orderEditor
                case .recall:
                    Text("Восстанови идею, ключевые шаги и вывод.").foregroundColor(.secondary)
                    responseEditor
                }
                Button("Открыть эталон") { revealed = true }
                    .buttonStyle(StudyPrimaryAction())
            }
            if !failure.isEmpty { Text(failure).font(.caption).foregroundColor(.secondary) }
        }
        .padding()
        #if os(macOS)
        .frame(minWidth: 560, minHeight: 460)
        #endif
        .onAppear(perform: restart)
        .onChange(of: mode) { _ in restart() }
    }

    private var responseEditor: some View {
        TextEditor(text: $response).frame(minHeight: 100).border(Color.secondary.opacity(0.3))
            .accessibilityLabel(mode == .missing ? "Пропущенный шаг" : "Доказательство по памяти")
    }

    private var orderEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Выбирай шаги в порядке доказательства.").foregroundColor(.secondary)
            List(shuffled.filter { !ordering.contains($0) }, id: \.self) { index in
                Button(proof.steps[index]) { ordering.append(index) }
                    .buttonStyle(PlainButtonStyle())
                    .padding(.vertical, 4)
            }
            HStack {
                Text("Выбрано \(ordering.count) из \(proof.steps.count)")
                Spacer()
                Button("Отменить шаг") { _ = ordering.popLast() }.disabled(ordering.isEmpty)
            }
        }
    }

    private var gapMarkdown: String {
        proof.steps.enumerated().map { index, text in
            index == hidden ? "**Шаг \(index + 1) пропущен.**" : text
        }.joined(separator: "\n\n")
    }

    private var reviewedMarkdown: String {
        let own: String
        if mode == .order {
            if ordering.count < proof.steps.count {
                own = "**Порядок восстановлен частично.**"
            } else {
                own = ordering == Array(proof.steps.indices) ? "**Порядок верный.**" : "**Сверь порядок с эталоном.**"
            }
        } else {
            own = response.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "**Ответ не введён.**" : "**Мой ответ**\n\n" + response
        }
        let reference = proof.steps.enumerated().map { index, text in
            "**Шаг \(index + 1)**\n\n" + text
        }.joined(separator: "\n\n")
        return own + "\n\n**Эталон**\n\n" + reference
    }

    private func restart() {
        var random = SystemRandomNumberGenerator()
        shuffled = ProofExercise.scrambledOrder(count: proof.steps.count, using: &random)
        hidden = proof.steps.isEmpty ? 0 : Int.random(in: proof.steps.indices, using: &random)
        ordering = []
        response = ""
        revealed = false
        failure = ""
    }

    private func saveGrade(_ grade: Int) {
        do { try rate(grade) } catch { failure = error.localizedDescription }
    }
}
