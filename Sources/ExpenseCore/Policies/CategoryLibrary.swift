import Foundation

public enum CategoryNameError: Error, Equatable, Sendable, CustomStringConvertible {
    case empty
    case tooLong(maximum: Int)
    case duplicate

    public var description: String {
        switch self {
        case .empty: return "The name can't be empty."
        case .tooLong(let maximum): return "The name can be at most \(maximum) characters."
        case .duplicate: return "Another active category already has this name."
        }
    }
}

/// Name rules for categories (requirements 2.3 and 2.4).
public enum CategoryNameValidator {
    public static let maximumLength = 30

    /// Accepts a name when its trimmed length is 1 through 30 characters (grapheme clusters)
    /// and no other *active* category has the same name ignoring letter case. Returns the
    /// trimmed name on success.
    public static func validate(
        _ proposed: String,
        among categories: [CategorySnapshot],
        excluding id: UUID? = nil
    ) -> Result<String, CategoryNameError> {
        let trimmed = proposed.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return .failure(.empty) }
        if trimmed.count > maximumLength { return .failure(.tooLong(maximum: maximumLength)) }
        let key = TextNormalizer.categoryName(trimmed)
        let clash = categories.contains { $0.isActive && $0.id != id && TextNormalizer.categoryName($0.name) == key }
        return clash ? .failure(.duplicate) : .success(trimmed)
    }
}

public enum CategoryLibraryError: Error, Equatable, Sendable {
    case invalidName(CategoryNameError)
    case unknownCategory
}

/// The set of categories as an immutable value. Every mutation returns a new library, so a
/// rejected change leaves the original untouched by construction.
public struct CategoryLibrary: Equatable, Sendable {
    public let categories: [CategorySnapshot]

    public init(categories: [CategorySnapshot]) {
        self.categories = categories
    }

    /// The built-in categories, all active.
    public static var seeded: CategoryLibrary { CategoryLibrary(categories: CategoryCatalog.builtIn) }

    public var activeCategories: [CategorySnapshot] { categories.filter(\.isActive) }
    public var activeCategoryIDs: Set<UUID> { Set(activeCategories.map(\.id)) }

    public func category(id: UUID) -> CategorySnapshot? { categories.first { $0.id == id } }

    /// Adds a custom category as active (requirement 2.2).
    public func adding(name: String, symbolName: String, colorToken: String,
                       id: UUID = UUID()) -> Result<CategoryLibrary, CategoryLibraryError> {
        switch CategoryNameValidator.validate(name, among: categories) {
        case .failure(let error): return .failure(.invalidName(error))
        case .success(let valid):
            let created = CategorySnapshot(id: id, name: valid, symbolName: symbolName, colorToken: colorToken)
            return .success(CategoryLibrary(categories: categories + [created]))
        }
    }

    /// Renames a category, keeping its identity (requirement 2.5).
    public func renaming(id: UUID, to name: String) -> Result<CategoryLibrary, CategoryLibraryError> {
        guard let index = categories.firstIndex(where: { $0.id == id }) else { return .failure(.unknownCategory) }
        // An archived category does not compete for names until it is restored.
        let validation = categories[index].isActive
            ? CategoryNameValidator.validate(name, among: categories, excluding: id)
            : CategoryNameValidator.validate(name, among: categories.filter { $0.id != id }, excluding: nil)
        switch validation {
        case .failure(let error): return .failure(.invalidName(error))
        case .success(let valid):
            var updated = categories
            updated[index].name = valid
            return .success(CategoryLibrary(categories: updated))
        }
    }

    /// Archives a category. Quick-set protection is enforced by `QuickSetPolicy`.
    public func archiving(id: UUID) -> Result<CategoryLibrary, CategoryLibraryError> {
        guard let index = categories.firstIndex(where: { $0.id == id }) else { return .failure(.unknownCategory) }
        var updated = categories
        updated[index].isArchived = true
        return .success(CategoryLibrary(categories: updated))
    }

    /// Restores an archived category (requirement 2.7). Fails if an active category now has its name.
    public func restoring(id: UUID) -> Result<CategoryLibrary, CategoryLibraryError> {
        guard let index = categories.firstIndex(where: { $0.id == id }) else { return .failure(.unknownCategory) }
        if categories[index].isActive { return .success(self) }
        if case .failure(let error) = CategoryNameValidator.validate(categories[index].name, among: categories, excluding: id) {
            return .failure(.invalidName(error))
        }
        var updated = categories
        updated[index].isArchived = false
        return .success(CategoryLibrary(categories: updated))
    }
}
