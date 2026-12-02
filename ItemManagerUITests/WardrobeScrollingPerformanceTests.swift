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
        enterReorderMode(in: app)
        let done = app.buttons["wardrobe.sort.done"]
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
        let center = CGVector(dx: 0.5, dy: 0.5)
        first.coordinate(withNormalizedOffset: center).press(forDuration: 0.8,
            thenDragTo: second.coordinate(withNormalizedOffset: center), withVelocity: .default, thenHoldForDuration: 0)
        let swapped = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in firstFollowsSecond() }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [swapped], timeout: 8), .completed)
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        XCTAssertTrue(firstFollowsSecond())
        enterReorderMode(in: app)
        XCTAssertTrue(firstFollowsSecond())
        let previousPosition = first.frame.midY
        let viewport = app.scrollViews.firstMatch
        let swipeStart = viewport.coordinate(withNormalizedOffset: CGVector(dx: 0.48, dy: 0.75))
        let swipeEnd = viewport.coordinate(withNormalizedOffset: CGVector(dx: 0.48, dy: 0.40))
        swipeStart.press(forDuration: 0, thenDragTo: swipeEnd, withVelocity: .fast, thenHoldForDuration: 0)
        XCTAssertTrue(done.exists)
        if first.exists {
            XCTAssertLessThan(first.frame.midY, previousPosition - 30)
        }
    }

    @MainActor
    private func enterReorderMode(in app: XCUIApplication) {
        let more = app.buttons["wardrobe.moreActions"]
        let reorder = app.buttons["调整顺序"]
        let done = app.buttons["wardrobe.sort.done"]
        for _ in 0..<2 {
            if !reorder.exists { more.tap() }
            guard reorder.waitForExistence(timeout: 4) else { continue }
            reorder.tap()
            if done.waitForExistence(timeout: 5) { return }
        }
        // 排序菜单和「调整顺序」都使用同一个衣橱排序入口。
        app.navigationBars.buttons["排序"].firstMatch.tap()
        let custom = app.buttons["自定义顺序"].firstMatch
        if custom.waitForExistence(timeout: 4) { custom.tap() }
        if done.waitForExistence(timeout: 5) { return }
        XCTAssertTrue(done.exists, app.debugDescription)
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
