import SwiftUI

struct DailyReviewLink: View {
    var body: some View {
        NavigationLink(destination: DailyReviewView()) {
            HStack(spacing: 12) {
                Image(systemName: "sparkles").font(.headline).foregroundColor(.white)
                    .frame(width: 36, height: 36)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(
                        LinearGradient(gradient: Gradient(colors: [StudyLogStyle.accent, StudyLogStyle.violet]),
                                       startPoint: .topLeading, endPoint: .bottomTrailing)))
                Text("总结今日收获").font(.headline).foregroundColor(.primary)
                Spacer()
                Text("30 分钟内").font(.caption).foregroundColor(.secondary)
                Image(systemName: "chevron.right").font(.caption.bold()).foregroundColor(.secondary)
            }
            .padding(.vertical, 12).padding(.horizontal, 16)
            .logSurface(22).contentShape(Rectangle())
        }.buttonStyle(PlainButtonStyle())
    }
}

struct DailyReviewView: View {
    @EnvironmentObject private var store: QuizStore
    @EnvironmentObject private var settings: SettingsStore
    @StateObject private var runner = ReviewRunner()
    @State private var banks: [ReviewBank] = []
    @State private var bankID = ""
    @State private var providerID = ""
    @State private var pending: ReviewPlan?
    @State private var notice: String?

    // Debug snapshots can use the fixed date of the synthetic cross-platform fixture.
    var now: () -> Date = { Date() }

