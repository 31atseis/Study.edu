import Foundation

public enum SubjectColor: String, CaseIterable, Identifiable {
    case coral, amber, lime, teal, sky, indigo, violet, rose

    public var id: String { rawValue }
}

public struct Subject: Identifiable, Equatable {
    public let id: UUID
    public let name: String
    public let icon: String
    public let color: SubjectColor
}

public struct SubjectDraft {
    public var name: String
    public var icon: String
    public var color: SubjectColor

    public init(name: String = "", icon: String = "book.fill", color: SubjectColor = .indigo) {
        self.name = name
        self.icon = icon
        self.color = color
    }

    public init(subject: Subject) {
        self.init(name: subject.name, icon: subject.icon, color: subject.color)
    }

    static let starters: [Self] = [
        .init(name: "Математический анализ", icon: "function", color: .violet),
        .init(name: "Дискретная математика", icon: "square.grid.2x2.fill", color: .amber),
        .init(name: "Линейная алгебра", icon: "tablecells", color: .teal),
        .init(name: "Язык C", icon: "terminal.fill", color: .coral),
        .init(name: "Алгоритмы и структуры данных", icon: "arrow.triangle.swap", color: .indigo),
        .init(name: "Английский", icon: "character.bubble.fill", color: .sky),
        .init(name: "Информационная безопасность и CTF", icon: "lock.shield.fill", color: .lime),
        .init(name: "IELTS", icon: "headphones", color: .rose)
    ]

    func validated() throws -> Self {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let icon = icon.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !name.isEmpty else { throw StudyStoreError.emptySubjectName }
        guard !icon.isEmpty else { throw StudyStoreError.emptySubjectIcon }
        return Self(name: name, icon: icon, color: color)
    }
}
