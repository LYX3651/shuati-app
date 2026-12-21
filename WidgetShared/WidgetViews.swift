import SwiftUI
import WidgetKit

// 小组件界面：仅使用 iOS 14 可用的 API，新系统特性按版本启用

enum WidgetTheme {
    static let accent = Color(red: 0.40, green: 0.42, blue: 1.00)
    static let violet = Color(red: 0.62, green: 0.38, blue: 1.00)
    static let pink = Color(red: 1.00, green: 0.42, blue: 0.66)
    static let correct = Color(red: 0.16, green: 0.72, blue: 0.46)
    static let flame = Color(red: 1.00, green: 0.54, blue: 0.20)
    static let gradient = LinearGradient(gradient: Gradient(colors: [accent, violet, pink]), startPoint: .leading, endPoint: .trailing)
}

/// 小组件背景
struct WidgetBackdrop: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        LinearGradient(gradient: Gradient(colors: scheme == .dark
            ? [Color(red: 0.09, green: 0.08, blue: 0.22), Color(red: 0.16, green: 0.09, blue: 0.28)]
            : [Color(red: 0.93, green: 0.94, blue: 1.00), Color(red: 0.98, green: 0.93, blue: 1.00)]),
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

struct WidgetHint: View {
    let compact: Bool

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "book.fill").font(.title2).foregroundColor(WidgetTheme.accent)
            Text(compact ? "打开 App 同步" : "打开一次刷题 App，即可同步学习数据")
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct WidgetProgressBar: View {
    let progress: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.10))
                Capsule().fill(WidgetTheme.gradient)
                    .frame(width: progress <= 0 ? 0 : max(6, geo.size.width * CGFloat(min(progress, 1))))
            }
        }
        .frame(height: 6)
    }
}

// MARK: - 今日刷题

struct TodayWidgetView: View {
    let snapshot: WidgetSnapshot?
    let date: Date
    let family: WidgetFamily

