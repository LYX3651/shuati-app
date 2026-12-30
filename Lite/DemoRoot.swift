#if DEBUG
import SwiftUI

struct DemoRoot: View {
    let name: String

    var body: some View {
        content
    }

    @ViewBuilder
    private var content: some View {
        if name.hasPrefix("typeset") {
            Demo.layoutScreen(name)
        } else if name.hasPrefix("math") || name.hasPrefix("magic") || name.hasPrefix("inline") {
            MathDemo(name: name) { LiteQuizView(session: $0) }
        } else if name == "fill", let s = Demo.session(.fill) {
            LiteQuizView(session: s)
        } else if name == "essay", let s = Demo.session(.essay, reveal: true) {
            LiteQuizView(session: s)
        } else if name == "wrong" {
            LiteListView(isWrong: true)
        } else if name == "studylog" {
            NavigationView { StudyLogView() }.navigationViewStyle(StackNavigationViewStyle())
        } else if ["weekly","monthly","yearly"].contains(name) {
            NavigationView { Demo.report(name) }.navigationViewStyle(StackNavigationViewStyle())
        } else if name == "pdfTiming" {
            PDFTimingDemo()
        } else if name == "opening" {
            LaunchArtwork(progress: 0.68)
        } else if name == "prep" || name == "materials" {
            NavigationView { ExamPrepView(bankID: "law-2026", initialTab: name == "prep" ? 0 : 1) }.navigationViewStyle(StackNavigationViewStyle())
        } else if name == "memory" {
            NavigationView { MemoryCurveView() }.navigationViewStyle(StackNavigationViewStyle())
        } else if name == "review" {
            NavigationView { DailyReviewView(now: Demo.reviewDate) }.navigationViewStyle(StackNavigationViewStyle())
        } else if name == "providers" {
            NavigationView { AISettingsView() }.navigationViewStyle(StackNavigationViewStyle())
        } else if name == "settings" {
            LiteSettingsView()
        } else {
            LiteRootView().onAppear { if name == "backup" { Demo.runBackup() } }
        }
    }
}
#endif
