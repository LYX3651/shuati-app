import SwiftUI

// MARK: - 考试首页（底栏「考试」）

struct ExamHomeView: View {
    @EnvironmentObject private var store: QuizStore
    @State private var bankId: String?
    @State private var minutes = 8
    @State private var count = 16
    @State private var shuffle = true
    @State private var running: ExamSession?
    @State private var path: [String] = []
    @State private var hint: String?

    private var poolCount: Int {
        store.examPoolCount(bankId: bankId)
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 16) {
                    ExamConfigCard(bankId: $bankId, minutes: $minutes, count: $count, shuffle: $shuffle,
                                   poolCount: poolCount, start: start)
                        .appearAnimation()
                    if !store.exams.isEmpty {
                        ExamHistoryCard()
                            .appearAnimation(delay: 0.05)
                        VStack(spacing: 10) {
                            ForEach(store.exams.prefix(30)) { r in
                                NavigationLink(value: r.id) { ExamHistoryRow(record: r) }
                                    .buttonStyle(PressableStyle(scale: 0.98))
                            }
                        }
                        .appearAnimation(delay: 0.1)
                    } else {
                        VStack(spacing: 8) {
                            Image(systemName: "chart.line.uptrend.xyaxis")
                                .font(.system(size: 36))
                                .foregroundStyle(Theme.heroGradient)
                            Text("完成考试后，这里会显示成绩趋势与薄弱知识点").font(.subheadline).foregroundStyle(.secondary)
                        }
                        .padding(28)
                        .frame(maxWidth: .infinity)
                        .glassCard(26)
                        .appearAnimation(delay: 0.05)
                    }
                }
                .padding()
                .padding(.bottom, 20)
            }
            .scrollIndicators(.hidden)
            .background(AuroraBackground(speed: 0.2))
            .navigationTitle("考试")
            .navigationDestination(for: String.self) { id in ExamReportView(recordId: id) }
            .fullScreenCover(item: $running) { s in
                ExamView(session: s) { record in
                    running = nil
                    if let r = record {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { path.append(r.id) }
                    }
                }
            }
            .alert("提示", isPresented: Binding(get: { hint != nil }, set: { if !$0 { hint = nil } })) {
                Button("好的", role: .cancel) {}
            } message: { Text(hint ?? "") }
            .onChange(of: minutes) { _, m in count = min(ExamConfig.suggestedCount(minutes: m), max(poolCount, 1)) }
            .onChange(of: bankId) { _, _ in count = min(count, max(poolCount, 1)) }
        }
    }

    private func start() {
        let cfg = ExamConfig(bankId: bankId, minutes: minutes, count: count, shuffleOptions: shuffle)
        guard let s = ExamSession(config: cfg, store: store) else {
            hint = "没有可以抽取的客观题，请先导入包含单选、多选或判断题的题库"
            return
        }
        Feedback.tap()
        running = s
    }
}

