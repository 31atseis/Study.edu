import StudyCore
import SwiftUI

public struct DevConsoleView: View {
    private struct Failure: Identifiable {
        let id = UUID()
        let message: String
    }

    private let store: StudyStore
    @State private var events: [StudyEvent] = []
    @State private var selectedEvent: StudyEvent?
    @State private var document: EventDocument?
    @State private var exporting = false
    @State private var failure: Failure?

    public init(store: StudyStore) {
        self.store = store
    }

    public var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if let event = selectedEvent {
                eventDetails(event)
            } else if events.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "list.bullet.rectangle")
                        .font(.largeTitle)
                        .accessibilityHidden(true)
                    Text("Журнал пуст")
                }
                .foregroundColor(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(events) { event in
                    Button {
                        selectedEvent = event
                    } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(event.message)
                                Text("\(categoryTitle(event.category)) · \(levelTitle(event.level))")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer(minLength: 0)
                            Text(event.timestamp, style: .time)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .padding(.vertical, 5)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
        }
        .frame(minHeight: 340)
        #if os(macOS)
        .frame(minWidth: 480, idealWidth: 640, idealHeight: 480)
        #endif
        .onAppear(perform: refresh)
        .fileExporter(
            isPresented: $exporting,
            document: document,
            contentType: .json,
            defaultFilename: "Study-Events"
        ) { result in
            if case let .failure(error) = result {
                showError(error, operation: "Не удалось экспортировать журнал")
            }
        }
        .alert(item: $failure) { failure in
            Alert(title: Text("Журнал событий"), message: Text(failure.message))
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Консоль разработчика")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 16) {
                Button(action: refresh) {
                    Label("Обновить", systemImage: "arrow.clockwise")
                }
                Button(action: export) {
                    Label("Экспорт JSON", systemImage: "square.and.arrow.up")
                }
                .disabled(events.isEmpty)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
    }

    private func eventDetails(_ event: StudyEvent) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Button {
                    selectedEvent = nil
                } label: {
                    Label("К событиям", systemImage: "chevron.backward")
                }
                Text(event.message)
                    .font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Text("\(categoryTitle(event.category)) · \(levelTitle(event.level))")
                    .foregroundColor(.secondary)
                Text(event.timestamp, style: .date)
                Text(event.timestamp, style: .time)
                ForEach(event.details.keys.sorted(), id: \.self) { key in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(key).font(.caption).foregroundColor(.secondary)
                        Text(event.details[key] ?? "")
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
    }

    private func refresh() {
        do {
            events = try store.events()
        } catch {
            showError(error, operation: "Не удалось прочитать журнал")
        }
    }

    private func export() {
        do {
            document = try EventDocument(events: store.events())
            exporting = true
        } catch {
            showError(error, operation: "Не удалось подготовить журнал")
        }
    }

    private func showError(_ error: Error, operation: String) {
        failure = Failure(message: error.localizedDescription)
        StudyLogger(store: store).record(
            category: .console, level: .error, message: operation,
            details: ["Ошибка": error.localizedDescription]
        )
    }

    private func categoryTitle(_ category: String) -> String {
        switch category {
        case "lifecycle": return "Приложение"
        case "subjects": return "Предметы"
        case "storage": return "Хранилище"
        case "importing": return "Импорт"
        case "console": return "Консоль"
        default: return category
        }
    }

    private func levelTitle(_ level: String) -> String {
        switch level {
        case "debug": return "Отладка"
        case "info": return "Информация"
        case "warning": return "Предупреждение"
        case "error": return "Ошибка"
        default: return level
        }
    }
}
