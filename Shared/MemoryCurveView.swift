import SwiftUI
import Combine

struct MemoryLink: View {
    var bankID = ""

    var body: some View {
        NavigationLink(destination: MemoryCurveView(bankID: bankID)) {
            HStack(spacing: 12) {
                Image(systemName: "waveform.path.ecg").font(.headline).foregroundColor(.white)
                    .frame(width: 36, height: 36)
                    .background(RoundedRectangle(cornerRadius: 12).fill(StudyLogStyle.accent))
                Text("记忆曲线").font(.headline)
                Spacer()
                Text("到期复习").font(.caption).foregroundColor(.secondary)
                Image(systemName: "chevron.right").font(.caption.bold()).foregroundColor(.secondary)
            }.padding(.vertical, 12).padding(.horizontal, 16).logSurface(22).contentShape(Rectangle())
        }.buttonStyle(PlainButtonStyle())
    }
}

struct MemoryNext: View {
    let slot: MemorySlot
    var body: some View {
        Label("下次复习 · " + slot.timeText(now: Date()), systemImage: "clock.arrow.circlepath")
            .font(.subheadline.bold()).foregroundColor(StudyLogStyle.accent)
    }
}

struct MemoryCurveView: View {
    @EnvironmentObject private var store: QuizStore
    @Environment(\.scenePhase) private var phase
    @State private var bankID: String
    @State private var selected = 0
    @State private var clock = Date()
    @State private var quiz: QuizSession?
    @State private var rules = false
    private let timer = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    init(bankID: String = "") { _bankID = State(initialValue: bankID) }

