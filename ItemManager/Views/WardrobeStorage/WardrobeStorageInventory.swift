import Foundation

/// A read-only projection of the existing wardrobe. No new persisted category or inventory.
nonisolated enum WardrobeStorageCategory: String, CaseIterable, Identifiable, Hashable {
    case wardrobe, shoes, bags, accessories, beauty, lifestyle

    static let defaultCategories: [Self] = [.wardrobe, .shoes, .bags, .accessories]
    private static let typeSeparators = CharacterSet(charactersIn: ",，、;/；|+＋ \n\t")
    private static let garmentTypes: Set<String> = ["jsk", "op", "sk", "blouse", "裙装", "连衣裙", "上衣", "外套", "衬衫", "裙子",
                                                      "内搭", "短袖", "长袖", "开衫", "半裙", "背带裙", "大衣", "斗篷", "南瓜裤", "撑"]
    private static let bagTypes: Set<String> = ["包", "包包", "手提包", "手袋", "肩包", "背包", "挎包", "痛包", "bag", "handbag"]
    private static let accessoryTypes: Set<String> = ["kc", "bnt"]

    var id: String { rawValue }
    var title: String {
        switch self {
        case .wardrobe: return "衣柜"
        case .shoes: return "鞋柜"
        case .bags: return "包包柜"
        case .accessories: return "配饰柜"
        case .beauty: return "美妆柜"
        case .lifestyle: return "生活柜"
        }
    }
    var symbol: String {
        switch self {
        case .wardrobe: return "tshirt"
        case .shoes: return "shoe"
        case .bags: return "handbag"
        case .accessories: return "gift"
        case .beauty: return "sparkles"
        case .lifestyle: return "house"
        }
    }
    var unit: String { self == .shoes ? "双" : self == .bags ? "个" : "件" }
    var shelfHeightRatio: Double {
        switch self {
        case .shoes: return 253.0 / 780
        case .bags, .lifestyle: return 350.0 / 780
        case .beauty: return 330.0 / 780
        case .accessories, .wardrobe: return 300.0 / 780
        }
    }
    var initialTypes: Set<String> {
        switch self {
        case .wardrobe: return []
        case .shoes: return ["鞋"]
        case .bags: return ["包"]
        case .accessories: return ["小物"]
        case .beauty: return ["美妆"]
        case .lifestyle: return ["生活"]
        }
    }

    static func classify(name: String, types: String = "", accessories: String = "",
                         tagNames: [String] = [], fallback: Self = .wardrobe) -> Self {
        let tokens = typeTokens(types)
        // A set belongs to its main garment, even when it also carries 小物 / 包 / KC tags.
        if !garmentTypes.isDisjoint(with: tokens) { return .wardrobe }
        // Legacy imports use the broad 小物 type for shoes and bags as well.
        let explicit = match(types)
        if let explicit, explicit != .accessories { return visibleCategory(explicit) }
        // 两个选择区沿用同一套关键词，小物未选时才读取标签分类。
        let accessoryTokens = typeTokens(accessories).filter { !$0.isEmpty }
        let keywords = accessoryTokens.isEmpty ? tagNames.joined(separator: ",") : accessories
        let keywordTokens = accessoryTokens.isEmpty ? typeTokens(keywords) : accessoryTokens
        if !bagTypes.isDisjoint(with: keywordTokens) {
            return .bags
        }
        if let tagged = match(keywords) { return visibleCategory(tagged) }
        if !accessoryTypes.isDisjoint(with: tokens) || !accessoryTypes.isDisjoint(with: keywordTokens) { return .accessories }
        return visibleCategory(match(name) ?? explicit ?? fallback)
    }

    static func hasMainGarmentType(_ types: String) -> Bool {
        return !garmentTypes.isDisjoint(with: typeTokens(types))
    }

    static func isSkirt(name: String, types: String) -> Bool {
        let skirtTypes: Set<String> = ["jsk", "op", "sk", "裙装", "裙子", "半裙", "背带裙", "连衣裙", "吊带裙"]
        if !skirtTypes.isDisjoint(with: typeTokens(types)) { return true }
        guard !hasMainGarmentType(types) else { return false }
        let normalized = name.folding(options: .widthInsensitive, locale: nil).lowercased()
        return normalized.contains("裙") || !skirtTypes.isDisjoint(with: normalized.components(separatedBy: .alphanumerics.inverted))
    }

    private static func typeTokens(_ types: String) -> [String] {
        types.folding(options: .widthInsensitive, locale: nil).lowercased()
            .components(separatedBy: typeSeparators)
    }

    private static func visibleCategory(_ category: Self) -> Self {
        defaultCategories.contains(category) ? category : .wardrobe
    }

    static func destination(clothingID: UUID, name: String, types: String, accessories: String,
                            tagNames: [String] = [], tagIDs: Set<UUID> = [],
                            customCabinets: [WardrobeStorageCustomCabinet] = []) -> WardrobeStorageDestination {
        // 显式绑定的标签会接管匹配记录；多个标签命中时，优先采用后建的柜子。
        if !tagIDs.isEmpty, let custom = customCabinets.last(where: { cabinet in
            cabinet.tagID.map { tagIDs.contains($0) } ?? false
        }) {
            return WardrobeStorageDestination(custom: custom)
        }
        if let custom = customCabinets.first(where: {
            $0.tagID == nil && $0.clothingIDs.contains(clothingID)
        }), !hasMainGarmentType(types) {
            return WardrobeStorageDestination(custom: custom)
        }
        return WardrobeStorageDestination(classify(name: name, types: types, accessories: accessories, tagNames: tagNames))
    }

    private static let categoryKeywords: [(Self, [String])] = [
        (.shoes, ["鞋", "靴", "玛丽珍", "乐福", "shoe", "boot", "sneaker", "loafer", "mary jane", "maryjane"]),
        (.bags, ["包包", "手提包", "手袋", "挎包", "背包", "肩包", "钱包", "handbag", "bag", "backpack", "tote", "purse", "包"]),
        (.beauty, ["美妆", "口红", "香水", "粉底", "眼影", "腮红", "护肤", "lipstick", "perfume", "makeup"]),
        (.lifestyle, ["生活", "玩偶", "娃娃", "毛绒", "公仔", "杯", "摆件", "文具", "doll", "plush"]),
        (.accessories, ["小物", "配饰", "头饰", "发饰", "发夹", "发带", "发卡", "边夹", "蝴蝶结", "项链", "耳环", "耳饰", "戒指", "胸针", "帽", "袜", "手袖", "腕饰", "手套", "遮阳伞", "扇子", "accessory", "sock", "bonnet"])
    ]

    private static func match(_ text: String) -> Self? {
        let value = text.lowercased()
        return categoryKeywords.first { _, hints in hints.contains(where: value.contains) }?.0
    }
}