    private var providers: [AIProvider] { settings.providers.items.filter { $0.configured } }
    private var provider: AIProvider? { providers.first { $0.id == providerID } }
    private var bank: ReviewBank? { banks.first { $0.id == bankID } }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                if let bank {
                    selection(bank)
                        .disabled(runner.progress != nil)
                    if let progress = runner.progress {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text(progress).font(.subheadline)
                            Spacer()
                            Button("停止") { runner.reset(); notice = "已停止。已发送的请求可能仍会计费。" }
                        }.padding(18).logSurface(22)
                    } else {
                        if let message = runner.error ?? notice {
                            Text(message).font(.subheadline).foregroundColor(.primary)
                                .padding(16).frame(maxWidth: .infinity, alignment: .leading).logSurface(20)
                        }
                        if let report = runner.report { results(report) }
                        if let provider {
                            Button(action: { prepare(bank, provider) }) {
                                Label(runner.report == nil ? "一键总结" : "重新生成", systemImage: "sparkles")
                                    .font(.headline).foregroundColor(.white)
                                    .frame(maxWidth: .infinity, minHeight: 52)
                                    .background(Capsule().fill(LinearGradient(
                                        gradient: Gradient(colors: [StudyLogStyle.accent, StudyLogStyle.violet]),
                                        startPoint: .leading, endPoint: .trailing)))
                            }.buttonStyle(PlainButtonStyle())
                        }
                        Text("按本地日期筛选今天的日志，重复作答一起分析。先用 5 分钟看总结，剩余时间按题量和思考时长安排。仅在确认后发送，本次选择不改变默认服务商。")
                            .font(.footnote).foregroundColor(.secondary).lineSpacing(3)
                            .padding(.horizontal, 4)
                    }
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "book").font(.largeTitle).foregroundColor(StudyLogStyle.accent)
                        Text("今天还没有学习记录").font(.headline)
                        Text("完成练习或模拟考试后，再来总结今日收获。").font(.subheadline).foregroundColor(.secondary)
                    }
                    .multilineTextAlignment(.center).padding(28).frame(maxWidth: .infinity).logSurface(26)
                }
            }
            .padding(16).frame(maxWidth: 720).frame(maxWidth: .infinity)
        }
        .background(StudyLogStyle.backdrop)
        .navigationBarTitle("今日收获", displayMode: .inline)
        .onAppear { refresh() }
        .onDisappear { if runner.progress != nil { runner.reset() } }
        .alert(item: $pending) { plan in
            Alert(title: Text("确认发送给 AI？"),
                  message: Text("此功能会大幅消耗 Token，请谨慎选择。\n\n「\(plan.bank.name)」今天的 \(plan.questions.count) 道题、\(plan.bank.rows.count) 条记录将发送给 \(plan.provider.name)（\(plan.provider.model) · \(plan.provider.endpointURL?.host ?? "")）。\n\n包含日志中的题干、所选与参考答案、结果、用时和是否提问。预计 \(plan.requests) 次请求，不含追问原文。"),
                  primaryButton: .default(Text("确认并发送")) { send(plan) },
                  secondaryButton: .cancel(Text("取消")))
        }
    }

    private func refresh() {
        banks = ReviewBank.today(store.user.studyLog, now: now())
        if bank == nil { bankID = banks.first?.id ?? "" }
        if provider == nil {
            providerID = providers.first { $0.id == settings.providers.activeID }?.id ?? providers.first?.id ?? ""
        }
    }

    private func prepare(_ bank: ReviewBank, _ provider: AIProvider) {
        notice = nil
        guard Calendar.current.isDate(bank.day, inSameDayAs: now()) else {
            runner.reset(); refresh(); notice = "日期已变更，请重新选择题库。"; return
        }
        do { pending = try ReviewPlan(bank: bank, provider: provider) }
        catch { notice = "整理日志失败，请重新打开今日收获。" }
    }

    private func send(_ plan: ReviewPlan) {
        let fresh = ReviewBank.today(store.user.studyLog, now: now()).first { $0.id == plan.bank.id }
        guard provider == plan.provider, fresh?.day == plan.bank.day,
              fresh?.rows.map(\.id) == plan.bank.rows.map(\.id) else {
            runner.reset(); refresh(); notice = "日期、记录或配置已变更，请重新确认。"; return
        }
        runner.start(plan)
    }

    private func selection(_ bank: ReviewBank) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Menu {
                ForEach(banks) { candidate in
                    Button(action: {
                        if candidate.id != bankID { runner.reset(); notice = nil; bankID = candidate.id; Feedback.select() }
                    }) {
                        Text(bankLabel(candidate) + " · \(candidate.count) 题")
                        if candidate.id == bankID { Image(systemName: "checkmark") }
                    }
                }
            } label: {
                pickerLabel("book.fill", "今日题库", bankLabel(bank), "\(bank.count) 道题 · \(bank.rows.count) 条记录")
            }
            Divider()
            if let provider {
                Menu {
                    ForEach(providers) { candidate in
                        Button(action: {
                            if candidate.id != providerID { runner.reset(); notice = nil; providerID = candidate.id; Feedback.select() }
                        }) {
                            Text(candidate.name + " · " + candidate.model)
                            if candidate.id == providerID { Image(systemName: "checkmark") }
                        }
                    }
                } label: {
                    pickerLabel("sparkles", "本次服务商", provider.name,
                                provider.model + " · " + (provider.endpointURL?.host ?? ""))
                }
            } else {
                NavigationLink(destination: AISettingsView()) {
                    Label("添加可用的 AI 服务商", systemImage: "plus.circle.fill").frame(minHeight: 44)
                }
            }
        }.padding(18).logSurface(26)
    }

    private func bankLabel(_ value: ReviewBank) -> String {
        banks.contains { $0.id != value.id && $0.name == value.name } ? "\(value.name) · \(value.id)" : value.name
    }

    private func pickerLabel(_ symbol: String, _ caption: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).foregroundColor(StudyLogStyle.accent).font(.headline)
                .frame(width: 42, height: 42).background(Circle().fill(StudyLogStyle.accent.opacity(0.12)))
            VStack(alignment: .leading, spacing: 4) {
                Text(caption).font(.caption).foregroundColor(.secondary)
                Text(title).font(.headline).foregroundColor(.primary).lineLimit(2)
                Text(detail).font(.footnote).foregroundColor(.secondary).lineLimit(2)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.up.chevron.down").font(.subheadline).foregroundColor(.secondary)
        }.multilineTextAlignment(.leading).contentShape(Rectangle())
    }

    @ViewBuilder
    private func results(_ report: ReviewReport) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("今天学到了什么", systemImage: "sparkles").font(.headline)
            Text(report.notes.gain).lineSpacing(4)
            Divider()
            Label("需要加强", systemImage: "scope").font(.headline)
            Text(report.notes.focus).lineSpacing(4)
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading).logSurface(24)
        HStack {
            Text("重点复习 · \(report.items.count) 题").font(.headline)
            Spacer()
            Text("含总结约 \(report.minutes) 分钟").font(.caption).foregroundColor(.secondary)
        }.padding(.horizontal, 4)
        ForEach(report.items) { item in
            ReviewQuestionCard(item: item)
        }
    }
}

private struct ReviewQuestionCard: View {
    let item: ReviewItem
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("题号 " + (QRef(key: item.row.key)?.questionId ?? "\(item.id)")).font(.subheadline.bold())
                    .foregroundColor(StudyLogStyle.accent).lineLimit(1)
                Spacer()
                Text("\(item.attempts) 条记录 · 错 \(item.errors) 次 · \(item.minutes) 分钟")
                    .font(.caption).foregroundColor(.secondary)
            }
            Text(item.row.stem).font(.headline)
            Text(item.why).font(.subheadline).foregroundColor(.secondary)
            DisclosureGroup("回顾答案", isExpanded: $open) {
                VStack(alignment: .leading, spacing: 8) {
                    if !item.row.choice.isEmpty {
                        Text((item.errors > 0 ? "最近错答：" : "我的答案：") + item.row.choice)
                    }
                    Text("参考答案：" + (item.row.expected.isEmpty ? "日志中没有参考答案" : item.row.expected))
                }.font(.subheadline).padding(.top, 8).frame(maxWidth: .infinity, alignment: .leading)
            }.font(.subheadline)
        }.padding(18).logSurface(22)
    }
}
