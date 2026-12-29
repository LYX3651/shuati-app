import SwiftUI

struct BankDetailView: View {
    let bankId: String
    @EnvironmentObject private var store: QuizStore
    @Environment(\.dismiss) private var dismiss
    @State private var session: QuizSession?
    @State private var askOrder = false
    @State private var recite = false
    @State private var showChapters = false
    @State private var confirmReset = false
    @State private var confirmDelete = false
    @State private var showRename = false
    @State private var newTitle = ""
    @State private var emptyHint: String?
    @Namespace private var glassNS

    var body: some View {
        Group {
            if let bank = store.bank(bankId) {
                content(bank)
            } else {
                ContentUnavailableView("题库不存在", systemImage: "questionmark.folder")
            }
        }
        .background(AuroraBackground())
        .fullScreenCover(item: $session) { s in
            QuizView(session: s)
        }
    }

    @ViewBuilder
    private func content(_ bank: QuestionBank) -> some View {
        let stats = store.stats(for: bank.id)
        ScrollView {
            VStack(spacing: 18) {
                header(bank, stats: stats)
                    .appearAnimation()

                // 背题模式开关
                HStack {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("背题模式").font(.headline)
                            Text("先看题目，点「查看答案」再显示答案和解析").font(.caption).foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: recite ? "eye.fill" : "eye")
                            .foregroundStyle(Theme.violet)
                            .contentTransition(.symbolEffect(.replace))
                    }
                    Spacer()
                    Toggle("", isOn: $recite.animation(.spring))
                        .labelsHidden()
                        .tint(Theme.violet)
                }
                .padding(16)
                .glassCard(22)
                .appearAnimation(delay: 0.05)
                .onChange(of: recite) { _, _ in Feedback.select() }

                GlassEffectContainer(spacing: 14) {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                        let seq = store.sequenceIndex(bankId: bank.id)
                        ModeTile(icon: "list.number", title: "顺序练习",
                                 subtitle: seq > 0 ? "继续第 \(min(seq + 1, bank.questions.count)) 题" : "从第 1 题开始",
                                 color: Theme.accent) { start(.sequential) }
                        if bank.requiresCalculation == true {
                            ModeTile(icon: "pencil.tip", title: "数学演算", subtitle: "手写草稿与公式", color: Theme.violet) {
                                start(.sequential, math: true)
                            }
                        }
                        ModeTile(icon: "shuffle", title: "随机练习", subtitle: "打乱顺序刷题", color: Theme.pink) { start(.random) }
                        ModeTile(icon: "list.bullet.indent", title: "章节练习",
                                 subtitle: bank.chapters.isEmpty ? "无章节信息" : "\(bank.chapters.count) 个章节",
                                 color: Theme.cyan) {
                            if bank.chapters.isEmpty { emptyHint = "该题库没有章节信息" } else { showChapters = true }
                        }
                        ModeTile(icon: "xmark.circle", title: "错题练习", subtitle: "\(stats.wrongBook) 道错题", color: Theme.wrong) { start(.wrong) }
                        ModeTile(icon: "star", title: "收藏练习", subtitle: "\(stats.favorites) 道收藏", color: Theme.gold) { start(.favorites) }
                        ModeTile(icon: "arrow.uturn.backward.circle", title: "未做题目",
                                 subtitle: "\(stats.total - stats.answered) 道未做", color: Theme.correct) { startUndone(bank) }
                    }
                }
                .appearAnimation(delay: 0.1)

                if bank.requiresCalculation == true {
                    NavigationLink(destination: FormulaOrganizerView(bank: bank)) {
                        HStack(spacing: 12) {
                            Image(systemName: "sparkles").font(.headline).foregroundColor(.white)
                                .frame(width: 36, height: 36)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Theme.violet))
                            Text("AI 整理公式").font(.headline)
                            Spacer()
                            Text("只排版，不改题").font(.caption).foregroundColor(.secondary)
                            Image(systemName: "chevron.right").font(.caption.bold()).foregroundColor(.secondary)
                        }.padding(.vertical, 12).padding(.horizontal, 16).logSurface(22).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
                MemoryLink(bankID: bank.id)
                PrepLink(bankID: bank.id)

