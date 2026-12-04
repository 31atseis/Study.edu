import CoreData

public enum StudyStoreError: LocalizedError, Equatable {
    case emptySubjectName
    case emptySubjectIcon
    case subjectNotFound
    case invalidSubjectOrder
    case invalidStoredColor
    case invalidMaterial
    case unsupportedStoreVersion
    case materialChanged
    case subjectContainsMaterials

    public var errorDescription: String? {
        switch self {
        case .emptySubjectName: return "Введите название предмета."
        case .emptySubjectIcon: return "Выберите иконку предмета."
        case .subjectNotFound: return "Предмет больше не существует."
        case .invalidSubjectOrder: return "Список предметов изменился. Обновите список и повторите."
        case .invalidStoredColor: return "Не удалось прочитать цвет предмета."
        case .invalidMaterial: return "Проверьте текст, предметы и страницы материала."
        case .unsupportedStoreVersion: return "Эта версия Study не поддерживает формат хранилища."
        case .materialChanged: return "Материал уже изменился. Откройте его заново."
        case .subjectContainsMaterials: return "Сначала перенесите сохранённые блоки этого предмета в другой предмет."
        }
    }
}

public final class StudyStore: StudyEventStore {
    private static let seededKey = "starterSubjectsAdded"
    private let context: NSManagedObjectContext

    public init(inMemory: Bool = false, storeURL: URL? = nil) throws {
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: StudySchema.makeModel())

        if inMemory {
            _ = try coordinator.addPersistentStore(ofType: NSInMemoryStoreType, configurationName: nil, at: nil)
        } else {
            let url = try storeURL ?? Self.defaultStoreURL()
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try StudyStoreMigration.migrateIfNeeded(at: url, coordinator: coordinator)
            _ = try coordinator.addPersistentStore(
                ofType: NSSQLiteStoreType,
                configurationName: nil,
                at: url,
                options: [
                    NSMigratePersistentStoresAutomaticallyOption: true,
                    NSInferMappingModelAutomaticallyOption: true
                ]
            )
        }

