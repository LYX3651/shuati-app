import SwiftUI

typealias MemoryQuizView = LiteQuizView

// Use the Lite palette and native grouped surfaces, without requiring Liquid Glass.
enum StudyLogStyle {
    static let accent = LiteColor.accent
    static let violet = Color(red: 0.55, green: 0.38, blue: 0.94)
    static let correct = LiteColor.correct
    static let wrong = LiteColor.wrong
    static var backdrop: some View {
        Color(UIColor.systemGroupedBackground)
            .overlay(LinearGradient(gradient: Gradient(colors: [accent.opacity(0.12), .clear]),
                                    startPoint: .top, endPoint: .center))
            .edgesIgnoringSafeArea(.all)
    }

    static func ring(_ progress: Double) -> some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.08), lineWidth: 8)
            Circle().trim(from: 0, to: CGFloat(progress))
                .stroke(AngularGradient(gradient: Gradient(colors: [accent, violet, accent]), center: .center),
                        style: StrokeStyle(lineWidth: 8, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}

extension View {
    func logSurface(_ radius: CGFloat, tint: Color? = nil) -> some View {
        background(RoundedRectangle(cornerRadius: min(radius, 20), style: .continuous)
            .fill(Color(UIColor.secondarySystemGroupedBackground)))
    }
}
