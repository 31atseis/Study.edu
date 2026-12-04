import DesignSystem
import DevConsole
import StudyCore
import SwiftUI

@MainActor
final class SubjectWorkspace: ObservableObject {
    static let didChange = Notification.Name("Study.subjectsDidChange")

    let store: StudyStore
    let logger: StudyLogger
    @Published private(set) var subjects: [Subject] = []

    init(store: StudyStore) {
        self.store = store
        logger = StudyLogger(store: store)
    }

    func reload() throws {
        do {
            subjects = try store.subjects()
        } catch {
            recordStorageFailure(error, action: "загрузка предметов")
            throw error
        }
    }

    func subject(withID id: UUID) -> Subject? {
        subjects.first { $0.id == id }
    }

    func save(_ draft: SubjectDraft, id: UUID?) throws {
        do {
            if let id {
                let subject = try store.updateSubject(id: id, draft: draft)
                if let index = subjects.firstIndex(where: { $0.id == subject.id }) {
                    subjects[index] = subject
                }
                recordSubjectChange("Предмет обновлён", id: id)
            } else {
                let subject = try store.createSubject(draft)
                subjects.append(subject)
                recordSubjectChange("Предмет создан", id: subject.id)
            }
        } catch {
            recordStorageFailure(error, action: "сохранение предмета")
            throw error
        }
    }

    func delete(_ subject: Subject) throws {
        do {
            try store.deleteSubject(id: subject.id)
            subjects.removeAll { $0.id == subject.id }
            recordSubjectChange("Предмет удалён", id: subject.id)
        } catch {
            recordStorageFailure(error, action: "удаление предмета")
            throw error
        }
    }

    func canMove(_ subject: Subject, by offset: Int) -> Bool {
        guard let index = subjects.firstIndex(where: { $0.id == subject.id }) else { return false }
        return subjects.indices.contains(index + offset)
    }

    func move(_ subject: Subject, by offset: Int) throws {
        guard let index = subjects.firstIndex(where: { $0.id == subject.id }),
              subjects.indices.contains(index + offset) else { return }

        var reordered = subjects
        let moved = reordered.remove(at: index)
        reordered.insert(moved, at: index + offset)
        do {
            try store.reorderSubjects(reordered.map(\.id))
            subjects = reordered
            recordSubjectChange("Порядок предметов изменён", id: subject.id)
        } catch {
            recordStorageFailure(error, action: "изменение порядка предметов")
            throw error
        }
    }

    private func recordSubjectChange(_ message: String, id: UUID) {
        logger.record(category: .subjects, message: message, details: ["id": id.uuidString])
        NotificationCenter.default.post(name: Self.didChange, object: self)
    }

    private func recordStorageFailure(_ error: Error, action: String) {
        logger.record(
            category: .storage,
            level: .error,
            message: "Действие с хранилищем завершилось ошибкой",
            details: ["действие": action, "ошибка": error.localizedDescription]
        )
    }
}

extension SubjectColor {
    var tint: StudyTint {
        switch self {
        case .coral: return .coral
        case .amber: return .amber
        case .lime: return .lime
        case .teal: return .teal
        case .sky: return .sky
        case .indigo: return .indigo
        case .violet: return .violet
        case .rose: return .rose
        }
    }

    var label: String {
        switch self {
        case .coral: return "Коралловый"
        case .amber: return "Янтарный"
        case .lime: return "Лаймовый"
        case .teal: return "Бирюзовый"
        case .sky: return "Голубой"
        case .indigo: return "Индиго"
        case .violet: return "Фиолетовый"
        case .rose: return "Розовый"
        }
    }
}
