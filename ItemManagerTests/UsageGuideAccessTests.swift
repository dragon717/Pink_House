import XCTest
@testable import ItemManager

@MainActor
final class UsageGuideAccessTests: XCTestCase {
    func testRestoredTaskGatesBecomeFreeWithoutChangingHiddenItemsOrPaidAccess() throws {
        let suite = "UsageGuideAccessTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let manager = FeatureUnlockManager(defaults: defaults)
        XCTAssertTrue(manager.isUnlocked(.batchImport))
        let conditions: [String: UnlockCondition] = [
            "batchImport": .clothingCount(1), "wealth": .loginDays(2),
            "customColorPersonalization": .manual(description: "体验任务"),
            "widgetCustomize": .vip()
        ]
        let hidden = FeatureStatus(isUnlocked: false, isVisible: false, unlockedAt: nil, unlockedBy: nil)
        defaults.set(try JSONEncoder().encode(conditions), forKey: "featureUnlock.conditions")
        defaults.set(try JSONEncoder().encode(["wealth": hidden]), forKey: "featureUnlock.statuses")
        manager.reloadFromDisk()

        XCTAssertTrue(manager.isUnlocked(.batchImport))
        XCTAssertTrue(manager.isUnlocked(.customColorPersonalization))
        XCTAssertTrue(manager.isUnlocked(.wealth))
        XCTAssertFalse(manager.isVisible(.wealth))
        XCTAssertEqual(manager.getCondition(for: .widgetCustomize), .vip())
        XCTAssertEqual(manager.getCondition(for: .aiAnalysis), .vip())
        XCTAssertEqual(manager.getCondition(for: .themeCustomize), .meowCoin(50))
        XCTAssertFalse(manager.canAccess(.spaceBook))
        XCTAssertFalse(manager.canAccess(.networkCommunity))
    }

    func testFirstGarmentWalkthroughIsBundled() {
        XCTAssertNotNil(Bundle.main.url(forResource: "FirstGarmentWalkthrough", withExtension: "mp4", subdirectory: "asserts/tutorials"))
    }
}
