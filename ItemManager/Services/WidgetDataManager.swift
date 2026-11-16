import Foundation

struct WidgetMonthInfo: Codable, Identifiable, Equatable, Sendable {
    var id: String { "\(year)-\(month)" }
    let month: Int
    let year: Int
    var count: Int
    var totalBalance: Decimal
    var totalDeposit: Decimal
}

struct WidgetData: Codable, Equatable, Sendable {
    let totalCount: Int
    let totalStyleCount: Int
    let totalPrice: Decimal
    let totalDeposit: Decimal
    let totalBalance: Decimal
    let monthStats: [WidgetMonthInfo]
    let watch: WatchWardrobeSnapshot?

    static let empty = WidgetData(
        totalCount: 0, totalStyleCount: 0, totalPrice: 0, totalDeposit: 0, totalBalance: 0, monthStats: [], watch: nil
    )
}

final class WidgetDataManager {
    static let shared = WidgetDataManager()
    static let appGroupIdentifier = WatchWardrobeSnapshot.appGroup
    static let widgetKind = "_____"

    private var fileURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Self.appGroupIdentifier)?
            .appendingPathComponent("widget_data.json")
    }

    /// Older snapshots decode automatically; their unused fields are ignored.
    func load() -> WidgetData { read(fileURL) ?? .empty }

    func saveIfChanged(_ data: WidgetData) throws -> Bool {
        guard let url = fileURL else { return false }
        guard read(url) != data else { return false }
        try JSONEncoder().encode(data).write(to: url, options: .atomic)
        return true
    }

    private func read(_ url: URL?) -> WidgetData? {
        guard let url, let bytes = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(WidgetData.self, from: bytes)
    }
}
