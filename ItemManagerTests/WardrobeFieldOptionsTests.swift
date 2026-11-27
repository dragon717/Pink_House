import SwiftData
import XCTest
@testable import ItemManager

@MainActor
final class WardrobeFieldOptionsTests: XCTestCase {
    func testRenamingAndDeletingEachFieldPersistsAllMatchingValues() async throws {
        let container = try makeContainer()
        let context = container.mainContext
        let dress = Clothing(name: "连衣裙", colors: "粉, 粉,粉蓝,玫红", sizes: "M,XL", length: "常规", accessories: "蝴蝶结,腰带")
        let archivedDress = Clothing(name: "回收站裙装", colors: "粉", sizes: "M", length: "常规", accessories: "蝴蝶结")
        archivedDress.deletedAt = Date()
        let accessory = AccessoryItem(name: "蝴蝶结", price: 20)
        dress.accessoryItems = [accessory]
        context.insert(dress)
        context.insert(archivedDress)
        try context.save()
        let previousUpdate = dress.updatedAt

        let cases: [(ClothingField, String, String, String, String)] = [
            (.colors, "粉", "玫红", "玫红,粉蓝", "粉蓝"),
            (.sizes, "M", "L", "L,XL", "XL"),
            (.length, "常规", "标准款", "标准款", ""),
            (.accessories, "蝴蝶结", "领结", "领结,腰带", "腰带"),
        ]
        for (field, original, renamed, expectedAfterRename, expectedAfterDelete) in cases {
            let renamedSuggestions = try WardrobeFieldOptions.update(original, with: renamed, field: field,
                                                                     suggestions: .init(), context: context)
            XCTAssertEqual(dress[keyPath: field.optionKeyPath], expectedAfterRename)
            XCTAssertEqual(archivedDress[keyPath: field.optionKeyPath], renamed)
            _ = try WardrobeFieldOptions.update(renamed, with: nil, field: field,
                                                 suggestions: renamedSuggestions, context: context)
            XCTAssertEqual(dress[keyPath: field.optionKeyPath], expectedAfterDelete)
            XCTAssertEqual(archivedDress[keyPath: field.optionKeyPath], "")
        }

        let fetched = try ModelContext(container).fetch(FetchDescriptor<Clothing>())
        let saved = try XCTUnwrap(fetched.first { $0.id == dress.id })
        XCTAssertEqual(saved.colors, "粉蓝")
        XCTAssertEqual(saved.sizes, "XL")
        XCTAssertEqual(saved.length, "")
        XCTAssertEqual(saved.accessories, "腰带")
        XCTAssertGreaterThan(saved.updatedAt, previousUpdate)
        XCTAssertEqual(saved.lastModified, saved.updatedAt)
        XCTAssertEqual(saved.accessoryItems?.first?.name, "蝴蝶结")
        XCTAssertEqual(saved.accessoryItems?.first?.price, 20)
    }

    func testAccessorySuggestionsCanBeRenamedAndRemovedWithoutDeletingItem() async throws {
        let container = try makeContainer()
        let context = container.mainContext
        let accessory = Clothing(name: "Pink Bow", types: "小物")
        context.insert(accessory)
        try context.save()

        let renamed = try WardrobeFieldOptions.update("PINK BOW", with: "粉色发夹", field: .accessories,
                                                      suggestions: .init(), context: context)
        let restored = try XCTUnwrap(WardrobeAccessorySuggestions(rawValue: renamed.rawValue))
        XCTAssertEqual(restored.options(for: accessory), ["粉色发夹"])

        let removed = try WardrobeFieldOptions.update("粉色发夹", with: nil, field: .accessories,
                                                       suggestions: restored, context: context)
        XCTAssertEqual(WardrobeAccessorySuggestions(rawValue: removed.rawValue)?.options(for: accessory), [])
        XCTAssertEqual(try context.fetch(FetchDescriptor<Clothing>()).map(\.name), ["Pink Bow"])
        XCTAssertNil(accessory.deletedAt)
    }

    private func makeContainer() throws -> ModelContainer {
        try ModelContainer(for: Clothing.self, CutoutItem.self,
                           configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
    }
}