        context = NSManagedObjectContext(concurrencyType: .privateQueueConcurrencyType)
        context.persistentStoreCoordinator = coordinator
        try seedSubjects()
    }

    public static func defaultStoreURL() throws -> URL {
        try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        .appendingPathComponent("Study", isDirectory: true)
        .appendingPathComponent("Study.sqlite", isDirectory: false)
    }

    public func subjects() throws -> [Subject] {
        try onContext {
            try subjectRecords().map { try $0.subject() }
        }
    }

    @discardableResult
    public func createSubject(_ draft: SubjectDraft) throws -> Subject {
        let draft = try draft.validated()
        return try transaction {
            let lastPosition = try subjectRecords().last?.position ?? -1
            return try insertSubject(draft, position: lastPosition + 1).subject()
        }
    }

    @discardableResult
    public func updateSubject(id: UUID, draft: SubjectDraft) throws -> Subject {
        let draft = try draft.validated()
        return try transaction {
            let record = try subjectRecord(id: id)
            record.apply(draft)
            return try record.subject()
        }
    }

    public func deleteSubject(id: UUID) throws {
        try transaction {
            let records = try subjectRecords()
            guard let index = records.firstIndex(where: { $0.id == id }) else {
                throw StudyStoreError.subjectNotFound
            }
            let blocks = NSFetchRequest<MaterialBlockRecord>(entityName: "MaterialBlock")
            blocks.predicate = NSPredicate(format: "subjectID == %@", id as NSUUID)
            blocks.fetchLimit = 1
            guard try context.count(for: blocks) == 0 else { throw StudyStoreError.subjectContainsMaterials }
            context.delete(records[index])
            for record in records.dropFirst(index + 1) {
                record.position -= 1
            }
        }
    }

    public func reorderSubjects(_ ids: [UUID]) throws {
        try transaction {
            let records = try subjectRecords()
            let positions = Dictionary(ids.enumerated().map { ($0.element, Int64($0.offset)) },
                                       uniquingKeysWith: { first, _ in first })
            guard records.count == ids.count, Set(positions.keys) == Set(records.map(\.id)) else {
                throw StudyStoreError.invalidSubjectOrder
            }

            for record in records {
                if let position = positions[record.id], record.position != position {
                    record.position = position
                }
            }
        }
    }

    public func appendEvent(_ event: StudyEvent) throws {
        try transaction {
            let request = NSFetchRequest<EventRecord>(entityName: "StudyEvent")
            request.predicate = NSPredicate(format: "id == %@", event.id as NSUUID)
            request.fetchLimit = 1
            if try context.count(for: request) == 0 {
                let record = EventRecord(entity: entity(named: "StudyEvent"), insertInto: context)
                try record.apply(event)
            }
        }
    }

    public func events() throws -> [StudyEvent] {
        try onContext {
            let request = NSFetchRequest<EventRecord>(entityName: "StudyEvent")
            request.sortDescriptors = [NSSortDescriptor(key: "timestamp", ascending: false)]
            return try context.fetch(request).map { try $0.event() }
        }
    }

    private func seedSubjects() throws {
        try transaction {
            let request = NSFetchRequest<MetadataRecord>(entityName: "Metadata")
            request.predicate = NSPredicate(format: "key == %@", Self.seededKey)
            request.fetchLimit = 1
            guard try context.count(for: request) == 0 else { return }

            if try subjectRecords().isEmpty {
                for (index, starter) in SubjectDraft.starters.enumerated() {
                    insertSubject(starter, position: Int64(index))
                }
            }

            let marker = MetadataRecord(entity: entity(named: "Metadata"), insertInto: context)
            marker.key = Self.seededKey
        }
    }

    @discardableResult
    private func insertSubject(_ draft: SubjectDraft, position: Int64) -> SubjectRecord {
        let record = SubjectRecord(entity: entity(named: "Subject"), insertInto: context)
        record.id = UUID()
        record.apply(draft)
        record.position = position
        return record
    }

    private func subjectRecords() throws -> [SubjectRecord] {
        let request = NSFetchRequest<SubjectRecord>(entityName: "Subject")
        request.sortDescriptors = [NSSortDescriptor(key: "position", ascending: true)]
        return try context.fetch(request)
    }

    private func subjectRecord(id: UUID) throws -> SubjectRecord {
        let request = NSFetchRequest<SubjectRecord>(entityName: "Subject")
        request.predicate = NSPredicate(format: "id == %@", id as NSUUID)
        request.fetchLimit = 1

        guard let record = try context.fetch(request).first else {
            throw StudyStoreError.subjectNotFound
        }
        return record
    }

    private func entity(named name: String) -> NSEntityDescription {
        // These names are declared by StudySchema before the context is attached.
        guard let entity = NSEntityDescription.entity(forEntityName: name, in: context) else {
            preconditionFailure("Missing Core Data entity \(name)")
        }
        return entity
    }

    private func transaction<Value>(_ changes: () throws -> Value) throws -> Value {
        try onContext {
            do {
                let value = try changes()
                if context.hasChanges { try context.save() }
                return value
            } catch {
                context.rollback()
                throw error
            }
        }
    }

    private func onContext<Value>(_ operation: () throws -> Value) throws -> Value {
        // The throwing Core Data overload requires macOS 12.
        var result: Result<Value, Error>?
        context.performAndWait {
            result = Result(catching: operation)
        }
        guard let result else {
            preconditionFailure("Core Data did not execute a synchronous context operation")
        }
        return try result.get()
    }
}