struct ExamConfigCard: View {
    @EnvironmentObject private var store: QuizStore
    @Binding var bankId: String?
    @Binding var minutes: Int
    @Binding var count: Int
    @Binding var shuffle: Bool
    let poolCount: Int
    let start: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.heroGradient)
                    Image(systemName: "timer").font(.title2.weight(.bold)).foregroundStyle(.white)
                }
                .frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text("模拟考试").font(.title3.weight(.bold))
                    Text("按知识点分层随机抽题 · 打乱选项 · 限时作答").font(.caption).foregroundStyle(.secondary)
                }
            }

            Menu {
                Button("全部题库") { bankId = nil }
                ForEach(store.banks) { b in Button(b.title) { bankId = b.id } }
            } label: {
                HStack {
                    Label("题库", systemImage: "books.vertical.fill").foregroundStyle(.secondary)
                    Spacer()
                    Text(bankId.flatMap { store.bank($0)?.title } ?? "全部题库").lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down").font(.caption).foregroundStyle(.secondary)
                }
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 14).padding(.vertical, 12)
                .glassCard(16, interactive: true)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 8) {
                Text("考试时长").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    ForEach(Array(ExamConfig.minuteRange), id: \.self) { m in
                        Button {
                            Feedback.select()
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { minutes = m }
                        } label: {
                            Text("\(m)′")
                                .font(.system(.subheadline, design: .rounded).weight(.bold))
                                .foregroundStyle(minutes == m ? .white : .primary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(Capsule().fill(minutes == m ? AnyShapeStyle(Theme.heroGradient) : AnyShapeStyle(Color.primary.opacity(0.06))))
                        }
                        .buttonStyle(PressableStyle(scale: 0.92))
                    }
                }
            }

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("题量").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Text("\(count) 题").font(.system(.title3, design: .rounded).weight(.bold))
                        .contentTransition(.numericText())
                }
                Spacer()
                Stepper("", value: $count, in: 1...max(1, min(60, poolCount)))
                    .labelsHidden()
            }

            Toggle(isOn: $shuffle) {
                Label("打乱选项顺序", systemImage: "shuffle").font(.subheadline.weight(.medium))
            }
            .tint(Theme.accent)

            Text("可抽 \(poolCount) 道客观题 · 平均每题约 \(count == 0 ? 0 : minutes * 60 / max(count, 1)) 秒 · 交卷后自动分析薄弱知识点")
                .font(.caption)
                .foregroundStyle(.secondary)

            Button(action: start) {
                Label("开始考试", systemImage: "play.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.glassProminent)
            .tint(Theme.accent)
            .disabled(poolCount == 0)
        }
        .padding(18)
        .glassCard(28)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: count)
    }
}

struct ExamHistoryCard: View {
    @EnvironmentObject private var store: QuizStore

    var body: some View {
        let recent = Array(store.exams.prefix(10).reversed())
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                StatPill(value: store.exams.count, label: "考试次数", icon: "doc.text.fill", color: Theme.accent)
                StatPill(value: store.examAverage, label: "平均分", icon: "chart.bar.fill", color: Theme.violet)
                StatPill(value: store.examBest, label: "最高分", icon: "trophy.fill", color: Theme.gold)
            }
            Text("最近成绩").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            ScoreBars(records: recent, highlight: recent.last?.id)
                .frame(height: 96)
        }
        .padding(16)
        .glassCard(26)
    }
}

/// 成绩柱状图
struct ScoreBars: View {
    let records: [ExamRecord]
    let highlight: String?
    @State private var shown = false

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(records) { r in
                VStack(spacing: 4) {
                    Text("\(r.score)").font(.system(size: 10, weight: .bold, design: .rounded)).foregroundStyle(.secondary)
                    GeometryReader { geo in
                        VStack {
                            Spacer(minLength: 0)
                            Capsule()
                                .fill(r.id == highlight ? AnyShapeStyle(Theme.heroGradient) : AnyShapeStyle(ScoreBars.color(r.score).opacity(0.55)))
                                .frame(height: max(6, geo.size.height * CGFloat(shown ? Double(r.score) / 100 : 0)))
                        }
                    }
                }
                .frame(maxWidth: 28)
            }
        }
        .frame(maxWidth: .infinity)
        .onAppear { withAnimation(.spring(response: 0.8, dampingFraction: 0.75).delay(0.1)) { shown = true } }
    }

    static func color(_ score: Int) -> Color {
        score >= 80 ? Theme.correct : (score >= 60 ? Theme.gold : Theme.wrong)
    }
}

struct ExamHistoryRow: View {
    let record: ExamRecord

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(ScoreBars.color(record.score).opacity(0.16))
                Text("\(record.score)")
                    .font(.system(.headline, design: .rounded).weight(.heavy))
                    .foregroundStyle(ScoreBars.color(record.score))
            }
            .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 3) {
                Text(record.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text("\(record.date.formatted(date: .abbreviated, time: .shortened)) · \(record.correctCount)/\(record.total) 题 · \(ExamReport.duration(record.usedSeconds))")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if record.aiAnalysis != nil {
                Image(systemName: "sparkles").foregroundStyle(Theme.violet)
            }
            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
        }
        .padding(14)
        .glassCard(22)
        .foregroundStyle(.primary)
    }
}

// MARK: - 答题界面

