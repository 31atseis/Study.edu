import DesignSystem
import StudyCore
import SwiftUI

struct SubjectEditor: View {
    private static let icons = [
        Icon(symbol: "book.fill", label: "Книга"),
        Icon(symbol: "function", label: "Функция"),
        Icon(symbol: "square.grid.2x2.fill", label: "Сетка"),
        Icon(symbol: "tablecells", label: "Таблица"),
        Icon(symbol: "terminal.fill", label: "Терминал"),
        Icon(symbol: "arrow.triangle.swap", label: "Обмен"),
        Icon(symbol: "character.bubble.fill", label: "Язык"),
        Icon(symbol: "lock.shield.fill", label: "Защита"),
        Icon(symbol: "headphones", label: "Наушники"),
        Icon(symbol: "globe", label: "Глобус"),
        Icon(symbol: "bolt.fill", label: "Молния"),
        Icon(symbol: "music.note", label: "Музыка")
    ]

    private let title: String
    private let action: String
    private let onSave: (SubjectDraft) throws -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.presentationMode) private var presentation
    @State private var draft: SubjectDraft
    @State private var failure: String?

    init(subject: Subject?, onSave: @escaping (SubjectDraft) throws -> Void) {
        title = subject == nil ? "Новый предмет" : "Редактировать предмет"
        action = subject == nil ? "Создать" : "Сохранить"
        self.onSave = onSave
        _draft = State(initialValue: subject.map(SubjectDraft.init(subject:)) ?? SubjectDraft())
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: StudyTheme.cardPadding) {
                    HStack(spacing: StudyTheme.rowSpacing) {
                        StudyBadge(symbol: draft.icon, tint: draft.color.tint, size: .large)
                        Text(title)
                            .font(StudyTheme.sectionTitle)
                            .accessibilityAddTraits(.isHeader)
                    }
                    .studySectionHeader(tint: draft.color.tint)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Название").font(.headline)
                        TextField("Например, Теория вероятностей", text: $draft.name)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                            .accessibilityLabel("Название предмета")
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Иконка").font(.headline)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 46), spacing: 8)], spacing: 8) {
                            ForEach(Self.icons) { icon in
                                choice(label: icon.label, selected: icon.id == draft.icon) {
                                    draft.icon = icon.id
                                } content: {
                                    Image(systemName: icon.id)
                                        .font(.body.weight(.medium))
                                }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Цвет").font(.headline)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 46), spacing: 8)], spacing: 8) {
                            ForEach(SubjectColor.allCases) { color in
                                choice(label: color.label, selected: color == draft.color) {
                                    draft.color = color
                                } content: {
                                    Circle().fill(color.tint.color).frame(width: 23, height: 23)
                                }
                            }
                        }
                    }

                    if let failure {
                        Text(failure)
                            .font(.callout)
                            .foregroundColor(.primary)
                            .accessibilityLabel("Ошибка сохранения. \(failure)")
                    }
                }
                .padding(StudyTheme.cardPadding)
            }

            Divider()

            HStack {
                Button("Отмена", action: dismiss)
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button(action, action: save)
                    .buttonStyle(StudyPrimaryAction())
                    .keyboardShortcut(.defaultAction)
                    .disabled(draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(StudyTheme.cardPadding)
        }
        .background(StudyTheme.panel(for: colorScheme))
        #if os(macOS)
        .frame(minWidth: 400, idealWidth: 440, minHeight: 450, idealHeight: 485)
        #endif
    }

    private func choice<Content: View>(
        label: String,
        selected: Bool,
        action: @escaping () -> Void,
        @ViewBuilder content: () -> Content
    ) -> some View {
        Button(action: action) {
            content()
                .frame(minWidth: 44, minHeight: 44)
                .background(RoundedRectangle(cornerRadius: 10).fill(StudyTheme.canvas(for: colorScheme)))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(StudyTheme.accent(for: colorScheme), lineWidth: selected ? 2 : 0)
                )
                .overlay(
                    Group {
                        if selected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.caption2.weight(.bold))
                                .foregroundColor(StudyTheme.accent(for: colorScheme))
                                .padding(3)
                        }
                    },
                    alignment: .topTrailing
                )
        }
        .buttonStyle(PlainButtonStyle())
        .accessibilityLabel(label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func save() {
        do {
            try onSave(draft)
            dismiss()
        } catch {
            failure = error.localizedDescription
        }
    }

    private func dismiss() {
        presentation.wrappedValue.dismiss()
    }

    private struct Icon: Identifiable {
        let symbol: String
        let label: String
        var id: String { symbol }
    }
}
