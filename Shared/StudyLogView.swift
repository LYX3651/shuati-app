import SwiftUI

extension View {
    func wrongOptionOrder(_ showing: Binding<Bool>, start: @escaping (Bool) -> Void) -> some View {
        actionSheet(isPresented: showing) {
            ActionSheet(title: Text("要打乱选项顺序吗？"),
                        message: Text("题目都会乱序。打乱单选、多选的选项后，答错会显示原标号，方便对照解析。"),
                        buttons: [.default(Text("保留原顺序")) { start(false) },
                                  .default(Text("打乱选项顺序")) { start(true) },
                                  .cancel(Text("取消"))])
        }
    }
}
import ActivityKit

struct StudyLogSettings: View {
    @AppStorage("study.live.enabled") private var enabled = true

    var body: some View {
        Section(header: Text("学习记录")) {
            NavigationLink(destination: StudyLogView()) {
                Label("使用日志", systemImage: "clock.arrow.circlepath")
            }
            if #available(iOS 16.1, *) {
                Toggle(isOn: $enabled) {
                    Label("灵动岛与锁屏实时活动", systemImage: "waveform")
                }
                if enabled && !ActivityAuthorizationInfo().areActivitiesEnabled {
                    Text("实时活动不可用，请检查系统设置中的实时活动权限。")
                        .font(.footnote).foregroundColor(.secondary)
                }
            }
        }
    }
}

private enum HistoryFilter: String, CaseIterable {
    case all = "全部", right = "答对", wrong = "答错", asked = "问过 AI"

    func includes(_ row: StudyLogEntry) -> Bool {
        switch self {
        case .all: return true
        case .right: return row.result == "right"
        case .wrong: return row.result == "wrong"
        case .asked: return row.asked
        }
    }
}

enum LogFormat {
    private static func make(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = format
        return f
    }
    static let clock = make("HH:mm:ss")
    static let full = make("yyyy-MM-dd HH:mm:ss")
    private static let monthDay = make("M月d日 EEE")
    private static let yearDay = make("yyyy年M月d日")
    static func date(_ ms: Int64) -> Date { Date(timeIntervalSince1970: Double(ms) / 1000) }

    static func day(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "今天" }
        if cal.isDateInYesterday(date) { return "昨天" }
        return (cal.isDate(date, equalTo: Date(), toGranularity: .year) ? monthDay : yearDay).string(from: date)
    }

    static func duration(_ ms: Int64) -> String {
        let seconds = max(0, ms) / 1000
        if seconds >= 3600 { return "\(seconds / 3600)小时\(seconds % 3600 / 60)分" }
        if seconds >= 60 { return "\(seconds / 60)分\(seconds % 60)秒" }
        return String(format: "%.1f 秒", Double(max(0, ms)) / 1000)
    }
}

private struct LogDay: Identifiable {
    let id: Date
    let rows: [StudyLogEntry]
}

/// Prepare chronological sections once per data change, not on every disclosure tap.
private struct LogSnapshot {
    var days: [LogDay]
    var right = 0
    var wrong = 0
    var requests = 0
    var duration: Int64 = 0
    var graded: Int { right + wrong }
    var ratio: Double { graded == 0 ? 0 : Double(right) / Double(graded) }

    init(_ rows: [StudyLogEntry]) {
        let calendar = Calendar.current
        let groups = Dictionary(grouping: rows.sorted { $0.lastActivity > $1.lastActivity }) {
            calendar.startOfDay(for: LogFormat.date($0.lastActivity))
        }
        days = groups.keys.sorted(by: >).map { LogDay(id: $0, rows: groups[$0] ?? []) }
        for row in rows {
            if row.result == "right" { right += 1 }
            if row.result == "wrong" { wrong += 1 }
            requests += row.ai.filter { $0.kind != "cache" }.count
            duration += max(0, row.durationMs)
        }
    }

