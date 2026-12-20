import SwiftUI

// MARK: - 错题本 / 收藏

/// 按题库分开：先列出题库，点进去再看题和练习
struct LiteListView: View {
    let isWrong: Bool
    @EnvironmentObject private var store: QuizStore

    var body: some View {
        let groups = isWrong ? store.wrongGroups : store.favoriteGroups
        NavigationView {
            List {
                Section(footer: Text(isWrong ? "做错的题会自动加入对应题库的错题本。" : "做题时点右上角星标即可收藏。")) {
                    if groups.isEmpty {
                        Text(isWrong ? "暂无错题，继续保持！" : "还没有收藏题目").foregroundColor(.secondary)
                    }
                    ForEach(groups) { g in
                        NavigationLink(destination: LiteBankListView(isWrong: isWrong, bankId: g.bankId)) {
                            HStack {
                                Text(g.title).lineLimit(2)
                                Spacer()
                                Text("\(g.count) 题").foregroundColor(.secondary)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }
            .listStyle(InsetGroupedListStyle())
            .navigationTitle(isWrong ? "错题本" : "收藏")
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
}

/// 某一个题库的错题 / 收藏
struct LiteBankListView: View {
    let isWrong: Bool
    let bankId: String
    @EnvironmentObject private var store: QuizStore
    @State private var session: QuizSession?
    @State private var recite = false
    @State private var showClear = false

    private var refs: [QRef] { isWrong ? store.wrongRefs(bankId: bankId) : store.favoriteRefs(bankId: bankId) }
    private var title: String { isWrong ? "错题本" : "收藏" }

    var body: some View {
            List {
                Section(footer: Text(isWrong ? "做错的题会自动加入错题本，左滑可移除。" : "做题时点右上角星标收藏，左滑可取消收藏。")) {
                    HStack {
                        Text("共 \(refs.count) 题").font(.headline)
                        Spacer()
                    }
                    Toggle("背题模式", isOn: $recite)
                    Button(action: { start(shuffle: false) }) {
                        Label("开始练习", systemImage: "play.fill")
                    }
                    .disabled(refs.isEmpty)
                    Button(action: { start(shuffle: true) }) {
                        Label("乱序练习", systemImage: "shuffle")
                    }
                    .disabled(refs.isEmpty)
                }

                Section {
                    ForEach(refs) { ref in
                        if let q = store.question(ref) {
                            NavigationLink(destination: LiteDetailView(ref: ref)) {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(q.type.shortTitle)
                                            .font(.caption2)
                                            .foregroundColor(.white)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Capsule().fill(LiteColor.accent))
                                        if let c = q.chapter {
                                            Text(c).font(.caption).foregroundColor(.secondary).lineLimit(1)
                                        }
                                        Spacer()
                                        if isWrong, let w = store.wrongEntry(ref) {
                                            Text("错\(w.wrongCount)次").font(.caption).foregroundColor(LiteColor.wrong)
                                        }
                                    }
                                    Text(q.stem).lineLimit(2)
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }
                    .onDelete { idx in
                        let list = refs
                        for i in idx where i < list.count {
                            if isWrong { store.removeWrong(list[i]) } else { _ = store.toggleFavorite(list[i]) }
                        }
                    }
                }
            }
            .listStyle(InsetGroupedListStyle())
            .navigationBarTitle(Text(store.bank(bankId)?.title ?? title), displayMode: .inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("清空") { showClear = true }
                        .disabled(refs.isEmpty)
                }
            }
            .actionSheet(isPresented: $showClear) {
                ActionSheet(title: Text("确定清空该题库的\(title)？"), buttons: [
                    .destructive(Text("清空")) {
                        if isWrong { store.clearWrong(bankId: bankId) } else { store.clearFavorites(bankId: bankId) }
                    },
                    .cancel(Text("取消"))
                ])
            }
            .fullScreenCover(item: $session) { s in
                LiteQuizView(session: s)
                    .environmentObject(store)
                    .environmentObject(SettingsStore.shared)
            }
    }

    private func start(shuffle: Bool) {
        var list = refs.filter { store.question($0) != nil }
        guard !list.isEmpty else { return }
        if shuffle { list.shuffle() }
        Feedback.tap()
        session = QuizSession(store: store, title: isWrong ? "错题练习" : "收藏练习",
                              mode: isWrong ? .wrong : .favorites, bankId: bankId,
                              refs: list, startIndex: 0, recite: recite)
    }
}

struct LiteDetailView: View {
    let ref: QRef
    @EnvironmentObject private var store: QuizStore
    @State private var showAI = false

    var body: some View {
        Group {
            if let q = store.question(ref) {
                let mine = store.wrongEntry(ref)?.lastSelected ?? store.record(ref)?.selected ?? []
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(q.type.title).font(.caption).foregroundColor(.secondary)
                        Text(q.stem).font(.headline).fixedSize(horizontal: false, vertical: true)
                        if let url = store.imageURL(for: q, bankId: ref.bankId), let img = ImageCache.image(at: url) {
                            Image(uiImage: img).resizable().scaledToFit()
                        }
                        ForEach(q.options) { opt in
                            LiteOptionRow(option: opt, state: state(opt.key, q: q, mine: mine)) {}
                                .allowsHitTesting(false)
                        }
                        Text(q.type.isSubjective ? "参考答案：\n\(q.referenceAnswer)" : "正确答案：\(q.answerDisplay)")
                            .foregroundColor(LiteColor.correct)
                            .bold()
                            .fixedSize(horizontal: false, vertical: true)
                        if !mine.isEmpty && !q.isCorrect(mine) {
                            Text("上次答案：\(q.display(for: mine))").foregroundColor(LiteColor.wrong)
                        }
                        if let e = q.explanation, !e.isEmpty {
                            Divider()
                            Text("解析").bold()
                            Text(e).fixedSize(horizontal: false, vertical: true)
                        }
                        if let ai = store.cachedAI(ref) {
                            Divider()
                            Text("AI 讲解").bold().foregroundColor(.purple)
                            RichText(text: ai, fontSize: 16)
                        }
                        Button(action: { showAI = true }) {
                            HStack {
                                Image(systemName: "sparkles")
                                Text(store.cachedAI(ref) == nil ? "AI 讲解" : "继续追问 AI")
                            }
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color.purple))
                        }
                        if store.isWrong(ref) {
                            Button(action: { store.removeWrong(ref) }) {
                                Text("已掌握，移出错题本")
                                    .frame(maxWidth: .infinity)
                                    .padding()
                                    .background(RoundedRectangle(cornerRadius: 12).stroke(LiteColor.accent))
                            }
                        }
                    }
                    .padding()
                }
                .sheet(isPresented: $showAI) {
                    LiteAIView(question: q, ref: ref, userAnswer: mine.isEmpty ? nil : mine)
                        .environmentObject(SettingsStore.shared)
                        .environmentObject(QuizStore.shared)
                }
            } else {
                Text("题目已不存在").foregroundColor(.secondary)
            }
        }
        .navigationBarTitle(Text("题目详情"), displayMode: .inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(action: { _ = store.toggleFavorite(ref) }) {
                    Image(systemName: store.isFavorite(ref) ? "star.fill" : "star")
                        .foregroundColor(LiteColor.gold)
                }
            }
        }
    }

