import XCTest
import SwiftUI
@testable import ItemManager

@MainActor
final class WardrobeStorageSettingsTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suite: String!
    private var settings: WardrobeStorageSettings!

    override func setUpWithError() throws {
        suite = "wardrobe-storage-settings-tests-" + UUID().uuidString
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        settings = WardrobeStorageSettings(defaults: defaults)
    }
    override func tearDownWithError() throws { defaults.removePersistentDomain(forName: suite) }

    func testNewInstallHasFourDefaultDestinationsAndNoSampleInventory() {
        XCTAssertEqual(settings.destinations.map(\.id), ["wardrobe", "shoes", "bags", "accessories"])
        XCTAssertTrue(settings.cabinets.isEmpty)
        XCTAssertTrue(WardrobeStorageInventory.entries(clothings: [], customCabinets: settings.cabinets).isEmpty)
    }

    func testDisplayOrderPersistsAndAcceptsNewCabinetsWithoutChangingTagPriority() async throws {
        let travel = Tag(name: "旅行")
        let hats = Tag(name: "礼帽")
        let first = try settings.saveCabinet(name: "旅行柜", icon: .star, tagID: travel.id)
        let second = try settings.saveCabinet(name: "礼帽柜", icon: .hat, tagID: hats.id)
        let hat = Clothing(name: "出游礼帽", types: "小物")
        hat.tags = [travel, hats]

        let order = [first.id, "accessories", second.id, "wardrobe", "bags", "shoes"]
        settings.setDestinationOrder(order)
        let restored = WardrobeStorageSettings(defaults: defaults)
        XCTAssertEqual(restored.destinations.map(\.id), order)
        XCTAssertEqual(restored.cabinets.map(\.id), [first.customID, second.customID].compactMap { $0 })
        XCTAssertEqual(WardrobeStorageInventory.entries(clothings: [hat], customCabinets: restored.cabinets).first?.storageID, second.id)

        let new = try restored.saveCabinet(name: "包包收藏", icon: .bags)
        try restored.deleteCabinet(id: XCTUnwrap(second.customID))
        XCTAssertEqual(restored.destinations.map(\.id), order.filter { $0 != second.id } + [new.id])

        restored.setDestinationOrder(["shoes", second.id, "shoes", first.id])
        XCTAssertEqual(WardrobeStorageSettings(defaults: defaults).destinations.map(\.id),
                       ["shoes", first.id, "accessories", "wardrobe", "bags", new.id])
    }

    func testItemSortPersistsIndependentlyAndPreservesManualOrderAcrossFilters() async {
        defaults.set(SortOption.priceDesc.rawValue, forKey: "UserPreference_SortOption")
        XCTAssertEqual(settings.itemOrder(for: "shoes").option, .createdAtDesc)
        let items = [Clothing(name: "Z", types: "鞋", price: 90),
                     Clothing(name: "B", types: "鞋", price: 30),
                     Clothing(name: "A", types: "鞋", price: 60)]
        let entries = WardrobeStorageInventory.entries(clothings: items)
        settings.setItemSort(.priceAsc, for: "shoes")
        XCTAssertEqual(settings.itemOrder(for: "shoes").sort(entries).map(\.title), ["B", "A", "Z"])
        settings.setItemSort(.nameAsc, for: "bags")
        settings.setManualItemOrder([entries[2].id, entries[0].id], for: "shoes")

        let reloaded = WardrobeStorageSettings(defaults: defaults)
        XCTAssertEqual(reloaded.itemOrder(for: "shoes").option, .custom)
        XCTAssertEqual(reloaded.itemOrder(for: "bags").option, .nameAsc)
        XCTAssertEqual(reloaded.itemOrder(for: "shoes").sort(entries).map(\.title), ["A", "Z", "B"])
        XCTAssertEqual(reloaded.itemOrder(for: "shoes").sort([entries[1], entries[2]]).map(\.title), ["A", "B"])
        reloaded.setItemSort(.nameDesc, for: "shoes")
        XCTAssertEqual(reloaded.itemOrder(for: "shoes").manualDraft(from: entries).map(\.title), ["A", "Z", "B"])
        XCTAssertEqual(defaults.string(forKey: "UserPreference_SortOption"), SortOption.priceDesc.rawValue)
    }

    func testInlineShoeOrderPreservesHiddenAndNewProducts() async {
        let fullOrder = ["new", "first", "hidden", "second", "third"]
        let draft = ["third", "removed", "first", "second"]
        let merged = WardrobeStorageItemOrder.mergingVisibleOrder(draft, into: fullOrder)
        XCTAssertEqual(merged, ["new", "third", "hidden", "first", "second"])
    }

    func testInlineDragMovesToDistantPositionAndRejectsAnEarlierDrag() async throws {
        let clothings = (1...4).map { Clothing(name: String($0), types: "鞋") }
        let entries = WardrobeStorageInventory.entries(clothings: clothings)
        let draft = WardrobeStorageInlineItemOrder(entries: entries)
        let discarded = draft.session.begin(entries[1].id)
        let active = draft.session.begin(entries[0].id)
        active.suggestedName = "系统生成的预览名称"

        func receive(_ provider: NSItemProvider) async -> String? {
            await withCheckedContinuation { continuation in
                if !draft.session.receiveDrop(from: [provider], completion: { continuation.resume(returning: $0) }) {
                    continuation.resume(returning: nil)
                }
            }
        }
        let rejected = await receive(discarded)
        XCTAssertNil(rejected)
        XCTAssertEqual(draft.entries.map(\.title), ["1", "2", "3", "4"])
        let accepted = await receive(active)
        let source = try XCTUnwrap(accepted)
        draft.move(source, to: entries[3].id)
        XCTAssertEqual(draft.entries.map(\.title), ["2", "3", "4", "1"])
    }

    func testCustomNameIconAndContentsSurviveReload() throws {
        let destination = try settings.saveCabinet(name: "  礼帽柜  ", icon: .hat)
        let id = try XCTUnwrap(destination.customID)
        let itemID = UUID()
        try settings.include(itemID, in: id)
        let restored = WardrobeStorageSettings(defaults: defaults)
        XCTAssertEqual(restored.cabinets.first?.name, "礼帽柜")
        XCTAssertEqual(restored.cabinets.first?.icon, .hat)
        XCTAssertEqual(restored.cabinets.first?.clothingIDs, [itemID])
        XCTAssertEqual(restored.destinations.last?.id, destination.id)
    }

    func testInvalidAndDuplicateNamesDoNotCreateCabinets() throws {
        XCTAssertThrowsError(try settings.saveCabinet(name: " \n ", icon: .hat))
        XCTAssertThrowsError(try settings.saveCabinet(name: String(repeating: "帽", count: 13), icon: .hat))
        XCTAssertThrowsError(try settings.saveCabinet(name: "鞋柜", icon: .shoes))
        _ = try settings.saveCabinet(name: "My Hats", icon: .hat)
        XCTAssertThrowsError(try settings.saveCabinet(name: "ｍｙ ｈａｔｓ", icon: .hat))
        XCTAssertEqual(settings.cabinets.count, 1)
    }

    func testEditingKeepsIdentityAndMembers() throws {
        let first = try settings.saveCabinet(name: "帽子", icon: .star)
        let id = try XCTUnwrap(first.customID)
        let itemID = UUID()
        try settings.include(itemID, in: id)
        let edited = try settings.saveCabinet(id: id, name: "礼帽柜", icon: .hat)
        XCTAssertEqual(edited.id, first.id)
        XCTAssertEqual(settings.cabinets.count, 1)
        XCTAssertEqual(settings.cabinets.first?.clothingIDs, [itemID])
        XCTAssertEqual(edited.icon, .hat)
    }

    func testMovingToAnotherCustomCabinetNeverDuplicatesInventory() throws {
        let first = try settings.saveCabinet(name: "礼帽柜", icon: .hat)
        let second = try settings.saveCabinet(name: "出游柜", icon: .star)
        let hat = Clothing(name: "玫瑰礼帽", types: "小物", imagePaths: ["hat.jpg"], price: 280)
        try settings.include(hat.id, in: XCTUnwrap(first.customID))
        try settings.include(hat.id, in: XCTUnwrap(second.customID))
        let entries = WardrobeStorageInventory.entries(clothings: [hat], customCabinets: settings.cabinets)
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries.first?.storageID, second.id)
        XCTAssertEqual(settings.cabinets.first?.clothingIDs, [])
        XCTAssertEqual(entries.first?.price, 280)
        XCTAssertEqual(hat.imagePaths, ["hat.jpg"])
        try savePriceValidation(entries)
        try settings.setContents([], for: XCTUnwrap(second.customID))
        XCTAssertEqual(WardrobeStorageInventory.entries(clothings: [hat], customCabinets: settings.cabinets).first?.storageID,
                       WardrobeStorageCategory.accessories.rawValue)
    }

    func testMainDressSetStaysInWardrobeEvenIfMembershipContainsItsID() throws {
        let cabinet = try settings.saveCabinet(name: "礼帽柜", icon: .hat)
        let dress = Clothing(name: "JSK＋包＋帽", types: "小物，jSk", accessories: "包,礼帽")
        try settings.include(dress.id, in: XCTUnwrap(cabinet.customID))
        let entries = WardrobeStorageInventory.entries(clothings: [dress], customCabinets: settings.cabinets)
        XCTAssertEqual(entries.first?.storageID, "wardrobe")
        XCTAssertEqual(home([dress], settings.cabinets).ids, [dress.id])
    }

    func testRemovedDefaultCategoriesRemainVisibleUntilUserOrganizesThem() throws {
        let perfume = Clothing(name: "玫瑰香水", types: "美妆", price: 420)
        let doll = Clothing(name: "小熊", types: "生活", price: 380)
        XCTAssertEqual(Set(home([perfume, doll], []).ids), Set([perfume.id, doll.id]))
        let cabinet = try settings.saveCabinet(name: "香水柜", icon: .beauty)
        try settings.include(perfume.id, in: XCTUnwrap(cabinet.customID))
        XCTAssertEqual(home([perfume, doll], settings.cabinets).ids, [doll.id])
        let entries = WardrobeStorageInventory.entries(clothings: [perfume, doll], customCabinets: settings.cabinets)
        XCTAssertEqual(entries.filter { $0.storageID == cabinet.id }.map(\.title), [perfume.name])
        XCTAssertEqual(entries.filter { $0.storageID == "wardrobe" }.map(\.title), [doll.name])
        XCTAssertEqual(entries.count, 2)
    }

    func testDeletedMembersStayExcludedAndNewItemCanBeIncluded() throws {
        let destination = try settings.saveCabinet(name: "袜子柜", icon: .star)
        let id = try XCTUnwrap(destination.customID)
        let deleted = Clothing(name: "旧袜子", types: "小物")
        deleted.isDeleted = true
        let item = Clothing(name: "蕾丝袜", types: "小物", price: 88)
        try settings.setContents([deleted.id], for: id)
        try settings.include(item.id, in: id)
        let entries = WardrobeStorageInventory.entries(clothings: [deleted, item], customCabinets: settings.cabinets)
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries.first?.storageID, destination.id)
        XCTAssertEqual(entries.first?.price, 88)
    }

    func testTagCabinetAutomaticallyTracksExistingAndChangedTags() async throws {
        let hats = Tag(name: "帽子")
        let sameName = Tag(name: "帽子")
        let set = Clothing(name: "带帽子的套装", types: "JSK")
        set.tags = [hats]
        let existing = Clothing(name: "礼帽", types: "小物")
        existing.tags = [hats]
        let later = Clothing(name: "贝雷帽", types: "小物")
        let unrelated = Clothing(name: "另一个标签的帽子", types: "小物")
        unrelated.tags = [sameName]
        let items = [set, existing, later, unrelated]
        XCTAssertEqual(home(items, []).ids, [set.id])

        let cabinet = try settings.saveCabinet(name: "帽子柜", icon: .hat, tagID: hats.id)
        let restored = WardrobeStorageSettings(defaults: defaults)
        XCTAssertEqual(restored.cabinets.first?.tagID, hats.id)
        XCTAssertTrue(home(items, restored.cabinets).ids.isEmpty)
        func members() -> [UUID] {
            WardrobeStorageInventory.entries(clothings: items, customCabinets: restored.cabinets)
                .filter { $0.storageID == cabinet.id }.compactMap { $0.clothing?.id }
        }
        XCTAssertEqual(members(), [set.id, existing.id])

        hats.name = "礼帽"
        later.tags = [hats]
        set.tags = []
        XCTAssertEqual(members(), [existing.id, later.id])
        XCTAssertEqual(home(items, restored.cabinets).ids, [set.id])
    }

    func testTagCabinetsKeepOneDestinationAndRestoreEarlierAssignmentOnDeletion() async throws {
        let hats = Tag(name: "帽子")
        let travel = Tag(name: "旅行")
        let hat = Clothing(name: "旅行帽", types: "小物")
        hat.tags = [hats, travel]
        let manual = try settings.saveCabinet(name: "小物收藏", icon: .accessories)
        try settings.include(hat.id, in: XCTUnwrap(manual.customID))
        let first = try settings.saveCabinet(name: "旅行柜", icon: .star, tagID: travel.id)
        let second = try settings.saveCabinet(name: "帽子柜", icon: .hat, tagID: hats.id)
        XCTAssertThrowsError(try settings.saveCabinet(name: "礼帽柜", icon: .hat, tagID: hats.id))

        func destinations() -> [String] {
            WardrobeStorageInventory.entries(clothings: [hat], customCabinets: settings.cabinets).map(\.storageID)
        }
        XCTAssertEqual(destinations(), [second.id])
        try settings.deleteCabinet(id: XCTUnwrap(second.customID))
        XCTAssertEqual(destinations(), [first.id])
        try settings.deleteCabinet(id: XCTUnwrap(first.customID))
        XCTAssertEqual(destinations(), [manual.id])
    }

    private func home(_ items: [Clothing], _ cabinets: [WardrobeStorageCustomCabinet]) -> WardrobeFilterResult {
        WardrobeFilterEngine.evaluate(WardrobeFilterInput(snapshots: items.map(WardrobeClothingSnapshot.init(clothing:)),
            searchText: "", selectedTagIDs: [], selectedBrandIDs: [], selectedTypes: [], selectedColors: [],
            selectedSizes: [], selectedLengths: [], selectedConditions: [], selectedAccessories: [],
            depositStatusFilterRawValue: "all", sortOptionRawValue: "", storageCabinets: cabinets))
    }

    private func savePriceValidation(_ entries: [WardrobeStorageEntry]) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("pink-house-storage-price-validation")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for showPrice in [true, false] {
            let renderer = ImageRenderer(content: WardrobeStorageItemLabel(entry: try XCTUnwrap(entries.first), showPrice: showPrice)
                .frame(width: 150).padding(24).background(WardrobeStorageArt.cream).colorScheme(.light))
            renderer.scale = 3
            let data = try XCTUnwrap(renderer.uiImage?.pngData())
            try data.write(to: directory.appendingPathComponent(showPrice ? "item-price-visible.png" : "item-price-hidden.png"))
        }
        let icons = ImageRenderer(content: HStack(spacing: 14) {
            ForEach(WardrobeStorageIconKind.allCases) { kind in
                VStack(spacing: 8) {
                    WardrobeStorageIcon(kind: kind, size: 56)
                    Text(kind.title).font(.system(size: 11)).foregroundStyle(WardrobeStorageArt.ink)
                }
            }
        }.padding(20).background(WardrobeStorageArt.cream))
        icons.scale = 3
        try XCTUnwrap(icons.uiImage?.pngData()).write(to: directory.appendingPathComponent("cabinet-icons.png"))
    }
}