    var body: some View {
        let plan = MemoryPlan(store: store, bankID: bankID, now: clock)
        ScrollView(showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: 16) {
                if bankID.isEmpty {
                    let counts = Dictionary(grouping: plan.ready, by: { $0.ref.bankId })
                    Text(store.banks.isEmpty ? "请先导入题库" : "选择一本题库复习").font(.title2.bold())
                    ForEach(store.banks) { bank in
                        Button { bankID = bank.id; selected = 0; refresh() } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "book.fill").foregroundColor(StudyLogStyle.accent)
                                Text(name(bank)).font(.headline).foregroundColor(.primary).lineLimit(2)
                                Spacer()
                                Text("\(counts[bank.id]?.count ?? 0) 题到期").font(.subheadline.bold()).fixedSize()
                                Image(systemName: "chevron.right")
                            }.padding(16).logSurface(20).contentShape(Rectangle())
                        }
                    }
                } else {
                    bankPicker
                    overview(plan)
                }
                if !bankID.isEmpty && plan.total > 0 {
                    weekChart(plan)
                    if !plan.week[selected].isEmpty {
                        Text(selected == 0 ? "今日安排 · 含逾期" : "计划复习 · " + LogFormat.day(plan.days[selected]))
                            .font(.headline).padding(.horizontal, 4)
                        ForEach(plan.week[selected]) { item in
                            MemoryRow(item: item, now: clock)
                        }
                    } else {
                        Text("这一天暂无复习安排").font(.subheadline).foregroundColor(.secondary)
                            .frame(maxWidth: .infinity).padding(.vertical, 10)
                    }
                }
                DisclosureGroup("间隔如何调整？", isExpanded: $rules) {
                    Text("答错后 10 分钟再练。答对后按 1、2、4、7、15、30、60 天拉长间隔。提前答对不升级；到期答对但用时达到 90 秒，沿用当前间隔。只看答案、未答或单独向 AI 提问不改计划。\n\n先复习最早到期的题，同一时间优先错题、问过 AI 的题。每轮最多 20 题，计划随作答自动更新。")
                        .font(.subheadline).lineSpacing(4).foregroundColor(.secondary).padding(.top, 10)
                }.font(.subheadline.bold()).padding(16).logSurface(20)
            }.padding(16).frame(maxWidth: 720).frame(maxWidth: .infinity)
        }.background(StudyLogStyle.backdrop)
        .navigationBarTitle("记忆曲线", displayMode: .inline)
        .onAppear { refresh() }
        .onReceive(timer) { now in
            if quiz == nil && (plan.nextDue.map { $0.due <= MemorySlot.ms(now) } == true ||
                               !Calendar.current.isDate(clock, inSameDayAs: now)) { refresh() }
        }
        .onChange(of: phase) { if $0 == .active { refresh() } }
        .fullScreenCover(item: $quiz, onDismiss: { refresh() }) { session in
            MemoryQuizView(session: session).environmentObject(store).environmentObject(SettingsStore.shared)
        }
    }

    private func refresh() {
        if !Calendar.current.isDateInToday(clock) { selected = 0 }
        if !bankID.isEmpty && store.bank(bankID) == nil { bankID = "" }
        if bankID.isEmpty && store.banks.count == 1 { bankID = store.banks[0].id }
        clock = Date()
    }

    private func name(_ bank: QuestionBank) -> String {
        store.banks.contains { $0.id != bank.id && $0.title == bank.title } ? bank.title + " · " + bank.id : bank.title
    }

    private var bankPicker: some View {
        Menu {
            if store.banks.count > 1 { Button("查看各题库到期数") { bankID = ""; selected = 0; refresh() } }
            ForEach(store.banks) { bank in
                Button(name(bank)) { bankID = bank.id; selected = 0; refresh() }
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "book.fill").foregroundColor(StudyLogStyle.accent)
                Text(store.bank(bankID).map(name) ?? "选择题库").font(.headline).foregroundColor(.primary).lineLimit(2)
                Spacer()
                Image(systemName: "chevron.up.chevron.down").foregroundColor(.secondary)
            }.padding(16).logSurface(20).contentShape(Rectangle())
        }
    }

    private func overview(_ plan: MemoryPlan) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("现在可复习", systemImage: "waveform.path.ecg").font(.headline)
                Spacer()
                Text("跟踪 \(plan.total) 题").font(.caption).foregroundColor(.secondary)
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(plan.ready.count)").font(.system(size: 46, weight: .heavy, design: .rounded))
                    .foregroundColor(StudyLogStyle.accent)
                Text("题").font(.headline)
                Spacer()
                Text("逾期 \(plan.overdue) · 今天稍后 \(plan.later)").font(.caption).foregroundColor(.secondary)
            }
            if !plan.ready.isEmpty {
                Button {
                    Feedback.tap()
                    refresh()
                    selected = 0
                    quiz = store.makeSession(bankId: bankID, mode: .memory)
                } label: {
                    Label("开始复习 · \(plan.batch.count) 题", systemImage: "play.fill")
                        .font(.headline).foregroundColor(.white).frame(maxWidth: .infinity, minHeight: 50)
                        .background(Capsule().fill(LinearGradient(gradient: Gradient(colors: [StudyLogStyle.accent, StudyLogStyle.violet]), startPoint: .leading, endPoint: .trailing)))
                }.buttonStyle(PlainButtonStyle())
            } else if let next = plan.nextDue {
                Label("下次复习 · " + next.timeText(now: clock), systemImage: "clock")
                    .font(.subheadline.bold()).foregroundColor(StudyLogStyle.accent)
            } else {
                Text("还没有已评分的题目。完成练习、考试或主观题自评后，这里会自动排好复习时间。")
                    .font(.subheadline).foregroundColor(.secondary)
            }
        }.padding(18).logSurface(26)
    }

    private func weekChart(_ plan: MemoryPlan) -> some View {
        let peak = max(1, plan.week.map { $0.count }.max() ?? 0)
        return VStack(spacing: 14) {
            HStack {
                Label("七天复习计划", systemImage: "chart.bar.fill").font(.headline)
                Spacer()
                Text("点日期看题目").font(.caption).foregroundColor(.secondary)
            }
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(0..<7, id: \.self) { index in
                    let count = plan.week[index].count
                    let active = selected == index
                    let tint = active ? StudyLogStyle.accent : StudyLogStyle.violet.opacity(0.50)
                    Button {
                        Feedback.select()
                        withAnimation(.easeInOut(duration: 0.2)) { selected = index }
                    } label: {
                        VStack(spacing: 7) {
                            Text("\(count)").font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.6)
                            Capsule().fill(count == 0 ? Color.secondary.opacity(0.2) : tint)
                                .frame(width: 14, height: max(4, 62 * CGFloat(count) / CGFloat(peak)))
                                .frame(height: 62, alignment: .bottom)
                            Text(index == 0 ? "今天" : "\(Calendar.current.component(.day, from: plan.days[index]))日")
                                .font(.caption).lineLimit(1).minimumScaleFactor(0.75)
                        }.frame(maxWidth: .infinity).padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 12).fill(StudyLogStyle.accent.opacity(active ? 0.13 : 0)))
                        .foregroundColor(active ? StudyLogStyle.accent : .secondary).contentShape(Rectangle())
                    }.buttonStyle(PlainButtonStyle())
                }
            }
        }.padding(16).logSurface(24)
    }
}

private struct MemoryRow: View {
    let item: MemoryItem
    let now: Date
    @State private var open = false
    var body: some View {
        Button { open.toggle() } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(item.bank + " · " + item.ref.questionId).lineLimit(1)
                    Spacer()
                    Text(item.slot.step == 0 ? "错题回顾" : "间隔 " + item.slot.interval)
                        .foregroundColor(item.slot.step == 0 ? StudyLogStyle.wrong : StudyLogStyle.violet)
                }.font(.caption.bold()).foregroundColor(.secondary)
                Text(item.stem).font(.body).lineLimit(open ? nil : 2).multilineTextAlignment(.leading)
                HStack {
                    Label(item.slot.timeText(now: now), systemImage: "clock")
                    Spacer()
                    Image(systemName: open ? "chevron.up" : "chevron.down")
                }.font(.caption).foregroundColor(.secondary)
            }.padding(16).logSurface(20).contentShape(Rectangle())
        }.buttonStyle(PlainButtonStyle())
    }
}
