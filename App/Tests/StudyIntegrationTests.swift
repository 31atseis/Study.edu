import DevConsole
import StudyCore
import Testing

struct StudyIntegrationTests {
    @Test
    func creatingAndReorderingSubjectsWithPersistentJournal() throws {
        let store = try StudyStore(inMemory: true)
        let subject = try store.createSubject(SubjectDraft(name: "Экзамен", icon: "book.fill", color: .violet))
        let remainingIDs = try store.subjects().map(\.id).filter { $0 != subject.id }
        try store.reorderSubjects([subject.id] + remainingIDs)
        StudyLogger(store: store).record(category: .subjects, message: "Предмет создан", details: ["ID": subject.id.uuidString])

        #expect(try store.subjects().first == subject)
        #expect(try store.events().first?.details["ID"] == subject.id.uuidString)
    }
}
