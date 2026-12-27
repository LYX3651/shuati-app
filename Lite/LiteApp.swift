import SwiftUI

// 兼容版：仅使用 iOS 14 可用的 SwiftUI API

@main
struct ShuatiLiteApp: App {
    @StateObject private var store = QuizStore.shared
    @StateObject private var settings = SettingsStore.shared

    @ViewBuilder
    private var root: some View {
        #if DEBUG
        if let name = Demo.name { DemoRoot(name: name) } else { LiteRootView() }
        #else
        LiteRootView()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            root
                .environmentObject(store)
                .environmentObject(settings)
                .modifier(StudyPresence(today: store.todayCount))
                .overlay(OpeningAnimation())
        }
    }
}

enum LiteColor {
    static let accent = Color(red: 0.36, green: 0.40, blue: 0.95)
    static let correct = Color(red: 0.16, green: 0.70, blue: 0.42)
    static let wrong = Color(red: 0.92, green: 0.28, blue: 0.33)
    static let gold = Color(red: 0.95, green: 0.70, blue: 0.10)
}

struct LiteRootView: View {
    @EnvironmentObject private var store: QuizStore

    @State private var tab = 0
    @StateObject private var reading = ReadingSession()

    var body: some View {
        TabView(selection: $tab) {
            LiteHomeView()
                .tabItem { Label("刷题", systemImage: "book.fill") }.tag(0)
            LiteListView(isWrong: true)
                .tabItem { Label("错题本", systemImage: "xmark.circle.fill") }.tag(1)
            ReadingTab(session: reading)
                .tabItem { Label("研读", systemImage: "books.vertical.fill") }.tag(2)
            LiteExamHomeView()
                .tabItem { Label("考试", systemImage: "timer") }.tag(4)
            LiteSettingsView()
                .tabItem { Label("设置", systemImage: "gearshape.fill") }.tag(3)
        }
        .onOpenURL { url in
            guard url.isFileURL else { return }
            if url.pathExtension.lowercased() == "pdf" {
                tab = 2
                _ = reading.controller.openPDF(url)
            } else { store.importFiles([url]) }
        }
        .accentColor(LiteColor.accent)
        .alert(item: $store.importNotice) { n in
            Alert(title: Text(n.title), message: Text(n.message), dismissButton: .default(Text("好的")))
        }
        // 不用系统弹窗：文件选择器还在收起时弹出的 alert 会被系统丢弃，导致选了备份没有反应
        .overlay(LiteRestoreCard())
    }
}

/// 恢复备份前的确认
struct LiteRestoreCard: View {
    @EnvironmentObject private var store: QuizStore

    var body: some View {
        ZStack {
            if let p = store.pendingRestore {
                Color.black.opacity(0.4).edgesIgnoringSafeArea(.all)
                if p.content.locked != nil {
                    BackupUnlockCard(pending: p)
                } else {
                    confirmation(p)
                }
            }
        }
    }

    private func confirmation(_ p: PendingRestore) -> some View {
        VStack(spacing: 14) {
            Text("恢复这份备份？").font(.headline)
            Text(p.summary)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: { store.confirmRestore() }) {
                Text("恢复并替换")
                    .bold()
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 12).fill(LiteColor.wrong))
            }
            Button(action: { store.cancelRestore() }) {
                Text("取消").frame(maxWidth: .infinity).padding(8)
            }
        }
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 18).fill(Color(UIColor.systemBackground)))
        .frame(maxWidth: 420)
        .padding(24)
    }
}

// MARK: - 首页

struct LiteHomeView: View {
    @EnvironmentObject private var store: QuizStore
    @State private var showShare = false
    @State private var showFavorites = false

    private func formatDuration(_ minutes: Int) -> String {
        if minutes < 60 {
            return "\(minutes)分"
        } else {
            let hours = Double(minutes) / 60.0
            return String(format: "%.1fh", hours)
        }
    }