struct ExamView: View {
    @ObservedObject var session: ExamSession
    let onFinish: (ExamRecord?) -> Void

    @EnvironmentObject private var store: QuizStore
    @State private var forward = true
    @State private var showSheet = false
    @State private var confirmSubmit = false
    @State private var confirmQuit = false

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                topBar.padding(.horizontal).padding(.top, 8)
                GradientProgressBar(progress: session.progress, height: 6)
                    .padding(.horizontal, 20)
                    .padding(.top, 12)

                ScrollView {
                    ExamQuestionPage(session: session, index: session.index, onTap: tap)
                        .id(session.index)
                        .transition(.asymmetric(
                            insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                            removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)))
                        .padding(.horizontal)
                        .padding(.top, 14)
                        .padding(.bottom, 16)
                }
                .scrollIndicators(.hidden)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    bottomBar.padding(.horizontal).padding(.vertical, 8)
                }
                .simultaneousGesture(
                    DragGesture(minimumDistance: 30).onEnded { v in
                        guard abs(v.translation.width) > abs(v.translation.height) * 1.5 else { return }
                        if v.translation.width < -60 { go(session.index + 1) }
                        if v.translation.width > 60 { go(session.index - 1) }
                    }
                )
            }
        }
        .background(AuroraBackground(speed: 0.2))
        .task { await watchClock() }
        .modifier(StudyFocus(clock: session.clock, index: session.index, count: session.count,
                             exam: true, paused: showSheet || confirmSubmit || confirmQuit || session.finished))
        .sheet(isPresented: $showSheet) {
            ExamAnswerSheet(session: session, onPick: { i in
                showSheet = false
                go(i)
            }, onSubmit: {
                showSheet = false
                askSubmit()
            })
            .presentationDetents([.medium, .large])
        }
        .alert("确定交卷吗？", isPresented: $confirmSubmit) {
            Button("继续答题", role: .cancel) {}
            Button("交卷") { submit(timedOut: false) }
        } message: {
            let left = session.count - session.answeredCount
            Text(left > 0 ? "还有 \(left) 题未作答，未答题按答错计算。" : "已全部作答，交卷后查看成绩分析。")
        }
        .alert("退出考试？", isPresented: $confirmQuit) {
            Button("继续考试", role: .cancel) {}
            Button("退出", role: .destructive) { onFinish(nil) }
        } message: {
            Text("退出后本次考试不会保存成绩。")
        }
    }

    private var topBar: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                Button { confirmQuit = true } label: {
                    Image(systemName: "xmark").font(.headline).frame(width: 44, height: 44)
                }
                .glassEffect(.regular.interactive(), in: Circle())

                CountdownPill(session: session)
                    .frame(maxWidth: .infinity)

                Button { Feedback.tap(); showSheet = true } label: {
                    Image(systemName: "square.grid.3x3.fill").font(.headline).frame(width: 44, height: 44)
                }
                .glassEffect(.regular.interactive(), in: Circle())
            }
        }
        .buttonStyle(.plain)
    }

    private var bottomBar: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                Button { go(session.index - 1) } label: {
                    Image(systemName: "chevron.left").font(.title3.weight(.bold)).frame(width: 52, height: 52)
                }
                .glassEffect(.regular.interactive(), in: Circle())
                .disabled(session.isFirst)
                .opacity(session.isFirst ? 0.4 : 1)

                Button { askSubmit() } label: {
                    VStack(spacing: 1) {
                        Text("交卷").font(.headline)
                        Text("已答 \(session.answeredCount)/\(session.count)").font(.caption2.weight(.semibold)).opacity(0.85)
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                }
                .glassEffect(.regular.tint(Theme.accent).interactive(), in: Capsule())

                Button { go(session.index + 1) } label: {
                    Image(systemName: "chevron.right").font(.title3.weight(.bold)).frame(width: 52, height: 52)
                }
                .glassEffect(.regular.interactive(), in: Circle())
                .disabled(session.isLast)
                .opacity(session.isLast ? 0.4 : 1)
            }
        }
        .buttonStyle(.plain)
    }

    private func tap(_ key: String) {
        Feedback.select()
        let done = session.tap(key)
        if done && !session.isLast {
            let at = session.index
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
                if session.index == at && !session.finished { go(at + 1) }
            }
        }
    }

    private func go(_ i: Int) {
        guard i >= 0, i < session.count, i != session.index else { return }
        Feedback.swipe()
        forward = i > session.index
        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { session.go(i) }
    }

    private func askSubmit() {
        Feedback.tap()
        confirmSubmit = true
    }

    private func submit(timedOut: Bool) {
        guard !session.finished else { return }
        let r = session.submit(store: store, timedOut: timedOut)
        Feedback.complete()
        onFinish(r)
    }

    /// 倒计时结束自动交卷
    private func watchClock() async {
        while !Task.isCancelled && !session.finished {
            if session.remaining() <= 0 {
                submit(timedOut: true)
                return
            }
            try? await Task.sleep(for: .milliseconds(500))
        }
    }
}

