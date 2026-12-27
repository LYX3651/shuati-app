import XCTest

final class ReadingTests: XCTestCase {
    func testEmptyShelfAndSharedAISettings() {
        continueAfterFailure = false
        for bundle in ["com.shuati.app", "com.shuati.lite"] {
            let app = XCUIApplication(bundleIdentifier: bundle)
            app.launch()
            let favorite = app.buttons["收藏"].firstMatch
            XCTAssertTrue(favorite.waitForExistence(timeout: 10), bundle)
            favorite.tap()
            let done = app.buttons["完成"].firstMatch
            XCTAssertTrue(done.waitForExistence(timeout: 5))
            done.tap()

            let reader = app.buttons["研读"].firstMatch
            XCTAssertTrue(reader.waitForExistence(timeout: 5))
            reader.tap()
            let page = app.webViews.firstMatch
            XCTAssertTrue(page.buttons["添加第一份文档"].firstMatch.waitForExistence(timeout: 15), bundle)
            XCTAssertTrue(page.buttons["粘贴文字"].firstMatch.exists)
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "\(bundle)-empty-shelf"
            shot.lifetime = .keepAlways
            add(shot)

            page.buttons["问 AI"].firstMatch.tap()
            let settings = page.buttons["刷题 AI 设置"].firstMatch
            XCTAssertTrue(settings.waitForExistence(timeout: 5))
            settings.tap()
            XCTAssertTrue(app.navigationBars["AI 讲解接口"].firstMatch.waitForExistence(timeout: 6))
            app.terminate()
        }
    }
}
