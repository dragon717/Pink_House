import Foundation

/// The complete data contract for the watch complication. No names, prices or images.
nonisolated struct WatchWardrobeSnapshot: Codable, Equatable, Sendable {
    static let widgetKind = "PinkHouseWatchWardrobe"
    static let appGroup = "group.bugod2.ItemManager"
    static let contextKey = "wardrobe.v1"
    static let garmentKey = "dial.garment.v1"
    static let maximumGarmentBytes = 110 * 1024
    static let maximumDateCount = 8

    let pendingCount: Int
    let wardrobeCount: Int
    let upcomingDates: [Date]

    func nextDate(on date: Date, calendar: Calendar = .current) -> Date? {
        let today = calendar.startOfDay(for: date)
        return upcomingDates.first { $0 >= today }
    }

    static var sharedDefaults: UserDefaults? { UserDefaults(suiteName: appGroup) }

    static func load() -> Self? {
        guard let data = sharedDefaults?.data(forKey: contextKey) else { return nil }
        return decode(data)
    }

    static func decode(_ data: Data) -> Self? {
        guard data.count <= 2048, let value = try? JSONDecoder().decode(Self.self, from: data),
              value.pendingCount >= 0, value.wardrobeCount >= 0,
              value.upcomingDates.count <= maximumDateCount else { return nil }
        return value
    }
}
