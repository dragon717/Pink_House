import Foundation

/// 入橱与全目录检查共用配色选图规则。多种配色可以明确绑定同一张合照。
public enum ShopCatalogProductImages {
    public struct GalleryImage {
        public let reference: String
        public let colorLabel: String?
    }

    public static func gallery(product: CatalogProduct, variants: [CatalogProductVariant],
                               asset: (String) -> CatalogAsset?) -> [GalleryImage] {
        let variants = variants.filter { $0.productID == product.id }
        let colors = Set(variants.compactMap { CatalogVariantColorGrouping.normalizedColor($0.color) })
        let fallback: String? = if colors.isEmpty {
            ShopCatalogColorPresentation.derivedLabel(forName: product.name)
        } else {
            colors.count == 1 ? colors.first : nil
        }

        var colorsByImage: [String: Set<String>] = [:]
        for variant in variants {
            guard let image = CatalogVariantColorGrouping.normalizedColor(variant.imageAssetID),
                  let color = CatalogVariantColorGrouping.normalizedColor(variant.color) else { continue }
            colorsByImage[identity(image, asset: asset), default: []].insert(color)
        }

        var seen = Set<String>()
        let images = references(product: product, variants: variants, selectedColor: nil, asset: asset)
        return images.compactMap { image in
            guard let reference = CatalogVariantColorGrouping.normalizedColor(image) else { return nil }
            let key = identity(reference, asset: asset)
            guard seen.insert(key).inserted else { return nil }
            // 多个配色共用一张图时，显示其中任意一个都会误导。
            let color = if let boundColors = colorsByImage[key] {
                boundColors.count == 1 ? boundColors.first : nil
            } else {
                fallback
            }
            return GalleryImage(reference: reference, colorLabel: color)
        }
    }

    private static func identity(_ reference: String, asset: (String) -> CatalogAsset?) -> String {
        let source = ShopCatalogImageSource.resolve(reference, asset: asset)
        return source.mediaKey.map { "media/" + $0 } ?? source.references.first ?? reference
    }

    public static func references(product: CatalogProduct, variants: [CatalogProductVariant],
                                  selectedColor: String?, asset: (String) -> CatalogAsset?) -> [String] {
        func colorKey(_ value: String?) -> String? {
            CatalogVariantColorGrouping.normalizedColor(value)?
                .folding(options: [.caseInsensitive, .widthInsensitive], locale: nil)
        }
        let variants = variants.filter { $0.productID == product.id }
        guard let selected = colorKey(selectedColor) else {
            return product.images.isEmpty ? variants.compactMap(\.imageAssetID) : product.images
        }
        let colors = Set(variants.compactMap { colorKey($0.color) })
        guard colors.isEmpty || colors.contains(selected) else { return [] }
        let matching = variants.filter { colorKey($0.color) == selected }
            .compactMap { CatalogVariantColorGrouping.normalizedColor($0.imageAssetID) }
        let matchingImages = Set(matching.map { identity($0, asset: asset) })
        let otherImages = Set(variants.filter {
            colorKey($0.color).map { $0 != selected } ?? false
        }.compactMap { CatalogVariantColorGrouping.normalizedColor($0.imageAssetID) }.map { identity($0, asset: asset) })
        var seen = Set<String>()
        return (matching + product.images).filter {
            let key = identity($0, asset: asset)
            // 所选颜色的明确绑定优先；仅属于其它配色的图才排除。
            return (matchingImages.contains(key) || !otherImages.contains(key)) && seen.insert(key).inserted
        }
    }
}
