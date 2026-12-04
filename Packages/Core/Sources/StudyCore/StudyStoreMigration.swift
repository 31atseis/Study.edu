import CoreData

enum StudyStoreMigration {
    static func migrateIfNeeded(at url: URL, coordinator: NSPersistentStoreCoordinator) throws {
        let files = FileManager.default
        guard files.fileExists(atPath: url.path) else { return }

        let metadata = try NSPersistentStoreCoordinator.metadataForPersistentStore(
            ofType: NSSQLiteStoreType, at: url, options: [NSReadOnlyPersistentStoreOption: true]
        )
        let destination = coordinator.managedObjectModel
        guard !destination.isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata) else { return }

        let previous = [2, 1].lazy.map { StudySchema.makeModel(version: $0) }
        guard let source = previous.first(where: { $0.isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata) }) else {
            throw StudyStoreError.unsupportedStoreVersion
        }

        let folder = url.deletingLastPathComponent().appendingPathComponent(UUID().uuidString, isDirectory: true)
        try files.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: folder) }

        let temporary = folder.appendingPathComponent(url.lastPathComponent)
        let mapping = try NSMappingModel.inferredMappingModel(forSourceModel: source, destinationModel: destination)
        let migration = NSMigrationManager(sourceModel: source, destinationModel: destination)
        try migration.migrateStore(
            from: url, sourceType: NSSQLiteStoreType, options: [NSReadOnlyPersistentStoreOption: true],
            with: mapping, toDestinationURL: temporary, destinationType: NSSQLiteStoreType, destinationOptions: nil
        )
        try coordinator.replacePersistentStore(
            at: url, destinationOptions: nil,
            withPersistentStoreFrom: temporary, sourceOptions: nil, ofType: NSSQLiteStoreType
        )
    }
}