struct WardrobeStorageEntry: Identifiable {
    let id: String
    let title: String
    let category: WardrobeStorageCategory
    let searchTerms: String
    let originalImagePath: String?
    let cutoutImagePath: String?
    let price: Decimal?
    let quantity: Int
    let clothing: Clothing?
    var originalImagePaths: [String] = []
    var imageRevision: TimeInterval = 0
    var cabinetID: String? = nil
    var storageID: String { cabinetID ?? category.rawValue }

    var imageSource: WardrobeStorageImageSource {
        WardrobeStorageImageSource(preferredCutout: cutoutImagePath,
            originals: originalImagePaths.isEmpty ? [originalImagePath].compactMap { $0 } : originalImagePaths,
            revision: imageRevision)
    }

    var statusLabel: String? {
        guard let clothing else { return nil }
        switch clothing.reservationKind {
        case .owned: return nil
        case .depositPlan: return "待付尾款"
        case .fullPaymentReservation: return "待到货"
        case .sold: return "已售出"
        }
    }
}

@MainActor
enum WardrobeStorageInventory {
    struct Summary: Equatable {
        var quantity = 0
        var statusCount = 0
    }

    static func summaries(clothings: [Clothing], customCabinets: [WardrobeStorageCustomCabinet] = []) -> [String: Summary] {
        var result: [String: Summary] = [:]
        for clothing in clothings where !clothing.isDeleted && clothing.deletedAt == nil {
            let tags = clothing.tags ?? []
            let id = destination(for: clothing, tags: tags, tagNames: tags.map(\.name), customCabinets: customCabinets).id
            if clothing.reservationKind == .owned {
                result[id, default: Summary()].quantity += max(clothing.stock, 1)
            } else {
                result[id, default: Summary()].statusCount += 1
            }
        }
        return result
    }

