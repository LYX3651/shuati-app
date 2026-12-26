import XCTest

final class StudyReportTests: XCTestCase {
    func testFirstDayAfterCalendarPadding() {
        continueAfterFailure = false
        // December 2026 starts on Tuesday, so Monday is a blank cell.
        for bundle in ["com.shuati.app", "com.shuati.lite"] {
            let app = XCUIApplication(bundleIdentifier: bundle)
            app.launchEnvironment["SHUATI_DEMO"] = "monthly"
            app.launch()
            let first = app.buttons["report.day.1"].firstMatch
            XCTAssertTrue(first.waitForExistence(timeout: 12), "Missing first day: \(bundle)")
            let second = app.buttons["report.day.2"].firstMatch
            XCTAssertTrue(second.exists)
            XCTAssertLessThan(first.frame.midX, second.frame.midX)
            XCTAssertEqual(first.frame.midY, second.frame.midY, accuracy: 2)
            app.terminate()
        }
    }
}
