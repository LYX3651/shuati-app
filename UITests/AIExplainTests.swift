import XCTest

final class AIExplainTests: XCTestCase {
    /// 内置题库和互通测试题库的首道单选题都有 A–D 四项。
    func testShowsOptionsAndKeepsFavoriteWhenReopened() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["SHUATI_DEMO"] = "recite"
        app.launch()

        let reveal = app.buttons["查看答案"].firstMatch
        XCTAssertTrue(reveal.waitForExistence(timeout: 8))
        let saved = app.buttons["取消收藏"].firstMatch
        let alreadySaved = saved.exists
        reveal.tap()

        let explain = app.buttons.matching(NSPredicate(format: "label CONTAINS 'AI' AND label CONTAINS '讲解'")).firstMatch
        for _ in 0..<2 {
            XCTAssertTrue(explain.waitForExistence(timeout: 5))
            for _ in 0..<3 where !explain.isHittable { app.swipeUp() }
            explain.tap()
            let close = app.buttons["关闭讲解"].firstMatch
            XCTAssertTrue(close.waitForExistence(timeout: 5))
            for key in ["A", "B", "C", "D"] {
                let row = app.descendants(matching: .any)["ai.option.\(key)"].firstMatch
                XCTAssertTrue(row.waitForExistence(timeout: 3), "缺少选项 \(key)")
                XCTAssertTrue(row.label.contains(key) && row.label.count > key.count, "缺少选项内容")
            }
            close.tap()
            XCTAssertTrue(saved.waitForExistence(timeout: 5), "退出讲解后题目应保持收藏")
        }
        if !alreadySaved { saved.tap() }
    }
}
