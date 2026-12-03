import AppIntentsTesting
import XCTest

@available(iOS 27.0, *)
final class PinkHouseAppIntentsUITests: XCTestCase {
    private let definitions = IntentDefinitions(bundleIdentifier: "bugod2.ItemManager")

    func testSystemRunsWardrobeCount() async throws {
        let result = try await definitions.intents["CountPinkHouseClothingIntent"].makeIntent().run()
        let count: Int = try result.value
        XCTAssertGreaterThanOrEqual(count, 0)
    }

    @MainActor func testSystemIntentOpensTimeHall() async throws {
        let app = XCUIApplication()
        app.launchArguments += ["-newbieGuide.hasSeenWelcome", "YES", "-AppleLanguages", "(zh-Hans)"]
        app.launch()
        if app.buttons["少女心愿，进入应用"].exists { app.buttons["少女心愿，进入应用"].tap() }
        let done = app.buttons["完成"].firstMatch
        if done.waitForExistence(timeout: 5), done.isHittable { done.tap() }
        let page = definitions.enums["PinkHousePage"].makeCase("timeHall")
        try await definitions.intents["OpenPinkHousePageIntent"].makeIntent(page: page).run()
        XCTAssertTrue(app.navigationBars["店家上新"].waitForExistence(timeout: 12))
    }
}
