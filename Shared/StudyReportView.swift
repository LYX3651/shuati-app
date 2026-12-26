import SwiftUI
import Combine

struct StudyReportView: View {
    @EnvironmentObject private var store: QuizStore
    @Environment(\.scenePhase) private var phase
    @State private var period: ReportPeriod
    @State private var now: Date
    @State private var anchor: Date
    private let fixed: Date?
    private let fixture: UserData?

    init(period: ReportPeriod = .week, date: Date? = nil, fixture: UserData? = nil) {
        let today = date ?? Date()
        _period = State(initialValue: period)
        _anchor = State(initialValue: today)
        _now = State(initialValue: today)
        self.fixed = date
        self.fixture = fixture
    }

    var body: some View {
        let report = StudyReport(user: fixture ?? store.user, exams: fixture == nil ? store.exams : [],
                                 period: period, anchor: anchor, now: now)
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                Picker("报告周期", selection: Binding(get: { period }, set: { next in
                    period = next
                    anchor = now
                    Feedback.select()
                })) {
                    ForEach(ReportPeriod.allCases, id: \.rawValue) { p in Text(p.unit + "报").tag(p) }
                }.pickerStyle(SegmentedPickerStyle())
                navigation(report)
                overview(report)
                ReportChart(report: report) { date in
                    anchor = date
                    period = .month
                }.id(report.total.date.description + period.unit)
                details(report)
            }.padding(16).frame(maxWidth: 720).frame(maxWidth: .infinity)
        }.background(StudyLogStyle.backdrop)
        .navigationBarTitle("学习报告", displayMode: .inline)
        .onAppear { refresh() }
        .onChange(of: phase) { if $0 == .active { refresh() } }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in refresh() }
    }

    private func refresh() {
        let date = fixed ?? Date()
        if Calendar.current.isDate(anchor, inSameDayAs: now) { anchor = date }
        now = date
    }

    private func navigation(_ r: StudyReport) -> some View {
        HStack(spacing: 4) {
            Button { anchor = r.previous; Feedback.select() } label: {
                Image(systemName: "chevron.left").frame(width: 44, height: 44).contentShape(Rectangle())
            }.accessibilityLabel(Text("上" + period.unit))
            Spacer(minLength: 0)
            VStack(spacing: 3) {
                Text(r.title).font(.headline).minimumScaleFactor(0.66).lineLimit(1)
                if !r.isCurrent {
                    Button("回到本" + period.unit) { anchor = now }.font(.caption.bold())
                }
            }
            Spacer(minLength: 0)
            Button { anchor = r.next; Feedback.select() } label: {
                Image(systemName: "chevron.right").frame(width: 44, height: 44).contentShape(Rectangle())
            }.disabled(r.isCurrent).accessibilityLabel(Text("下" + period.unit))
        }.font(.headline).padding(.horizontal, 4).logSurface(20)
    }

    private func overview(_ r: StudyReport) -> some View {
        let data = r.total
        return VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Label("累计作答", systemImage: "pencil.circle.fill").font(.subheadline.bold()).foregroundColor(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(data.count)").font(.system(size: 43, weight: .heavy, design: .rounded))
                            .foregroundColor(StudyLogStyle.accent).lineLimit(1).minimumScaleFactor(0.5)
                        Text("题").font(.headline)
                    }
                    Text(r.comparison).font(.caption).foregroundColor(.secondary)
                }
                Spacer()
                ZStack {
                    StudyLogStyle.ring(Double(data.right) / Double(max(1, data.count)))
                    VStack(spacing: 2) {
                        Text(data.accuracy).font(.system(size: 23, weight: .heavy, design: .rounded))
                        Text("正确率").font(.caption).foregroundColor(.secondary)
                    }
                }.frame(width: 94, height: 94)
            }
            Divider()
            HStack(spacing: 4) {
                metric("clock.fill", data.duration, "学习时长", StudyLogStyle.accent)
                metric("calendar", "\(r.activeDays) 天", "答题天数", StudyLogStyle.violet)
                metric("flame.fill", "\(r.longest) 天", "最长连答", .orange)
            }
            if let top = r.best {
                Label("最高纪录  ·  \(top.label) 作答 \(top.count) 题", systemImage: "star.fill")
                    .font(.footnote.bold()).foregroundColor(StudyLogStyle.violet)
            } else {
                Text("这段时间还没有已评分的作答。").font(.footnote).foregroundColor(.secondary)
            }
        }.padding(18).logSurface(26)
    }

    private func metric(_ icon: String, _ value: String, _ title: String, _ tint: Color) -> some View {
        VStack(spacing: 5) {
            Image(systemName: icon).foregroundColor(tint)
            Text(value).font(.headline).lineLimit(1).minimumScaleFactor(0.55)
            Text(title).font(.caption).foregroundColor(.secondary)
        }.frame(maxWidth: .infinity)
    }

    private func details(_ r: StudyReport) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("训练明细", systemImage: "books.vertical.fill").font(.headline)
            HStack {
                Label("考试 \(r.examCount) 次", systemImage: "timer")
                Spacer()
                Label("AI 提问 \(r.requests) 次", systemImage: "sparkles")
            }.font(.subheadline.bold()).foregroundColor(StudyLogStyle.accent)
            if !r.banks.isEmpty {
                Divider()
                ForEach(Array(r.banks.prefix(5).indices), id: \.self) { index in
                    let bank = r.banks[index]
                    VStack(spacing: 8) {
                        HStack {
                            Text(bank.label).font(.subheadline.bold()).lineLimit(2)
                            Spacer()
                            Text("\(bank.count) 题  ·  \(bank.accuracy)").font(.caption).foregroundColor(.secondary).fixedSize()
                        }
                        ProgressView(value: Double(bank.count), total: Double(r.banks[0].count)).accentColor(StudyLogStyle.violet)
                    }
                }
            }
            Text("题库按作答量列出前五，右侧为正确率。题库明细与 AI 提问仅统计保留的日志；查看缓存不算提问。")
                .font(.footnote).lineSpacing(3).foregroundColor(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(16).logSurface(22)
    }
}

