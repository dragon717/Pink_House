import Foundation
import Observation

nonisolated enum WardrobeStorageIconKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case wardrobe, shoes, bags, accessories, beauty, lifestyle, hat, star
    var id: String { rawValue }
    var title: String {
        switch self {
        case .wardrobe: return "衣柜"
        case .shoes: return "鞋履"
        case .bags: return "包包"
        case .accessories: return "蝴蝶结"
        case .beauty: return "香水"
        case .lifestyle: return "小屋"
        case .hat: return "礼帽"
        case .star: return "星星"
        }
    }
    var style: WardrobeStorageCategory {
        switch self {
        case .shoes: return .shoes
        case .bags: return .bags
        case .beauty: return .beauty
        case .lifestyle: return .lifestyle
        default: return .accessories
        }
    }
}

nonisolated struct WardrobeStorageDestination: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let category: WardrobeStorageCategory
    let icon: WardrobeStorageIconKind
    let iconImageFile: String?
    let namedIcon: WardrobeStorageNamedIcon?
    let customID: UUID?

    init(_ category: WardrobeStorageCategory) {
        id = category.rawValue; title = category.title; self.category = category
        icon = WardrobeStorageIconKind(rawValue: category.rawValue) ?? .accessories
        customID = nil
        iconImageFile = nil
        namedIcon = nil
    }

    init(custom: WardrobeStorageCustomCabinet) {
        id = "custom/" + custom.id.uuidString; title = custom.name
        category = custom.icon.style; icon = custom.icon; customID = custom.id
        iconImageFile = custom.displayedIconImageFile
        namedIcon = custom.namedIcon
    }

    static let defaults: [Self] = WardrobeStorageCategory.defaultCategories.map(Self.init)
}

nonisolated struct WardrobeStorageNamedIcon: Codable, Hashable, Identifiable, Sendable {
    enum Source: String, Codable, Sendable {
        case tag, type

        var title: String { self == .tag ? "标签" : "类型" }
        var symbol: String { self == .tag ? "tag" : "tshirt" }
    }

    let source: Source
    let name: String
    var id: String { source.rawValue + "/" + name }

    static func options(from names: [String], source: Source) -> [Self] {
        Set(names.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) })
            .filter { !$0.isEmpty }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            .map { Self(source: source, name: $0) }
    }
}

nonisolated struct WardrobeStorageCustomCabinet: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var name: String
    var icon: WardrobeStorageIconKind
    var clothingIDs: Set<UUID> = []
    var iconImageFile: String? = nil
    var tagID: UUID? = nil
    var prefersBuiltInIcon: Bool? = nil
    // 图标记录选用时的名称，标签改名或删除后仍能显示。
    var namedIcon: WardrobeStorageNamedIcon? = nil

    // 旧柜子有照片时继续显示照片，切换到内置图标时仍可保留该照片。
    var displayedIconImageFile: String? { prefersBuiltInIcon == true ? nil : iconImageFile }
}

nonisolated enum WardrobeStorageIconUpdate: Sendable {
    case keep, useBuiltIn, useNamed(WardrobeStorageNamedIcon), useStoredPhoto, replace(Data)
}

/// Local display organization only. Clothing, photos and CloudKit models are unchanged.
@Observable @MainActor
final class WardrobeStorageSettings {
    static let shared: WardrobeStorageSettings = {
        #if DEBUG
        // UI acceptance can use isolated preferences without populating user cabinets.
        if let suite = ProcessInfo.processInfo.environment["PINK_HOUSE_STORAGE_TEST_SUITE"],
           suite.hasPrefix("pink-house-storage-ui-tests-"), let defaults = UserDefaults(suiteName: suite) {
            return WardrobeStorageSettings(defaults: defaults)
        }
        #endif
        return WardrobeStorageSettings()
    }()
    private(set) var cabinets: [WardrobeStorageCustomCabinet]
    // 展示顺序独立于建柜顺序，保留多个标签同时命中时的归位优先级。
    private var destinationOrder: [String]
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let iconStore: WardrobeStorageIconStore
    @ObservationIgnored private let key = "wardrobe.storage.custom-cabinets.v1"
    @ObservationIgnored private let orderKey = "wardrobe.storage.destination-order.v1"

    init(defaults: UserDefaults = .standard, iconStore: WardrobeStorageIconStore? = nil) {
        self.defaults = defaults
        self.iconStore = iconStore ?? .shared
        cabinets = defaults.data(forKey: key).flatMap {
            try? JSONDecoder().decode([WardrobeStorageCustomCabinet].self, from: $0)
        } ?? []
        destinationOrder = defaults.stringArray(forKey: orderKey) ?? []
    }