    func visible(_ filter: HistoryFilter, _ query: String) -> [LogDay] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard filter != .all || !term.isEmpty else { return days }
        return days.compactMap { day in
            let matches = day.rows.filter { row in
                filter.includes(row) && (term.isEmpty || [row.bank, row.key, row.stem, row.choice, row.expected]
                    .contains(where: { $0.localizedCaseInsensitiveContains(term) }))
            }
            return matches.isEmpty ? nil : LogDay(id: day.id, rows: matches)
        }
    }
}

struct StudyLogView: View {
    @EnvironmentObject private var store: QuizStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var snapshot = LogSnapshot([])
    @State private var query = ""
    @State private var filter = HistoryFilter.all
    @State private var dialog: Dialog?
    private enum Dialog: Int, Identifiable {
        case info, clear
        var id: Int { rawValue }
    }

    var body: some View {
        let days = snapshot.visible(filter, query)
        return ScrollView(showsIndicators: false) {
            LazyVStack(spacing: 14) {
                if snapshot.days.isEmpty {
                    placeholder(empty: true)
                } else {
                    overview
                    DailyReviewLink()
                    searchBar
                    filters
                    if days.isEmpty {
                        placeholder(empty: false)
                    }
                    ForEach(days) { day in
                        Section(header: heading(day)) {
                            ForEach(day.rows) { row in
                                StudyHistoryCard(row: row)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 32)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .background(StudyLogStyle.backdrop)
        .navigationBarTitle("使用日志", displayMode: .inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button(action: { dialog = .info }) { Label("记录说明", systemImage: "info.circle") }
                    Button(action: { dialog = .clear }) { Label("清空日志", systemImage: "trash") }
                        .disabled(snapshot.days.isEmpty)
                } label: {
                    Image(systemName: "ellipsis").font(.headline).frame(minWidth: 32, minHeight: 32)
                }.accessibilityLabel(Text("日志选项"))
            }
        }
        .onReceive(store.$user) { snapshot = LogSnapshot($0.studyLog) }
        .alert(item: $dialog) { item in
            switch item {
            case .info:
                return Alert(title: Text("记录说明"),
                    message: Text("保留最近 5,000 条，按最近活动时间分组。概览统计全部保留记录，正确率只统计已评分的作答。\n\n思考时间不含后台时间。自评题计至查看答案，考试计至最后一次选择。提问次数包括讲解、重新生成和追问，不含读取缓存。日志不记录追问原文。"),
                    dismissButton: .default(Text("知道了")))
            case .clear:
                return Alert(title: Text("清空全部使用日志？"),
                    message: Text("所有日志都会被删除，无法撤销。做题统计、错题和收藏不受影响。"),
                    primaryButton: .destructive(Text("清空")) { resetFilters(); store.clearStudyLog() },
                    secondaryButton: .cancel(Text("取消")))
            }
        }
    }

    private var overview: some View {
        HStack(spacing: 22) {
            ZStack {
                StudyLogStyle.ring(snapshot.ratio)
                VStack(spacing: 1) {
                    Text(snapshot.graded > 0 ? "\(Int((snapshot.ratio * 100).rounded()))%" : "—")
                        .font(.system(size: 23, weight: .heavy, design: .rounded))
                        .lineLimit(1).minimumScaleFactor(0.8)
                    Text("正确率").font(.system(size: 11, weight: .medium)).foregroundColor(.secondary)
                }
            }.frame(width: 78, height: 78)
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text("\(snapshot.graded)").font(.system(size: 28, weight: .heavy, design: .rounded))
                    Text("次作答").font(.headline)
                }
                HStack(spacing: 14) {
                    metric("checkmark.circle.fill", "\(snapshot.right) 对", StudyLogStyle.correct)
                    metric("xmark.circle.fill", "\(snapshot.wrong) 错", StudyLogStyle.wrong)
                }
                HStack(spacing: 12) {
                    metric("timer", LogFormat.duration(snapshot.duration), StudyLogStyle.accent)
                    metric("sparkles", "\(snapshot.requests) 次提问", StudyLogStyle.violet)
                }
            }
            .lineLimit(1).minimumScaleFactor(0.75)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 22).padding(.vertical, 18)
        .logSurface(28, tint: StudyLogStyle.accent.opacity(0.04))
        .accessibilityElement(children: .combine)
    }

    private func metric(_ symbol: String, _ value: String, _ color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).foregroundColor(color)
            Text(value).foregroundColor(.primary.opacity(0.8))
        }.font(.subheadline.weight(.medium))
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundColor(.secondary)
            TextField("搜索题库、题号、题干或答案", text: $query)
                .textFieldStyle(PlainTextFieldStyle()).disableAutocorrection(true)
            if !query.isEmpty {
                Button(action: { query = "" }) {
                    Image(systemName: "xmark.circle.fill").foregroundColor(.secondary).frame(width: 32, height: 44)
                }.accessibilityLabel(Text("清除搜索"))
            }
        }
        .font(.subheadline)
        .padding(.horizontal, 16).frame(minHeight: 46)
        .logSurface(23)
    }

    private var filters: some View {
        HStack(spacing: 2) {
            ForEach(HistoryFilter.allCases, id: \.rawValue) { item in
                let selected = filter == item
                Button(action: {
                    if filter != item { Feedback.select() }
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { filter = item }
                }) {
                    Text(item.rawValue)
                        .font(.subheadline.weight(selected ? .bold : .medium))
                        .lineLimit(1).minimumScaleFactor(0.75)
                        .foregroundColor(selected ? .white : .primary.opacity(0.75))
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(Capsule().fill(LinearGradient(gradient: Gradient(colors: [
                            StudyLogStyle.accent, StudyLogStyle.violet]), startPoint: .leading, endPoint: .trailing))
                            .opacity(selected ? 1 : 0))
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PlainButtonStyle())
                .accessibility(addTraits: selected ? .isSelected : [])
            }
        }
        .padding(.horizontal, 4).logSurface(22)
    }

    private func heading(_ day: LogDay) -> some View {
        HStack {
            Text(LogFormat.day(day.id)).font(.headline)
            Spacer()
            Text("\(day.rows.count) 条记录").font(.subheadline).foregroundColor(.secondary)
        }
        .padding(.horizontal, 4).padding(.top, 5)
    }

    private func resetFilters() {
        query = ""
        filter = .all
    }

    private func placeholder(empty: Bool) -> some View {
        VStack(spacing: 12) {
            Image(systemName: empty ? "clock.arrow.circlepath" : "magnifyingglass")
                .font(.system(size: 30, weight: .medium)).foregroundColor(StudyLogStyle.accent)
                .frame(width: 66, height: 66).background(Circle().fill(StudyLogStyle.accent.opacity(0.12)))
            Text(empty ? "还没有学习记录" : "没有匹配的记录").font(.headline)
            if empty {
                Text("练习、考试和单题 AI 讲解都会记在这里。")
                    .font(.subheadline).foregroundColor(.secondary).multilineTextAlignment(.center)
            } else {
                Button("重置筛选", action: resetFilters)
            }
        }
        .padding(28).frame(maxWidth: .infinity).logSurface(26)
    }
}


