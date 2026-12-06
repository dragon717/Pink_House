import SwiftUI

/// 所有商品在同一页选好，一次确认后分别保存为独立衣物。
struct ShopCatalogWardrobeIndividualAdditionView: View {
    let addition: ShopCatalogWardrobeIndividualAddition
    @ObservedObject var store: ShopCatalogStore
    let priceChoices: [ShopCatalogWardrobeColorChoice: ShopCatalogCardPriceChoice]
    let colorChoices: [ShopCatalogWardrobeColorChoice]
    let sizeByColorChoice: [ShopCatalogWardrobeColorChoice: String]
    let onProductsAdded: ([String]) -> Void

    var body: some View {
        NavigationStack {
            ShopCatalogWardrobeMergeView(
                selectedProductIDs: addition.productIDs,
                priceChoices: priceChoices,
                colorChoices: colorChoices,
                sizeByColorChoice: sizeByColorChoice,
                store: store,
                saveIndividually: true
            ) { _ in
                onProductsAdded(addition.productIDs)
            }
        }
    }
}
