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
    var garmentCount: Int? = nil
    var accessoryCount: Int? = nil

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
              value.upcomingDates.count <= maximumDateCount,
              (value.garmentCount ?? 0) >= 0, (value.accessoryCount ?? 0) >= 0 else { return nil }
        return value
    }
}

nonisolated enum DialPalette: String, Codable, CaseIterable, Sendable {
    case onyx, rose, emerald, scarlet, indigo
}

nonisolated enum WatchDialSlot: String, Codable, CaseIterable, Identifiable, Sendable {
    case garment, accessoryOne, accessoryTwo, accessoryThree

    var id: Self { self }
    var widthFraction: Double { self == .garment ? 0.43 : 0.23 }
    var heightFraction: Double { self == .garment ? 0.24 : 0.19 }
    var maximumBytes: Int { self == .garment ? 14 * 1024 : 9 * 1024 }

    var defaultX: Double {
        switch self {
        case .garment: 0.50
        case .accessoryOne: 0.22
        case .accessoryTwo: 0.78
        case .accessoryThree: 0.50
        }
    }

    var defaultY: Double {
        switch self {
        case .garment: 0.75
        case .accessoryOne, .accessoryTwo: 0.32
        case .accessoryThree: 0.20
        }
    }

    func clampedX(_ value: Double) -> Double {
        let inset = widthFraction / 2 + 0.025
        return value.isFinite ? min(max(value, inset), 1 - inset) : defaultX
    }

    func clampedY(_ value: Double) -> Double {
        let inset = heightFraction / 2
        return value.isFinite ? min(max(value, 0.06 + inset), 0.88 - inset) : defaultY
    }
}

nonisolated struct WatchDialPlacement: Codable, Equatable, Identifiable, Sendable {
    var id: WatchDialSlot
    var x: Double
    var y: Double
    var imageData: Data

    mutating func clampPosition() {
        x = id.clampedX(x)
        y = id.clampedY(y)
    }
}

nonisolated struct WatchDialLayout: Codable, Equatable, Sendable {
    static let contextKey = "dial.layout.v2"
    private static let maximumLayoutBytes = 50 * 1024

    var placements: [WatchDialPlacement] = []
    var palette: DialPalette = .onyx

    func encoded() -> Data? {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        guard isValid, let data = try? encoder.encode(self), data.count <= Self.maximumLayoutBytes else { return nil }
        return data
    }

    static func decode(_ data: Data) -> Self? {
        guard data.count <= maximumLayoutBytes, var value = try? PropertyListDecoder().decode(Self.self, from: data),
              value.isValid else { return nil }
        for index in value.placements.indices { value.placements[index].clampPosition() }
        return value
    }

    static func legacy(_ data: Data?) -> Self {
        guard let data, !data.isEmpty, data.count <= WatchWardrobeSnapshot.maximumGarmentBytes else { return Self() }
        return Self(placements: [.init(id: .garment, x: WatchDialSlot.garment.defaultX,
                                       y: WatchDialSlot.garment.defaultY, imageData: data)])
    }

    private var isValid: Bool {
        placements.count <= WatchDialSlot.allCases.count &&
            Set(placements.map(\.id)).count == placements.count &&
            placements.allSatisfy { !$0.imageData.isEmpty && $0.imageData.count <= $0.id.maximumBytes }
    }
}
