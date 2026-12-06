import XCTest
@testable import SharedCatalog

final class ShopCatalogProductImagesTests: XCTestCase {
    private let product = CatalogProduct(id: "bb-hat", shopID: "shop", seriesID: "series",
        name: "BB帽", category: "小物", images: ["group-photo"])

    func testGalleryLabelsWhiteAndNavyUsingTheImageBindingsInGalleryOrder() {
        let dress = CatalogProduct(id: "product-8daba3fb", shopID: "shop", seriesID: "series",
            name: "满绣罩纱JSK", category: "JSK", images: ["asset-72fab5814750", "asset-5a39fb0f65e5"])
        let variants = [
            CatalogProductVariant(id: "navy", productID: dress.id, color: "绀色", size: "S",
                                  imageAssetID: "asset-5a39fb0f65e5"),
            CatalogProductVariant(id: "white-m", productID: dress.id, color: "白色", size: "M",
                                  imageAssetID: "asset-72fab5814750"),
            CatalogProductVariant(id: "white-s", productID: dress.id, color: "白色", size: "S",
                                  imageAssetID: "asset-72fab5814750")
        ]
        let gallery = ShopCatalogProductImages.gallery(product: dress, variants: variants, asset: { _ in nil })
        XCTAssertEqual(gallery.map(\.reference), dress.images)
        XCTAssertEqual(gallery.map(\.colorLabel), ["白色", "绀色"])
    }

    func testGalleryMatchesMediaAliasesAndHidesAmbiguousLabels() {
        var product = product
        product.images = ["group-photo", "navy-alias", "unbound"]
        let variants = [
            CatalogProductVariant(id: "white-group", productID: product.id, color: "白色", imageAssetID: "group-photo"),
            CatalogProductVariant(id: "navy-group", productID: product.id, color: "绀色", imageAssetID: "group-photo"),
            CatalogProductVariant(id: "navy", productID: product.id, color: "绀色", imageAssetID: "navy-photo")
        ]
        func asset(_ id: String) -> CatalogAsset? {
            guard ["navy-alias", "navy-photo"].contains(id) else { return nil }
            return CatalogAsset(id: id, type: .productImage, originalURL: "",
                                mediaKey: String(repeating: "a", count: 64))
        }
        XCTAssertEqual(ShopCatalogProductImages.gallery(product: product, variants: variants, asset: asset)
            .map(\.colorLabel), [nil, "绀色", nil])
        XCTAssertEqual(ShopCatalogProductImages.gallery(product: product, variants: [variants[0]], asset: asset)
            .map(\.colorLabel), ["白色", "白色", "白色"])
    }

    func testEveryColorCanUseExplicitlySharedGroupPhoto() {
        let variants = ["粉色", "黄色", "蓝色"].map {
            CatalogProductVariant(id: $0, productID: product.id, color: $0, imageAssetID: "group-photo")
        }
        for color in ["粉色", "黄色", "蓝色"] {
            XCTAssertEqual(ShopCatalogProductImages.references(product: product, variants: variants,
                selectedColor: color, asset: { _ in nil }), ["group-photo"])
        }
    }

    func testSharedCanonicalAliasesRemainSelectedButExclusiveOtherColorDoesNot() {
        var product = product
        product.images = ["blue-only", "shared-alias", "detail"]
        let variants = [
            CatalogProductVariant(id: "pink", productID: product.id, color: "粉色", imageAssetID: "shared"),
            CatalogProductVariant(id: "blue", productID: product.id, color: "蓝色", imageAssetID: "shared-alias"),
            CatalogProductVariant(id: "blue-2", productID: product.id, color: "蓝色", imageAssetID: "blue-only"),
            CatalogProductVariant(id: "unbound", productID: product.id, color: "绿色")]
        let key = String(repeating: "a", count: 64)
        func asset(_ id: String) -> CatalogAsset? {
            guard ["shared", "shared-alias"].contains(id) else { return nil }
            return CatalogAsset(id: id, type: .productImage, originalURL: "", mediaKey: key)
        }
        XCTAssertEqual(ShopCatalogProductImages.references(product: product, variants: variants,
            selectedColor: " 粉色 ", asset: asset), ["shared", "detail"])
        XCTAssertEqual(ShopCatalogProductImages.references(product: product, variants: variants,
            selectedColor: "绿色", asset: asset), ["detail"])
        XCTAssertTrue(ShopCatalogProductImages.references(product: product, variants: variants,
            selectedColor: "不存在的配色", asset: asset).isEmpty)
    }
}