/// 倒计时：只有这个小视图每秒刷新
struct CountdownPill: View {
    @ObservedObject var session: ExamSession

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let left = session.remaining(at: ctx.date)
            let urgent = left <= 60
            HStack(spacing: 6) {
                Image(systemName: urgent ? "alarm.fill" : "timer")
                    .symbolEffect(.pulse, isActive: urgent)
                Text(String(format: "%02d:%02d", Int(left) / 60, Int(left) % 60))
                    .font(.system(.title3, design: .rounded).weight(.bold).monospacedDigit())
                    .contentTransition(.numericText(countsDown: true))
            }
            .foregroundStyle(urgent ? Theme.wrong : .primary)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .glassEffect(.regular.tint(urgent ? Theme.wrong.opacity(0.25) : .clear), in: Capsule())
            .animation(.default, value: Int(left))
        }
    }
}

struct ExamQuestionPage: View {
    @ObservedObject var session: ExamSession
    @EnvironmentObject private var store: QuizStore
    let index: Int
    let onTap: (String) -> Void

    var body: some View {
        let eq = session.questions[index]
        let q = eq.question
        let selected = session.selected(index)
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    Text("第 \(index + 1) 题").font(.caption.weight(.heavy)).foregroundStyle(Theme.accent)
                    TypeBadge(type: q.type)
                    if let c = q.chapter, !c.isEmpty {
                        Text(c).font(.caption.weight(.medium)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    FormulaCalibration(.question, allowAI: false)
                }
                FormulaFieldText(q.stem, size: 19)
                    .font(.title3.weight(.semibold))
                    .lineSpacing(5)
                    .fixedSize(horizontal: false, vertical: true)
                if let url = store.imageURL(for: q, bankId: eq.ref.bankId), let img = ImageCache.image(at: url) {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                if q.type == .multiple {
                    Label("多选题：选出所有正确答案", systemImage: "checklist")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.violet)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(28)

            ForEach(q.options) { o in
                OptionRow(option: o, state: selected.contains(o.key) ? .selected : .normal, isJudge: q.type == .judge) {
                    onTap(o.key)
                }
            }
        }
        .mathBank(eq.ref, enabled: store.allowsCalculation(eq.ref))
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: selected)
    }
}

struct ExamAnswerSheet: View {
    @ObservedObject var session: ExamSession
    let onPick: (Int) -> Void
    let onSubmit: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                HStack(spacing: 16) {
                    legend(Theme.accent, "已答")
                    legend(Color.primary.opacity(0.15), "未答")
                }
                .font(.caption)
                .padding(.top, 8)

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 6), spacing: 12) {
                    ForEach(0..<session.count, id: \.self) { i in
                        Button { Feedback.tap(); onPick(i) } label: {
                            Text("\(i + 1)")
                                .font(.system(.subheadline, design: .rounded).weight(.bold))
                                .foregroundStyle(session.isAnswered(i) ? .white : .primary)
                                .frame(width: 44, height: 44)
                                .background(Circle().fill(session.isAnswered(i) ? Theme.accent.opacity(0.9) : Color.primary.opacity(0.08)))
                                .overlay(Circle().strokeBorder(Theme.violet, lineWidth: i == session.index ? 2.5 : 0))
                        }
                        .buttonStyle(PressableStyle(scale: 0.9))
                    }
                }
                .padding()

                Button(action: onSubmit) {
                    Label("交卷", systemImage: "paperplane.fill").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent)
                .tint(Theme.accent)
                .padding(.horizontal)
            }
            .navigationTitle("答题卡 · 已答 \(session.answeredCount)/\(session.count)")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func legend(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(c).frame(width: 10, height: 10)
            Text(t).foregroundStyle(.secondary)
        }
    }
}