    var body: some View {
        if #available(iOS 16.0, *), isAccessory {
            AccessoryTodayView(snapshot: snapshot, date: date, family: family)
        } else if let s = snapshot {
            if family == .systemSmall {
                summary(s)
            } else {
                HStack(spacing: 18) {
                    summary(s)
                    week(s)
                }
            }
        } else {
            WidgetHint(compact: family == .systemSmall)
        }
    }

    private var isAccessory: Bool {
        if #available(iOS 16.0, *) {
            return family == .accessoryCircular || family == .accessoryRectangular || family == .accessoryInline
        }
        return false
    }

    private func summary(_ s: WidgetSnapshot) -> some View {
        let n = s.count(on: date)
        let minutes = s.studyMinutes(on: date)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: "pencil.circle.fill").foregroundColor(WidgetTheme.accent)
                Text("今日刷题").foregroundColor(.secondary)
            }
            .font(.system(size: 13, weight: .semibold))
            Spacer(minLength: 4)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text("\(n)")
                    .font(.system(size: 42, weight: .heavy, design: .rounded))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                Text("题").font(.system(size: 14, weight: .semibold)).foregroundColor(.secondary)
            }
            Spacer(minLength: 4)
            HStack(spacing: 4) {
                Image(systemName: "target").foregroundColor(WidgetTheme.correct)
                Text(n == 0 ? "还没开始" : "正确率 \(Int(s.accuracy(on: date) * 100))%")
            }
            .font(.system(size: 12, weight: .medium))
            HStack(spacing: 4) {
                Image(systemName: "clock.fill").foregroundColor(WidgetTheme.accent)
                Text(formatMinutes(minutes))
            }
            .font(.system(size: 12, weight: .medium))
            .padding(.top, 3)
            HStack(spacing: 4) {
                Image(systemName: "flame.fill").foregroundColor(WidgetTheme.flame)
                Text("连续 \(s.streak(on: date)) 天")
            }
            .font(.system(size: 12, weight: .medium))
            .padding(.top, 3)
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func formatMinutes(_ minutes: Int) -> String {
        if minutes < 60 {
            return "\(minutes)分钟"
        } else {
            let hours = Double(minutes) / 60.0
            return String(format: "%.1f小时", hours)
        }
    }

    private func week(_ s: WidgetSnapshot) -> some View {
        let data = s.week(endingAt: date)
        let top = max(data.map { $0.count }.max() ?? 1, 1)
        return HStack(alignment: .bottom, spacing: 7) {
            ForEach(0..<data.count, id: \.self) { i in
                VStack(spacing: 4) {
                    Text(data[i].count > 0 ? "\(data[i].count)" : " ")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    GeometryReader { geo in
                        VStack(spacing: 0) {
                            Spacer(minLength: 0)
                            Capsule()
                                .fill(i == data.count - 1 ? WidgetTheme.accent : WidgetTheme.accent.opacity(0.35))
                                .frame(height: max(5, geo.size.height * CGFloat(data[i].count) / CGFloat(top)))
                        }
                    }
                    Text(data[i].label).font(.system(size: 10)).foregroundColor(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// 锁屏小组件
@available(iOS 16.0, *)
struct AccessoryTodayView: View {
    let snapshot: WidgetSnapshot?
    let date: Date
    let family: WidgetFamily

    var body: some View {
        let n = snapshot?.count(on: date) ?? 0
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: -2) {
                    Text("\(n)").font(.system(size: 22, weight: .bold, design: .rounded)).minimumScaleFactor(0.5).lineLimit(1)
                    Text("题").font(.system(size: 10, weight: .medium))
                }
                .padding(6)
            }
        case .accessoryRectangular:
            let minutes = snapshot?.studyMinutes(on: date) ?? 0
            VStack(alignment: .leading, spacing: 1) {
                Text("今日刷题 \(n) 题").font(.headline)
                Text("正确率 \(Int((snapshot?.accuracy(on: date) ?? 0) * 100))%").font(.caption)
                Text(formatMinutesCompact(minutes)).font(.caption)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            Text("今日刷题 \(n) 题")
        }
    }

    private func formatMinutesCompact(_ minutes: Int) -> String {
        if minutes < 60 {
            return "\(minutes)分钟"
        } else {
            let hours = Double(minutes) / 60.0
            return String(format: "%.1f小时", hours)
        }
    }
}

// MARK: - 题库进度

struct BanksWidgetView: View {
    let snapshot: WidgetSnapshot?
    let date: Date
    let family: WidgetFamily

    var body: some View {
        if let s = snapshot {
            let list = s.banksByRecent
            if list.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "tray.fill").font(.title2).foregroundColor(WidgetTheme.accent)
                    Text("还没有题库").font(.caption).foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if family == .systemSmall {
                single(list[0])
            } else {
                rows(list, limit: family == .systemMedium ? 3 : 8)
            }
        } else {
            WidgetHint(compact: family == .systemSmall)
        }
    }

    private func single(_ b: WidgetBank) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(b.title).font(.system(size: 13, weight: .semibold)).lineLimit(2)
            Spacer(minLength: 4)
            Text("\(Int(b.progress * 100))%")
                .font(.system(size: 34, weight: .heavy, design: .rounded))
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text("已做 \(b.answered)/\(b.total)").font(.system(size: 11)).foregroundColor(.secondary).lineLimit(1)
            WidgetProgressBar(progress: b.progress).padding(.top, 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func rows(_ list: [WidgetBank], limit: Int) -> some View {
        let shown = Array(list.prefix(limit))
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: "books.vertical.fill").foregroundColor(WidgetTheme.accent)
                Text("题库进度").foregroundColor(.secondary)
                Spacer(minLength: 0)
                if list.count > shown.count { Text("共 \(list.count) 个").foregroundColor(.secondary).font(.system(size: 11)) }
            }
            .font(.system(size: 13, weight: .semibold))
            ForEach(shown) { b in
                Spacer(minLength: 2)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(b.title).font(.system(size: 12, weight: .medium)).lineLimit(1)
                        Spacer(minLength: 4)
                        Text("\(b.answered)/\(b.total)").font(.system(size: 11)).foregroundColor(.secondary)
                        Text("\(Int(b.progress * 100))%")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundColor(WidgetTheme.accent)
                    }
                    WidgetProgressBar(progress: b.progress)
                }
            }
            if shown.count < limit { Spacer(minLength: 0) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
