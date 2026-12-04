import StudyCore
import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

enum MaterialPrompt {
    static let storageKey = "Study.materialPromptTemplate"
    static let defaultTemplate = MaterialPromptTemplate.defaultTemplate

    static func copy(block: MaterialBlock, subject: Subject, template: String) -> Bool {
        let prompt = MaterialPromptTemplate.render(template, values: [
            "subject": subject.name,
            "topic": present(block.topic, empty: "Тема не указана."),
            "kind": title(for: block.kind),
            "text": block.text,
            "answer": present(block.answer, empty: "Ответ ещё не добавлен."),
            "solution": "Решение приложения отсутствует."
        ])
        return write(prompt)
    }

    static func write(_ prompt: String) -> Bool {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        return NSPasteboard.general.setString(prompt, forType: .string)
        #else
        UIPasteboard.general.string = prompt
        return true
        #endif
    }

    private static func present(_ value: String, empty: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? empty : value
    }

    private static func title(for kind: MaterialBlockKind) -> String {
        switch kind {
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
}

struct MaterialPromptSettings: View {
    @AppStorage(MaterialPrompt.storageKey) private var template = MaterialPrompt.defaultTemplate
    @State private var draft = ""

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Шаблон для ChatGPT")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Text("Поля: {{subject}}, {{topic}}, {{kind}}, {{text}}, {{answer}}, {{solution}}.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                TextEditor(text: $draft)
                    .font(.system(.body, design: .monospaced))
                    .frame(minHeight: 140)
                    .accessibilityLabel("Текст шаблона")
                HStack {
                    Button("По умолчанию") { draft = MaterialPrompt.defaultTemplate }
                    Spacer()
                    Button("Сохранить") { template = draft }
                        .disabled(draft == template || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding()
        }
        .onAppear { draft = template }
    }
}