// MARK: - 成绩报告

struct ExamReportView: View {
    let recordId: String
    @EnvironmentObject private var store: QuizStore
    @Environment(\.dismiss) private var dismiss
    @State private var showAI = false
    @State private var practice: QuizSession?
    @State private var detail: ExamItemSelection?
    @State private var confetti = 0
    @State private var confirmDelete = false

    var body: some View {
        Group {
            if let rec = store.exam(recordId) {
                content(ExamReport(record: rec, allExams: store.exams))
            } else {
                ContentUnavailableView("记录不存在", systemImage: "doc.questionmark")
            }
        }
        .background(AuroraBackground(speed: 0.2))
        .navigationTitle("成绩分析")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("删除这次记录", systemImage: "trash", role: .destructive) { confirmDelete = true }
                } label: { Image(systemName: "ellipsis") }
            }
        }
        .alert("删除这次考试记录？", isPresented: $confirmDelete) {
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) {
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { store.deleteExam(recordId) }
            }
        }
        .sheet(isPresented: $showAI) {
            if let rec = store.exam(recordId) { AIExplainView(exam: rec) }
        }
        .sheet(item: $detail) { d in
            ExamItemDetailView(item: d.item, number: d.number)
                .presentationDetents([.medium, .large])
        }
        .fullScreenCover(item: $practice) { s in QuizView(session: s) }
    }

    @ViewBuilder
    private func content(_ report: ExamReport) -> some View {
        let r = report.record
        ZStack {
            ScrollView {
                VStack(spacing: 16) {
                    ExamScoreCard(record: r, previous: report.previousScore).appearAnimation()
                    statGrid(r).appearAnimation(delay: 0.05)
                    knowledgeCard(report).appearAnimation(delay: 0.1)
                    suggestionCard(report).appearAnimation(delay: 0.15)
                    aiCard(r).appearAnimation(delay: 0.2)
                    if report.history.count > 1 {
                        VStack(alignment: .leading, spacing: 12) {
                            Label("成绩趋势", systemImage: "chart.line.uptrend.xyaxis").font(.headline)
                            ScoreBars(records: report.history, highlight: r.id).frame(height: 100)
                        }
                        .padding(18)
                        .glassCard(24)
                        .appearAnimation(delay: 0.25)
                    }
                    itemsCard(r).appearAnimation(delay: 0.3)
                }
                .padding()
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
            ConfettiView(trigger: confetti, count: 140, origin: UnitPoint(x: 0.5, y: 0.25), duration: 2.6)
                .allowsHitTesting(false)
        }
        .onAppear {
            if r.score >= 90, Date().timeIntervalSince(r.date) < 20 * 60 + Double(r.limitSeconds) { confetti += 1 }
        }
    }

    private func statGrid(_ r: ExamRecord) -> some View {
        let cols = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)
        return LazyVGrid(columns: cols, spacing: 10) {
            ExamStatTile(value: "\(r.correctCount)", label: "答对", color: Theme.correct)
            ExamStatTile(value: "\(r.wrongCount)", label: "答错", color: Theme.wrong)
            ExamStatTile(value: "\(r.unansweredCount)", label: "未答", color: .gray)
            ExamStatTile(value: ExamReport.duration(r.usedSeconds), label: "用时", color: Theme.accent)
            ExamStatTile(value: "\(Int(r.avgSeconds)) 秒", label: "平均每题", color: Theme.violet)
            ExamStatTile(value: "\(Int(r.accuracy * 100))%", label: "正确率", color: Theme.cyan)
        }
    }

    private func knowledgeCard(_ report: ExamReport) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("知识点掌握", systemImage: "brain.head.profile").font(.headline)
                Spacer()
                if !report.weak.isEmpty {
                    Text("\(report.weak.count) 个薄弱").font(.caption.weight(.bold)).foregroundStyle(Theme.wrong)
                }
            }
            ForEach(report.chapters) { c in
                KnowledgeRow(stat: c) { practiceChapter(c.name, report: report) }
            }
            Divider().opacity(0.5)
            Text("题型").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(report.types) { t in KnowledgeRow(stat: t, action: nil) }
        }
        .padding(18)
        .glassCard(24)
    }

    private func suggestionCard(_ report: ExamReport) -> some View {
        let wrongRefs = report.record.items.filter { !$0.correct }.compactMap { $0.ref }.filter { store.question($0) != nil }
        let weakRefs = weakPracticeRefs(report)
        return VStack(alignment: .leading, spacing: 12) {
            Label("复习建议", systemImage: "lightbulb.fill").font(.headline).foregroundStyle(Theme.gold)
            ForEach(Array(report.suggestions.enumerated()), id: \.offset) { _, s in
                HStack(alignment: .top, spacing: 8) {
                    Circle().fill(Theme.heroGradient).frame(width: 6, height: 6).padding(.top, 8)
                    Text(s).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: 10) {
                if !wrongRefs.isEmpty {
                    Button {
                        startPractice(wrongRefs, title: "考试错题重练")
                    } label: {
                        Label("重做错题 \(wrongRefs.count)", systemImage: "arrow.counterclockwise").font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(Theme.wrong)
                }
                if !weakRefs.isEmpty {
                    Button {
                        startPractice(weakRefs, title: "薄弱知识点专项")
                    } label: {
                        Label("专项训练", systemImage: "target").font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)
                }
            }
            .padding(.top, 4)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(24, tint: Theme.gold.opacity(0.06))
    }

    private func aiCard(_ r: ExamRecord) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("AI 深度分析", systemImage: "sparkles").font(.headline).foregroundStyle(Theme.violet)
                Spacer()
            }
            if let a = r.aiAnalysis, !a.isEmpty {
                RichText(text: a)
                Button { Feedback.tap(); showAI = true } label: {
                    Label("继续追问 / 重新分析", systemImage: "bubble.left.and.text.bubble.right.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
            } else {
                Text("让 AI 根据本次错题和知识点数据，分析薄弱环节、给出训练优先级和复习计划。")
                    .font(.subheadline).foregroundStyle(.secondary)
                Button { Feedback.tap(); showAI = true } label: {
                    Label("开始 AI 分析", systemImage: "wand.and.stars").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 4)
                }
                .buttonStyle(.glassProminent)
                .tint(Theme.violet)
            }
        }
        .padding(18)
        .glassCard(24, tint: Theme.violet.opacity(0.06))
    }

    private func itemsCard(_ r: ExamRecord) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("答题详情", systemImage: "list.number").font(.headline)
            ForEach(Array(r.items.enumerated()), id: \.offset) { i, it in
                Button {
                    Feedback.tap()
                    detail = ExamItemSelection(item: it, number: i + 1)
                } label: {
                    ExamItemRow(item: it, number: i + 1)
                }
                .buttonStyle(PressableStyle(scale: 0.98))
            }
        }
        .padding(18)
        .glassCard(24)
    }

    private func weakPracticeRefs(_ report: ExamReport) -> [QRef] {
        let names = Set(report.weak.map { $0.name }.filter { $0 != "未分类" })
        guard !names.isEmpty else { return [] }
        let bankIds = Set(report.record.items.compactMap { $0.ref?.bankId })
        var refs: [QRef] = []
        for id in bankIds {
            guard let b = store.bank(id) else { continue }
            refs += b.questions.filter { names.contains($0.chapter ?? "") }.map { QRef(bankId: id, questionId: $0.id) }
        }
        return Array(refs.shuffled().prefix(30))
    }

    private func practiceChapter(_ name: String, report: ExamReport) {
        guard name != "未分类" else { return }
        let bankIds = Set(report.record.items.filter { $0.chapter == name }.compactMap { $0.ref?.bankId })
        var refs: [QRef] = []
        for id in bankIds {
            guard let b = store.bank(id) else { continue }
            refs += b.questions.filter { $0.chapter == name }.map { QRef(bankId: id, questionId: $0.id) }
        }
        startPractice(refs.shuffled(), title: name)
    }

    private func startPractice(_ refs: [QRef], title: String) {
        guard !refs.isEmpty else { return }
        Feedback.tap()
        practice = QuizSession(store: store, title: title, mode: .custom, bankId: nil, refs: refs, startIndex: 0, recite: false)
    }
}

