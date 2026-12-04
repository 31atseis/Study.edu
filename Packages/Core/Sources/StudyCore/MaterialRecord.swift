import CoreData

@objc(StudyMaterialRecord)
final class MaterialRecord: NSManagedObject {
    @NSManaged var id: UUID
    @NSManaged var filename: String
    @NSManaged var kind: String
    @NSManaged var pageCount: Int64
    @NSManaged var revision: Int64
    @NSManaged var original: Data

    func summary(blocks: [MaterialBlock]) throws -> MaterialSummary {
        guard let fileKind = MaterialFileKind(rawValue: kind) else {
            throw StudyStoreError.invalidMaterial
        }
        return MaterialSummary(id: id, filename: filename, kind: fileKind, pageCount: Int(pageCount), blocks: blocks)
    }

    func material(blocks: [MaterialBlock]) throws -> Material {
        let summary = try summary(blocks: blocks)
        var material = Material(
            id: id, filename: filename, kind: summary.kind,
            pageCount: summary.pageCount, original: original, blocks: blocks
        )
        material.revision = revision
        return material
    }
}

@objc(StudyMaterialBlockRecord)
final class MaterialBlockRecord: NSManagedObject {
    @NSManaged var id: UUID
    @NSManaged var materialID: UUID
    @NSManaged var subjectID: UUID
    @NSManaged var position: Int64
    @NSManaged var payload: Data
}
