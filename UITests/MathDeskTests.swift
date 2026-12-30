import XCTest

final class MathDeskTests: XCTestCase {
    func testOrdinaryPracticeHasNoMathTools() {
        continueAfterFailure = false
        for bundle in ["com.shuati.app", "com.shuati.lite"] {
            let app = XCUIApplication(bundleIdentifier: bundle)
            app.launchEnvironment["SHUATI_DEMO"] = "fill"
            app.launch()
            XCTAssertTrue(app.buttons["查看答案"].firstMatch.waitForExistence(timeout: 60), bundle)
            for label in ["数学演算", "收起演算", "展开演算", "公式", "魔法圈画", "校准本题", "校准解析"] {
                XCTAssertFalse(app.buttons[label].firstMatch.exists, label)
            }
            app.terminate()
        }
    }

    func testMagicSelectionAndSendPreview() {
        continueAfterFailure = false
        for bundle in ["com.shuati.app", "com.shuati.lite"] {
            let app = XCUIApplication(bundleIdentifier: bundle)
            app.launchEnvironment["SHUATI_DEMO"] = "magic"
            app.launch()
            for label in ["帮我计算", "转文字", "问 AI"] {
                XCTAssertTrue(app.buttons[label].firstMatch.waitForExistence(timeout: 15), label)
            }
            app.buttons["问 AI"].firstMatch.tap()
            XCTAssertTrue(app.buttons["发送圈内图片"].firstMatch.waitForExistence(timeout: 15))
            XCTAssertTrue(app.buttons["复制图片"].firstMatch.exists)
            XCTAssertTrue(app.buttons["检测读图"].firstMatch.exists)
            let preview = XCTAttachment(screenshot: app.screenshot())
            preview.name = "Image input - " + bundle
            preview.lifetime = .keepAlways
            add(preview)
            app.buttons["仅文字"].firstMatch.tap()
            XCTAssertTrue(app.buttons["仅发送文字"].firstMatch.waitForExistence(timeout: 8))
            XCTAssertFalse(app.buttons["检测读图"].firstMatch.exists)
            XCTAssertTrue(app.textViews["核对选区文字"].firstMatch.exists)
            app.terminate()
        }
    }

    func testSingleQuestionAndExplanationCalibration() {
        continueAfterFailure = false
        for bundle in ["com.shuati.app", "com.shuati.lite"] {
            let app = XCUIApplication(bundleIdentifier: bundle)
            app.launchEnvironment["SHUATI_DEMO"] = "inline"
            app.launch()
            func button(_ label: String) -> XCUIElement {
                let control = app.buttons[label].firstMatch
                XCTAssertTrue(control.waitForExistence(timeout: 20), "\(bundle) \(label)")
                return control
            }
            button("校准本题").tap()
            _ = button("恢复本题")
            XCTAssertFalse(app.buttons["校准解析"].firstMatch.exists)
            button("查看答案").tap()
            button("校准解析").tap()
            _ = button("恢复解析")
            button("恢复本题").tap()
            _ = button("校准本题")
            button("恢复解析").tap()
            _ = button("校准解析")
            app.terminate()
        }
    }

    func testFormulaLayoutAndReset() {
        continueAfterFailure = false
        for bundle in ["com.shuati.app", "com.shuati.lite"] {
            let app = XCUIApplication(bundleIdentifier: bundle)
            app.launchEnvironment["SHUATI_DEMO"] = "typeset"
            app.launch()
            let apply = app.buttons["应用所选排版"].firstMatch
            XCTAssertTrue(apply.waitForExistence(timeout: 25), bundle)
            apply.tap()
            let reset = app.buttons["全部恢复原样"].firstMatch
            XCTAssertTrue(reset.waitForExistence(timeout: 20), bundle)
            reset.tap()
            let confirm = app.alerts.buttons["恢复原样"].firstMatch
            XCTAssertTrue(confirm.waitForExistence(timeout: 8), bundle)
            confirm.tap()
            XCTAssertTrue(apply.waitForExistence(timeout: 20), bundle)
            app.terminate()
        }
    }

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
            tap("魔法圈画")
            tap("取消")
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