    var destinations: [WardrobeStorageDestination] {
        let available = WardrobeStorageDestination.defaults + cabinets.map(WardrobeStorageDestination.init(custom:))
        return Self.ordered(available, using: destinationOrder)
    }

    func setDestinationOrder(_ ids: [String]) {
        // 编辑期间新增或删除的柜子，以当前仍然存在的柜子为准。
        let available = destinations
        let order = Self.ordered(available, using: ids).map(\.id)
        guard order != available.map(\.id) else { return }
        defaults.set(order, forKey: orderKey)
        destinationOrder = order
    }

    private static func ordered(_ available: [WardrobeStorageDestination], using ids: [String]) -> [WardrobeStorageDestination] {
        guard !ids.isEmpty else { return available }
        var byID = Dictionary(available.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let ranked = ids.compactMap { byID.removeValue(forKey: $0) }
        return ranked + available.filter { byID.removeValue(forKey: $0.id) != nil }
    }

    func saveCabinet(id: UUID? = nil, name: String, icon: WardrobeStorageIconKind,
                     iconUpdate: WardrobeStorageIconUpdate = .keep, tagID: UUID? = nil) throws -> WardrobeStorageDestination {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= 12 else { throw ValidationError.invalidName }
        let names = WardrobeStorageCategory.defaultCategories.map(\.title) + cabinets.filter { $0.id != id }.map(\.name)
        guard !names.contains(where: { $0.compare(name, options: [.caseInsensitive, .widthInsensitive]) == .orderedSame }) else {
            throw ValidationError.duplicateName
        }
        if let tagID, cabinets.contains(where: { $0.id != id && $0.tagID == tagID }) {
            throw ValidationError.duplicateTag
        }
        var updated = cabinets
        let index: Int
        if let id {
            guard let existing = updated.firstIndex(where: { $0.id == id }) else { throw ValidationError.missingCabinet }
            index = existing
            updated[index].name = name; updated[index].icon = icon
        } else {
            index = updated.count
            updated.append(WardrobeStorageCustomCabinet(name: name, icon: icon))
        }
        updated[index].tagID = tagID
        let previousImage = updated[index].iconImageFile
        var createdImage: String?
        do {
            switch iconUpdate {
            case .keep: break
            case .useBuiltIn:
                updated[index].prefersBuiltInIcon = previousImage == nil ? nil : true
                updated[index].namedIcon = nil
            case .useNamed(let namedIcon):
                updated[index].prefersBuiltInIcon = previousImage == nil ? nil : true
                updated[index].namedIcon = namedIcon
            case .useStoredPhoto: updated[index].prefersBuiltInIcon = nil
            case .replace(let data):
                let file = try iconStore.save(data)
                createdImage = file
                updated[index].iconImageFile = file
                updated[index].prefersBuiltInIcon = nil
            }
            try persist(updated)
        } catch {
            if let createdImage { iconStore.remove(named: createdImage) }
            throw error
        }
        if let previousImage, previousImage != updated[index].iconImageFile,
           !updated.contains(where: { $0.iconImageFile == previousImage }) {
            iconStore.remove(named: previousImage)
        }
        return WardrobeStorageDestination(custom: updated[index])
    }

    func deleteCabinet(id: UUID) throws {
        guard let cabinet = cabinets.first(where: { $0.id == id }) else { return }
        let remaining = cabinets.filter { $0.id != id }
        try persist(remaining)
        if let file = cabinet.iconImageFile, !remaining.contains(where: { $0.iconImageFile == file }) {
            iconStore.remove(named: file)
        }
    }

    func setContents(_ clothingIDs: Set<UUID>, for id: UUID) throws {
        guard cabinets.contains(where: { $0.id == id && $0.tagID == nil }) else { return }
        var updated = cabinets
        for index in updated.indices {
            if updated[index].id == id { updated[index].clothingIDs = clothingIDs }
            else { updated[index].clothingIDs.subtract(clothingIDs) }
        }
        try persist(updated)
    }

    func include(_ clothingID: UUID, in id: UUID) throws {
        guard let cabinet = cabinets.first(where: { $0.id == id }) else { return }
        try setContents(cabinet.clothingIDs.union([clothingID]), for: id)
    }

    private func persist(_ updated: [WardrobeStorageCustomCabinet]) throws {
        let data = try JSONEncoder().encode(updated)
        defaults.set(data, forKey: key)
        cabinets = updated
    }

    nonisolated enum ValidationError: LocalizedError {
        case invalidName, duplicateName, duplicateTag, missingCabinet
        var errorDescription: String? {
            switch self {
            case .missingCabinet: return "这个柜子已被删除。"
            case .invalidName: return "柜子名称请输入 1–12 个字。"
            case .duplicateName: return "已经有同名的柜子了，换个名字吧。"
            case .duplicateTag: return "这个标签已关联到另一个柜子。"
            }
        }
    }
}