    private func state(_ key: String, q: Question, mine: [String]) -> OptionState {
        if q.answer.contains(key) { return mine.isEmpty || mine.contains(key) ? .correct : .missed }
        if mine.contains(key) { return .wrong }
        return .normal
    }
}

// MARK: - AI 讲解

struct LiteAIView: View {
    private let question: Question?
    private let ref: QRef?
    private let userAnswer: [String]?
    private let exam: ExamRecord?
    private var logID: String?

    init(question: Question, ref: QRef, userAnswer: [String]?, logID: String? = nil) {
        self.logID = logID
        self.question = question; self.ref = ref; self.userAnswer = userAnswer; self.exam = nil
    }

    init(exam: ExamRecord) {
        self.question = nil; self.ref = nil; self.userAnswer = nil; self.exam = exam
    }

    @EnvironmentObject private var store: QuizStore
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.presentationMode) private var presentationMode
    @StateObject private var chat = AIChatModel()
    @State private var input = ""

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if let q = question, let ref = ref {
                            AIQuestionSummary(question: q, ref: ref, userAnswer: userAnswer,
                                              badge: Text(q.type.title).font(.caption).bold().foregroundColor(LiteColor.accent))
                        } else if let exam = exam {
                            Text("\(exam.title) · \(exam.score) 分 · 答对 \(exam.correctCount)/\(exam.total)")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                                .lineLimit(4)
                        }
                        if !settings.aiConfigured {
                            Text("还没有配置 AI 接口，请到「设置 → AI 讲解接口」填写 API 地址、Key 和模型。")
                                .foregroundColor(LiteColor.wrong)
                        }
                        ForEach(chat.visibleMessages) { m in
                            if m.role == "user" {
                                HStack {
                                    Spacer(minLength: 40)
                                    Text(m.content)
                                        .foregroundColor(.white)
                                        .padding(10)
                                        .background(RoundedRectangle(cornerRadius: 12).fill(LiteColor.accent))
                                }
                            } else {
                                let live = chat.isStreaming && m.id == chat.visibleMessages.last?.id
                                VStack(alignment: .leading, spacing: 8) {
                                    if !m.reasoning.isEmpty && m.content.isEmpty {
                                        Text("深度思考中：" + String(m.reasoning.suffix(200)))
                                            .font(.footnote)
                                            .foregroundColor(.secondary)
                                    }
                                    ForEach(m.activities) { a in
                                        HStack(spacing: 6) {
                                            Text(a.status == .running ? "⏳" : (a.status == .done ? (a.kind == "search" ? "🔍" : "📄") : "⚠️"))
                                            Text((a.kind == "search" ? "搜索：" : "阅读：") + a.title + (a.detail.isEmpty ? "" : " · " + a.detail))
                                                .font(.footnote)
                                                .foregroundColor(.secondary)
                                                .lineLimit(2)
                                        }
                                    }
                                    if m.content.isEmpty {
                                        Text(m.activities.contains { $0.status == .running } ? "正在联网搜索…" : "思考中…")
                                            .foregroundColor(.secondary)
                                    } else {
                                        RichText(text: m.content, streaming: live, fontSize: 16)
                                    }
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Color(UIColor.secondarySystemBackground)))
                            }
                        }
                        if let e = chat.errorText {
                            Text(e).foregroundColor(LiteColor.wrong)
                            Button("重试") { chat.regenerate() }
                        }
                    }
                    .padding()
                }
                HStack {
                    TextField("继续追问…", text: $input, onCommit: send)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                    Button(chat.isStreaming ? "停止" : "发送") {
                        if chat.isStreaming { chat.stop() } else { send() }
                    }
                    .disabled(!settings.aiConfigured)
                }
                .padding()
            }
            .navigationBarTitle(Text(exam == nil ? "AI 讲解" : "AI 考试分析"), displayMode: .inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("关闭") { presentationMode.wrappedValue.dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("重新生成") { chat.regenerate() }
                        .disabled(chat.isStreaming || !settings.aiConfigured)
                }
            }
        }
        .onAppear {
            if settings.aiConfigured { begin() }
        }
        .onDisappear { chat.stop() }
    }

    private func begin() {
        if let q = question, let r = ref {
            chat.begin(question: q, ref: r, userAnswer: userAnswer, logID: logID)
        } else if let e = exam {
            let current = store.exam(e.id) ?? e
            let report = ExamReport(record: current, allExams: store.exams)
            let s = store
            chat.beginCustom(prompt: report.aiPrompt(store: store), cached: current.aiAnalysis) { text in
                s.setExamAnalysis(text, id: e.id)
            }
        }
    }

    private func send() {
        let t = input
        input = ""
        chat.ask(t)
    }

    /// 去掉 Markdown 标记，方便纯文本显示
    static func clean(_ s: String) -> String {
        s.components(separatedBy: "\n").map { line -> String in
            var l = line
            while l.hasPrefix("#") { l.removeFirst() }
            return l.replacingOccurrences(of: "**", with: "").trimmingCharacters(in: .whitespaces)
        }.joined(separator: "\n")
    }
}

