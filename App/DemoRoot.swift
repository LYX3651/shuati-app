#if DEBUG
import SwiftUI

struct DemoRoot: View {
    let name: String

    var body: some View {
        switch name {
        case "typeset", "typeset390", "typeset768", "typeset1440": Demo.layoutScreen(name)
        case "inline", "inline390", "inline768", "inline1440",
             "magic", "magic390", "magic768", "magic1440", "math", "math390", "math768", "math1440": MathDemo(name: name) { QuizView(session: $0) }
        case "quiz": quiz(Demo.session(.single))
        case "multiple": quiz(Demo.session(.multiple))
        case "fill": quiz(Demo.session(.fill))
        case "essay": quiz(Demo.session(.essay, reveal: true))
        case "recite": quiz(Demo.session(.single, recite: true))
        case "last": quiz(lastSession)
        case "wrong": QuestionListScreen(kind: .wrong)
        case "wrongbank": NavigationStack { BankQuestionListView(kind: .wrong, bankId: "law-2026") }
        case "bank": NavigationStack { BankDetailView(bankId: "law-2026") }
        case "exam": ExamHomeView()
        case "examrun": if let s = ExamSession(config: ExamConfig(), store: QuizStore.shared) { ExamView(session: s) { _ in } }
        case "settings": SettingsView()
        case "providers": NavigationStack { AISettingsView() }
        case "weekly", "monthly", "yearly": NavigationStack { Demo.report(name) }
        case "pdfTiming": PDFTimingDemo()
        case "opening": LaunchArtwork(progress: 0.68)
        case "prep": NavigationStack { ExamPrepView(bankID: "law-2026") }
        case "materials": NavigationStack { ExamPrepView(bankID: "law-2026", initialTab: 1) }
        case "memory": NavigationStack { MemoryCurveView() }
        case "review": NavigationStack { DailyReviewView(now: Demo.reviewDate) }
        case "studylog": NavigationStack { StudyLogView() }
        case "widgets": DemoWidgets()
        default: RootView().onAppear { if name == "backup" { Demo.runBackup() } }
        }
    }

    private var lastSession: QuizSession? {
        let s = Demo.session(.single)
        s?.jump(to: (s?.count ?? 1) - 1)
        return s
    }

    @ViewBuilder
    private func quiz(_ s: QuizSession?) -> some View {
        if let s { QuizView(session: s) } else { Text("没有题目") }
    }
}
#endif