    static func entries(clothings: [Clothing], cutouts: [CutoutItem] = [], customCabinets: [WardrobeStorageCustomCabinet] = []) -> [WardrobeStorageEntry] {
        let byID = Dictionary(cutouts.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var byClothing: [UUID: [CutoutItem]] = [:]
        for cutout in cutouts {
            if let id = cutout.linkedClothingID { byClothing[id, default: []].append(cutout) }
        }
        var result: [WardrobeStorageEntry] = []
        result.reserveCapacity(clothings.count)

        for clothing in clothings where !clothing.isDeleted && clothing.deletedAt == nil {
            let tags = clothing.tags ?? []
            let tagNames = tags.map(\.name)
            let destination = destination(for: clothing, tags: tags, tagNames: tagNames, customCabinets: customCabinets)
            let cutout = clothing.replacedCutoutID.flatMap { byID[$0] }
                ?? matchingCutout(for: clothing, tagNames: tagNames, linked: byClothing[clothing.id] ?? [])
            result.append(WardrobeStorageEntry(
                id: "clothing/\(clothing.id)", title: clothing.name, category: destination.category,
                searchTerms: ([clothing.name, clothing.types, clothing.accessories, clothing.colors, clothing.brand?.name ?? ""] + tagNames).joined(separator: " "),
                originalImagePath: clothing.imagePaths.first, cutoutImagePath: cutout?.imagePath,
                price: clothing.price,
                quantity: clothing.reservationKind == .owned ? max(clothing.stock, 1) : 0, clothing: clothing,
                originalImagePaths: clothing.imagePaths,
                imageRevision: max(clothing.lastModified, cutout?.timestamp ?? .distantPast).timeIntervalSince1970,
                cabinetID: destination.id
            ))
            // AccessoryItem is a set's price/detail breakdown, not another inventory record.
            // Only independently saved Clothing records enter separate cabinets.
        }
        return result
    }

    private static func destination(for clothing: Clothing, tags: [Tag], tagNames: [String],
                                    customCabinets: [WardrobeStorageCustomCabinet]) -> WardrobeStorageDestination {
        WardrobeStorageCategory.destination(clothingID: clothing.id, name: clothing.name,
            types: clothing.types, accessories: clothing.accessories, tagNames: tagNames,
            tagIDs: customCabinets.isEmpty ? [] : Set(tags.map(\.id)), customCabinets: customCabinets)
    }

    private static func matchingCutout(for clothing: Clothing, tagNames: [String], linked: [CutoutItem]) -> CutoutItem? {
        guard !linked.isEmpty else { return nil }
        let newestFirst = linked.sorted { $0.timestamp > $1.timestamp }
        if let match = newestFirst.first(where: { $0.clothingName == clothing.name })
            ?? newestFirst.first(where: { $0.clothingName == nil }) {
            return match
        }
        let category = WardrobeStorageCategory.classify(name: clothing.name, types: clothing.types,
                                                       accessories: clothing.accessories, tagNames: tagNames)
        return newestFirst.first {
            WardrobeStorageCategory.classify(name: $0.clothingName ?? "", types: $0.category, fallback: category) == category
        }
    }
}
