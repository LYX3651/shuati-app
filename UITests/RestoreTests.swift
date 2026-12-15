import XCTest

final class ReproTests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "com.shuati.app")
    private var log: [String] = []

    func testMatrix() {
        for old in ["1", "0"] {
            for d in ["0", "0.15", "0.3", "0.45", "0.6", "0.9"] { log.append("picker old=\(old) delay=\(d): \(picker(old, d))") }
            log.append("openurl old=\(old): \(openURL(old))")
        }
        for l in log { print("RESULT \(l)") }
    }

    private func start(_ old: String, _ delay: String) {
        app.launchEnvironment = ["REPRO_OLD": old, "REPRO_DELAY": delay]
        app.launch()
    }

    private func outcome(_ name: String) -> String {
        let confirm = app.buttons["恢复并替换"].firstMatch
        guard confirm.waitForExistence(timeout: 8) else {
            shot(name)
            let t = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '失败' OR label CONTAINS '正在导入'")).firstMatch
            return "NO CONFIRM " + (t.exists ? t.label : "")
        }
        confirm.tap()
        let done = app.staticTexts["恢复完成"].waitForExistence(timeout: 15)
        if !done { shot(name) }
        return done ? "ok" : "NOT DONE"
    }

    private func picker(_ old: String, _ delay: String) -> String {
        start(old, delay)
        app.buttons["设置"].firstMatch.tap()
        let entry = app.buttons["从备份恢复"].firstMatch
        for _ in 0..<12 where !(entry.exists && entry.isHittable) { app.swipeUp() }
        guard entry.exists else { return "no entry" }
        entry.tap()
        let browse = app.buttons["Browse"].firstMatch
        _ = browse.waitForExistence(timeout: 60)
        let file = app.cells.matching(NSPredicate(format: "label CONTAINS '刷题备份'")).firstMatch
        if !file.waitForExistence(timeout: 4) { browse.tap() }
        guard file.waitForExistence(timeout: 10) else { shot("nofile"); return "no file" }
        file.tap()
        let open = app.buttons["Open"].firstMatch
        if open.waitForExistence(timeout: 2), open.isHittable { open.tap() }
        return outcome("picker-\(old)-\(delay)")
    }

    private func openURL(_ old: String) -> String {
        start(old, "0")
        app.open(URL(fileURLWithPath: "/tmp/open/刷题备份-open.zip"))
        return outcome("open-\(old)")
    }

    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }
}
