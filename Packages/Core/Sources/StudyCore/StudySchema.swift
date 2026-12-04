import CoreData

enum StudySchema {
    static func makeModel(version: Int = 3) -> NSManagedObjectModel {
        let model = NSManagedObjectModel()
        model.versionIdentifiers = ["Study.v\(version)"]
        model.entities = [
            entity(SubjectRecord.self, name: "Subject", uniqueKey: "id", attributes: [
                attribute("id", .UUIDAttributeType),
                attribute("name", .stringAttributeType),
                attribute("icon", .stringAttributeType),
                attribute("color", .stringAttributeType),
                attribute("position", .integer64AttributeType)
            ]),
            entity(EventRecord.self, name: "StudyEvent", uniqueKey: "id", attributes: [
                attribute("id", .UUIDAttributeType),
                attribute("timestamp", .dateAttributeType),
                attribute("category", .stringAttributeType),
                attribute("level", .stringAttributeType),
                attribute("message", .stringAttributeType),
                attribute("details", .binaryDataAttributeType)
            ]),
            entity(MetadataRecord.self, name: "Metadata", uniqueKey: "key", attributes: [
                attribute("key", .stringAttributeType)
            ])
        ]
        if version >= 2 {
            let original = attribute("original", .binaryDataAttributeType)
            original.allowsExternalBinaryDataStorage = true
            model.entities += [
                entity(MaterialRecord.self, name: "Material", uniqueKey: "id", attributes: [
                    attribute("id", .UUIDAttributeType),
                    attribute("filename", .stringAttributeType),
                    attribute("kind", .stringAttributeType),
                    attribute("pageCount", .integer64AttributeType),
                    attribute("revision", .integer64AttributeType),
                    original
                ]),
                entity(MaterialBlockRecord.self, name: "MaterialBlock", uniqueKey: "id", attributes: [
                    attribute("id", .UUIDAttributeType),
                    attribute("materialID", .UUIDAttributeType),
                    attribute("subjectID", .UUIDAttributeType),
                    attribute("position", .integer64AttributeType),
                    attribute("payload", .binaryDataAttributeType)
                ])
            ]
        }
        if version >= 3 {
            model.entities.append(entity(StudyFeatureRecord.self, name: "StudyFeature", uniqueKey: "key", attributes: [
                attribute("key", .stringAttributeType),
                attribute("payload", .binaryDataAttributeType)
            ]))
        }
        return model
    }

    private static func entity(
        _ record: NSManagedObject.Type,
        name: String,
        uniqueKey: String,
        attributes: [NSAttributeDescription]
    ) -> NSEntityDescription {
        let entity = NSEntityDescription()
        entity.name = name
        entity.managedObjectClassName = NSStringFromClass(record)
        entity.properties = attributes
        entity.uniquenessConstraints = [[uniqueKey]]
        return entity
    }

    private static func attribute(_ name: String, _ type: NSAttributeType) -> NSAttributeDescription {
        let attribute = NSAttributeDescription()
        attribute.name = name
        attribute.attributeType = type
        return attribute
    }
}

@objc(StudySubjectRecord)
final class SubjectRecord: NSManagedObject {
    @NSManaged var id: UUID
    @NSManaged var name: String
    @NSManaged var icon: String
    @NSManaged var color: String
    @NSManaged var position: Int64

    func apply(_ draft: SubjectDraft) {
        name = draft.name
        icon = draft.icon
        color = draft.color.rawValue
    }

    func subject() throws -> Subject {
        guard let storedColor = SubjectColor(rawValue: color) else {
            throw StudyStoreError.invalidStoredColor
        }
        return Subject(id: id, name: name, icon: icon, color: storedColor)
    }
}

@objc(StudyEventRecord)
final class EventRecord: NSManagedObject {
    @NSManaged var id: UUID
    @NSManaged var timestamp: Date
    @NSManaged var category: String
    @NSManaged var level: String
    @NSManaged var message: String
    @NSManaged var details: Data

    func apply(_ event: StudyEvent) throws {
        details = try JSONEncoder().encode(event.details)
        id = event.id
        timestamp = event.timestamp
        category = event.category
        level = event.level
        message = event.message
    }

    func event() throws -> StudyEvent {
        StudyEvent(
            id: id,
            timestamp: timestamp,
            category: category,
            level: level,
            message: message,
            details: try JSONDecoder().decode([String: String].self, from: details)
        )
    }
}

@objc(StudyMetadataRecord)
final class MetadataRecord: NSManagedObject {
    @NSManaged var key: String
}
