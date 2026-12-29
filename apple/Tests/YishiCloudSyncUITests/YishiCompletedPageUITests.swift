import XCTest

#if DEBUG
@MainActor
final class YishiCompletedPageUITests: XCTestCase {
    func testOldListReproduction() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "--seed-demo", "--demo-later", "--demo-later-reset", "--demo-light", "--demo-completed=60",
            "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN",
        ]
        #if os(macOS)
        app.launchMacUITest()
        let row = app.disclosureTriangles.matching(NSPredicate(format: "label BEGINSWITH '已完成 · '")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        attach("before", app)
        row.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 26, dy: 6)).click()
        #else
        app.launch()
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '已完成 · '")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        attach("before", app)
        row.tap()
        #endif
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 2))
        attach("after", app)
    }

    private func attach(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
#endif
