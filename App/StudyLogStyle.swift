import SwiftUI

typealias MemoryQuizView = QuizView

enum StudyLogStyle {
    static let accent = Theme.accent
    static let violet = Theme.violet
    static let correct = Theme.correct
    static let wrong = Theme.wrong
    static var backdrop: some View { AuroraBackground(speed: 0.2) }
    static func ring(_ progress: Double) -> some View {
        RingView(progress: progress, lineWidth: 8)
    }
}

extension View {
    func logSurface(_ radius: CGFloat, tint: Color? = nil) -> some View {
        glassCard(radius, tint: tint)
    }
}
