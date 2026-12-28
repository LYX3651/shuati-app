import XCTest

final class MathDeskTests: XCTestCase {
    func testTemplateAndReturnToDraft() {
        continueAfterFailure = false
        for bundle in ["com.shuati.app", "com.shuati.lite"] {
            let app = XCUIApplication(bundleIdentifier: bundle)
            app.launchEnvironment["SHUATI_DEMO"] = "math"
            app.launch()
            func tap(_ label: String) {
                let button = app.buttons[label].firstMatch
                XCTAssertTrue(button.waitForExistence(timeout: 12), "\(bundle) \(label)")
                button.tap()
            }
            tap("展开演算")
            tap("公式")
            tap("分数")
            tap("7")
            tap("下一空")
            tap("8")
            let source = app.textViews["我的公式"].firstMatch
            let saved = source.value as? String
            XCTAssertTrue(saved?.contains("\\frac{7}{8}") == true, saved ?? "Empty template")
            tap("收起演算")
            tap("数学演算")
            tap("公式")
            XCTAssertTrue(source.waitForExistence(timeout: 5))
            XCTAssertEqual(source.value as? String, saved)
            app.terminate()
        }
    }
}
