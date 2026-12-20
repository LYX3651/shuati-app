import ActivityKit
import SwiftUI
import WidgetKit

@available(iOSApplicationExtension 16.1, *)
struct StudyLiveWidget: Widget {
    private let accent = Color(red: 0.52, green: 0.79, blue: 1)

    private func progress(_ state: StudyAttributes.ContentState) -> String {
        state.total > 0 ? "\(state.current)/\(state.total)" : "\(state.today) 题"
    }

    private func title(_ state: StudyAttributes.ContentState) -> String {
        state.total == 0 ? "今日刷题" : (state.exam ? "模拟考试" : "继续练习")
    }

    var body: some WidgetConfiguration {
        // Use ActivityKit's default app launch. No file URL or navigation reset on tap.
        ActivityConfiguration(for: StudyAttributes.self) { context in
            HStack(spacing: 14) {
                Image(systemName: "book.fill").font(.title2).foregroundColor(accent)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title(context.state)).font(.headline)
                    Text("轻点返回刷题").font(.caption).foregroundColor(.white.opacity(0.75))
                }
                Spacer()
                Text(progress(context.state)).monospacedDigit().font(.title2.bold())
                Image(systemName: "chevron.right").foregroundColor(accent)
            }
            .foregroundColor(.white).padding(18)
            .activityBackgroundTint(Color(red: 0.09, green: 0.12, blue: 0.22))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(title(context.state), systemImage: "book.fill").foregroundColor(accent)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(progress(context.state)).monospacedDigit().bold()
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Text("今日已答 \(context.state.today) 题")
                        Spacer()
                        Label("返回刷题", systemImage: "arrow.up.forward").foregroundColor(accent)
                    }.font(.subheadline).padding(.top, 6)
                }
            } compactLeading: {
                Image(systemName: "book.fill").foregroundColor(accent)
            } compactTrailing: {
                Text(progress(context.state)).monospacedDigit().font(.caption.bold()).minimumScaleFactor(0.65)
            } minimal: {
                Image(systemName: "book.fill").foregroundColor(accent)
            }
            .keylineTint(accent)
        }
    }
}
