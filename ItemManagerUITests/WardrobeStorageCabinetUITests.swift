import XCTest

@MainActor
final class WardrobeStorageCabinetUITests: XCTestCase {
    func testReorderBuiltInCabinetInDrawerAndRoom() {
        let app = launchStorage()
        openDrawer(in: app)
        app.buttons["storage.sort.open"].tap()
        let navigation = app.navigationBars["调整顺序"]
        XCTAssertTrue(navigation.waitForExistence(timeout: 8), app.debugDescription)
        let wardrobe = app.cells.containing(.staticText, identifier: "衣柜").firstMatch
        let accessories = app.cells.containing(.staticText, identifier: "配饰柜").firstMatch
        XCTAssertTrue(accessories.isHittable, app.debugDescription)
        accessories.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5))
            .press(forDuration: 0.6, thenDragTo: wardrobe.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.1)))
        XCTAssertLessThan(accessories.frame.minY, wardrobe.frame.minY, app.debugDescription)

        navigation.buttons["storage.sort.save"].tap()
        XCTAssertTrue(navigation.waitForNonExistence(timeout: 8))
        let first = app.buttons["storage.category.accessories"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertLessThan(first.frame.minY, app.buttons["storage.category.wardrobe"].frame.minY)
        first.tap()
        let rail = app.buttons["storage.rail.accessories"]
        XCTAssertTrue(rail.waitForExistence(timeout: 8))
        XCTAssertLessThan(rail.frame.minY, app.buttons["storage.rail.wardrobe"].frame.minY)
    }

    func testCreateCabinetCancelThenConfirmDeletion() {
        let app = launchStorage()
        let open = app.buttons["storage.open.handle"]
        openDrawer(in: app)
        let add = app.buttons["storage.cabinet.add"]
        if !add.isHittable { app.scrollViews["storage.drawer.cabinets"].swipeUp() }
        add.tap()
        let field = app.textFields["storage.custom.name"]
        field.tap()
        field.typeText("TestCabinet")
        app.buttons["storage.custom.save"].tap()

        let manage = app.buttons["管理柜子"]
        XCTAssertTrue(manage.waitForExistence(timeout: 8))
        manage.tap()
        app.buttons["删除柜子"].tap()
        let alert = app.alerts["删除「TestCabinet」？"]
        XCTAssertTrue(alert.exists)
        alert.buttons["取消"].tap()
        manage.tap()
        app.buttons["删除柜子"].tap()
        alert.buttons["删除柜子"].tap()
        XCTAssertTrue(open.waitForExistence(timeout: 8))
        openDrawer(in: app)
        XCTAssertTrue(app.buttons["storage.category.bags"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "storage.category.custom/")).firstMatch.exists)
    }

    func testBuiltInIconChangesPreviewAndSavedCabinetArtwork() {
        let app = launchStorage()
        openDrawer(in: app)
        app.buttons["storage.category.accessories"].tap()
        let add = app.buttons["storage.cabinet.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 8), app.debugDescription)
        add.tap()
        let preview = app.descendants(matching: .any)["storage.custom.icon.preview"].firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 8), app.debugDescription)
        XCTAssertEqual(preview.value as? String, "蝴蝶结")
        let bow = preview.screenshot().pngRepresentation

        let star = app.buttons["storage.custom.icon.star"]
        star.tap()
        XCTAssertEqual(preview.value as? String, "星星")
        XCTAssertNotEqual(preview.screenshot().pngRepresentation, bow)

        let field = app.textFields["storage.custom.name"]
        field.tap()
        field.typeText("IconCabinet")
        app.buttons["storage.custom.save"].tap()
        let railItem = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "storage.rail.custom/")).firstMatch
        XCTAssertTrue(railItem.waitForExistence(timeout: 8), app.debugDescription)
        let savedStar = railItem.screenshot().pngRepresentation

        let manage = app.buttons["管理柜子"]
        XCTAssertTrue(manage.isHittable)
        manage.tap()
        app.buttons["编辑柜子"].tap()
        XCTAssertTrue(preview.waitForExistence(timeout: 8))
        XCTAssertEqual(preview.value as? String, "星星")
        app.buttons["storage.custom.icon.hat"].tap()
        XCTAssertEqual(preview.value as? String, "礼帽")
        app.buttons["storage.custom.save"].tap()
        XCTAssertTrue(railItem.waitForExistence(timeout: 8))
        XCTAssertNotEqual(railItem.screenshot().pngRepresentation, savedStar)

        manage.tap()
        app.buttons["编辑柜子"].tap()
        XCTAssertTrue(preview.waitForExistence(timeout: 8))
        XCTAssertEqual(preview.value as? String, "礼帽")
        let photo = app.buttons["storage.custom.photo.select"]
        if !photo.isHittable { app.swipeUp() }
        XCTAssertTrue(photo.exists)
    }

    func testIllustratedHairClipCanBeSavedDirectlyFromBuiltInIcons() {
        let app = launchStorage()
        openDrawer(in: app)
        app.buttons["storage.category.accessories"].tap()
        let add = app.buttons["storage.cabinet.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 8), app.debugDescription)
        add.tap()

        let preview = app.descendants(matching: .any)["storage.custom.icon.preview"].firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 8))
        let hairClip = app.buttons["storage.custom.icon.hairClip"]
        if !hairClip.isHittable { app.swipeUp() }
        XCTAssertTrue(hairClip.isHittable, app.debugDescription)
        hairClip.tap()
        XCTAssertFalse(app.buttons["storage.custom.icon.tags"].exists)
        XCTAssertFalse(app.buttons["storage.custom.icon.types"].exists)

        let field = app.textFields["storage.custom.name"]
        if !field.isHittable { app.swipeDown() }
        XCTAssertEqual(preview.value as? String, "发夹")
        field.tap()
        field.typeText("TypeCabinet")
        app.buttons["storage.custom.save"].tap()
        let manage = app.buttons["管理柜子"]
        XCTAssertTrue(manage.waitForExistence(timeout: 8))
        manage.tap()
        app.buttons["编辑柜子"].tap()
        XCTAssertTrue(preview.waitForExistence(timeout: 8))
        XCTAssertEqual(preview.value as? String, "发夹")
    }

    func testCabinetItemsCanSortByPriceAndManualOrder() {
        let app = launchStorage(count: 8)
        openDrawer(in: app)
        app.buttons["storage.category.accessories"].tap()
        let sort = app.buttons["storage.item.sort"]
        XCTAssertTrue(sort.waitForExistence(timeout: 8), app.debugDescription)
        app.buttons["列表"].tap()
        let older = app.staticTexts["性能压测裙装 #4"]
        let newer = app.staticTexts["性能压测裙装 #8"]
        XCTAssertTrue(older.waitForExistence(timeout: 8), app.debugDescription)
        XCTAssertLessThan(newer.frame.minX, older.frame.minX)

        sort.tap()
        app.buttons["价格从低到高"].tap()
        XCTAssertLessThan(older.frame.minX, newer.frame.minX)

        sort.tap()
        app.buttons["自定义顺序"].tap()
        let sheet = app.navigationBars["调整顺序"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 8), app.debugDescription)
        let first = app.cells.containing(.staticText, identifier: "性能压测裙装 #4").firstMatch
        let second = app.cells.containing(.staticText, identifier: "性能压测裙装 #8").firstMatch
        second.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5))
            .press(forDuration: 0.6, thenDragTo: first.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.1)))
        XCTAssertLessThan(second.frame.minY, first.frame.minY)
        sheet.buttons["storage.item.sort.save"].tap()
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 8), app.debugDescription)
        XCTAssertLessThan(newer.frame.minX, older.frame.minX)
    }

    func testShoesReorderOnTheCabinetAndListCards() {
        let app = launchStorage(count: 8, seedShoes: true)
        openDrawer(in: app)
        app.buttons["storage.category.shoes"].tap()
        let room = app.navigationBars["我的收纳柜"]
        let sort = app.buttons["storage.item.sort"]
        XCTAssertTrue(sort.waitForExistence(timeout: 8), app.debugDescription)

        let older = app.buttons["性能压测裙装 #4"]
        let newer = app.buttons["性能压测裙装 #8"]
        XCTAssertTrue(older.waitForExistence(timeout: 8), app.debugDescription)
        XCTAssertLessThan(newer.frame.minX, older.frame.minX)

        sort.tap()
        app.buttons["自定义顺序"].tap()
        let done = room.buttons["storage.item.sort.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertFalse(app.navigationBars["调整顺序"].exists)
        let center = CGVector(dx: 0.5, dy: 0.5)
        newer.coordinate(withNormalizedOffset: center)
            .press(forDuration: 1, thenDragTo: older.coordinate(withNormalizedOffset: center),
                   withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertLessThan(older.frame.minX, newer.frame.minX)
        done.tap()
        XCTAssertTrue(sort.waitForExistence(timeout: 5))

        app.buttons["列表"].tap()
        let olderLabel = app.staticTexts["性能压测裙装 #4"]
        let newerLabel = app.staticTexts["性能压测裙装 #8"]
        XCTAssertTrue(newerLabel.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertLessThan(olderLabel.frame.minX, newerLabel.frame.minX)

        sort.tap()
        app.buttons["自定义顺序"].tap()
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        olderLabel.coordinate(withNormalizedOffset: center)
            .press(forDuration: 1, thenDragTo: newerLabel.coordinate(withNormalizedOffset: center),
                   withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertLessThan(newerLabel.frame.minX, olderLabel.frame.minX)
        room.buttons["storage.item.sort.cancel"].tap()
        XCTAssertTrue(sort.waitForExistence(timeout: 5))
        XCTAssertLessThan(olderLabel.frame.minX, newerLabel.frame.minX)
    }

    private func launchStorage(count: Int = 2, seedShoes: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-newbieGuide.hasSeenWelcome", "YES", "-AppleLanguages", "(zh-Hans)",
                               "-app.selected_language", "zh-Hans", "-useCloudSync", "NO",
                               "--in-memory-wardrobe-perf", "--seed-wardrobe-perf", "--count", String(count),
                               "--seed-image-size", "200", "-UserPreference_ViewLayout", "双列"]
        if seedShoes { app.launchArguments.append("--seed-storage-shoes") }
        app.launchEnvironment["PINK_HOUSE_STORAGE_TEST_SUITE"] = "pink-house-storage-ui-tests-" + UUID().uuidString
        app.launch()
        let open = app.buttons["storage.open.handle"]
        let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "wardrobe.item.")).firstMatch
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let deadline = Date().addingTimeInterval(60)
        repeat {
            for title in ["不允许", "Don’t Allow", "Don't Allow"] {
                let deny = springboard.alerts.buttons[title].firstMatch
                if deny.exists && deny.isHittable { deny.tap() }
            }
            for title in ["少女心愿，进入应用", "完成"] {
                let button = app.buttons[title].firstMatch
                if button.exists && button.isHittable { button.tap() }
            }
            if card.exists && card.isHittable && open.isHittable { break }
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        } while Date() < deadline
        XCTAssertTrue(open.isHittable)
        XCTAssertTrue(card.isHittable)
        return app
    }

    private func openDrawer(in app: XCUIApplication) {
        let open = app.buttons["storage.open.handle"]
        let sort = app.buttons["storage.sort.open"]
        open.tap()
        if !sort.waitForExistence(timeout: 3), open.isHittable {
            open.tap()
        }
        XCTAssertTrue(sort.waitForExistence(timeout: 5), app.debugDescription)
    }
}
