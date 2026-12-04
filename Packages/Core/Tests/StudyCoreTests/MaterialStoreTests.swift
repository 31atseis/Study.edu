import CoreData
import Testing
@testable import StudyCore

struct MaterialStoreTests {
    @Test @MainActor
    func migratesStageOneSQLiteAndPreservesEventsAndSubjects() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("Study.sqlite")
        let subjectID = UUID()

        do {
            let coordinator = NSPersistentStoreCoordinator(managedObjectModel: StudySchema.makeModel(version: 1))
            _ = try coordinator.addPersistentStore(ofType: NSSQLiteStoreType, configurationName: nil, at: url)
            let context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
            context.persistentStoreCoordinator = coordinator
            let subject = SubjectRecord(entity: try #require(coordinator.managedObjectModel.entitiesByName["Subject"]), insertInto: context)
            subject.id = subjectID
            subject.apply(SubjectDraft(name: "Экзамен"))
            subject.position = 0
            let marker = MetadataRecord(entity: try #require(coordinator.managedObjectModel.entitiesByName["Metadata"]), insertInto: context)
            marker.key = "starterSubjectsAdded"
            let event = EventRecord(entity: try #require(coordinator.managedObjectModel.entitiesByName["StudyEvent"]), insertInto: context)
            try event.apply(StudyEvent(category: "subjects", level: "info", message: "Создан предмет"))
            try context.save()
        }

        let store = try StudyStore(storeURL: url)
        #expect(try store.subjects().map(\.id) == [subjectID])
        #expect(try store.events().first?.message == "Создан предмет")
        let material = makeMaterial(subjectID: subjectID)
        try store.saveMaterial(material)
        let reopened = try StudyStore(storeURL: url)
        #expect(try reopened.material(id: material.id)?.blocks == material.blocks)
        #expect(try reopened.material(id: material.id)?.original == material.original)
    }

    @Test
    func filtersMaterialBySubjectAndRejectsStaleEdits() throws {
        let store = try StudyStore(inMemory: true)
        let subjects = try store.subjects()
        var material = makeMaterial(subjectID: subjects[0].id)
        var second = material.blocks[0]
        second.id = UUID()
        second.subjectID = subjects[1].id
        second.kind = .ticket
        second.relatedBlockIDs = [material.blocks[0].id]
        material.blocks.append(second)
        var saved = try store.saveMaterial(material)

        #expect(try store.materialSummaries(subjectID: subjects[1].id).first?.blocks == [second])
        #expect(try store.materialSummaries(subjectID: subjects[2].id).isEmpty)
        #expect(throws: StudyStoreError.subjectContainsMaterials) { try store.deleteSubject(id: subjects[0].id) }
        saved.blocks[0].topic = "Векторы"
        try store.saveMaterial(saved)
        #expect(throws: StudyStoreError.materialChanged) { try store.saveMaterial(saved) }
        #expect(try store.material(id: material.id)?.blocks[0].topic == "Векторы")
    }

    @Test @MainActor
    func migratesStageTwoWithOriginalFilesAndPersistsTrainingState() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("Study.sqlite")
        var material = makeMaterial(subjectID: UUID())
        material.original = Data(repeating: 0xAD, count: 2 * 1024 * 1024)

        do {
            let coordinator = NSPersistentStoreCoordinator(managedObjectModel: StudySchema.makeModel(version: 2))
            _ = try coordinator.addPersistentStore(ofType: NSSQLiteStoreType, configurationName: nil, at: url)
            let context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
            context.persistentStoreCoordinator = coordinator
            let entities = coordinator.managedObjectModel.entitiesByName
            let file = MaterialRecord(entity: try #require(entities["Material"]), insertInto: context)
            file.id = material.id
            file.filename = material.filename
            file.kind = material.kind.rawValue
            file.pageCount = Int64(material.pageCount)
            file.revision = 1
            file.original = material.original

            let block = try #require(material.blocks.first)
            let record = MaterialBlockRecord(entity: try #require(entities["MaterialBlock"]), insertInto: context)
            record.id = block.id
            record.materialID = file.id
            record.subjectID = block.subjectID
            record.position = 0
            record.payload = try JSONEncoder().encode(block)
            try context.save()
        }

        do {
            let store = try StudyStore(storeURL: url)
            #expect(try store.material(id: material.id)?.original == material.original)
            #expect(try store.material(id: material.id)?.blocks == material.blocks)
            try store.updateFeature("training-test", default: [String: Int]()) { $0["hints"] = 2 }
            #expect(throws: StudyStoreError.materialChanged) {
                try store.updateFeature("training-test", default: [String: Int]()) { value in
                    value["hints"] = 4
                    throw StudyStoreError.materialChanged
                }
            }
        }

        let reopened = try StudyStore(storeURL: url)
        #expect(try reopened.feature("training-test", default: [String: Int]()) == ["hints": 2])
        #expect(try reopened.material(id: material.id)?.original == material.original)
    }

    private func makeMaterial(subjectID: UUID) -> Material {
        let region = MaterialRegion(x: 0.1, y: 0.3, width: 0.75, height: 0.2)
        let block = MaterialBlock(
            text: "Определение 1. Вектор", kind: .definition, confidence: 0.65,
            needsReview: true, anchors: [MaterialAnchor(page: 1, region: region)], subjectID: subjectID
        )
        return Material(filename: "Лекция.pdf", kind: .pdf, pageCount: 1, original: Data([1, 2, 3]), blocks: [block])
    }
}