private struct StudyHistoryCard: View {
    let row: StudyLogEntry
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var expanded = false

    private var status: (title: String, icon: String, color: Color) {
        // Darker ink than the decorative ring for small text on light glass.
        switch row.result {
        case "right": return ("第 \(row.correctCount) 次答对", "checkmark.circle.fill",
                              scheme == .dark ? StudyLogStyle.correct : Color(red: 0.02, green: 0.45, blue: 0.31))
        case "wrong": return ("第 \(row.attempts - row.correctCount) 次答错", "xmark.circle.fill",
                              scheme == .dark ? StudyLogStyle.wrong : Color(red: 0.78, green: 0.16, blue: 0.26))
        case "skip": return ("未作答", "minus.circle", .secondary)
        case "ai": return ("单题讲解", "sparkles", StudyLogStyle.violet)
        default: return ("查看答案", "eye", StudyLogStyle.accent)
        }
    }

    var body: some View {
        Button(action: {
            Feedback.tap()
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { expanded.toggle() }
        }) {
            VStack(alignment: .leading, spacing: 10) {
                header
                Text(row.stem).font(.headline).foregroundColor(.primary)
                    .lineLimit(expanded ? nil : 2).fixedSize(horizontal: false, vertical: true)
                if !row.choice.isEmpty {
                    answer("我的答案", row.choice)
                }
                if expanded {
                    if !row.expected.isEmpty {
                        answer("参考答案", row.expected)
                    }
                    details
                }
                Divider()
                footer
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .multilineTextAlignment(.leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(PlainButtonStyle())
        .logSurface(22)
        .accessibilityHint(Text(expanded ? "收起详情" : "展开查看答案和学习详情"))
    }

    private var header: some View {
        let badge = status
        return HStack(spacing: 8) {
            HStack(spacing: 4) {
                Image(systemName: badge.icon)
                Text(badge.title).bold()
            }
            .foregroundColor(badge.color)
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(Capsule().fill(badge.color.opacity(0.11)))
            .layoutPriority(1)
            Text(row.mode)
            Spacer(minLength: 0)
            Text(LogFormat.clock.string(from: LogFormat.date(row.lastActivity)))
                .font(.system(.caption, design: .monospaced)).layoutPriority(1)
            Image(systemName: "chevron.down").font(.caption.bold()).rotationEffect(.degrees(expanded ? 180 : 0))
        }
        .font(.caption).foregroundColor(.secondary).lineLimit(1).minimumScaleFactor(0.8)
    }

    private func answer(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(label).foregroundColor(.secondary).fixedSize()
            Text(value).foregroundColor(.primary).lineLimit(expanded ? nil : 2)
                .fixedSize(horizontal: false, vertical: true)
        }.font(.subheadline)
    }

    private var footer: some View {
        HStack(spacing: 12) {
            HStack(spacing: 4) {
                Image(systemName: "book")
                Text(row.bank).lineLimit(expanded ? nil : 1)
            }
            Spacer(minLength: 0)
            if row.result != "ai" {
                HStack(spacing: 4) {
                    Image(systemName: "timer")
                    Text(LogFormat.duration(row.durationMs))
                }.layoutPriority(1).accessibilityLabel(Text("思考 " + LogFormat.duration(row.durationMs)))
            }
            HStack(spacing: 4) {
                Image(systemName: "sparkles").foregroundColor(row.asked ? StudyLogStyle.violet : .secondary)
                Text(row.asked ? "已提问 AI" : (row.ai.isEmpty ? "未提问 AI" : "仅缓存"))
            }.layoutPriority(1)
        }
        .font(.caption).foregroundColor(.secondary)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("累计 \(row.attempts) 次 · 答对 \(row.correctCount) 次 · 答错 \(row.attempts - row.correctCount) 次")
                .font(.subheadline.weight(.medium)).foregroundColor(.primary)
            Text(row.key)
            Text("记录时间  " + LogFormat.full.string(from: LogFormat.date(row.at)))
            ForEach(row.ai.indices, id: \.self) { index in
                let event = row.ai[index]
                let names = ["ask": "请求 AI 讲解", "cache": "查看 AI 缓存", "retry": "重新生成", "follow": "继续追问"]
                HStack(spacing: 5) {
                    Image(systemName: "sparkles").foregroundColor(StudyLogStyle.violet)
                    Text(names[event.kind] ?? "AI")
                    Spacer()
                    Text(LogFormat.full.string(from: LogFormat.date(event.at)))
                }
            }
        }
        .font(.caption).foregroundColor(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(StudyLogStyle.accent.opacity(0.065)))
    }
}