    var body: some View {
        NavigationView {
            List {
                Section(header: Text("学习概况")) {
                    HStack {
                        LiteStat(value: "\(store.todayCount)", label: "今日做题")
                        LiteStat(value: "\(Int(store.overallAccuracy * 100))%", label: "正确率")
                        LiteStat(value: "\(store.streakDays)", label: "连续天数")
                        LiteStat(value: "\(store.wrongCount)", label: "错题")
                    }
                    .padding(.vertical, 6)
                    HStack {
                        LiteStat(value: formatDuration(store.todayStudyMinutes), label: "今日时长")
                        LiteStat(value: formatDuration(store.totalStudyMinutes), label: "总计时长")
                    }
                    .padding(.vertical, 6)
                    NavigationLink(destination: StudyReportView()) {
                        Label("学习报告 · 周报 / 月报 / 年报", systemImage: "chart.bar.fill")
                    }
                    NavigationLink(destination: MemoryCurveView()) {
                        Label("记忆曲线", systemImage: "waveform.path.ecg")
                    }
                    NavigationLink(destination: DailyReviewView()) {
                        Label("总结今日收获", systemImage: "sparkles")
                    }
                }

                Section(header: Text("我的题库（\(store.banks.count)）")) {
                    if store.banks.isEmpty {
                        Text("还没有题库，点击右上角导入 .zip 题库")
                            .foregroundColor(.secondary)
                    }
                    ForEach(store.banks) { bank in
                        NavigationLink(destination: LiteBankView(bankId: bank.id)) {
                            LiteBankRow(bank: bank)
                        }
                    }
                    Button(action: { FilePicker.pick() }) {
                        Label("导入题库", systemImage: "square.and.arrow.down")
                    }
                }

                if store.isImporting {
                    Section {
                        HStack {
                            ProgressView()
                            Text("正在导入…").padding(.leading, 8)
                        }
                    }
                }
            }
            .listStyle(InsetGroupedListStyle())
            .navigationTitle("刷题")
            .fullScreenCover(isPresented: $showFavorites) { LiteListView(isWrong: false) }
            .sheet(isPresented: $showShare) { ShareCardView().environmentObject(store) }
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    HStack(spacing: 18) {
                        Button(action: { showFavorites = true }) {
                            Image(systemName: "star.fill").foregroundColor(LiteColor.gold)
                        }.accessibilityLabel("收藏")
                        Button(action: { showShare = true }) {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { FilePicker.pick() }) {
                        Image(systemName: "square.and.arrow.down")
                    }
                }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
}

struct LiteStat: View {
    let value: String
    let label: String

    var body: some View {
        VStack(spacing: 4) {
            Text(value).font(.headline)
            Text(label).font(.caption2).foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

struct LiteBankRow: View {
    @EnvironmentObject private var store: QuizStore
    let bank: QuestionBank

    var body: some View {
        let s = store.stats(for: bank.id)
        VStack(alignment: .leading, spacing: 6) {
            Text(bank.title).font(.headline).lineLimit(2)
            ProgressView(value: s.progress)
            Text("已做 \(s.answered)/\(s.total) · 正确率 \(Int(s.accuracy * 100))% · 错题 \(s.wrongBook)")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - 题库详情

struct LiteBankView: View {
    let bankId: String
    @EnvironmentObject private var store: QuizStore
    @State private var session: QuizSession?
    @State private var askOrder = false
    @State private var recite = false
    @State private var hint: LiteHint?
    @State private var showDelete = false
    @Environment(\.presentationMode) private var presentationMode

    var body: some View {
        Group {
            if let bank = store.bank(bankId) {
                let s = store.stats(for: bankId)
                List {
                    Section {
                        HStack {
                            LiteStat(value: "\(bank.questions.count)", label: "题目")
                            LiteStat(value: "\(s.answered)", label: "已做")
                            LiteStat(value: "\(Int(s.accuracy * 100))%", label: "正确率")
                            LiteStat(value: "\(s.wrongBook)", label: "错题")
                        }
                        .padding(.vertical, 6)
                        Toggle("背题模式（点开才显示答案）", isOn: $recite)
                    }

                    Section(header: Text("练习模式")) {
                        NavigationLink(destination: ExamPrepView(bankID: bankId)) {
                            Label("备考中心 · 知识地图与资料", systemImage: "map.fill")
                        }
                        NavigationLink(destination: MemoryCurveView(bankID: bankId)) {
                            Label("记忆曲线", systemImage: "waveform.path.ecg")
                        }
                        modeButton("顺序练习", icon: "list.number",
                                   detail: store.sequenceIndex(bankId: bankId) > 0 ? "继续第 \(store.sequenceIndex(bankId: bankId) + 1) 题" : nil) {
                            start(.sequential)
                        }
                        modeButton("随机练习", icon: "shuffle", detail: nil) { start(.random) }
                        modeButton("错题练习", icon: "xmark.circle", detail: "\(s.wrongBook) 题") { start(.wrong) }
                        modeButton("错题随机练习", icon: "shuffle", detail: "\(s.wrongBook) 题") {
                            if s.wrongBook > 0 { askOrder = true } else { start(.randomWrong) }
                        }
                        .wrongOptionOrder($askOrder) { start(.randomWrong, shuffleOptions: $0) }
                        modeButton("收藏练习", icon: "star", detail: "\(s.favorites) 题") { start(.favorites) }
                        modeButton("未做题目", icon: "circle.dashed", detail: "\(s.total - s.answered) 题") {
                            let refs = bank.questions.map { QRef(bankId: bankId, questionId: $0.id) }.filter { store.record($0) == nil }
                            if let ss = store.makeSession(bankId: bankId, mode: .custom, recite: recite, refs: refs) {
                                session = ss
                            } else {
                                hint = LiteHint(text: "所有题目都做过了")
                            }
                        }
                    }

                    Section(header: Text("题型专项练习")) {
                        ForEach(QuestionType.allCases, id: \.rawValue) { type in
                            let count = bank.questions.filter { $0.type == type }.count
                            if count > 0 {
                                modeButton(type.title, icon: "play.circle", detail: "\(count) 题") { start(.byType(type)) }
                            }
                        }
                    }

                    if !bank.chapters.isEmpty {
                        Section(header: Text("章节练习")) {
                            ForEach(bank.chapters, id: \.self) { c in
                                modeButton(c, icon: "bookmark", detail: "\(bank.questions.filter { $0.chapter == c }.count) 题") {
                                    start(.chapter(c))
                                }
                            }
                        }
                    }

                    Section {
                        Button("重置做题进度") { store.resetProgress(bankId: bankId) }
                        Button("删除题库") { showDelete = true }
                            .foregroundColor(LiteColor.wrong)
                    }
                }
                .listStyle(InsetGroupedListStyle())
                .navigationTitle(bank.title)
            } else {
                Text("题库不存在").foregroundColor(.secondary)
            }
        }
        .fullScreenCover(item: $session) { s in
            LiteQuizView(session: s)
                .environmentObject(store)
                .environmentObject(SettingsStore.shared)
        }
        .alert(item: $hint) { h in
            Alert(title: Text(h.text))
        }
        .actionSheet(isPresented: $showDelete) {
            ActionSheet(title: Text("删除题库后，相关错题和收藏也会清除"), buttons: [
                .destructive(Text("删除")) {
                    presentationMode.wrappedValue.dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { store.deleteBank(bankId) }
                },
                .cancel(Text("取消"))
            ])
        }
    }

    private func modeButton(_ title: String, icon: String, detail: String?, action: @escaping () -> Void) -> some View {
        Button(action: {
            Feedback.tap()
            action()
        }) {
            HStack {
                Image(systemName: icon).foregroundColor(LiteColor.accent).frame(width: 26)
                Text(title).foregroundColor(.primary)
                Spacer()
                if let d = detail { Text(d).foregroundColor(.secondary).font(.subheadline) }
                Image(systemName: "chevron.right").font(.caption).foregroundColor(.secondary)
            }
        }
    }

    private func start(_ mode: QuizMode, shuffleOptions: Bool = false) {
        if let s = store.makeSession(bankId: bankId, mode: mode, recite: recite, shuffleOptions: shuffleOptions) {
            session = s
        } else {
            hint = LiteHint(text: (mode == .wrong || mode == .randomWrong) ? "这个题库还没有错题" : (mode == .favorites ? "还没有收藏题目" : "没有可练习的题目"))
        }
    }
}

struct LiteHint: Identifiable {
    let id = UUID()
    let text: String
}