struct ExamItemSelection: Identifiable {
    let item: ExamItem
    let number: Int
    var id: Int { number }
}

struct ExamScoreCard: View {
    let record: ExamRecord
    let previous: Int?
    @State private var shown = 0.0

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                RingView(progress: shown, lineWidth: 16,
                         colors: [ScoreBars.color(record.score), Theme.accent, Theme.violet, ScoreBars.color(record.score)])
                VStack(spacing: 2) {
                    Text("\(Int(shown * 100))")
                        .font(.system(size: 52, weight: .heavy, design: .rounded))
                        .contentTransition(.numericText())
                    Text(record.grade).font(.subheadline.weight(.bold)).foregroundStyle(ScoreBars.color(record.score))
                }
            }
            .frame(width: 170, height: 170)

            Text(record.title).font(.headline).multilineTextAlignment(.center)
            HStack(spacing: 8) {
                Text(record.date.formatted(date: .abbreviated, time: .shortened))
                if record.timedOut {
                    Text("超时自动交卷").font(.caption2.weight(.bold)).padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Capsule().fill(Theme.wrong.opacity(0.15))).foregroundStyle(Theme.wrong)
                }
                if let p = previous {
                    let d = record.score - p
                    Text(d >= 0 ? "较上次 +\(d)" : "较上次 \(d)")
                        .font(.caption2.weight(.bold)).padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Capsule().fill((d >= 0 ? Theme.correct : Theme.wrong).opacity(0.15)))
                        .foregroundStyle(d >= 0 ? Theme.correct : Theme.wrong)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(22)
        .frame(maxWidth: .infinity)
        .glassCard(30)
        .onAppear {
            withAnimation(.spring(response: 1.2, dampingFraction: 0.85).delay(0.15)) { shown = Double(record.score) / 100 }
        }
    }
}

