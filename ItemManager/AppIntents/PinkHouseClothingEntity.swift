import AppIntents
import SwiftData

struct PinkHouseClothingEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Garment"
    static let defaultQuery = PinkHouseClothingQuery()

    let id: UUID
    @Property(title: "Name") var name: String
    @Property(title: "Brand") var brand: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            subtitle: brand.isEmpty ? nil : "\(brand)"
        )
    }

    @MainActor init(_ clothing: Clothing) {
        id = clothing.id
        name = clothing.name
        brand = clothing.brand?.name ?? ""
    }
}

struct PinkHouseClothingQuery: EntityStringQuery {
    @MainActor func entities(for identifiers: [UUID]) async throws -> [PinkHouseClothingEntity] {
        try lookup(identifiers)
    }

    @MainActor func entities(matching string: String) async throws -> [PinkHouseClothingEntity] {
        let key = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return [] }
        return try search(key)
    }

    @MainActor func lookup(_ identifiers: [UUID]) throws -> [PinkHouseClothingEntity] {
        guard !identifiers.isEmpty else { return [] }
        try PinkHouseIntentAccess.require(.wardrobe)
        let context = try Self.readContext()
        var descriptor = FetchDescriptor<Clothing>(predicate: #Predicate {
            $0.deletedAt == nil && identifiers.contains($0.id)
        })
        descriptor.relationshipKeyPathsForPrefetching = [\Clothing.brand]
        let garments = try context.fetch(descriptor).map(PinkHouseClothingEntity.init)
        let byID = Dictionary(garments.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return identifiers.compactMap { byID[$0] }
    }

    @MainActor func search(_ key: String) throws -> [PinkHouseClothingEntity] {
        try PinkHouseIntentAccess.require(.wardrobe)
        return try Self.search(key, in: Self.readContext())
    }

    @MainActor static func search(_ key: String, in context: ModelContext) throws -> [PinkHouseClothingEntity] {
        var descriptor = FetchDescriptor<Clothing>(
            predicate: #Predicate {
                $0.deletedAt == nil && ($0.name.localizedStandardContains(key)
                    || $0.brand?.name.localizedStandardContains(key) == true)
            },
            sortBy: [SortDescriptor(\Clothing.createdAt, order: .reverse)]
        )
        descriptor.fetchLimit = 50
        descriptor.relationshipKeyPathsForPrefetching = [\Clothing.brand]
        return try context.fetch(descriptor).map(PinkHouseClothingEntity.init)
    }

    @MainActor static func unpaid(in context: ModelContext) throws -> [PinkHouseClothingEntity] {
        let kind = WealthSavingEntryKind.finalPayment.rawValue
        let payments = try context.fetch(FetchDescriptor<WealthSavingEntry>(predicate: #Predicate {
            $0.entryKind == kind && $0.voidedAt == nil
        }))
        let paidByID = Dictionary(grouping: payments, by: \.clothingID)
        var descriptor = FetchDescriptor<Clothing>(
            predicate: #Predicate { $0.isDepositPlan && $0.deletedAt == nil },
            sortBy: [SortDescriptor(\Clothing.finalPaymentDate), SortDescriptor(\Clothing.createdAt, order: .reverse)]
        )
        descriptor.relationshipKeyPathsForPrefetching = [\Clothing.brand, \Clothing.accessoryItems]
        var seen = Set<UUID>()
        return try context.fetch(descriptor).compactMap { clothing in
            guard WealthSavingLedger.remainingFinalPaymentAmount(
                for: clothing, entries: paidByID[clothing.id] ?? []
            ) > 0, seen.insert(clothing.id).inserted else { return nil }
            return PinkHouseClothingEntity(clothing)
        }
    }

    @MainActor static func readContext() throws -> ModelContext {
        guard !SwiftDataMigrationManager.shared.isMigrating else { throw PinkHouseIntentError.storeUnavailable }
        let context = ModelContext(SharedPersistence.shared.sharedModelContainer)
        context.autosaveEnabled = false
        return context
    }
}
