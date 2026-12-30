import SwiftUI
import Combine

// 兼容版考试：仅使用 iOS 14 API

enum LiteFormat {
    static let date: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "M月d日 HH:mm"
        return f
    }()
}

struct LiteExamHomeView: View {
    @EnvironmentObject private var store: QuizStore
    @State private var bankId = ""
    @State private var minutes = 8
    @State private var count = 16
    @State private var shuffle = true
    @State private var running: ExamSession?
    @State private var reportId: String?
    @State private var showReport = false
    @State private var hint: LiteHint?

    private var poolCount: Int {
        store.examPoolCount(bankId: bankId.isEmpty ? nil : bankId)
    }

    var body: some View {
        NavigationView {
            List {
                Section(header: Text("模拟考试"), footer: Text("按知识点分层随机抽题、打乱选项、限时作答；交卷后分析薄弱知识点。填空题、简答题不参与考试，可抽 \(poolCount) 题。")) {
                    Picker("题库", selection: $bankId) {
                        Text("全部题库").tag("")
                        ForEach(store.banks) { b in Text(b.title).tag(b.id) }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("考试时长（分钟）").font(.subheadline)
                        Picker("时长", selection: $minutes) {
                            ForEach(Array(ExamConfig.minuteRange), id: \.self) { m in Text("\(m)").tag(m) }
                        }
                        .pickerStyle(SegmentedPickerStyle())
                    }
                    .padding(.vertical, 4)
                    Stepper("题量：\(count) 题", value: $count, in: 1...max(1, min(60, poolCount)))
                    Toggle("打乱选项顺序", isOn: $shuffle)
                    Button(action: start) {
                        HStack {
                            Spacer()
                            Label("开始考试", systemImage: "play.fill").font(.headline)
                            Spacer()
                        }
                    }
                    .disabled(poolCount == 0)
                }

                if !store.exams.isEmpty {
                    Section(header: Text("成绩概况")) {
                        HStack {
                            LiteStat(value: "\(store.exams.count)", label: "考试次数")
                            LiteStat(value: "\(store.examAverage)", label: "平均分")
                            LiteStat(value: "\(store.examBest)", label: "最高分")
                        }
                        .padding(.vertical, 6)
                        LiteScoreBars(records: Array(store.exams.prefix(10).reversed()))
                            .frame(height: 80)
                            .padding(.vertical, 6)
                    }
                    Section(header: Text("历史记录")) {
                        ForEach(store.exams.prefix(30)) { r in
                            NavigationLink(destination: LiteExamReportView(recordId: r.id)) {
                                LiteExamRow(record: r)
                            }
                        }
                    }
                }
            }
            .listStyle(InsetGroupedListStyle())
            .navigationTitle("考试")
            .background(
                NavigationLink(destination: LiteExamReportView(recordId: reportId ?? ""), isActive: $showReport) { EmptyView() }
            )
            .onChange(of: minutes) { m in count = min(ExamConfig.suggestedCount(minutes: m), max(poolCount, 1)) }
            .onChange(of: bankId) { _ in count = min(count, max(poolCount, 1)) }
            .fullScreenCover(item: $running) { s in
                LiteExamView(session: s) { record in
                    running = nil
                    if let r = record {
                        reportId = r.id
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { showReport = true }
                    }
                }
                .environmentObject(store)
                .environmentObject(SettingsStore.shared)
            }
            .alert(item: $hint) { h in Alert(title: Text(h.text)) }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private func start() {
        let cfg = ExamConfig(bankId: bankId.isEmpty ? nil : bankId, minutes: minutes, count: count, shuffleOptions: shuffle)
        guard let s = ExamSession(config: cfg, store: store) else {
            hint = LiteHint(text: "没有可以抽取的题目，请先导入题库")
            return
        }
        Feedback.tap()
        running = s
    }
}

struct LiteScoreBars: View {
    let records: [ExamRecord]

    var body: some View {
        HStack(alignment: .bottom, spacing: 6) {
            ForEach(records) { r in
                VStack(spacing: 2) {
                    Text("\(r.score)").font(.system(size: 9)).foregroundColor(.secondary)
                    GeometryReader { geo in
                        VStack {
                            Spacer(minLength: 0)
                            RoundedRectangle(cornerRadius: 3)
                                .fill(LiteExamReportView.color(r.score))
                                .frame(height: max(4, geo.size.height * CGFloat(r.score) / 100))
                        }
                    }
                }
                .frame(maxWidth: 24)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

struct LiteExamRow: View {
    let record: ExamRecord

    var body: some View {
        HStack(spacing: 12) {
            Text("\(record.score)")
                .font(.headline)
                .foregroundColor(LiteExamReportView.color(record.score))
                .frame(width: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(record.title).lineLimit(1)
                Text("\(LiteFormat.date.string(from: record.date)) · \(record.correctCount)/\(record.total) · \(ExamReport.duration(record.usedSeconds))")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }
}

// MARK: - 答题

struct LiteExamView: View {
    @ObservedObject var session: ExamSession
    let onFinish: (ExamRecord?) -> Void
    @EnvironmentObject private var store: QuizStore
    @State private var now = Date()
    @State private var showSheet = false
    @State private var dialog: Dialog?

    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    enum Dialog: Int, Identifiable {
        case submit, quit
        var id: Int { rawValue }
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                ProgressView(value: session.progress)
                    .padding(.horizontal)
                    .padding(.top, 4)
                ScrollView {
                    page.padding()
                }
                HStack {
                    Button(action: { session.go(session.index - 1) }) { Label("上一题", systemImage: "chevron.left") }
                        .disabled(session.isFirst)
                    Spacer()
                    Button(action: { dialog = .submit }) {
                        Text("交卷（\(session.answeredCount)/\(session.count)）").bold()
                    }
                    Spacer()
                    Button(action: { session.go(session.index + 1) }) {
                        HStack(spacing: 4) { Text("下一题"); Image(systemName: "chevron.right") }
                    }
                    .disabled(session.isLast)
                }
                .padding()
            }
            .navigationBarTitle(Text("\(session.index + 1) / \(session.count)"), displayMode: .inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("退出") { dialog = .quit }
                }
                ToolbarItem(placement: .principal) {
                    let left = session.remaining(at: now)
                    Text(String(format: "⏱ %02d:%02d", Int(left) / 60, Int(left) % 60))
                        .font(.system(.headline, design: .monospaced))
                        .foregroundColor(left <= 60 ? LiteColor.wrong : .primary)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { showSheet = true }) { Image(systemName: "square.grid.2x2") }
                }
            }
            .modifier(StudyFocus(clock: session.clock, index: session.index, count: session.count,
                                 exam: true, paused: showSheet || dialog != nil || session.finished))
            .sheet(isPresented: $showSheet) {
                LiteExamSheet(session: session) { i in
                    showSheet = false
                    session.go(i)
                }
            }
            .alert(item: $dialog) { d in
                switch d {
                case .submit:
                    let left = session.count - session.answeredCount
                    return Alert(title: Text("确定交卷吗？"),
                                 message: Text(left > 0 ? "还有 \(left) 题未作答，未答题按答错计算。" : "已全部作答。"),
                                 primaryButton: .default(Text("交卷")) { submit(timedOut: false) },
                                 secondaryButton: .cancel(Text("继续答题")))
                case .quit:
                    return Alert(title: Text("退出考试？"), message: Text("退出后本次考试不会保存成绩。"),
                                 primaryButton: .destructive(Text("退出")) { onFinish(nil) },
                                 secondaryButton: .cancel(Text("继续考试")))
                }
            }
            .onReceive(timer) { t in
                now = t
                if session.remaining(at: t) <= 0 { submit(timedOut: true) }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private var page: some View {
        let eq = session.current
        let q = eq.question
        let selected = session.selected(session.index)
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(q.type.title)
                    .font(.caption).bold()
                    .foregroundColor(.white)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Capsule().fill(LiteColor.accent))
                if let c = q.chapter, !c.isEmpty {
                    Text(c).font(.caption).foregroundColor(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                FormulaCalibration(.question, allowAI: false)
            }
            FormulaFieldText(q.stem, size: 19).font(.headline).fixedSize(horizontal: false, vertical: true)
            if let url = store.imageURL(for: q, bankId: eq.ref.bankId), let img = ImageCache.image(at: url) {
                Image(uiImage: img).resizable().scaledToFit().frame(maxWidth: .infinity)
            }
            if q.type == .multiple {
                Text("多选题：选出所有正确答案").font(.caption).foregroundColor(.secondary)
            }
            ForEach(q.options) { o in
                LiteOptionRow(option: o, state: selected.contains(o.key) ? .selected : .normal) { tap(o.key) }
            }
        }
        .mathBank(eq.ref, enabled: store.allowsCalculation(eq.ref))
    }

    private func tap(_ key: String) {
        Feedback.select()
        let done = session.tap(key)
        if done && !session.isLast {
            let at = session.index
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                if session.index == at && !session.finished { session.go(at + 1) }
            }
        }
    }

    private func submit(timedOut: Bool) {
        guard !session.finished else { return }
        let r = session.submit(store: store, timedOut: timedOut)
        Feedback.complete()
        onFinish(r)
    }
}

struct LiteExamSheet: View {
    @ObservedObject var session: ExamSession
    let onPick: (Int) -> Void

    var body: some View {
        NavigationView {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 6), spacing: 10) {
                    ForEach(0..<session.count, id: \.self) { i in
                        Button(action: { onPick(i) }) {
                            Text("\(i + 1)")
                                .bold()
                                .foregroundColor(session.isAnswered(i) ? .white : .primary)
                                .frame(width: 42, height: 42)
                                .background(Circle().fill(session.isAnswered(i) ? LiteColor.accent : Color(UIColor.tertiarySystemFill)))
                                .overlay(Circle().stroke(LiteColor.gold, lineWidth: i == session.index ? 2 : 0))
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
                .padding()
            }
            .navigationBarTitle(Text("答题卡 · 已答 \(session.answeredCount)/\(session.count)"), displayMode: .inline)
        }
    }
}

// MARK: - 报告

struct LiteExamReportView: View {
    let recordId: String
    @EnvironmentObject private var store: QuizStore
    @State private var showAI = false
    @State private var practice: QuizSession?
    @State private var detail: LiteExamItemSel?

    static func color(_ score: Int) -> Color {
        score >= 80 ? LiteColor.correct : (score >= 60 ? LiteColor.gold : LiteColor.wrong)
    }

    var body: some View {
        Group {
            if let rec = store.exam(recordId) {
                list(ExamReport(record: rec, allExams: store.exams))
            } else {
                Text("记录不存在").foregroundColor(.secondary)
            }
        }
        .navigationBarTitle(Text("成绩分析"), displayMode: .inline)
        .sheet(isPresented: $showAI) {
            if let rec = store.exam(recordId) {
                LiteAIView(exam: rec)
                    .environmentObject(store)
                    .environmentObject(SettingsStore.shared)
            }
        }
        .fullScreenCover(item: $practice) { s in
            LiteQuizView(session: s)
                .environmentObject(store)
                .environmentObject(SettingsStore.shared)
        }
        .background(
            EmptyView().sheet(item: $detail) { d in
                LiteExamItemDetail(item: d.item, number: d.number)
                    .environmentObject(store)
                    .environmentObject(SettingsStore.shared)
            }
        )
    }

    private func list(_ report: ExamReport) -> some View {
        let r = report.record
        let wrongRefs = r.items.filter { !$0.correct }.compactMap { $0.ref }.filter { store.question($0) != nil }
        return List {
            Section {
                VStack(spacing: 6) {
                    Text("\(r.score)")
                        .font(.system(size: 56, weight: .heavy, design: .rounded))
                        .foregroundColor(LiteExamReportView.color(r.score))
                    Text(r.grade).bold()
                    Text(r.title).font(.subheadline)
                    Text(LiteFormat.date.string(from: r.date) + (r.timedOut ? " · 超时自动交卷" : "")
                         + (report.previousScore.map { " · 较上次 \(r.score - $0 >= 0 ? "+" : "")\(r.score - $0)" } ?? ""))
                        .font(.caption).foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                HStack {
                    LiteStat(value: "\(r.correctCount)", label: "答对")
                    LiteStat(value: "\(r.wrongCount)", label: "答错")
                    LiteStat(value: "\(r.unansweredCount)", label: "未答")
                }
                HStack {
                    LiteStat(value: ExamReport.duration(r.usedSeconds), label: "用时")
                    LiteStat(value: "\(Int(r.avgSeconds))秒", label: "平均每题")
                    LiteStat(value: "\(Int(r.accuracy * 100))%", label: "正确率")
                }
            }

            Section(header: Text("知识点掌握（由弱到强）")) {
                ForEach(report.chapters) { c in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(c.name).lineLimit(1)
                            if c.isWeak { Text("薄弱").font(.caption2).bold().foregroundColor(LiteColor.wrong) }
                            Spacer()
                            Text("\(c.correct)/\(c.total) · \(Int(c.accuracy * 100))%").font(.caption)
                                .foregroundColor(LiteExamReportView.color(Int(c.accuracy * 100)))
                        }
                        ProgressView(value: c.accuracy)
                            .accentColor(LiteExamReportView.color(Int(c.accuracy * 100)))
                        if c.isWeak && c.name != "未分类" {
                            Button("专项练习该知识点") { practiceChapter(c.name, report: report) }
                                .font(.caption)
                        }
                    }
                    .padding(.vertical, 4)
                }
                ForEach(report.types) { t in
                    HStack {
                        Text(t.name).foregroundColor(.secondary)
                        Spacer()
                        Text("\(t.correct)/\(t.total) · \(Int(t.accuracy * 100))%").font(.caption)
                    }
                }
            }

            Section(header: Text("复习建议")) {
                ForEach(Array(report.suggestions.enumerated()), id: \.offset) { _, s in
                    Text("• " + s).font(.subheadline)
                }
                if !wrongRefs.isEmpty {
                    Button("重做本次错题（\(wrongRefs.count)）") {
                        practice = QuizSession(store: store, title: "考试错题重练", mode: .custom, bankId: nil,
                                               refs: wrongRefs, startIndex: 0, recite: false)
                    }
                }
            }

            Section(header: Text("AI 深度分析")) {
                if let a = r.aiAnalysis, !a.isEmpty {
                    RichText(text: a, fontSize: 15)
                    Button("继续追问 / 重新分析") { showAI = true }
                } else {
                    Text("让 AI 根据错题与知识点数据分析薄弱环节、训练优先级和复习计划。")
                        .font(.subheadline).foregroundColor(.secondary)
                    Button("开始 AI 分析") { showAI = true }
                }
            }

            if report.history.count > 1 {
                Section(header: Text("成绩趋势")) {
                    LiteScoreBars(records: report.history).frame(height: 80).padding(.vertical, 6)
                }
            }

            Section(header: Text("答题详情")) {
                ForEach(Array(r.items.enumerated()), id: \.offset) { i, it in
                    Button(action: { detail = LiteExamItemSel(item: it, number: i + 1) }) {
                        HStack(alignment: .top) {
                            Text(it.correct ? "✓" : (it.answered ? "✗" : "—"))
                                .bold()
                                .foregroundColor(it.correct ? LiteColor.correct : (it.answered ? LiteColor.wrong : .secondary))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(i + 1). " + (it.ref.flatMap { store.question($0)?.stem } ?? "题目已删除"))
                                    .lineLimit(2)
                                    .foregroundColor(.primary)
                                Text("\(it.chapter) · \(Int(it.seconds)) 秒").font(.caption).foregroundColor(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .listStyle(InsetGroupedListStyle())
    }

    private func practiceChapter(_ name: String, report: ExamReport) {
        let bankIds = Set(report.record.items.filter { $0.chapter == name }.compactMap { $0.ref?.bankId })
        var refs: [QRef] = []
        for id in bankIds {
            guard let b = store.bank(id) else { continue }
            refs += b.questions.filter { $0.chapter == name }.map { QRef(bankId: id, questionId: $0.id) }
        }
        guard !refs.isEmpty else { return }
        practice = QuizSession(store: store, title: name, mode: .custom, bankId: nil, refs: refs.shuffled(), startIndex: 0, recite: false)
    }
}

struct LiteExamItemSel: Identifiable {
    let item: ExamItem
    let number: Int
    var id: Int { number }
}

struct LiteExamItemDetail: View {
    let item: ExamItem
    let number: Int
    @EnvironmentObject private var store: QuizStore
    @Environment(\.presentationMode) private var presentationMode
    @State private var showAI = false

    var body: some View {
        NavigationView {
            ScrollView {
                if let ref = item.ref, let q = store.question(ref) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("\(q.type.title) · \(item.chapter) · 用时 \(Int(item.seconds)) 秒")
                                .font(.caption).foregroundColor(.secondary)
                            Spacer(minLength: 0)
                            FormulaCalibration(.question)
                        }
                        FormulaFieldText(q.stem, size: 19).font(.headline).fixedSize(horizontal: false, vertical: true)
                        ForEach(Array(ordered(q).enumerated()), id: \.offset) { i, o in
                            LiteOptionRow(option: QOption(key: q.type == .judge ? o.key : letter(i), text: o.text),
                                          state: state(o.key, q)) {}
                        }
                        Text(item.answered ? (item.correct ? "回答正确" : "回答错误") : "未作答")
                            .bold()
                            .foregroundColor(item.correct ? LiteColor.correct : LiteColor.wrong)
                        if let e = q.explanation, !e.isEmpty {
                            HStack {
                                Text("解析").bold()
                                Spacer(minLength: 0)
                                FormulaCalibration(.explanation)
                            }
                            FormulaFieldText(e, part: .explanation)
                        }
                        Button("AI 讲解这道题") { showAI = true }
                            .padding(.top, 6)
                    }
                    .padding()
                    .mathBank(ref, enabled: store.allowsCalculation(ref))
                    .sheet(isPresented: $showAI) {
                        LiteAIView(question: q, ref: ref, userAnswer: item.selected.isEmpty ? nil : item.selected, logID: item.logID)
                            .environmentObject(store)
                            .environmentObject(SettingsStore.shared)
                    }
                } else {
                    Text("题目已删除").foregroundColor(.secondary).padding()
                }
            }
            .navigationBarTitle(Text("第 \(number) 题"), displayMode: .inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("关闭") { presentationMode.wrappedValue.dismiss() }
                }
            }
        }
    }

    private func ordered(_ q: Question) -> [QOption] {
        let byKey = Dictionary(q.options.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        let o = item.order.compactMap { byKey[$0] }
        return o.count == q.options.count ? o : q.options
    }

    private func letter(_ i: Int) -> String { String(UnicodeScalar(UInt8(65 + min(i, 25)))) }

    private func state(_ key: String, _ q: Question) -> OptionState {
        let isAnswer = q.answer.contains(key)
        let mine = item.selected.contains(key)
        if isAnswer { return mine ? .correct : .missed }
        return mine ? .wrong : .normal
    }
}
