import XCTest

/// 按用户的真实操作恢复备份：设置 → 从备份恢复 → 系统文件选择器 → 确认
final class RestoreTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func testStandard() { restore("com.shuati.app") }
    func testLite() { restore("com.shuati.lite") }
    /// 从「导入题库」多选入口选备份：需要点「打开」
    func testStandardMultiple() { restore("com.shuati.app", button: "导入题库（.zip / .json）") }

    private func restore(_ id: String, button: String = "从备份恢复") {
        let app = XCUIApplication(bundleIdentifier: id)
        app.launch()
        app.buttons["设置"].firstMatch.tap()
        let entry = app.buttons[button].firstMatch
        for _ in 0..<12 where !(entry.exists && entry.isHittable) { app.swipeUp() }
        shot(app, "\(id)-1-settings")
        entry.tap()

        // 模拟器首次打开文件选择器可能长时间白屏，先等它加载出来
        _ = app.buttons["Browse"].firstMatch.waitForExistence(timeout: 60)
        let file = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '刷题备份' OR identifier CONTAINS '刷题备份'")).firstMatch
        if !file.waitForExistence(timeout: 8) {
            for name in ["Browse", "浏览", "On My iPhone", "我的 iPhone"] {
                let b = app.descendants(matching: .any)[name].firstMatch
                if !file.exists, b.waitForExistence(timeout: 2), b.isHittable { b.tap() }
            }
        }
        shot(app, "\(id)-2-picker")
        guard file.waitForExistence(timeout: 25) else { print(app.debugDescription); return XCTFail("文件选择器里找不到备份") }
        file.tap()
        for name in ["Open", "打开"] {
            let b = app.buttons[name].firstMatch
            if b.waitForExistence(timeout: 2), b.isHittable { b.tap(); break }
        }
        let password = app.secureTextFields["backup.password"].firstMatch
        guard password.waitForExistence(timeout: 10) else { return XCTFail("未要求解锁加密备份") }
        shot(app, "\(id)-unlock")
        password.tap()
        password.typeText("ShuatiTest034")
        app.buttons["解锁"].firstMatch.tap()
        let confirm = app.buttons["恢复并替换"].firstMatch
        let ok = confirm.waitForExistence(timeout: 10)
        shot(app, "\(id)-3-confirm")
        guard ok else { print(app.debugDescription); return XCTFail("没有出现恢复确认") }
        confirm.tap()
        XCTAssertTrue(app.staticTexts["恢复完成"].waitForExistence(timeout: 10), "没有提示恢复完成")
        shot(app, "\(id)-4-done")
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }
}