private struct ReportChart: View {
    let report: StudyReport
    let month: (Date) -> Void
    @State private var selected: Int?
    @State private var duration = false

    private var index: Int { min(selected ?? report.lastIndex, report.lastIndex) }
    private func value(_ row: ReportSlice) -> Double { duration ? Double(row.ms) : Double(row.count) }

    var body: some View {
        let peak = max(1, report.slices.map(value).max() ?? 0)
        let row = report.slices[index]
        let isYear = report.period == .year
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(report.period == .month ? "学习日历" : "学习趋势", systemImage: "chart.bar.fill").font(.headline)
                Spacer()
                Picker("趋势指标", selection: $duration) {
                    Text("题量").tag(false)
                    Text("时长").tag(true)
                }.pickerStyle(SegmentedPickerStyle()).frame(width: 126)
            }
            if report.period == .month { days(peak) } else { bars(peak) }
            if duration && report.period == .week { Text("单位：分钟 · 不足一分钟按 0 显示").font(.caption).foregroundColor(.secondary) }
            Divider()
            HStack {
                Text(isYear ? row.label : DateFormatter.localizedString(from: row.date, dateStyle: .medium, timeStyle: .none))
                    .font(.subheadline.bold())
                Spacer()
                if isYear {
                    Button("查看月报") { month(row.date) }.font(.subheadline.bold())
                } else {
                    Text("点选日期查看").font(.caption).foregroundColor(.secondary)
                }
            }
            Text("作答 \(row.count) 题  ·  答对 \(row.right) 题  ·  \(row.duration)")
                .font(.subheadline).foregroundColor(.secondary)
        }.padding(16).logSurface(22)
    }

    private func bars(_ peak: Double) -> some View {
        let yearly = report.period == .year
        return HStack(alignment: .bottom, spacing: yearly ? 2 : 6) {
            ForEach(report.slices.indices, id: \.self) { i in
                let item = report.slices[i]
                let active = i == index
                let color = active ? StudyLogStyle.accent : StudyLogStyle.violet.opacity(0.46)
                Button { selected = i; Feedback.select() } label: {
                    VStack(spacing: 8) {
                        if !yearly {
                            Text(i > report.lastIndex ? "·" : duration ? "\(item.ms / 60000)" : "\(item.count)")
                                .font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.55).foregroundColor(active ? StudyLogStyle.accent : .secondary)
                        }
                        ZStack(alignment: .bottom) {
                            Capsule().fill(Color.primary.opacity(0.055))
                            Capsule().fill(color).frame(height: CGFloat(94 * value(item) / peak))
                        }.frame(width: yearly ? 11 : 17, height: 94)
                        Text(yearly ? String(i + 1) : item.label).font(.caption.bold())
                            .foregroundColor(active ? StudyLogStyle.accent : .secondary)
                    }.frame(maxWidth: .infinity).padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 9).fill(StudyLogStyle.accent.opacity(active ? 0.12 : 0)))
                    .contentShape(Rectangle())
                }.buttonStyle(PlainButtonStyle()).disabled(i > report.lastIndex).opacity(i > report.lastIndex ? 0.4 : 1)
                    .accessibilityLabel(Text("\(item.label)，\(item.count) 题，\(item.duration)"))
            }
        }
    }

    private func days(_ peak: Double) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 7), spacing: 6) {
            ForEach(["一","二","三","四","五","六","日"], id: \.self) { label in
                Text(label).font(.caption).foregroundColor(.secondary)
            }
            // Keep padding IDs disjoint from zero-based day IDs in the same LazyVGrid.
            ForEach((-report.leading)..<0, id: \.self) { _ in Color.clear.frame(height: 35) }
            ForEach(report.slices.indices, id: \.self) { i in
                let item = report.slices[i]
                let ratio = value(item) / peak
                Button { selected = i; Feedback.select() } label: {
                    Text(item.label).font(.subheadline.bold())
                        .foregroundColor(ratio > 0.55 ? .white : .primary)
                        .frame(maxWidth: .infinity, minHeight: 35)
                        .background(RoundedRectangle(cornerRadius: 10).fill(ratio > 0 ?
                            StudyLogStyle.accent.opacity(0.16 + ratio * 0.84) : Color.primary.opacity(0.05)))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(i == index ? Color.primary : Color.clear, lineWidth: 1.5))
                }.buttonStyle(PlainButtonStyle()).disabled(i > report.lastIndex).opacity(i > report.lastIndex ? 0.32 : 1)
                    .accessibilityLabel(Text("\(item.label)日，\(item.count) 题，\(item.duration)"))
                    .accessibilityIdentifier("report.day.\(i + 1)")
            }
        }
    }
}
