import XCTest

@MainActor
final class WardrobeDetailNavigationUITests: XCTestCase {
    func testReturnToWardrobeAndReopenSameDress() throws {
        let app = try launchWardrobe()
        let cards = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "wardrobe.item."))
        checkReturn(app, to: app.buttons[cards.firstMatch.identifier])
    }

    func testEditAndDeleteOptionsFromGarmentEditor() throws {
        let app = try launchWardrobe()
        let card = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "性能压测裙装 #2")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 8))
        card.tap()
        let detail = app.navigationBars["衣橱详情"]
        XCTAssertTrue(detail.waitForExistence(timeout: 8))
        detail.buttons["更多"].tap()
        app.buttons["编辑"].tap()
        let saveGarment = app.navigationBars["编辑"].buttons["保存"]
        let editorReady = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == YES AND enabled == YES"), object: saveGarment)
        XCTAssertEqual(XCTWaiter.wait(for: [editorReady], timeout: 60), .completed, app.debugDescription)

        let options = [("types", "类型", "OP"), ("colors", "颜色", "蓝色"), ("sizes", "尺码", "M"),
                       ("length", "衣长", "常规"), ("accessories", "小物", "蝴蝶结")]
        for (field, title, option) in options {
            let more = app.buttons["wardrobe.field.more.\(field)"]
            let picker = app.navigationBars["选择\(title)"]
            openFieldPicker(more, picker: picker, in: app)
            let row = app.buttons["wardrobe.field.option.\(option)"]
            XCTAssertTrue(row.waitForExistence(timeout: 8), app.debugDescription)
            row.swipeLeft()
            let edit = app.buttons["wardrobe.field.option.rename.\(option)"]
            XCTAssertTrue(edit.waitForExistence(timeout: 8), app.debugDescription)
            edit.tap()
            let rename = app.alerts["重命名"]
            let name = rename.textFields.firstMatch
            XCTAssertTrue(name.waitForExistence(timeout: 5))
            name.typeText("2")
            let renamed = try XCTUnwrap(name.value as? String)
            XCTAssertNotEqual(renamed, option)
            rename.buttons["保存"].tap()
            let updatedRow = app.buttons["wardrobe.field.option.\(renamed)"]
            XCTAssertTrue(updatedRow.waitForExistence(timeout: 5), app.debugDescription)
            XCTAssertFalse(row.exists)
            updatedRow.swipeLeft()
            let delete = app.buttons["wardrobe.field.option.delete.\(renamed)"]
            XCTAssertTrue(delete.waitForExistence(timeout: 5), app.debugDescription)
            delete.tap()
            app.alerts["删除"].buttons["删除"].tap()
            let removed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == NO"), object: updatedRow)
            XCTAssertEqual(XCTWaiter.wait(for: [removed], timeout: 5), .completed)
            let feedback = app.descendants(matching: .any)["operationFeedbackCard"].firstMatch
            if feedback.exists { XCTAssertTrue(feedback.waitForNonExistence(timeout: 5)) }
            picker.buttons["完成"].tap()
            XCTAssertTrue(picker.waitForNonExistence(timeout: 5), app.debugDescription)

            openFieldPicker(more, picker: picker, in: app)
            XCTAssertFalse(updatedRow.exists)
            picker.buttons["取消"].tap()
            XCTAssertTrue(picker.waitForNonExistence(timeout: 5), app.debugDescription)
        }
    }

    private func openFieldPicker(_ more: XCUIElement, picker: XCUIElement, in app: XCUIApplication) {
        let viewport = app.windows.firstMatch.frame
        for _ in 0..<6 where !more.isHittable {
            let scrollBack = more.exists && !more.frame.isEmpty && more.frame.midY < viewport.midY
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: scrollBack ? 0.35 : 0.65))
            let finish = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: scrollBack ? 0.65 : 0.35))
            start.press(forDuration: 0.05, thenDragTo: finish)
        }
        XCTAssertTrue(more.isHittable, app.debugDescription)
        more.tap()
        XCTAssertTrue(picker.waitForExistence(timeout: 5), app.debugDescription)
    }

    func testReturnToCabinetAndReopenSameItem() throws {
        let app = try launchWardrobe()
        app.buttons["storage.open.handle"].tap()
        app.buttons["storage.category.accessories"].tap()
        checkReturn(app, to: app.buttons["性能压测裙装 #4"])
        XCTAssertTrue(app.navigationBars["我的收纳柜"].exists)
    }

    func testWardrobeAndCabinetFiltersKeepIndependentSelections() throws {
        let app = try launchWardrobe(fullPaymentFixture: true)
        let ownedDress = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "性能压测裙装 #2")).firstMatch
        let fullPaymentDress = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "性能压测裙装 #5")).firstMatch
        XCTAssertTrue(ownedDress.waitForExistence(timeout: 5))
        XCTAssertTrue(fullPaymentDress.exists)
        app.buttons["wardrobe.filter"].tap()
        try tapFilterMenuItem("状态", in: app)
        try tapFilterMenuItem("已售出", in: app)

        let wardrobeFiltered = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == NO"), object: ownedDress)
        XCTAssertEqual(XCTWaiter.wait(for: [wardrobeFiltered], timeout: 8), .completed)

        let open = app.buttons["storage.open.handle"]
        let accessories = app.buttons["storage.category.accessories"]
        open.tap()
        XCTAssertTrue(accessories.waitForExistence(timeout: 5))
        XCTAssertTrue(accessories.label.contains("1件"), accessories.label)
        accessories.tap()
        let item = app.buttons["性能压测裙装 #4"]
        XCTAssertTrue(item.waitForExistence(timeout: 8))

        app.buttons["storage.filter"].tap()
        try tapFilterMenuItem("状态", in: app)
        try tapFilterMenuItem("全款预约", in: app)
        XCTAssertTrue(app.staticTexts["没有找到这件收藏"].waitForExistence(timeout: 5))
        XCTAssertFalse(item.exists)
        app.navigationBars["我的收纳柜"].buttons["BackButton"].tap()
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        XCTAssertFalse(ownedDress.exists)
        XCTAssertFalse(fullPaymentDress.exists)

        open.tap()
        XCTAssertTrue(accessories.waitForExistence(timeout: 5))
        XCTAssertTrue(accessories.label.contains("0件"), accessories.label)
        try tapFilterMenuItem("筛选", in: app)
        try tapFilterMenuItem("清除筛选", in: app)
        XCTAssertTrue(accessories.label.contains("1件"), accessories.label)
        accessories.tap()
        XCTAssertTrue(item.waitForExistence(timeout: 8))
        app.navigationBars["我的收纳柜"].buttons["BackButton"].tap()
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        XCTAssertFalse(ownedDress.exists)
    }

    private func tapFilterMenuItem(_ title: String, in app: XCUIApplication) throws {
        let items = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", title))
        XCTAssertTrue(items.firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        let item = try XCTUnwrap(items.allElementsBoundByIndex.first(where: \.isHittable), app.debugDescription)
        item.tap()
    }

    func testReturnToDepositPlanAndReopenSameDress() throws {
        let app = try launchWardrobe()
        app.tabBars.buttons["心愿尾款"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "性能压测裙装 #1")).firstMatch
        if !row.isHittable { app.swipeUp() }
        checkReturn(app, to: row)
    }

    func testTopLeftModeOpensFullPaymentReservationsAndReturnsFromDetail() throws {
        let app = try launchWardrobe(fullPaymentFixture: true)
        let modeMenu = app.buttons["wardrobe.mode"]
        XCTAssertTrue(modeMenu.isHittable, app.debugDescription)
        modeMenu.tap()
        for title in ["少女衣橱", "心愿尾款", "全款预约"] {
            XCTAssertTrue(app.buttons[title].firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        }
        app.buttons["全款预约"].firstMatch.tap()

        let reservations = app.scrollViews["wardrobe.fullPaymentReservations"]
        XCTAssertTrue(reservations.waitForExistence(timeout: 8), app.debugDescription)
        let reserved = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "性能压测裙装 #5")).firstMatch
        let finalPayment = reservations.buttons.matching(NSPredicate(format: "label CONTAINS %@", "性能压测裙装 #1")).firstMatch
        XCTAssertFalse(finalPayment.exists)
        checkReturn(app, to: reserved)

        modeMenu.tap()
        app.buttons["心愿尾款"].firstMatch.tap()
        XCTAssertFalse(reservations.isHittable)
        XCTAssertFalse(reserved.isHittable)
    }

    func testSwitchDressWithListVisibleInWideWindow() throws {
        let device = XCUIDevice.shared
        let original = device.orientation
        device.orientation = .landscapeLeft
        defer { device.orientation = original }
        let app = try launchWardrobe(wide: true)
        let cards = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "wardrobe.item."))
        for title in ["性能压测裙装 #2", "性能压测裙装 #3"] {
            let card = cards.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
            XCTAssertTrue(card.waitForExistence(timeout: 5))
            card.tap()
            XCTAssertTrue(app.navigationBars["衣橱详情"].waitForExistence(timeout: 5))
            XCTAssertTrue(card.isHittable)
            let visibleName = app.staticTexts.matching(NSPredicate(format: "label == %@", title))
            let inDetail = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                visibleName.allElementsBoundByIndex.contains { $0.frame.minX > card.frame.maxX }
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [inDetail], timeout: 10), .completed, app.debugDescription)
        }
    }

    private func launchWardrobe(wide: Bool = false, fullPaymentFixture: Bool = false) throws -> XCUIApplication {
        #if !targetEnvironment(simulator)
        throw XCTSkip("此用例使用模拟器内存衣橱")
        #endif
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-app.selected_language", "zh-Hans",
                               "-newbieGuide.hasSeenWelcome", "YES", "-useCloudSync", "NO",
                               "--in-memory-wardrobe-perf", "--seed-wardrobe-perf", "--count", fullPaymentFixture ? "5" : "4",
                               "--seed-image-size", "200", "-UserPreference_ViewLayout", "双列"]
        if fullPaymentFixture { app.launchArguments.append("--seed-full-payment-reservation") }
        app.launch()
        let regular = app.windows.firstMatch.horizontalSizeClass == .regular
        try XCTSkipUnless(regular == wide, "用例需要对应的窗口宽度")
        let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "wardrobe.item.")).firstMatch
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let deadline = Date().addingTimeInterval(60)
        repeat {
            for label in ["不允许", "Don’t Allow", "Don't Allow"] {
                let deny = springboard.alerts.buttons[label].firstMatch
                if deny.exists && deny.isHittable { deny.tap() }
            }
            for label in ["少女心愿，进入应用", "完成"] {
                let button = app.buttons[label].firstMatch
                if button.exists && button.isHittable { button.tap() }
            }
            if card.exists && card.isHittable { break }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        } while Date() < deadline
        XCTAssertTrue(card.isHittable)
        return app
    }

    private func checkReturn(_ app: XCUIApplication, to sameCard: XCUIElement) {
        XCTAssertTrue(sameCard.waitForExistence(timeout: 8), app.debugDescription)
        let bar = app.navigationBars["衣橱详情"]
        sameCard.tap()
        XCTAssertTrue(bar.waitForExistence(timeout: 6))
        let back = bar.buttons.matching(NSPredicate(format: "identifier == 'BackButton' OR label IN %@",
                                                    ["返回", "Back", "衣橱", "少女衣橱", "心愿尾款", "全款预约", "我的收纳柜"])).firstMatch
        XCTAssertTrue(back.isHittable, bar.debugDescription)
        back.tap()
        XCTAssertTrue(sameCard.waitForExistence(timeout: 5))
        XCTAssertTrue(sameCard.isHittable)
        sameCard.tap()
        XCTAssertTrue(bar.waitForExistence(timeout: 6))
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.008, dy: 0.72))
        edge.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.88, dy: 0.72)))
        XCTAssertTrue(sameCard.waitForExistence(timeout: 5))
        XCTAssertTrue(sameCard.isHittable)
        XCTAssertFalse(bar.exists)
    }
}
