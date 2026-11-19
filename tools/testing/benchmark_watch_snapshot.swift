// Compile with WatchWardrobeSnapshot.swift and WidgetDataManager.swift using swiftc -O.
import Foundation

@main
struct WatchSnapshotBenchmark {
    static func main() throws {
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = calendar.startOfDay(for: base)
        let days = (0..<WatchWardrobeSnapshot.maximumDateCount).map { start.addingTimeInterval(Double($0) * 86400) }
        let expected = WatchWardrobeSnapshot(pendingCount: 37, wardrobeCount: 483, upcomingDates: days,
                                             garmentCount: 168, accessoryCount: 93)
        let data = try JSONEncoder().encode(expected)
        precondition(WatchWardrobeSnapshot.decode(data) == expected)
        precondition(WatchWardrobeSnapshot.decode(Data(repeating: 0, count: 2049)) == nil)
        precondition(WatchWardrobeSnapshot.decode(try! JSONEncoder().encode(
            WatchWardrobeSnapshot(pendingCount: -1, wardrobeCount: 0, upcomingDates: [])
        )) == nil)
        precondition(expected.nextDate(on: days[0] + 3600, calendar: calendar) == days[0])
        precondition(expected.nextDate(on: days[2] + 3600, calendar: calendar) == days[2])
        precondition(expected.nextDate(on: days.last! + 86400, calendar: calendar) == nil)
        let legacy = """
        {"totalCount":4,"totalStyleCount":3,"totalPrice":100,"totalDeposit":5,"totalBalance":10,"monthStats":[],"lastUpdated":1,"recentClothings":[]}
        """
        precondition(try! JSONDecoder().decode(WidgetData.self, from: Data(legacy.utf8)).watch == nil)
        let olderWatch = Data(#"{"pendingCount":2,"wardrobeCount":24,"upcomingDates":[]}"#.utf8)
        precondition(WatchWardrobeSnapshot.decode(olderWatch)?.wardrobeCount == 24)
        precondition(WatchWardrobeSnapshot.decode(olderWatch)?.garmentCount == nil)
        let placements = WatchDialSlot.allCases.map {
            WatchDialPlacement(id: $0, x: $0.defaultX, y: $0.defaultY, imageData: Data(repeating: 1, count: $0.maximumBytes))
        }
        let layout = WatchDialLayout(placements: placements, palette: .emerald)
        let encodedLayout = layout.encoded()!
        precondition(WatchDialLayout.decode(encodedLayout) == layout)
        precondition(encodedLayout.count < 43 * 1024)
        precondition(WatchDialLayout(placements: [placements[0], placements[0]]).encoded() == nil)
        precondition(WatchDialLayout.decode(WatchDialLayout().encoded()!)?.placements.isEmpty == true)
        var misplaced = placements[0]
        misplaced.x = -2
        misplaced.y = 20
        let corrected = WatchDialLayout.decode(WatchDialLayout(placements: [misplaced]).encoded()!)!.placements[0]
        precondition(corrected.x == misplaced.id.clampedX(-2) && corrected.y == misplaced.id.clampedY(20))
        let suite = "PinkHouseWatchBenchmark." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(data, forKey: WatchWardrobeSnapshot.contextKey)
        func read() -> Date? {
            defaults.data(forKey: WatchWardrobeSnapshot.contextKey)
                .flatMap(WatchWardrobeSnapshot.decode)
                .flatMap { $0.nextDate(on: days[2], calendar: calendar) }
        }
        let firstStart = DispatchTime.now().uptimeNanoseconds
        precondition(read() == days[2])
        let firstMs = Double(DispatchTime.now().uptimeNanoseconds - firstStart) / 1e6
        var readings = [Double]()
        readings.reserveCapacity(10_000)
        for _ in 0..<10_000 {
            let started = DispatchTime.now().uptimeNanoseconds
            precondition(read() == days[2])
            readings.append(Double(DispatchTime.now().uptimeNanoseconds - started) / 1e6)
        }
        readings.sort()
        print(String(format: "snapshot: %d B | first: %.4f ms | n=10000 p50: %.4f ms p95: %.4f ms p99: %.4f ms",
                     data.count, firstMs, readings[4999], readings[9499], readings[9899]))
        print("PASS: validation, date rollovers, legacy decoding")
    }
}
