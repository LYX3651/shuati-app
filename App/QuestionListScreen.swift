import SwiftUI

enum ListKind {
    case wrong, favorites

    var title: String { self == .wrong ? "错题本" : "收藏" }
    var icon: String { self == .wrong ? "xmark.app.fill" : "star.fill" }
    var color: Color { self == .wrong ? Theme.wrong : Theme.gold }
    var mode: QuizMode { self == .wrong ? .wrong : .favorites }
}

/// 错题本 / 收藏首页：按题库分开，点进某个题库再查看和练习
struct QuestionListScreen: View {
    @Environment(\.dismiss) private var dismiss
    let kind: ListKind
    @EnvironmentObject private var store: QuizStore

    private var groups: [BankGroup] { kind == .wrong ? store.wrongGroups : store.favoriteGroups }

    var body: some View {
        let groups = self.groups
        let total = groups.reduce(0) { $0 + $1.count }
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 14) {
                    summary(total: total, banks: groups.count)
                        .appearAnimation()

                    if groups.isEmpty {
                        emptyView
                            .appearAnimation(delay: 0.1)
                    } else {
                        ForEach(groups) { g in
                            NavigationLink(value: BankRoute(bankId: g.bankId)) {
                                bankCard(g)
                            }
                            .buttonStyle(PressableStyle())
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 30)
                .animation(.spring(response: 0.45, dampingFraction: 0.8), value: groups)
            }
            .scrollIndicators(.hidden)
            .background(AuroraBackground())
            .navigationTitle(kind.title)
            .toolbar {
                if kind == .favorites {
                    ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
                }
            }
            .navigationDestination(for: BankRoute.self) { r in
                BankQuestionListView(kind: kind, bankId: r.bankId)
            }
            .navigationDestination(for: QRef.self) { ref in
                QuestionDetailView(ref: ref, kind: kind)
            }
        }
    }

    private func summary(total: Int, banks: Int) -> some View {
        HStack(spacing: 16) {
            ZStack {
                Circle().fill(kind.color.gradient)
                Image(systemName: kind.icon)
                    .font(.title)
                    .foregroundStyle(.white)
                    .symbolEffect(.bounce, value: total)
            }
            .frame(width: 60, height: 60)
            .shadow(color: kind.color.opacity(0.5), radius: 10, y: 4)

            VStack(alignment: .leading, spacing: 2) {
                Text("\(total)")
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .contentTransition(.numericText())
                Text(total == 0 ? (kind == .wrong ? "道错题待攻克" : "道收藏题目")
                     : "\(kind == .wrong ? "道错题" : "道收藏")，分布在 \(banks) 个题库")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .glassCard(30, tint: kind.color.opacity(0.08))
    }

    private func bankCard(_ g: BankGroup) -> some View {
        HStack(spacing: 14) {
            Image(systemName: "book.closed.fill")
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: 46, height: 46)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(kind.color.gradient))
            VStack(alignment: .leading, spacing: 4) {
                Text(g.title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text("\(g.count) 道\(kind == .wrong ? "错题" : "收藏")")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.bold))
                .foregroundStyle(.tertiary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(RoundedRectangle(cornerRadius: 24))
        .glassCard(24, interactive: true)
    }

    private var emptyView: some View {
        VStack(spacing: 14) {
            Image(systemName: kind == .wrong ? "checkmark.seal.fill" : "star.square.on.square.fill")
                .font(.system(size: 50))
                .foregroundStyle(kind == .wrong ? Theme.correct.gradient : Theme.gold.gradient)
            Text(kind == .wrong ? "暂无错题，继续保持！" : "还没有收藏题目")
                .font(.headline)
            Text(kind == .wrong ? "做错的题目会自动出现在这里" : "做题时点击右上角的星标即可收藏")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(36)
        .frame(maxWidth: .infinity)
        .glassCard(30)
    }
}

struct BankRoute: Hashable {
    let bankId: String
}

/// 某一个题库的错题 / 收藏
struct BankQuestionListView: View {
    let kind: ListKind
    let bankId: String
    @EnvironmentObject private var store: QuizStore
    @Environment(\.dismiss) private var dismiss
    @State private var session: QuizSession?
    @State private var askOrder = false
    @State private var confirmClear = false
    @State private var recite = false

    private var refs: [QRef] {
        kind == .wrong ? store.wrongRefs(bankId: bankId) : store.favoriteRefs(bankId: bankId)
    }

    var body: some View {
        let refs = self.refs
        ScrollView {
            LazyVStack(spacing: 14) {
                practiceCard(refs)
                    .appearAnimation()

                ForEach(Array(refs.enumerated()), id: \.element) { i, ref in
                    if let q = store.question(ref) {
                        NavigationLink(value: ref) {
                            QuestionRow(kind: kind, ref: ref, question: q, index: i + 1)
                        }
                        .buttonStyle(PressableStyle())
                        .contextMenu {
                            if kind == .wrong {
                                Button(role: .destructive) {
                                    withAnimation(.spring) { store.removeWrong(ref) }
                                } label: { Label("移出错题本", systemImage: "trash") }
                            }
                            Button {
                                withAnimation(.spring) { _ = store.toggleFavorite(ref) }
                            } label: {
                                Label(store.isFavorite(ref) ? "取消收藏" : "收藏",
                                      systemImage: store.isFavorite(ref) ? "star.slash" : "star")
                            }
                        }
                        .transition(.asymmetric(insertion: .opacity, removal: .scale(scale: 0.8).combined(with: .opacity)))
                    }
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 30)
            .animation(.spring(response: 0.45, dampingFraction: 0.8), value: refs)
        }
        .scrollIndicators(.hidden)
        .background(AuroraBackground())
        .navigationTitle(store.bank(bankId)?.title ?? kind.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button(role: .destructive) { confirmClear = true } label: {
                        Label("清空该题库的\(kind.title)", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .disabled(refs.isEmpty)
            }
        }
        .confirmationDialog("确定清空该题库的\(kind.title)吗？", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("清空", role: .destructive) {
                if kind == .wrong { store.clearWrong(bankId: bankId) } else { store.clearFavorites(bankId: bankId) }
                dismiss()
            }
        }
        .fullScreenCover(item: $session) { s in
            QuizView(session: s)
        }
    }

    private func practiceCard(_ refs: [QRef]) -> some View {
        VStack(spacing: 16) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(refs.count)")
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .contentTransition(.numericText())
                Text(kind == .wrong ? "道错题" : "道收藏")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }

            Toggle(isOn: $recite) {
                Label("背题模式", systemImage: "eye")
                    .font(.subheadline.weight(.medium))
            }
            .tint(Theme.violet)

            HStack(spacing: 10) {
                Button {
                    startPractice(shuffle: false)
                } label: {
                    Label("开始练习", systemImage: "play.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent)
                .tint(kind.color)

                Button {
                    if kind == .wrong { askOrder = true } else { startPractice(shuffle: true) }
                } label: {
                    Label("乱序", systemImage: "shuffle")
                        .font(.headline)
                        .fixedSize()
                        .padding(.vertical, 6)
                }
                .buttonStyle(.glass)
                .wrongOptionOrder($askOrder) { startPractice(shuffle: true, shuffleOptions: $0) }
            }
            .disabled(refs.isEmpty)
        }
        .padding(18)
        .glassCard(30, tint: kind.color.opacity(0.08))
    }

    private func startPractice(shuffle: Bool, shuffleOptions: Bool = false) {
        Feedback.tap()
        var list = refs
        if shuffle { list.shuffle() }
        guard !list.isEmpty else { return }
        session = QuizSession(store: store, title: kind == .wrong ? "错题练习" : "收藏练习", mode: kind == .wrong && shuffle ? .randomWrong : kind.mode, bankId: bankId,
                              refs: list, startIndex: 0, recite: recite, shuffleOptions: shuffleOptions)
    }
}

struct QuestionRow: View {
    let kind: ListKind
    let ref: QRef
    let question: Question
    let index: Int
    @EnvironmentObject private var store: QuizStore

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                TypeBadge(type: question.type)
                if let c = question.chapter {
                    Text(c).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                if kind == .wrong, let w = store.wrongEntry(ref) {
                    HStack(spacing: 3) {
                        Image(systemName: "xmark.circle.fill")
                        Text("\(w.wrongCount)")
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.wrong)
                    if w.streak > 0 {
                        HStack(spacing: 3) {
                            Image(systemName: "checkmark.circle.fill")
                            Text("\(w.streak)")
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.correct)
                    }
                } else if store.isFavorite(ref) {
                    Image(systemName: "star.fill").font(.caption).foregroundStyle(Theme.gold)
                }
            }
            Text(question.stem)
                .font(.body.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
            HStack {
                Text(question.type.isSubjective ? "点开查看参考答案" : "正确答案：\(question.answerDisplay)")
                    .foregroundStyle(question.type.isSubjective ? Color.secondary : Theme.correct)
                if kind == .wrong, let w = store.wrongEntry(ref), !w.lastSelected.isEmpty {
                    Text("上次：\(question.display(for: w.lastSelected))")
                        .foregroundStyle(Theme.wrong)
                }
                Spacer()
                if store.cachedAI(ref) != nil {
                    Image(systemName: "sparkles").foregroundStyle(Theme.violet)
                }
            }
            .font(.caption.weight(.semibold))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(RoundedRectangle(cornerRadius: 24))
        .glassCard(24, interactive: true)
    }
}

// MARK: - 题目详情

struct QuestionDetailView: View {
    let ref: QRef
    let kind: ListKind
    @EnvironmentObject private var store: QuizStore
    @Environment(\.dismiss) private var dismiss
    @State private var showAI = false
    @State private var favBounce = 0

    var body: some View {
        Group {
            if let q = store.question(ref) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                TypeBadge(type: q.type)
                                if let c = q.chapter { Text(c).font(.caption).foregroundStyle(.secondary) }
                                Spacer(minLength: 0)
                                FormulaCalibration(.question)
                            }
                            FormulaFieldText(q.stem, size: 19)
                                .font(.title3.weight(.semibold))
                                .lineSpacing(5)
                                .textSelection(.enabled)
                            if let url = store.imageURL(for: q, bankId: ref.bankId), let img = ImageCache.image(at: url) {
                                Image(uiImage: img).resizable().scaledToFit()
                                    .clipShape(RoundedRectangle(cornerRadius: 14))
                            }
                        }
                        .padding(20)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassCard(28)
                        .appearAnimation()

                        let mine = store.wrongEntry(ref)?.lastSelected ?? store.record(ref)?.selected ?? []
                        MathDraftLink(ref: ref, question: q)
                        if q.type.isSubjective {
                            ReferenceAnswerCard(answer: q.referenceAnswer)
                                .appearAnimation(delay: 0.05)
                        } else {
                        GlassEffectContainer(spacing: 12) {
                            VStack(spacing: 12) {
                                ForEach(q.options) { opt in
                                    OptionRow(option: opt, state: state(opt.key, q: q, mine: mine), isJudge: q.type == .judge) {}
                                        .allowsHitTesting(false)
                                }
                            }
                        }
                        .appearAnimation(delay: 0.05)

                        ResultBanner(correct: mine.isEmpty ? nil : q.isCorrect(mine),
                                     answer: q.answerDisplay,
                                     mine: mine.isEmpty ? nil : q.display(for: mine))
                            .appearAnimation(delay: 0.1)
                        }

                        if let e = q.explanation, !e.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Label("解析", systemImage: "lightbulb.fill").font(.headline).foregroundStyle(Theme.gold)
                                    Spacer(minLength: 0)
                                    FormulaCalibration(.explanation)
                                }
                                FormulaFieldText(e, part: .explanation).lineSpacing(4).textSelection(.enabled)
                            }
                            .padding(18)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .glassCard(24)
                            .appearAnimation(delay: 0.15)
                        }

                        if let cached = store.cachedAI(ref) {
                            VStack(alignment: .leading, spacing: 10) {
                                Label("AI 讲解", systemImage: "sparkles").font(.headline).foregroundStyle(Theme.violet)
                                RichText(text: cached)
                            }
                            .padding(18)
                            .glassCard(24, tint: Theme.violet.opacity(0.06))
                            .appearAnimation(delay: 0.2)
                        }

                        GlassEffectContainer(spacing: 10) {
                            VStack(spacing: 10) {
                                Button {
                                    Feedback.tap()
                                    showAI = true
                                } label: {
                                    Label(store.cachedAI(ref) == nil ? "AI 深度讲解" : "继续追问 AI", systemImage: "sparkles")
                                        .font(.headline)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 6)
                                }
                                .buttonStyle(.glassProminent)
                                .tint(Theme.violet)

                                if store.isWrong(ref) {
                                    Button(role: .destructive) {
                                        Feedback.tap()
                                        store.removeWrong(ref)
                                        dismiss()
                                    } label: {
                                        Label("我已掌握，移出错题本", systemImage: "checkmark.circle")
                                            .font(.headline)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 6)
                                    }
                                    .buttonStyle(.glass)
                                }
                            }
                        }
                    }
                    .padding()
                    .padding(.bottom, 30)
                }
                .mathBank(ref, enabled: store.allowsCalculation(ref))
                .sheet(isPresented: $showAI) {
                    AIExplainView(question: q, ref: ref, userAnswer: mineAnswer)
                }
            } else {
                ContentUnavailableView("题目已不存在", systemImage: "questionmark.circle")
            }
        }
        .background(AuroraBackground())
        .navigationTitle(kind == .wrong ? "错题详情" : "收藏详情")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                let fav = store.isFavorite(ref)
                Button {
                    if store.toggleFavorite(ref) { Feedback.favorite() } else { Feedback.tap() }
                    favBounce += 1
                } label: {
                    Image(systemName: fav ? "star.fill" : "star")
                        .foregroundStyle(fav ? Theme.gold : .primary)
                        .symbolEffect(.bounce, value: favBounce)
                }
            }
        }
    }

    private var mineAnswer: [String]? {
        let m = store.wrongEntry(ref)?.lastSelected ?? store.record(ref)?.selected ?? []
        return m.isEmpty ? nil : m
    }

    private func state(_ key: String, q: Question, mine: [String]) -> OptionState {
        if q.answer.contains(key) { return mine.isEmpty || mine.contains(key) ? .correct : .missed }
        if mine.contains(key) { return .wrong }
        return .normal
    }
}
