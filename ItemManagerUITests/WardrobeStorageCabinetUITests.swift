import XCTest

@MainActor
final class WardrobeStorageCabinetUITests: XCTestCase {
    func testCreateCabinetCancelThenConfirmDeletion() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-newbieGuide.hasSeenWelcome", "YES", "-AppleLanguages", "(zh-Hans)",
                               "-app.selected_language", "zh-Hans", "-useCloudSync", "NO"]
        app.launchEnvironment["PINK_HOUSE_STORAGE_TEST_SUITE"] = "pink-house-storage-ui-tests-" + UUID().uuidString
        app.launch()
        let open = app.buttons["storage.open.handle"]
        let deadline = Date().addingTimeInterval(60)
        repeat {
            for title in ["少女心愿，进入应用", "完成"] {
                let button = app.buttons[title].firstMatch
                if button.exists && button.isHittable { button.tap() }
            }
            if open.exists && open.isHittable { break }
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        } while Date() < deadline
        XCTAssertTrue(open.isHittable)
        open.tap()
        app.buttons["storage.cabinet.add"].tap()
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
        open.tap()
        XCTAssertTrue(app.buttons["storage.category.bags"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "storage.category.custom/")).firstMatch.exists)
    }
}