struct ExamStatTile: View {
    let value: String
    let label: String
    let color: Color

    var body: some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(.headline, design: .rounded).weight(.bold))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .glassCard(18, tint: color.opacity(0.08))
    }
}

struct KnowledgeRow: View {
    let stat: ExamGroupStat
    let action: (() -> Void)?
    @State private var shown = false

    var body: some View {
        let color = ScoreBars.color(Int(stat.accuracy * 100))
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(stat.name).font(.subheadline.weight(.medium)).lineLimit(1)
                if stat.isWeak && action != nil {
                    Text("薄弱").font(.caption2.weight(.heavy)).foregroundStyle(.white)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Capsule().fill(Theme.wrong))
                }
                Spacer()
                Text("\(stat.correct)/\(stat.total) · \(Int(stat.accuracy * 100))%")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(color)
                if let a = action, stat.name != "未分类" {
                    Button(action: a) {
                        Image(systemName: "play.circle.fill").font(.title3).foregroundStyle(Theme.accent)
                    }
                    .buttonStyle(.plain)
                }
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.08))
                    Capsule().fill(color.gradient)
                        .frame(width: max(6, geo.size.width * CGFloat(shown ? stat.accuracy : 0)))
                }
            }
            .frame(height: 7)
        }
        .onAppear { withAnimation(.spring(response: 0.9, dampingFraction: 0.8).delay(0.2)) { shown = true } }
    }
}

struct ExamItemRow: View {
    let item: ExamItem
    let number: Int
    @EnvironmentObject private var store: QuizStore

