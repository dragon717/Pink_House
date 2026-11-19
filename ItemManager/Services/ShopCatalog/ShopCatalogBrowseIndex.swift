import Foundation

/// 和合并后的目录一起替换，滚动新卡片时只读取本商品、本款式的数据。
struct ShopCatalogBrowseIndex {
    struct CardGroup: Identifiable {
        let category: String
        let baseName: String
        let products: [CatalogProduct]
        var id: String { "\(category)|\(baseName)" }
    }

    struct MenuSection: Identifiable {
        let id: String
        let count: Int
        let groups: [CardGroup]
    }

    private nonisolated struct Design: Hashable {
        let series: String
        let key: String
        init(_ p: CatalogProduct) {
            series = p.seriesID
            key = ShopCatalogSameDesignGrouper.designKey(of: p)
        }
    }

    let productsBySeries: [String: [CatalogProduct]]
    let firstProduct: [String: CatalogProduct]
    let liveProduct: [String: CatalogProduct]
    let events: [String: [CatalogSaleEvent]]
    let variants: [String: [CatalogProductVariant]]
    let assets: [String: CatalogAsset]
    let seriesByShop: [String: [CatalogSeries]]
    let sizeRuns: [String: [String]]
    let prices: [String: CatalogPriceArchive]
    let seriesDates: [String: [Date]]
    let shopDates: [String: [Date]]
    private let designProducts: [Design: [CatalogProduct]]
    private let designCharts: [Design: [CatalogSizeChart]]

    init(_ catalog: ShopCatalog?, published: ShopCatalog? = nil) {
        let products = catalog?.products ?? []
        let live = products.filter { $0.archivedAt == nil }
        firstProduct = Dictionary(products.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        liveProduct = Dictionary(live.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        variants = Dictionary(grouping: catalog?.variants ?? [], by: \.productID)
        events = Dictionary(grouping: catalog?.saleEvents ?? [], by: \.productID)
        assets = Dictionary((catalog?.assets ?? []).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let variantSizes = catalog.map(ShopCatalogSizeChartSharing.variantSizesByProduct) ?? [:]
        designProducts = Dictionary(grouping: products, by: Design.init)
        var charts: [Design: [CatalogSizeChart]] = [:]
        for chart in catalog?.sizeCharts ?? [] {
            if let product = firstProduct[chart.productID] { charts[Design(product), default: []].append(chart) }
        }
        designCharts = charts
        var runs: [String: [String]] = [:]
        for (design, colors) in designProducts {
            let chart = charts[design].flatMap { rows in
                ShopCatalogSizeChartSharing.canonicalChart(for: colors[0], among: colors, charts: rows)
            }
            let shared = ShopCatalogSizeChartSharing.sizeLabels(of: chart)
            let fallback = colors.lazy.compactMap { variantSizes[$0.id] }.first ?? []
            for color in colors where firstProduct[color.id].map(Design.init) == design {
                runs[color.id] = shared.isEmpty ? variantSizes[color.id] ?? fallback : shared
            }
        }
        sizeRuns = runs
        var archives: [String: CatalogPriceArchive] = [:]
        for (id, history) in events {
            archives[id] = CatalogPriceArchive(events: history, correction: firstProduct[id]?.priceCorrection)
        }
        for (id, product) in firstProduct where archives[id] == nil {
            if let correction = product.priceCorrection {
                archives[id] = CatalogPriceArchive(events: [], correction: correction)
            }
        }
        prices = archives
        let publishedBySeries = Dictionary(grouping: published?.products ?? [], by: \.seriesID)
        productsBySeries = Dictionary(grouping: live, by: \.seriesID).mapValues { rows in
            let overrides = Dictionary((publishedBySeries[rows[0].seriesID] ?? []).map { ($0.id, $0) },
                                       uniquingKeysWith: { _, last in last })
            return CatalogProductOrdering.ordered(rows.map { product in
                guard let override = overrides[product.id] else { return product }
                var copy = product
                copy.displayOrder = override.displayOrder
                return copy
            })
        }
        seriesByShop = Dictionary(grouping: (catalog?.series ?? []).filter { $0.archivedAt == nil }, by: \.shopID)
            .mapValues { rows in rows.sorted {
                let left = $0.year ?? .min, right = $1.year ?? .min
                return left == right ? $0.id < $1.id : left > right
            } }
        var byShop: [String: [Date]] = [:], bySeries: [String: [Date]] = [:]
        for event in catalog?.saleEvents ?? [] {
            guard let date = event.startAt, let product = liveProduct[event.productID] else { continue }
            byShop[product.shopID, default: []].append(date)
            bySeries[product.seriesID, default: []].append(date)
        }
        shopDates = byShop.mapValues { $0.sorted() }
        seriesDates = bySeries.mapValues { $0.sorted() }
    }

    func menuSections(seriesID: String) -> [MenuSection] {
        // productsBySeries 已按发布顺序排列，同品类连续。保留同款首次出现的位置。
        let products = productsBySeries[seriesID] ?? []
        var categories: [String] = []
        var byCategory: [String: [CatalogProduct]] = [:]
        for product in products {
            if byCategory[product.category] == nil { categories.append(product.category) }
            byCategory[product.category, default: []].append(product)
        }
        return categories.map { category in
            let items = byCategory[category] ?? []
            var designs: [String] = []
            var groups: [String: [CatalogProduct]] = [:]
            for item in items {
                let name = ShopCatalogSameDesignGrouper.designName(of: item)
                if groups[name] == nil { designs.append(name) }
                groups[name, default: []].append(item)
            }
            return MenuSection(id: category, count: items.count, groups: designs.map {
                CardGroup(category: category, baseName: $0, products: groups[$0] ?? [])
            })
        }
    }

    func siblings(of product: CatalogProduct) -> [CatalogProduct] { designProducts[Design(product)] ?? [] }
    func charts(for product: CatalogProduct) -> [CatalogSizeChart] { designCharts[Design(product)] ?? [] }

    static func latest(_ dates: [Date]?, through now: Date) -> Date? {
        guard let dates else { return nil }
        var lower = 0, upper = dates.count
        while lower < upper {
            let mid = lower + (upper - lower) / 2
            if dates[mid] <= now { lower = mid + 1 } else { upper = mid }
        }
        return lower == 0 ? nil : dates[lower - 1]
    }
}
