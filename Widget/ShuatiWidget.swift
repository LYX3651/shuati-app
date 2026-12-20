import SwiftUI
import WidgetKit

struct StudyEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

struct StudyProvider: TimelineProvider {
    private static let cacheKey = "snapshot"

    /// 主应用在运行时取最新数据，否则用上次缓存
    private func load() -> WidgetSnapshot? {
        if let s = WidgetChannel.fetch() {
            if let d = WidgetChannel.encode(s) { UserDefaults.standard.set(d, forKey: StudyProvider.cacheKey) }
            return s
        }
        return UserDefaults.standard.data(forKey: StudyProvider.cacheKey).flatMap { WidgetChannel.decode($0) }
    }

    func placeholder(in context: Context) -> StudyEntry { StudyEntry(date: Date(), snapshot: .sample) }

    func getSnapshot(in context: Context, completion: @escaping (StudyEntry) -> Void) {
        if context.isPreview {
            completion(StudyEntry(date: Date(), snapshot: load() ?? .sample))
        } else {
            completion(StudyEntry(date: Date(), snapshot: load()))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StudyEntry>) -> Void) {
        let now = Date()
        let s = load()
        // 零点后「今日」归零：提前排好第二天的条目
        let midnight = Calendar.current.startOfDay(for: WidgetSnapshot.day(now, offset: 1))
        completion(Timeline(entries: [StudyEntry(date: now, snapshot: s), StudyEntry(date: midnight, snapshot: s)],
                            policy: .after(midnight.addingTimeInterval(60))))
    }
}

/// 背景与边距：iOS 17 起使用系统的 containerBackground
struct WidgetContainer<Content: View>: View {
    let accessory: Bool
    let content: Content

    var body: some View {
        if #available(iOS 17.0, *) {
            content.containerBackground(for: .widget) {
                if !accessory { WidgetBackdrop() }
            }
        } else if accessory {
            content
        } else {
            ZStack {
                WidgetBackdrop()
                content.padding(16)
            }
        }
    }
}

struct TodayEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: StudyEntry

    var body: some View {
        WidgetContainer(accessory: accessory, content: TodayWidgetView(snapshot: entry.snapshot, date: entry.date, family: family))
    }

    private var accessory: Bool {
        family != .systemSmall && family != .systemMedium && family != .systemLarge
    }
}

struct BanksEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: StudyEntry

    var body: some View {
        WidgetContainer(accessory: false, content: BanksWidgetView(snapshot: entry.snapshot, date: entry.date, family: family))
    }
}

struct TodayWidget: Widget {
    private var families: [WidgetFamily] {
        if #available(iOS 16.0, *) {
            return [.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline]
        }
        return [.systemSmall, .systemMedium]
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ShuatiToday", provider: StudyProvider()) { TodayEntryView(entry: $0) }
            .configurationDisplayName("今日刷题")
            .description("今天做了多少题、正确率、连续学习天数和近 7 天趋势")
            .supportedFamilies(families)
    }
}

struct BanksWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ShuatiBanks", provider: StudyProvider()) { BanksEntryView(entry: $0) }
            .configurationDisplayName("题库进度")
            .description("每个题库的完成进度，最近学习的排在前面")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

@main
struct ShuatiWidgets: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        BanksWidget()
        if #available(iOSApplicationExtension 16.1, *) { StudyLiveWidget() }
    }
}
