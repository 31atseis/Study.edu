import Foundation
import StudyCore
import Testing
@testable import DevConsole

struct DevConsoleTests {
    @Test
    func loggerPersistsStructuredEventAndExportsJSON() throws {
        let store = try StudyStore(inMemory: true)
        StudyLogger(store: store).record(
            category: .subjects, level: .warning, message: "Предмет обновлён",
            details: ["Изменение": "цвет"]
        )

        let events = try store.events()
        #expect(events.count == 1)
        let event = try #require(events.first)
        #expect(event.category == "subjects")
        #expect(event.level == "warning")
        #expect(event.message == "Предмет обновлён")
        #expect(event.details == ["Изменение": "цвет"])

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let exported = try #require(decoder.decode([StudyEvent].self, from: EventExport.encode(events)).first)
        #expect(exported.id == event.id)
        #expect(exported.details == event.details)
        #expect(exported.category == event.category)
        #expect(abs(exported.timestamp.timeIntervalSince(event.timestamp)) < 1)
    }
}
