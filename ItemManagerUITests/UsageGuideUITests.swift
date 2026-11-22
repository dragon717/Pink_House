import XCTest

final class UsageGuideUITests: XCTestCase {
    @MainActor
    func testOpenLessonAndDismissVideoFromMe() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-newbieGuide.hasSeenWelcome", "YES", "-AppleLanguages", "(zh-Hans)",
                               "-AppleLocale", "zh_CN", "-app.selected_language", "zh-Hans"]
        app.launch()
        let me = app.tabBars.buttons["我"]
        let deadline = Date().addingTimeInterval(60)
        repeat {
            for name in ["少女心愿，进入应用", "完成"] {
                let button = app.buttons[name].firstMatch
                if button.exists && button.isHittable { button.tap() }
            }
            if me.exists && me.isHittable { break }
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        } while Date() < deadline
        XCTAssertTrue(me.isHittable)
        me.tap()
        let guideLink = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "使用教程")).firstMatch
        XCTAssertTrue(guideLink.waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["魔法任务"].exists)
        guideLink.tap()
        let lesson = app.buttons["录入第一件裙装"]
        XCTAssertTrue(lesson.waitForExistence(timeout: 5))
        lesson.tap()
        let video = app.buttons["观看操作演示"]
        XCTAssertTrue(video.waitForExistence(timeout: 5))
        video.tap()
        let done = app.buttons["完成"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
        XCTAssertTrue(video.isHittable)
    }
}
