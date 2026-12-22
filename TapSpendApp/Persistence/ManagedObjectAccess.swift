import CoreData
import Foundation

/// Typed reads over key-value access, since the records are plain `NSManagedObject`s.
extension NSManagedObject {
    func uuid(_ key: String) -> UUID? { value(forKey: key) as? UUID }
    func string(_ key: String) -> String? { value(forKey: key) as? String }
    func date(_ key: String) -> Date? { value(forKey: key) as? Date }
    func bool(_ key: String) -> Bool { (value(forKey: key) as? NSNumber)?.boolValue ?? false }
    func int(_ key: String) -> Int { (value(forKey: key) as? NSNumber)?.intValue ?? 0 }
}

/// Small fetch helpers shared by the store, seeding and repository code.
enum StoreFetch {
    static func all(_ entity: String, in context: NSManagedObjectContext,
                    where predicate: NSPredicate? = nil,
                    sortedBy sort: [NSSortDescriptor] = []) throws -> [NSManagedObject] {
        let request = NSFetchRequest<NSManagedObject>(entityName: entity)
        request.predicate = predicate
        request.sortDescriptors = sort
        return try context.fetch(request)
    }

    static func first(_ entity: String, in context: NSManagedObjectContext,
                      where predicate: NSPredicate) throws -> NSManagedObject? {
        let request = NSFetchRequest<NSManagedObject>(entityName: entity)
        request.predicate = predicate
        request.fetchLimit = 1
        return try context.fetch(request).first
    }

    static func count(_ entity: String, in context: NSManagedObjectContext,
                      where predicate: NSPredicate? = nil) throws -> Int {
        let request = NSFetchRequest<NSManagedObject>(entityName: entity)
        request.predicate = predicate
        return try context.count(for: request)
    }

    /// How many records of `entity` hold each value of a UUID attribute, in one grouped query.
    /// Records without a value are not counted.
    static func countsByUUID(_ entity: String, groupedBy key: String,
                             in context: NSManagedObjectContext) throws -> [UUID: Int] {
        let countKey = "recordCount"
        let count = NSExpressionDescription()
        count.name = countKey
        count.expression = NSExpression(forFunction: "count:", arguments: [NSExpression(forKeyPath: key)])
        count.expressionResultType = .integer64AttributeType
        let request = NSFetchRequest<NSDictionary>(entityName: entity)
        request.resultType = .dictionaryResultType
        request.predicate = NSPredicate(format: "%K != nil", key)
        request.propertiesToGroupBy = [key]
        request.propertiesToFetch = [key, count]
        var counts: [UUID: Int] = [:]
        for row in try context.fetch(request) {
            guard let id = row[key] as? UUID, let number = row[countKey] as? NSNumber else { continue }
            counts[id] = number.intValue
        }
        return counts
    }
    static func insert(_ entity: String, in context: NSManagedObjectContext,
                       values: [String: Any?]) -> NSManagedObject {
        let object = NSEntityDescription.insertNewObject(forEntityName: entity, into: context)
        for (key, value) in values { object.setValue(value, forKey: key) }
        return object
    }
}
