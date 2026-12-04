import Foundation
import StudyCore
import Testing

struct StudyStoreTests {
    @Test
    func createsEditsAndDeletesSubject() throws {
        let store = try StudyStore(inMemory: true)
        let initial = try store.subjects()

        let created = try store.createSubject(.init(name: "  Физика \n", icon: "atom", color: .sky))
        #expect(created.name == "Физика")
        #expect(created.icon == "atom")
        #expect(created.color == .sky)
        #expect(try store.subjects() == initial + [created])

        var draft = SubjectDraft(subject: created)
        draft.name = "Механика"
        draft.icon = "gear"
        draft.color = .lime
        let edited = try store.updateSubject(id: created.id, draft: draft)

        #expect(edited.id == created.id)
        #expect(edited.name == "Механика")
        #expect(edited.icon == "gear")
        #expect(edited.color == .lime)
        #expect(try store.subjects() == initial + [edited])

        try store.deleteSubject(id: created.id)
        #expect(try store.subjects() == initial)
        #expect(throws: StudyStoreError.subjectNotFound) {
            try store.deleteSubject(id: created.id)
        }
    }

    @Test
    func rejectsInvalidEditsAndPermutationsWithoutChangingSubjects() throws {
        let store = try StudyStore(inMemory: true)
        let initial = try store.subjects()
        let subject = try #require(initial.first)
        let ids = initial.map(\.id)

        #expect(throws: StudyStoreError.emptySubjectName) {
            try store.createSubject(.init(name: " \n "))
        }
        #expect(throws: StudyStoreError.emptySubjectIcon) {
            try store.updateSubject(id: subject.id, draft: .init(name: "Физика", icon: " "))
        }

        for invalidIDs in [Array(ids.dropLast()), [subject.id] + ids.dropLast(), [UUID()] + ids.dropFirst()] {
            #expect(throws: StudyStoreError.invalidSubjectOrder) {
                try store.reorderSubjects(invalidIDs)
            }
        }
        #expect(try store.subjects() == initial)
    }

    @Test
    func reorderedSubjectsAndLogsPersistAfterSQLiteReopens() throws {
        try withTemporaryStore { database in
            let older = event(at: 100)
            let newer = event(at: 200)
            let savedOrder = try saveSubjectsAndEvents(at: database, events: [newer, older])

            let reopened = try StudyStore(storeURL: database)
            #expect(try reopened.subjects() == savedOrder)
            #expect(try reopened.events() == [newer, older])
        }
    }

    @Test
    func starterSubjectsAreSeededOnceEvenWhenAllAreDeleted() throws {
        try withTemporaryStore { database in
            let starterIDs = try removeStarterSubjects(at: database)
            let reopened = try StudyStore(storeURL: database)
            #expect(starterIDs.count == 8)
            #expect(try reopened.subjects().isEmpty)

            let newSubject = try reopened.createSubject(.init(name: "Свой предмет"))
            #expect(!starterIDs.contains(newSubject.id))
            #expect(try reopened.subjects() == [newSubject])
        }
    }

    @Test
    func retryingEventDoesNotDuplicateOrReplaceIt() throws {
        let store = try StudyStore(inMemory: true)
        let original = event(at: 100)
        let retry = StudyEvent(id: original.id, category: "app", level: "info", message: "Повтор")

        try store.appendEvent(original)
        try store.appendEvent(retry)

        #expect(try store.events() == [original])
    }

    @Test
    func openingInvalidDatabaseLeavesFileIntact() throws {
        try withTemporaryStore { database in
            let existingContents = Data("Сторонние данные".utf8)
            try existingContents.write(to: database)

            #expect(throws: (any Error).self) {
                try StudyStore(storeURL: database)
            }
            #expect(try Data(contentsOf: database) == existingContents)
        }
    }

    private func saveSubjectsAndEvents(at database: URL, events: [StudyEvent]) throws -> [Subject] {
        let store = try StudyStore(storeURL: database)
        let original = try store.subjects()
        let userSubject = try store.createSubject(.init(name: "Физика", icon: "atom", color: .sky))
        let reordered = [userSubject] + original.reversed()
        try store.reorderSubjects(reordered.map(\.id))
        for event in events {
            try store.appendEvent(event)
        }
        return reordered
    }

    private func removeStarterSubjects(at database: URL) throws -> Set<UUID> {
        let store = try StudyStore(storeURL: database)
        let subjects = try store.subjects()
        #expect(subjects.count == 8)
        #expect(Set(subjects.map(\.name)).count == 8)
        for subject in subjects {
            try store.deleteSubject(id: subject.id)
        }
        return Set(subjects.map(\.id))
    }

    private func event(at time: TimeInterval) -> StudyEvent {
        StudyEvent(
            timestamp: Date(timeIntervalSince1970: time),
            category: "subjects",
            level: "info",
            message: "Предмет обновлён",
            details: ["name": "Алгебра"]
        )
    }

    private func withTemporaryStore(_ test: (URL) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        try test(directory.appendingPathComponent("Study.sqlite"))
    }
}

extension StudyStoreTests {
    @Test
    func backupRestoresSubjectsAndFeatureDataAndPreservesPreviousState() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }

        let source = try StudyStore(inMemory: true)
        let target = try StudyStore(storeURL: directory.appendingPathComponent("Study.sqlite"))
        let before = try target.subjects()
        let recovery = directory.appendingPathComponent("recovery.json")
        let subject = try source.createSubject(.init(name: "Резервная копия"))
        let block = MaterialBlock(text: "Определение", kind: .definition,
                                  anchors: [.init(page: 1, region: nil)], subjectID: subject.id)
        let material = try source.saveMaterial(.init(
            filename: "Source.pdf", kind: .pdf, pageCount: 1,
            original: Data(repeating: 0xAD, count: 2 * 1024 * 1024), blocks: [block]
        ))
        let event = StudyEvent(category: "backup", level: "info", message: "Тест")
        try source.appendEvent(event)
        try source.updateFeature("test.progress", default: [Int]()) { $0 = [1, 2, 3] }
        let archive = try source.exportBackup()

        #expect(throws: (any Error).self) {
            try target.restoreBackup(Data(archive.dropLast()), recoveryURL: recovery)
        }
        #expect(try target.subjects() == before)
        #expect(!FileManager.default.fileExists(atPath: recovery.path))

        let compared = try target.exportBackup()
        #expect(try target.exportBackup() == compared)
        let added = try target.createSubject(.init(name: "После сравнения"))
        #expect(throws: (any Error).self) {
            try target.restoreBackup(archive, recoveryURL: recovery, matching: compared)
        }
        #expect(try target.subjects() == before + [added])
        #expect(!FileManager.default.fileExists(atPath: recovery.path))
        try target.deleteSubject(id: added.id)

        try target.restoreBackup(archive, recoveryURL: recovery, matching: compared)
        #expect(try target.subjects() == source.subjects())
        #expect(try target.material(id: material.id) == material)
        #expect(try target.events() == [event])
        #expect(try target.feature("test.progress", default: [Int]()) == [1, 2, 3])

        try target.restoreBackup(
            Data(contentsOf: recovery),
            recoveryURL: directory.appendingPathComponent("undo.json")
        )
        #expect(try target.subjects() == before)
        #expect(try target.feature("test.progress", default: [Int]()).isEmpty)
        #expect(try target.material(id: material.id) == nil)
        #expect(try target.events().isEmpty)
    }
}
