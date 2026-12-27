import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var store: QuizStore
    @State private var showFormatHelp = false
    @State private var showFavorites = false
    @State private var showShare = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    DashboardCard()
                        .appearAnimation()
                    MemoryLink()
                    DailyReviewLink()

                    HStack {
                        Text("我的题库")
                            .font(.title2.weight(.bold))
                        Spacer()
                        Text("\(store.banks.count) 个 · \(store.totalQuestions) 题")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .contentTransition(.numericText())
                    }
                    .padding(.horizontal, 4)
                    .padding(.top, 6)

                    if store.banks.isEmpty {
                        EmptyBankView(importAction: { FilePicker.pick() }, helpAction: { showFormatHelp = true })
                            .appearAnimation(delay: 0.1)
                    } else {
                        ForEach(Array(store.banks.enumerated()), id: \.element.id) { i, bank in
                            NavigationLink(value: bank.id) {
                                BankCard(bank: bank)
                            }
                            .buttonStyle(PressableStyle())
                            .simultaneousGesture(TapGesture().onEnded { Feedback.tap() })
                            .appearAnimation(delay: 0.05 * Double(min(i, 8)) + 0.1)
                        }

                        Button {
                            FilePicker.pick()
                        } label: {
                            Label("导入新题库", systemImage: "plus.circle.fill")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.glass)
                        .padding(.top, 4)
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
            .background(AuroraBackground())
            .navigationTitle("刷题")
            .navigationDestination(for: String.self) { id in
                BankDetailView(bankId: id)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showShare = true
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        FilePicker.pick()
                    } label: {
                        Image(systemName: "square.and.arrow.down")
                    }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button { showFavorites = true } label: {
                        Image(systemName: "star.fill").foregroundStyle(.orange)
                    }
                    .accessibilityLabel("收藏")
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showFormatHelp = true
                    } label: {
                        Image(systemName: "questionmark.circle")
                    }
                }
            }
            .fullScreenCover(isPresented: $showFavorites) {
                QuestionListScreen(kind: .favorites)
            }
            .sheet(isPresented: $showFormatHelp) {
                FormatHelpView()
            }
            .sheet(isPresented: $showShare) {
                ShareCardView().environmentObject(store)
            }
        }
    }
}

// MARK: - 数据面板

struct DashboardCard: View {
    @EnvironmentObject private var store: QuizStore