    var body: some View {
        let q = item.ref.flatMap { store.question($0) }
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: item.correct ? "checkmark.circle.fill" : (item.answered ? "xmark.circle.fill" : "minus.circle.fill"))
                .font(.title3)
                .foregroundStyle(item.correct ? Theme.correct : (item.answered ? Theme.wrong : .gray))
            VStack(alignment: .leading, spacing: 4) {
                Text("\(number). \(q?.stem ?? "题目已删除")").font(.subheadline).lineLimit(2).multilineTextAlignment(.leading)
                HStack(spacing: 8) {
                    Text(item.correct ? "正确" : (item.answered ? "错误" : "未作答"))
                        .foregroundStyle(item.correct ? Theme.correct : (item.answered ? Theme.wrong : .secondary))
                    Text(item.chapter).foregroundStyle(.secondary).lineLimit(1)
                    Spacer()
                    Text("\(Int(item.seconds)) 秒").foregroundStyle(.secondary)
                }
                .font(.caption.weight(.semibold))
            }
        }
        .foregroundStyle(.primary)
        .padding(.vertical, 4)
    }
}

struct ExamItemDetailView: View {
    let item: ExamItem
    let number: Int
    @EnvironmentObject private var store: QuizStore
    @State private var showAI = false

    var body: some View {
        NavigationStack {
            ScrollView {
                if let ref = item.ref, let q = store.question(ref) {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            TypeBadge(type: q.type)
                            Text(item.chapter).font(.caption).foregroundStyle(.secondary)
                            Spacer(minLength: 0)
                            Text("用时 \(Int(item.seconds)) 秒").font(.caption).foregroundStyle(.secondary)
                            FormulaCalibration(.question)
                        }
                        FormulaFieldText(q.stem, size: 19).font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                        ForEach(Array(orderedOptions(q).enumerated()), id: \.offset) { i, o in
                            OptionRow(option: QOption(key: q.type == .judge ? o.key : letter(i), text: o.text),
                                      state: state(o.key, q), isJudge: q.type == .judge) {}
                                .allowsHitTesting(false)
                        }
                        ResultBanner(correct: item.answered ? item.correct : false,
                                     answer: answerText(q, orig: q.answer),
                                     mine: item.answered ? answerText(q, orig: item.selected) : "未作答")
                        if let e = q.explanation, !e.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Label("解析", systemImage: "lightbulb.fill").font(.headline).foregroundStyle(Theme.gold)
                                    Spacer(minLength: 0)
                                    FormulaCalibration(.explanation)
                                }
                                FormulaFieldText(e, part: .explanation).textSelection(.enabled)
                            }
                            .padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .glassCard(22)
                        }
                        Button { showAI = true } label: {
                            Label("AI 讲解这道题", systemImage: "sparkles").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glassProminent)
                        .tint(Theme.violet)
                    }
                    .padding()
                    .mathBank(ref, enabled: store.allowsCalculation(ref))
                    .sheet(isPresented: $showAI) {
                        AIExplainView(question: q, ref: ref, userAnswer: item.selected.isEmpty ? nil : item.selected, logID: item.logID)
                    }
                } else {
                    ContentUnavailableView("题目已删除", systemImage: "doc.questionmark")
                }
            }
            .navigationTitle("第 \(number) 题")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    /// 按考试时的选项顺序展示
    private func orderedOptions(_ q: Question) -> [QOption] {
        let byKey = Dictionary(q.options.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        let ordered = item.order.compactMap { byKey[$0] }
        return ordered.count == q.options.count ? ordered : q.options
    }

    private func letter(_ i: Int) -> String { String(UnicodeScalar(UInt8(65 + min(i, 25)))) }

    /// 把原始 key 转成考试时看到的字母
    private func answerText(_ q: Question, orig: [String]) -> String {
        if q.type == .judge { return q.display(for: orig) }
        let opts = orderedOptions(q)
        return opts.enumerated().filter { orig.contains($0.element.key) }.map { letter($0.offset) }.joined()
    }

    private func state(_ key: String, _ q: Question) -> OptionState {
        let isAnswer = q.answer.contains(key)
        let mine = item.selected.contains(key)
        if isAnswer { return mine ? .correct : .missed }
        return mine ? .wrong : .normal
    }
}
