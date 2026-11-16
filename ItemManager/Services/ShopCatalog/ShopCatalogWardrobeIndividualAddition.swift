import Foundation

nonisolated struct ShopCatalogWardrobeColorChoice: Hashable, Sendable {
    let productID: String
    let color: String?

    static func options(for product: CatalogProduct, colors: [String]) -> [Self] {
        let colors = colors.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        if colors.isEmpty {
            return [Self(productID: product.id,
                         color: ShopCatalogColorPresentation.derivedLabel(forName: product.name))]
        }
        return colors.map { Self(productID: product.id, color: $0) }
    }
}

/// 一次确认、一批保存；每个勾选配色（包括小物）均生成独立衣橱记录。
struct ShopCatalogWardrobeIndividualAddition: Identifiable {
    let id = UUID()
    let productIDs: [String]

    init(productIDs: [String]) {
        var seen = Set<String>()
        self.productIDs = productIDs.filter { seen.insert($0).inserted }
    }

    @MainActor
    func makeDrafts(selections: [ShopCatalogWardrobeDraftBuilder.Selection],
                    store: ShopCatalogStore, note: String = "") throws
        -> [(draft: ClothingEditDraft, selection: ShopCatalogWardrobeDraftBuilder.Selection)] {
        guard !productIDs.isEmpty else { throw ShopCatalogWardrobeError.emptySelection }
        let selectionsByProduct = Dictionary(grouping: selections, by: \.productID)
        return try productIDs.flatMap { id in
            guard let choices = selectionsByProduct[id] else {
                throw ShopCatalogWardrobeError.productNotFound(id)
            }
            var seen = Set<String?>()
            return try choices.filter { seen.insert($0.color).inserted }.map { selection in
                guard let draft = ShopCatalogWardrobeDraftBuilder.makeDraft(selection: selection, store: store)
                else { throw ShopCatalogWardrobeError.productNotFound(id) }
                return (draft.with(note: note), selection)
            }
        }
    }
}
