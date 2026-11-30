import XCTest

final class WardrobeScrollingPerformanceTests: XCTestCase {
    @MainActor
    func testScrollPopulatedWardrobe() throws {
        try measureScroll(layout: "双列")
    }

    @MainActor
    func testScrollDetailedList() throws {
        try measureScroll(layout: "单行详细")
    }

    @MainActor
    private func measureScroll(layout: String) throws {
        let app = try launchWardrobe(layout: layout)
        let options = XCTMeasureOptions()
        options.iterationCount = 3
        measure(metrics: [XCTOSSignpostMetric.scrollingAndDecelerationMetric], options: options) {
            app.swipeUp(velocity: .fast)
        }
    }

    @MainActor
    func testDropMovesDressInCustomGrid() throws {
        try verifyLongPressMovesDress(layout: "双列")
    }

    @MainActor
    func testDropMovesDressInCustomList() throws {
        try verifyLongPressMovesDress(layout: "单行详细")
    }

    @MainActor
    private func verifyLongPressMovesDress(layout: String) throws {
        let app = try launchWardrobe(layout: layout, customOrder: true, count: 16)
        app.buttons["wardrobe.moreActions"].tap()
        app.buttons["调整顺序"].tap()
        let items = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "wardrobe.item."))
        let first = items.matching(NSPredicate(format: "label MATCHES %@", ".*性能压测裙装 #3([^0-9].*)?")).firstMatch
        let second = items.matching(NSPredicate(format: "label MATCHES %@", ".*性能压测裙装 #5([^0-9].*)?")).firstMatch
        XCTAssertTrue(first.isHittable && second.isHittable)
        func firstFollowsSecond() -> Bool {
            let a = first.frame, b = second.frame
            if abs(a.midY - b.midY) < 3 { return a.midX > b.midX }
            return a.midY > b.midY
        }
        XCTAssertFalse(firstFollowsSecond())
        first.press(forDuration: 1, thenDragTo: second, withVelocity: .slow, thenHoldForDuration: 0.3)
        let swapped = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in firstFollowsSecond() }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [swapped], timeout: 8), .completed)
        let done = app.buttons["wardrobe.sort.done"]
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        XCTAssertTrue(firstFollowsSecond())
    }

    @MainActor
    private func launchWardrobe(layout: String, customOrder: Bool = false, count: Int = 2_000) throws -> XCUIApplication {
        #if !targetEnvironment(simulator)
        throw XCTSkip("压测使用模拟器内存数据库")
        #endif
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-app.selected_language", "zh-Hans",
                               "-newbieGuide.hasSeenWelcome", "YES", "--seed-wardrobe-perf",
                               "--count", String(count), "--seed-image-size", "200", "--in-memory-wardrobe-perf", "-useCloudSync", "NO",
                               "-UserPreference_ViewLayout", layout, "-UserPreference_SortOption",
                               customOrder ? "自定义顺序" : "添加时间从晚到早"]
        app.launch()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "性能压测裙装")).firstMatch
        let deadline = Date().addingTimeInterval(180)
        while Date() < deadline {
            let deny = springboard.alerts.buttons.matching(NSPredicate(format: "label IN %@", ["不允许", "Don’t Allow", "Don't Allow"])).firstMatch
            if deny.exists { deny.tap() }
            if row.exists, row.isHittable { return app }
            RunLoop.current.run(until: Date().addingTimeInterval(1))
        }
        XCTFail("等待压测裙装出现在衣橱中")
        return app
    }
}