extension StudyStore {
    @discardableResult
    public func saveMaterial(_ material: Material) throws -> Material {
        let ids = Set(material.blocks.map(\.id))
        guard !material.original.isEmpty, !material.filename.isEmpty, material.pageCount > 0,
              !ids.isEmpty, ids.count == material.blocks.count,
              material.blocks.allSatisfy({ block in
                  !block.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                      !block.anchors.isEmpty &&
                      block.anchors.allSatisfy { (1...material.pageCount).contains($0.page) }
              }) else {
            throw StudyStoreError.invalidMaterial
        }

        return try transaction {
            let existing = try materialRecord(id: material.id)
            guard (existing?.revision ?? 0) == material.revision else { throw StudyStoreError.materialChanged }
            let subjectIDs = Set(try subjectRecords().map(\.id))
            guard material.blocks.allSatisfy({ subjectIDs.contains($0.subjectID) }) else {
                throw StudyStoreError.subjectNotFound
            }
            let record = existing ?? MaterialRecord(entity: entity(named: "Material"), insertInto: context)
            if existing == nil {
                record.id = material.id
                record.filename = material.filename
                record.kind = material.kind.rawValue
                record.pageCount = Int64(material.pageCount)
                record.original = material.original
            } else if record.pageCount != Int64(material.pageCount) || record.kind != material.kind.rawValue {
                throw StudyStoreError.invalidMaterial
            }
            record.revision = material.revision + 1

            let blocks = try blockRecords(materialID: material.id)
            let byID = Dictionary(uniqueKeysWithValues: blocks.map { ($0.id, $0) })
            for block in blocks where !ids.contains(block.id) { context.delete(block) }
            let encoder = JSONEncoder()
            for (position, block) in material.blocks.enumerated() {
                let item = byID[block.id] ?? MaterialBlockRecord(entity: entity(named: "MaterialBlock"), insertInto: context)
                item.id = block.id
                item.materialID = material.id
                item.subjectID = block.subjectID
                item.position = Int64(position)
                item.payload = try encoder.encode(block)
            }
            return try record.material(blocks: material.blocks)
        }
    }

    public func materialSummaries(subjectID: UUID) throws -> [MaterialSummary] {
        try onContext {
            let request = NSFetchRequest<MaterialBlockRecord>(entityName: "MaterialBlock")
            request.predicate = NSPredicate(format: "subjectID == %@", subjectID as NSUUID)
            request.sortDescriptors = [NSSortDescriptor(key: "position", ascending: true)]
            let decoder = JSONDecoder()
            let grouped = Dictionary(grouping: try context.fetch(request), by: \.materialID)
            guard !grouped.isEmpty else { return [] }
            let materials = NSFetchRequest<MaterialRecord>(entityName: "Material")
            materials.predicate = NSPredicate(format: "id IN %@", grouped.keys.map { $0 as NSUUID })
            materials.sortDescriptors = [NSSortDescriptor(key: "filename", ascending: true)]
            return try context.fetch(materials).map { record in
                let blocks = try (grouped[record.id] ?? []).map { try decoder.decode(MaterialBlock.self, from: $0.payload) }
                return try record.summary(blocks: blocks)
            }
        }
    }

    public func material(id: UUID) throws -> Material? {
        try onContext {
            guard let record = try materialRecord(id: id) else { return nil }
            let decoder = JSONDecoder()
            let blocks = try blockRecords(materialID: id).map { try decoder.decode(MaterialBlock.self, from: $0.payload) }
            return try record.material(blocks: blocks)
        }
    }

    private func materialRecord(id: UUID) throws -> MaterialRecord? {
        let request = NSFetchRequest<MaterialRecord>(entityName: "Material")
        request.predicate = NSPredicate(format: "id == %@", id as NSUUID)
        request.fetchLimit = 1
        return try context.fetch(request).first
    }

    private func blockRecords(materialID: UUID) throws -> [MaterialBlockRecord] {
        let request = NSFetchRequest<MaterialBlockRecord>(entityName: "MaterialBlock")
        request.predicate = NSPredicate(format: "materialID == %@", materialID as NSUUID)
        request.sortDescriptors = [NSSortDescriptor(key: "position", ascending: true)]
        return try context.fetch(request)
    }
}

@objc(StudyFeatureRecord)
final class StudyFeatureRecord: NSManagedObject {
    @NSManaged var key: String
    @NSManaged var payload: Data
}

extension StudyStore {
    public func feature<Value: Decodable>(_ key: String, default defaultValue: @autoclosure () -> Value) throws -> Value {
        try onContext {
            guard let record = try featureRecord(key) else { return defaultValue() }
            return try JSONDecoder().decode(Value.self, from: record.payload)
        }
    }