    var body: some View {
        VStack(spacing: 18) {
            HStack(spacing: 20) {
                ZStack {
                    RingView(progress: store.overallAccuracy, lineWidth: 12)
                    VStack(spacing: 0) {
                        Text("\(Int(store.overallAccuracy * 100))%")
                            .font(.system(size: 26, weight: .heavy, design: .rounded))
                            .contentTransition(.numericText())
                        Text("正确率").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 104, height: 104)

                VStack(alignment: .leading, spacing: 10) {
                    Text(greeting)
                        .font(.title3.weight(.bold))
                    HStack(spacing: 6) {
                        Image(systemName: "flame.fill")
                            .foregroundStyle(Color.orange.gradient)
                            .symbolEffect(.pulse, options: .repeating, isActive: store.streakDays > 0)
                        Text(store.streakDays > 0 ? "已连续学习 \(store.streakDays) 天" : "今天开始打卡吧")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    WeekBars(data: store.lastSevenDays)
                        .frame(height: 38)
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 10) {
                StatPill(value: store.todayCount, label: "今日做题", icon: "pencil.line", color: Theme.accent)
                StatPill(value: store.wrongCount, label: "错题", icon: "xmark.circle.fill", color: Theme.wrong)
                StatPill(value: store.favoriteCount, label: "收藏", icon: "star.fill", color: Theme.gold)
            }

            HStack(spacing: 10) {
                DurationPill(minutes: store.todayStudyMinutes, label: "今日时长", color: Theme.accent)
                DurationPill(minutes: store.totalStudyMinutes, label: "总计时长", color: Theme.accent.opacity(0.8))
            }
            NavigationLink(destination: StudyReportView()) {
                HStack(spacing: 8) {
                    Image(systemName: "chart.bar.fill").foregroundStyle(Theme.accent)
                    Text("学习报告").font(.headline)
                    Spacer()
                    Text("周报 · 月报 · 年报").font(.footnote).foregroundStyle(.secondary)
                    Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
                }.frame(minHeight: 32).contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
        .padding(18)
        .glassCard(30)
    }

    private var greeting: String {
        let h = Calendar.current.component(.hour, from: Date())
        switch h {
        case 5..<11: return "早上好，开始刷题吧 ☀️"
        case 11..<14: return "中午好，来几道题 🍵"
        case 14..<19: return "下午好，保持专注 ✨"
        default: return "晚上好，今天也很棒 🌙"
        }
    }
}

struct WeekBars: View {
    let data: [(label: String, count: Int)]

    var body: some View {
        let maxV = max(data.map { $0.count }.max() ?? 1, 1)
        HStack(alignment: .bottom, spacing: 6) {
            ForEach(Array(data.enumerated()), id: \.offset) { i, item in
                VStack(spacing: 3) {
                    Capsule()
                        .fill(i == data.count - 1 ? AnyShapeStyle(Theme.heroGradient) : AnyShapeStyle(Theme.accent.opacity(0.35)))
                        .frame(width: 10, height: max(4, 26 * CGFloat(item.count) / CGFloat(maxV)))
                    Text(item.label.suffix(1))
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .animation(.spring(response: 0.6, dampingFraction: 0.7), value: data.map { $0.count })
    }
}

struct StatPill: View {
    let value: Int
    let label: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.caption).foregroundStyle(color)
                Text("\(value)")
                    .font(.system(.title3, design: .rounded).weight(.bold))
                    .contentTransition(.numericText())
            }
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .glassCard(18, tint: color.opacity(0.12))
        .animation(.spring, value: value)
    }
}

struct DurationPill: View {
    let minutes: Int
    let label: String
    let color: Color

    private var display: String {
        if minutes < 60 {
            return "\(minutes)分"
        } else {
            let hours = Double(minutes) / 60.0
            return String(format: "%.1fh", hours)
        }
    }

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: "clock.fill").font(.caption).foregroundStyle(color)
                Text(display)
                    .font(.system(.title3, design: .rounded).weight(.bold))
                    .contentTransition(.numericText())
            }
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .glassCard(18, tint: color.opacity(0.12))
        .animation(.spring, value: minutes)
    }
}

// MARK: - 题库卡片

struct BankCard: View {
    @EnvironmentObject private var store: QuizStore
    let bank: QuestionBank

    var body: some View {
        let stats = store.stats(for: bank.id)
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Theme.heroGradient)
                    Image(systemName: "text.book.closed.fill")
                        .font(.title2)
                        .foregroundStyle(.white)
                }
                .frame(width: 52, height: 52)
                .shadow(color: Theme.violet.opacity(0.4), radius: 8, y: 4)

                VStack(alignment: .leading, spacing: 4) {
                    Text(bank.title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text(bank.subtitle ?? "共 \(bank.questions.count) 道题")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(.tertiary)
            }

            GradientProgressBar(progress: stats.progress)

            HStack {
                Label("\(stats.answered)/\(stats.total)", systemImage: "checklist")
                Spacer()
                Label("\(Int(stats.accuracy * 100))%", systemImage: "target")
                Spacer()
                Label("\(stats.wrongBook)", systemImage: "xmark.circle")
                    .foregroundStyle(stats.wrongBook > 0 ? Theme.wrong : .secondary)
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
        }
        .padding(18)
        .contentShape(RoundedRectangle(cornerRadius: 26))
        .glassCard(26, interactive: true)
    }
}

struct EmptyBankView: View {
    var importAction: () -> Void
    var helpAction: () -> Void
    @State private var bounce = 0

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "tray.and.arrow.down.fill")
                .font(.system(size: 54))
                .foregroundStyle(Theme.heroGradient)
                .symbolEffect(.bounce, value: bounce)
                .onAppear { bounce += 1 }
            Text("还没有题库").font(.title3.weight(.bold))
            Text("导入 .zip 题库压缩包即可开始刷题，\n也可以从「文件」或微信直接用本应用打开。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button(action: importAction) {
                Label("导入题库", systemImage: "square.and.arrow.down")
                    .font(.headline)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.glassProminent)
            Button("题库格式说明", action: helpAction)
                .font(.footnote)
        }
        .padding(30)
        .frame(maxWidth: .infinity)
        .glassCard(30)
    }
}

struct FormatHelpView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    MarkdownText(text: FormatHelp.text)
                    Text(FormatHelp.example)
                        .font(.system(.footnote, design: .monospaced))
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassCard(16)
                        .textSelection(.enabled)
                }
                .padding()
            }
            .background(AuroraBackground())
            .navigationTitle("题库格式")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                }
            }
        }
    }
}