                Button { if stats.wrongBook > 0 { askOrder = true } else { start(.randomWrong) } } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "shuffle").foregroundStyle(Theme.wrong)
                        Text("错题随机练习").font(.headline)
                        Spacer()
                        Text("\(stats.wrongBook) 题").font(.subheadline).foregroundStyle(.secondary)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(16)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .glassCard(22, tint: Theme.wrong.opacity(0.08), interactive: true)

                .wrongOptionOrder($askOrder) { start(.randomWrong, shuffleOptions: $0) }

                HStack {
                    Label("题型专项练习", systemImage: "square.grid.2x2.fill").font(.headline)
                    Spacer()
                    Text("点选题型开始").font(.caption).foregroundStyle(.secondary)
                }
                typeBreakdown(bank)
                    .appearAnimation(delay: 0.15)
            }
            .padding(.horizontal)
            .padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
        .navigationTitle(bank.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { newTitle = bank.title; showRename = true } label: { Label("重命名", systemImage: "pencil") }
                    Button { confirmReset = true } label: { Label("重置做题进度", systemImage: "arrow.counterclockwise") }
                    Button(role: .destructive) { confirmDelete = true } label: { Label("删除题库", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis")
                }
            }
        }
        .sheet(isPresented: $showChapters) {
            ChapterPicker(bank: bank) { chapter in
                showChapters = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { start(.chapter(chapter)) }
            }
            .presentationDetents([.medium, .large])
        }
        .confirmationDialog("重置后将清空该题库的做题记录（错题本和收藏保留）", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("重置进度", role: .destructive) { store.resetProgress(bankId: bank.id) }
        }
        .confirmationDialog("删除题库后，相关错题、收藏和本地资料也会被清除", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("删除题库", role: .destructive) {
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { store.deleteBank(bank.id) }
            }
        }
        .alert("重命名题库", isPresented: $showRename) {
            TextField("题库名称", text: $newTitle)
            Button("取消", role: .cancel) {}
            Button("保存") {
                let t = newTitle.trimmingCharacters(in: .whitespaces)
                if !t.isEmpty { store.renameBank(bank.id, title: t) }
            }
        }
        .alert("提示", isPresented: Binding(get: { emptyHint != nil }, set: { if !$0 { emptyHint = nil } })) {
            Button("好的", role: .cancel) {}
        } message: {
            Text(emptyHint ?? "")
        }
    }

    private func header(_ bank: QuestionBank, stats: BankStats) -> some View {
        VStack(spacing: 16) {
            HStack(spacing: 18) {
                ZStack {
                    RingView(progress: stats.progress, lineWidth: 11)
                    VStack(spacing: 0) {
                        Text("\(Int(stats.progress * 100))%")
                            .font(.system(size: 24, weight: .heavy, design: .rounded))
                            .contentTransition(.numericText())
                        Text("完成度").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 96, height: 96)

                VStack(alignment: .leading, spacing: 6) {
                    Text(bank.title).font(.title3.weight(.bold)).lineLimit(2)
                    if let s = bank.subtitle { Text(s).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
                    Text("共 \(bank.questions.count) 题").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                StatPill(value: stats.answered, label: "已做", icon: "checkmark.circle.fill", color: Theme.accent)
                StatPill(value: Int(stats.accuracy * 100), label: "正确率%", icon: "target", color: Theme.correct)
                StatPill(value: stats.wrongBook, label: "错题", icon: "xmark.circle.fill", color: Theme.wrong)
            }
        }
        .padding(18)
        .glassCard(30)
    }

    private func typeBreakdown(_ bank: QuestionBank) -> some View {
        let counts = QuestionType.allCases.map { t in (t, bank.questions.filter { $0.type == t }.count) }
            .filter { $0.1 > 0 }
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
            ForEach(Array(counts.enumerated()), id: \.offset) { _, item in
                Button { start(.byType(item.0)) } label: {
                    VStack(spacing: 6) {
                        TypeBadge(type: item.0)
                        Label("\(item.1) 题", systemImage: "play.fill").font(.subheadline.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .glassCard(20, interactive: true)
            }
        }
    }

    private func start(_ mode: QuizMode, shuffleOptions: Bool = false, math: Bool = false) {
        Feedback.tap()
        if let s = store.makeSession(bankId: bankId, mode: mode, recite: recite, shuffleOptions: shuffleOptions) {
            s.mathMode = math
            session = s
        } else {
            switch mode {
            case .wrong, .randomWrong: emptyHint = "这个题库还没有错题，继续保持！"
            case .favorites: emptyHint = "还没有收藏题目，做题时点击右上角星标即可收藏"
            default: emptyHint = "没有可以练习的题目"
            }
        }
    }

    private func startUndone(_ bank: QuestionBank) {
        Feedback.tap()
        let refs = bank.questions
            .map { QRef(bankId: bank.id, questionId: $0.id) }
            .filter { store.record($0) == nil }
        if let s = store.makeSession(bankId: bankId, mode: .custom, recite: recite, refs: refs) {
            session = s
        } else {
            emptyHint = "太棒了，所有题目都做过了！"
        }
    }
}

struct ModeTile: View {
    let icon: String
    let title: String
    let subtitle: String
    let color: Color
    let action: () -> Void
    @State private var tapped = 0

    var body: some View {
        Button {
            tapped += 1
            action()
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: icon)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(color)
                    .symbolEffect(.bounce, value: tapped)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(color.opacity(0.16)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline).foregroundStyle(.primary)
                    Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .contentShape(RoundedRectangle(cornerRadius: 24))
        }
        .buttonStyle(PressableStyle())
        .glassCard(24, tint: color.opacity(0.10), interactive: true)
    }
}

struct ChapterPicker: View {
    let bank: QuestionBank
    let onPick: (String) -> Void
    @EnvironmentObject private var store: QuizStore

    var body: some View {
        NavigationStack {
            List {
                ForEach(bank.chapters, id: \.self) { c in
                    let qs = bank.questions.filter { $0.chapter == c }
                    let done = qs.filter { store.record(QRef(bankId: bank.id, questionId: $0.id)) != nil }.count
                    Button {
                        Feedback.tap()
                        onPick(c)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(c).font(.body.weight(.medium)).foregroundStyle(.primary)
                                Text("\(done)/\(qs.count) 已完成").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            RingView(progress: qs.isEmpty ? 0 : Double(done) / Double(qs.count), lineWidth: 4)
                                .frame(width: 26, height: 26)
                        }
                    }
                }
            }
            .navigationTitle("选择章节")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