// MARK: - 设置

struct LiteSettingsView: View {
    @EnvironmentObject private var store: QuizStore
    @EnvironmentObject private var settings: SettingsStore
    @State private var testing = false
    @State private var testText: String?
    @State private var confirm: LiteDanger?
    @State private var exporting = false
    @State private var showPassword = false
    @State private var exportPassword: String?
    @State private var exported: SharedFile?
    @State private var exportError: String?

    enum LiteDanger: Int, Identifiable {
        case wrong, fav, records
        var id: Int { rawValue }
    }

    var body: some View {
        NavigationView {
            Form {
                StudyLogSettings()
                Section(header: Text("AI 讲解接口"), footer: Text("支持所有 OpenAI 兼容接口。Key 仅保存在本机。")) {
                    Picker("快速选择", selection: Binding(get: { "" }, set: { name in
                        if let p = AIPreset.all.first(where: { $0.name == name }) { settings.apply(p) }
                    })) {
                        Text("请选择").tag("")
                        ForEach(AIPreset.all) { p in Text(p.name).tag(p.name) }
                    }
                    TextField("API 地址，如 https://api.deepseek.com/v1", text: $settings.aiBaseURL)
                        .keyboardType(.URL)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                    SecureField("API Key", text: $settings.aiKey)
                    TextField("模型名称，如 deepseek-chat", text: $settings.aiModel)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                    Button(testing ? "测试中…" : "测试连接") { test() }
                        .disabled(testing || !settings.aiConfigured)
                    if let t = testText {
                        Text(t).font(.footnote).foregroundColor(.secondary)
                    }
                }

                Section(header: Text("联网搜索"), footer: Text("AI 会在遇到较新的时事、政策类题目时自行联网搜索。需要填写搜索服务的 Key；AI 接口用智谱时选「智谱 Web Search」可留空复用。")) {
                    Toggle("允许 AI 联网搜索", isOn: $settings.webSearchEnabled)
                    if settings.webSearchEnabled {
                        Picker("搜索服务", selection: Binding(get: { settings.searchEngine },
                                                           set: { settings.selectSearchEngine($0) })) {
                            ForEach(SearchEngine.allCases) { Text($0.title).tag($0) }
                        }
                        SecureField("搜索 API Key", text: $settings.searchKey)
                        Text(WebSearch.effectiveKey(settings).isEmpty ? "未填写 Key，暂不能联网" : "已启用")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                }

                Section(header: Text("系统提示词")) {
                    TextEditor(text: $settings.aiSystemPrompt)
                        .frame(minHeight: 100)
                    Button("恢复默认") { settings.aiSystemPrompt = SettingsStore.defaultSystemPrompt }
                }

                Section(header: Text("练习")) {
                    Toggle("答题音效", isOn: $settings.soundEnabled)
                    Toggle("触感反馈", isOn: $settings.hapticsEnabled)
                    Toggle("答对自动下一题", isOn: $settings.autoNextOnCorrect)
                    Picker("错题自动移出", selection: $settings.autoRemoveThreshold) {
                        Text("不自动移出").tag(0)
                        Text("答对 1 次").tag(1)
                        Text("连续答对 2 次").tag(2)
                        Text("连续答对 3 次").tag(3)
                        Text("连续答对 5 次").tag(5)
                    }
                }

                Section(header: Text("题库管理"), footer: Text("左滑删除题库。")) {
                    ForEach(store.banks) { b in
                        Text("\(b.title)（\(b.questions.count) 题）")
                    }
                    .onDelete { idx in
                        let ids = idx.map { store.banks[$0].id }
                        ids.forEach { store.deleteBank($0) }
                    }
                    Button("导入题库（.zip / .json）") { FilePicker.pick() }
                }

                Section(header: Text("全局备份"), footer: Text("包含全部题库、做题记录、错题、收藏、考试记录、AI 讲解和所有设置。iOS 版、iOS 兼容版、安卓版的备份可以互相导入。\n如果在这里选不了文件，可以在「文件」App 里长按备份，点「分享」，再选择刷题 App。\n配置了 AI 或搜索 Key 时，导出需设置密码。仅设置加密，题库和记录仍可读取。")) {
                    Button(exporting ? "正在导出…" : "导出全局备份") { export() }
                        .disabled(exporting)
                        .sheet(isPresented: $showPassword, onDismiss: {
                            if let password = exportPassword {
                                exportPassword = nil
                                writeBackup(password: password)
                            }
                        }) {
                            ScrollView {
                                BackupPasswordForm(creating: true, submit: {
                                    exportPassword = $0
                                    showPassword = false
                                }, cancel: { showPassword = false })
                            }
                        }
                    Button("从备份恢复") { FilePicker.pick(multiple: false) }
                    if let e = exportError {
                        Text("导出失败：\(e)").font(.footnote).foregroundColor(LiteColor.wrong)
                    }
                }

                Section(header: Text("数据")) {
                    Button("清空全部错题") { confirm = .wrong }.foregroundColor(LiteColor.wrong)
                    Button("清空全部收藏") { confirm = .fav }.foregroundColor(LiteColor.wrong)
                    Button("清空做题记录") { confirm = .records }.foregroundColor(LiteColor.wrong)
                }

                Section(header: Text("关于")) {
                    HStack {
                        Text("版本")
                        Spacer()
                        Text(SettingsStore.appVersion).foregroundColor(.secondary)
                    }
                }
            }
            .navigationTitle("设置")
            .sheet(item: $exported) { f in ShareSheet(url: f.url) }
            .alert(item: $confirm) { c in
                Alert(title: Text("确定清空吗？"), message: Text("此操作不可撤销"),
                      primaryButton: .destructive(Text("清空")) {
                          switch c {
                          case .wrong: store.clearWrong()
                          case .fav: store.clearFavorites()
                          case .records: store.resetAllRecords()
                          }
                      },
                      secondaryButton: .cancel(Text("取消")))
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private func export() {
        Feedback.tap()
        if settings.backup().hasKeys {
            showPassword = true
        } else {
            writeBackup(password: nil)
        }
    }

    private func writeBackup(password: String?) {
        exporting = true
        exportError = nil
        store.exportBackup(password: password) { result in
            exporting = false
            switch result {
            case .success(let url): exported = SharedFile(url: url)
            case .failure(let e): exportError = e.localizedDescription
            }
        }
    }

    private func test() {
        testing = true
        testText = nil
        AIChatModel.testConnection(settings: settings) { result in
            testing = false
            switch result {
            case .success(let s): testText = "✅ 连接成功：\(s.prefix(40))"
            case .failure(let e): testText = "❌ \(e.localizedDescription)"
            }
        }
    }
}
