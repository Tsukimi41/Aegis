import CoreData
import Foundation
import StoicaCore

enum PersistenceError: LocalizedError {
    case appGroupUnavailable, corruptRecord(String)
    var errorDescription: String? {
        switch self {
        case .appGroupUnavailable: "App Groupの共有領域を開けません。署名とentitlementを確認してください。"
        case .corruptRecord(let key): "保存データ「\(key)」を読み取れません。"
        }
    }
}

@MainActor
final class PersistenceController {
    static let shared = PersistenceController()
    let container: NSPersistentContainer

    private init(inMemory: Bool = false) {
        let model = Self.makeModel()
        container = NSPersistentContainer(name: "Stoica", managedObjectModel: model)
        let description = NSPersistentStoreDescription()
        if inMemory {
            description.url = URL(fileURLWithPath: "/dev/null")
        } else if let group = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: SharedConstants.appGroup
        ) {
            let storeDirectory = group.appendingPathComponent("Database", isDirectory: true)
            try? FileManager.default.createDirectory(at: storeDirectory, withIntermediateDirectories: true)
            description.url = storeDirectory.appendingPathComponent("Stoica.sqlite")
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            var mutableDirectory = storeDirectory
            try? mutableDirectory.setResourceValues(values)
        }
        description.shouldMigrateStoreAutomatically = true
        description.shouldInferMappingModelAutomatically = true
        description.setOption(true as NSNumber, forKey: NSPersistentHistoryTrackingKey)
        container.persistentStoreDescriptions = [description]
        container.loadPersistentStores { _, error in
            if let error { assertionFailure("Core Data store failed: \(error)") }
        }
        container.viewContext.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
        container.viewContext.automaticallyMergesChangesFromParent = true
    }

    func load<T: Decodable>(_ type: T.Type, key: String, fallback: @autoclosure () -> T) throws -> T {
        let request = NSFetchRequest<NSManagedObject>(entityName: "Record")
        request.predicate = NSPredicate(format: "key == %@", key)
        request.fetchLimit = 1
        guard let object = try container.viewContext.fetch(request).first,
              let data = object.value(forKey: "data") as? Data else { return fallback() }
        do { return try JSONDecoder.stoica.decode(type, from: data) }
        catch { throw PersistenceError.corruptRecord(key) }
    }

    func save<T: Encodable>(_ value: T, key: String) throws {
        let context = container.viewContext
        let request = NSFetchRequest<NSManagedObject>(entityName: "Record")
        request.predicate = NSPredicate(format: "key == %@", key)
        request.fetchLimit = 1
        let object = try context.fetch(request).first ?? NSEntityDescription.insertNewObject(forEntityName: "Record", into: context)
        object.setValue(key, forKey: "key")
        object.setValue(try JSONEncoder.stoica.encode(value), forKey: "data")
        object.setValue(Date.now, forKey: "updatedAt")
        if context.hasChanges { try context.save() }
    }

    func save(records: [String: Data]) throws {
        let context = container.viewContext
        try context.performAndWait {
            for (key, data) in records {
                let request = NSFetchRequest<NSManagedObject>(entityName: "Record")
                request.predicate = NSPredicate(format: "key == %@", key)
                request.fetchLimit = 1
                let object = try context.fetch(request).first ??
                    NSEntityDescription.insertNewObject(forEntityName: "Record", into: context)
                object.setValue(key, forKey: "key")
                object.setValue(data, forKey: "data")
                object.setValue(Date.now, forKey: "updatedAt")
            }
            if context.hasChanges { try context.save() }
        }
    }

    func deleteAll() throws {
        let request = NSFetchRequest<NSFetchRequestResult>(entityName: "Record")
        try container.viewContext.execute(NSBatchDeleteRequest(fetchRequest: request))
        container.viewContext.reset()
    }

    private static func makeModel() -> NSManagedObjectModel {
        let model = NSManagedObjectModel()
        let entity = NSEntityDescription()
        entity.name = "Record"
        entity.managedObjectClassName = "NSManagedObject"
        let key = NSAttributeDescription()
        key.name = "key"; key.attributeType = .stringAttributeType; key.isOptional = false
        let data = NSAttributeDescription()
        data.name = "data"; data.attributeType = .binaryDataAttributeType; data.isOptional = false
        data.allowsExternalBinaryDataStorage = true
        let updatedAt = NSAttributeDescription()
        updatedAt.name = "updatedAt"; updatedAt.attributeType = .dateAttributeType; updatedAt.isOptional = false
        entity.properties = [key, data, updatedAt]
        entity.uniquenessConstraints = [["key"]]
        model.entities = [entity]
        return model
    }
}

extension JSONEncoder {
    static var stoica: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }
}
extension JSONDecoder {
    static var stoica: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