    @discardableResult
    public func updateFeature<Value: Codable, Result>(
        _ key: String, default defaultValue: @autoclosure () -> Value, _ change: (inout Value) throws -> Result
    ) throws -> Result {
        try transaction {
            let existing = try featureRecord(key)
            var value = try existing.map { try JSONDecoder().decode(Value.self, from: $0.payload) } ?? defaultValue()
            let result = try change(&value)
            let data = try JSONEncoder().encode(value)
            let record = existing ?? StudyFeatureRecord(entity: entity(named: "StudyFeature"), insertInto: context)
            record.key = key
            record.payload = data
            return result
        }
    }

    private func featureRecord(_ key: String) throws -> StudyFeatureRecord? {
        let request = NSFetchRequest<StudyFeatureRecord>(entityName: "StudyFeature")
        request.predicate = NSPredicate(format: "key == %@", key)
        request.fetchLimit = 1
        return try context.fetch(request).first
    }
}

extension StudyStore {
    /// Exports a consistent snapshot, including original documents and opaque feature data.
    public func exportBackup() throws -> Data {
        try onContext { try encodeBackup() }
    }

    /// Replaces the database in one transaction after saving a recovery snapshot.
    public func restoreBackup(_ data: Data, recoveryURL: URL, matching currentBackup: Data? = nil) throws {
        let archive = try JSONDecoder().decode(StudyBackupEnvelope.self, from: data)
        let tables = try archive.validatedTables()
        try transaction {
            guard let model = context.persistentStoreCoordinator?.managedObjectModel,
                  Set(tables.keys) == Set(model.entitiesByName.keys) else {
                throw StudyBackupError.invalidArchive
            }
            let recovery = try encodeBackup()
            if let currentBackup, currentBackup != recovery {
                throw StudyBackupError.localDatabaseChanged
            }
            for (name, rows) in tables {
                let schema = entity(named: name)
                guard let key = schema.uniquenessConstraints.first?.first as? String else {
                    throw StudyBackupError.invalidArchive
                }
                let request = NSFetchRequest<NSManagedObject>(entityName: name)
                var existing = Dictionary(uniqueKeysWithValues: try context.fetch(request).map {
                    (try StudyBackupValue($0.value(forKey: key)), $0)
                })
                var seen = Set<StudyBackupValue>()
                for row in rows {
                    guard Set(row.keys) == Set(schema.attributesByName.keys),
                          let identity = row[key], seen.insert(identity).inserted else {
                        throw StudyBackupError.invalidArchive
                    }
                    let object = existing.removeValue(forKey: identity)
                        ?? NSManagedObject(entity: schema, insertInto: context)
                    for (field, value) in row {
                        guard let attribute = schema.attributesByName[field], value.matches(attribute.attributeType) else {
                            throw StudyBackupError.invalidArchive
                        }
                        object.setValue(value.foundationValue, forKey: field)
                    }
                }
                for object in existing.values { context.delete(object) }
            }
            try recovery.write(to: recoveryURL, options: .atomic)
        }
    }

    private func encodeBackup() throws -> Data {
        guard let model = context.persistentStoreCoordinator?.managedObjectModel else {
            throw StudyBackupError.invalidArchive
        }
        var tables: StudyBackupEnvelope.Tables = [:]
        for (name, schema) in model.entitiesByName {
            let request = NSFetchRequest<NSManagedObject>(entityName: name)
            guard let key = schema.uniquenessConstraints.first?.first as? String else {
                throw StudyBackupError.invalidArchive
            }
            request.sortDescriptors = [NSSortDescriptor(key: key, ascending: true)]
            tables[name] = try context.fetch(request).map { object in
                try schema.attributesByName.mapValues { attribute in
                    try StudyBackupValue(object.value(forKey: attribute.name))
                }
            }
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let payload = try encoder.encode(tables)
        return try encoder.encode(StudyBackupEnvelope(payload: payload))
    }
}
