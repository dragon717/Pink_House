import SwiftData
import XCTest
@testable import ItemManager

@MainActor
final class PinkHouseClothingIntentQueryTests: XCTestCase {
    func testSearchMatchesNamesAndBrandsWithoutReturningDeletedRecords() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let byName = Clothing(name: "Rose Garden")
        let byBrand = Clothing(name: "Moon Dress", brand: Brand(name: "Rosé Studio"))
        let deleted = Clothing(name: "Rose Deleted")
        deleted.deletedAt = .now
        let unrelated = Clothing(name: "Cloud")
        [byName, byBrand, deleted, unrelated].forEach { context.insert($0) }
        try context.save()

        let names = try PinkHouseClothingQuery.search("rose", in: context)
        XCTAssertEqual(Set(names.map(\.id)), Set([byName.id, byBrand.id]))
        XCTAssertEqual(names.first(where: { $0.id == byBrand.id })?.brand, "Rosé Studio")
    }

    func testUnpaidUsesLedgerAndExcludesDeletedAndFullPaymentReservations() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let partial = Clothing(name: "Partial", balance: 100, isDepositPlan: true)
        let paid = Clothing(name: "Paid", balance: 100, isDepositPlan: true)
        let full = Clothing(name: "Full", deposit: 100, isDepositPlan: true)
        let deleted = Clothing(name: "Deleted", balance: 100, isDepositPlan: true)
        deleted.deletedAt = .now
        [partial, paid, full, deleted].forEach { context.insert($0) }

        let voided = WealthSavingEntry(amount: 60, clothingID: partial.id, entryKind: .finalPayment)
        voided.voidedAt = .now
        context.insert(voided)
        context.insert(WealthSavingEntry(amount: 40, clothingID: partial.id, entryKind: .finalPayment))
        context.insert(WealthSavingEntry(amount: 100, clothingID: paid.id, entryKind: .finalPayment))
        try context.save()

        XCTAssertEqual(try PinkHouseClothingQuery.unpaid(in: context).map(\.id), [partial.id])
        XCTAssertTrue(paid.isDepositPlan, "A read must not reconcile or write back the wardrobe record.")
    }

    private func makeContainer() throws -> ModelContainer {
        try ModelContainer(for: Clothing.self, WealthSavingEntry.self,
                           configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
    }
}
