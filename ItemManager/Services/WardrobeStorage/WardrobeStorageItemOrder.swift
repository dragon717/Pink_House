import Foundation

struct WardrobeStorageItemOrder: Codable, Equatable {
    private var sortRawValue = SortOption.createdAtDesc.rawValue
    private(set) var manualIDs: [String] = []

    var option: SortOption {
        get { SortOption(rawValue: sortRawValue) ?? .createdAtDesc }
        set { sortRawValue = newValue.rawValue }
    }

    mutating func setManualIDs(_ ids: [String]) {
        var seen = Set<String>()
        manualIDs = ids.filter { seen.insert($0).inserted }
        option = .custom
    }

    func sort(_ entries: [WardrobeStorageEntry]) -> [WardrobeStorageEntry] {
        switch option {
        case .createdAtDesc:
            // 收纳柜查询已按添加时间倒序，筛选和归位均保留这个顺序。
            return entries
        case .custom:
            let byID = Dictionary(entries.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            let rankedIDs = Set(manualIDs)
            return manualIDs.compactMap { byID[$0] } + entries.filter { !rankedIDs.contains($0.id) }
        case .brand:
            return entries.sorted { lhs, rhs in
                guard let a = lhs.clothing else { return false }
                guard let b = rhs.clothing else { return true }
                return WardrobeBrandOrder.precedes(id: a.id, brandID: a.brand?.id, name: a.brand?.name,
                    createdAt: a.createdAt, id: b.id, brandID: b.brand?.id, name: b.brand?.name,
                    createdAt: b.createdAt, preferredBrandID: "")
            }
        default:
            let descriptors = option.sortDescriptors
            return entries.sorted { lhs, rhs in
                guard let a = lhs.clothing else { return false }
                guard let b = rhs.clothing else { return true }
                for descriptor in descriptors {
                    let comparison = descriptor.compare(a, b)
                    if comparison != .orderedSame { return comparison == .orderedAscending }
                }
                return false
            }
        }
    }

    func manualDraft(from entries: [WardrobeStorageEntry]) -> [WardrobeStorageEntry] {
        guard !manualIDs.isEmpty else { return sort(entries) }
        var custom = self
        custom.option = .custom
        return custom.sort(entries)
    }

    static func mergingVisibleOrder(_ visibleIDs: [String], into fullOrder: [String]) -> [String] {
        let remainingIDs = Set(fullOrder)
        let visible = visibleIDs.filter { remainingIDs.contains($0) }
        let visibleSet = Set(visible)
        var reordered = visible.makeIterator()
        return fullOrder.map { id in
            visibleSet.contains(id) ? (reordered.next() ?? id) : id
        }
    }
}
