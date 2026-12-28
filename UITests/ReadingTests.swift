import XCTest

final class ReadingTests: XCTestCase {
    func testPDFTimeRecordedOnReturn() {
        continueAfterFailure = false
        for bundle in ["com.shuati.app", "com.shuati.lite"] {
            let app = XCUIApplication(bundleIdentifier: bundle)
            app.launchEnvironment["SHUATI_DEMO"] = "pdfTiming"
            app.launch()
            let page = app.webViews.firstMatch
            XCTAssertTrue(page.buttons["页码与目录"].firstMatch.waitForExistence(timeout: 20), bundle)
            XCTAssertTrue(app.staticTexts["等待计时"].firstMatch.exists)
            let back = page.buttons["返回"].firstMatch
            XCTAssertTrue(back.waitForExistence(timeout: 5))
            back.tap()
            XCTAssertTrue(app.staticTexts["PDF 计时已保存"].firstMatch.waitForExistence(timeout: 10), bundle)
            app.terminate()
        }
    }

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
            // Wait for the native container and the first WebKit accessibility tree
            // separately. A cold AX snapshot can take >12s on a loaded simulator.
            XCTAssertTrue(page.waitForExistence(timeout: 20), bundle)
            XCTAssertTrue(page.buttons["添加第一份文档"].firstMatch.waitForExistence(timeout: 60), bundle)
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "\(bundle)-empty-shelf"
            shot.lifetime = .keepAlways
            add(shot)

            // WebKit includes the row's secondary description in the accessibility label.
            let paste = page.buttons.matching(NSPredicate(format: "label CONTAINS %@", "粘贴文字")).firstMatch
            XCTAssertTrue(paste.waitForExistence(timeout: 6), bundle)
            let ask = page.buttons["问 AI"].firstMatch
            XCTAssertTrue(ask.waitForExistence(timeout: 6), bundle)
            ask.tap()
            let settings = page.buttons["刷题 AI 设置"].firstMatch
            XCTAssertTrue(settings.waitForExistence(timeout: 5))
            settings.tap()
            let form = app.descendants(matching: .any)["AI 讲解接口"].firstMatch
            XCTAssertTrue(form.waitForExistence(timeout: 10), bundle)
            app.terminate()
        }
    }
}
