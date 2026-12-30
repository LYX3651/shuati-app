import SwiftUI

struct QuizView: View {
    @ObservedObject var session: QuizSession
    @EnvironmentObject private var store: QuizStore
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss

    @State private var forward = true
    @State private var shake: CGFloat = 0
    @State private var sparkle = 0
    @State private var bigConfetti = 0
    @State private var showSheet = false
    @State private var showAI = false
    @State private var showSummary = false
    @State private var favBounce = 0
    @State private var resultPulse = false

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal)
                    .padding(.top, 8)

                GradientProgressBar(progress: session.progress, height: 6)
                    .padding(.horizontal, 20)
                    .padding(.top, 12)

                if session.mathMode {
                    MathLayout(session: session) { questionPage }
                    bottomBar.padding(.horizontal).padding(.vertical, 6)
                } else {
                    ScrollView {
                        ZStack {
                            questionPage
                                .id(session.index)
                                .transition(.asymmetric(
                                    insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                                    removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)))
                        }
                        .modifier(ShakeEffect(animatableData: shake))
                        .padding(.horizontal)
                        .padding(.top, 14)
                        .padding(.bottom, 16)
                    }
                    .scrollIndicators(.hidden)
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        bottomBar
                            .padding(.horizontal)
                            .padding(.vertical, 8)
                    }
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 30)
                            .onEnded { v in
                                guard abs(v.translation.width) > abs(v.translation.height) * 1.5 else { return }
                                if v.translation.width < -60 { goNext() }
                                if v.translation.width > 60 { goPrev() }
                            }
                    )
                }
            }

            ConfettiView(trigger: sparkle, count: 36, origin: UnitPoint(x: 0.5, y: 0.45), duration: 1.4)
                .ignoresSafeArea()
            ConfettiView(trigger: bigConfetti, count: 160, origin: UnitPoint(x: 0.5, y: 0.3), duration: 2.8)
                .ignoresSafeArea()

            if showSummary {
                SummaryOverlay(session: session,
                               onRetryWrong: retryWrong,
                               onClose: { dismiss() },
                               onReview: { withAnimation(.spring) { showSummary = false } })
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
                    .zIndex(10)
            }
        }
        .background(AuroraBackground(speed: 0.25))
        .modifier(StudyFocus(clock: session.clock, index: session.index, count: session.count,
                             exam: false, paused: showSheet || showAI || showSummary))
        .sheet(isPresented: $showSheet) {
            AnswerSheetView(session: session) { i in
                showSheet = false
                jump(to: i)
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showAI) {
            AIExplainView(question: session.teacherQuestion,
                          ref: session.currentRef,
                          userAnswer: session.teacherAnswer, logID: session.clock.logID(session.index))
        }
    }

    private var questionPage: some View {
        QuestionPage(session: session,
                     index: session.index,
                     onTapOption: handleTap,
                     onSubmit: handleSubmit,
                     onReveal: handleReveal,
                     onRate: handleRate,
                     onAI: { Feedback.tap(); showAI = true })
    }

    // MARK: - 顶栏

    private var topBar: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                CircleGlassButton(icon: "xmark") {
                    Feedback.tap()
                    dismiss()
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(session.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    HStack(spacing: 4) {
                        Text("\(session.index + 1)")
                            .contentTransition(.numericText())
                            .foregroundStyle(Theme.accent)
                        Text("/ \(session.count)")
                            .foregroundStyle(.secondary)
                        if session.currentReciting {
                            Text("· 背题").foregroundStyle(Theme.violet)
                        }
                    }
                    .font(.caption.weight(.bold).monospacedDigit())
                }
                .padding(.horizontal, 14)
                .frame(height: 44)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassCapsule()

                if session.allowsCalculation {
                    CircleGlassButton(icon: "pencil.tip", color: session.mathMode ? Theme.accent : .primary) {
                        Feedback.select()
                        session.mathMode.toggle()
                    }
                    .accessibilityLabel(session.mathMode ? "收起演算" : "数学演算")
                }

                CircleGlassButton(icon: "square.grid.3x3.fill") {
                    Feedback.tap()
                    showSheet = true
                }

                let fav = store.isFavorite(session.currentRef)
                CircleGlassButton(icon: fav ? "star.fill" : "star", color: fav ? Theme.gold : .primary, bounce: favBounce) {
                    let now = store.toggleFavorite(session.currentRef)
                    if now { Feedback.favorite() } else { Feedback.tap() }
                    favBounce += 1
                }
                .accessibilityLabel(fav ? "取消收藏" : "收藏题目")
            }
        }
    }

    // MARK: - 底栏

    private var bottomBar: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                CircleGlassButton(icon: "chevron.left", size: 52) { goPrev() }
                .disabled(session.isFirst)

                HStack(spacing: 14) {
                    Label("\(session.correctCount)", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(Theme.correct)
                        .contentTransition(.numericText())
                    Label("\(session.wrongCount)", systemImage: "xmark.circle.fill")
                        .foregroundStyle(Theme.wrong)
                        .contentTransition(.numericText())
                }
                .font(.subheadline.weight(.bold).monospacedDigit())
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .glassCapsule()

                if session.isLast {
                    Button {
                        finish()
                    } label: {
                        Label("完成", systemImage: "flag.checkered")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .fixedSize()
                            .padding(.horizontal, 18)
                            .frame(height: 52)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.tint(Theme.accent).interactive(), in: Capsule())
                    .transition(.scale.combined(with: .opacity))
                } else {
                    CircleGlassButton(icon: "chevron.right", size: 52) { goNext() }
                }
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.75), value: session.isLast)
        .animation(.spring, value: session.correctCount)
        .animation(.spring, value: session.wrongCount)
    }

    // MARK: - 交互

    private func handleTap(_ key: String) {
        let q = session.current
        if q.type == .multiple && !session.currentAnswered && !session.currentReciting {
            Feedback.select()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.65)) {
                session.tapOption(key)
            }
            return
        }
        var result: Bool?
        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
            result = session.tapOption(key)
        }
        if let r = result { react(r) }
    }

    private func handleSubmit() {
        var result: Bool?
        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
            result = session.submitPending()
        }
        if let r = result { react(r) }
    }

    private func handleReveal() {
        Feedback.tap()
        withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { session.reveal() }
    }

    private func handleRate(_ mastered: Bool) {
        var result: Bool?
        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { result = session.selfRate(mastered) }
        if let r = result { react(r) }
    }

    private func react(_ correct: Bool) {
        if correct {
            Feedback.correct()
            sparkle += 1
            if !session.mathMode && settings.autoNextOnCorrect && !session.isLast {
                let current = session.index
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                    if !session.mathMode && session.index == current { goNext() }
                }
            }
        } else {
            Feedback.wrong()
            withAnimation(.linear(duration: 0.45)) { shake += 1 }
        }
        if session.allAnswered && !session.mathMode {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { if !session.mathMode { finish() } }
        }
    }

    private func goNext() {
        guard !session.isLast else {
            if session.allAnswered || session.recite { finish() }
            return
        }
        Feedback.swipe()
        forward = true
        withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { _ = session.next() }
    }

    private func goPrev() {
        guard !session.isFirst else { return }
        Feedback.swipe()
        forward = false
        withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { _ = session.previous() }
    }

    private func jump(to i: Int) {
        forward = i >= session.index
        withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { session.jump(to: i) }
    }

    private func finish() {
        guard !showSummary else { return }
        if session.answeredCount == 0 && !session.recite {
            dismiss()
            return
        }
        Feedback.complete()
        bigConfetti += 1
        withAnimation(.spring(response: 0.55, dampingFraction: 0.75)) { showSummary = true }
    }

    private func retryWrong() {
        let wrong = session.wrongRefsInSession
        guard !wrong.isEmpty else { return }
        Feedback.tap()
        forward = true
        withAnimation(.spring) {
            showSummary = false
            session.restart(with: wrong)
        }
    }
}

// MARK: - 题目页

struct QuestionPage: View {
    @ObservedObject var session: QuizSession
    @EnvironmentObject private var store: QuizStore
    let index: Int
    let onTapOption: (String) -> Void
    let onSubmit: () -> Void
    let onReveal: () -> Void
    let onRate: (Bool) -> Void
    let onAI: () -> Void

    var body: some View {
        let q = session.question(at: index)
        let ref = session.ref(at: index)
        let answered = session.isAnswered(index)
        let reciting = session.isReciting(index)
        let reveal = session.isRevealed(index)

        VStack(alignment: .leading, spacing: 16) {
            // 题干卡片
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    TypeBadge(type: q.type)
                    if let c = q.chapter, !c.isEmpty {
                        Text(c)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if let w = store.wrongEntry(ref) {
                        Label("错 \(w.wrongCount) 次", systemImage: "exclamationmark.triangle.fill")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Theme.wrong)
                    }
                    FormulaCalibration(.question)
                }
                FormulaFieldText(q.stem, size: 19)
                    .font(.title3.weight(.semibold))
                    .lineSpacing(5)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)

                if let url = store.imageURL(for: q, bankId: ref.bankId), let img = ImageCache.image(at: url) {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(28)

            // 选项
            if !q.options.isEmpty {
                GlassEffectContainer(spacing: 12) {
                    VStack(spacing: 12) {
                        ForEach(q.options) { opt in
                            OptionRow(option: opt,
                                      state: session.optionState(opt.key, at: index),
                                      isJudge: q.type == .judge, original: session.originalLabel(opt.key, at: index)) {
                                onTapOption(opt.key)
                            }
                        }
                    }
                }
            }

            if reciting && !reveal {
                VStack(spacing: 8) {
                    Button(action: onReveal) {
                        Label("查看答案", systemImage: "eye.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(Theme.violet)
                    Text("先想一想答案，再点开核对").font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .transition(.scale(scale: 0.95).combined(with: .opacity))
            }

            if q.type == .multiple && !reveal && !reciting {
                Button(action: onSubmit) {
                    Label("提交答案", systemImage: "paperplane.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent)
                .tint(Theme.violet)
                .disabled(session.currentPending.isEmpty)
                .transition(.scale.combined(with: .opacity))
            }

            if reveal {
                VStack(alignment: .leading, spacing: 14) {
                    if q.type.isSubjective {
                        ReferenceAnswerCard(answer: q.referenceAnswer)
                        if answered {
                            RatedBanner(mastered: session.results[index] == true)
                        } else {
                            SelfRateBar(onRate: onRate)
                        }
                    } else if let result = session.results[index] {
                        ResultBanner(correct: result, answer: q.answerDisplay, mine: q.display(for: session.answers[index] ?? []))
                    } else {
                        ResultBanner(correct: nil, answer: q.answerDisplay, mine: nil)
                    }

                    if session.mode == .memory, answered, let slot = store.record(ref)?.memory {
                        MemoryNext(slot: slot)
                    }
                    if let e = q.explanation, !e.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Label("解析", systemImage: "lightbulb.fill")
                                    .font(.headline)
                                    .foregroundStyle(Theme.gold)
                                Spacer(minLength: 0)
                                FormulaCalibration(.explanation)
                            }
                            FormulaFieldText(e, part: .explanation)
                                .font(.body)
                                .lineSpacing(4)
                                .fixedSize(horizontal: false, vertical: true)
                                .textSelection(.enabled)
                        }
                        .padding(18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassCard(24)
                    }

                    Button(action: onAI) {
                        HStack {
                            Image(systemName: "sparkles")
                                .symbolEffect(.pulse, options: .repeating)
                            Text(store.cachedAI(ref) == nil ? "AI 深度讲解" : "查看 AI 讲解")
                            Spacer()
                            Image(systemName: "chevron.right").font(.footnote.weight(.bold))
                        }
                        .font(.headline)
                        .padding(.vertical, 6)
                        .padding(.horizontal, 4)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(Theme.violet)
                    TransferPractice(ref: ref, logID: session.clock.logID(index)).id(ref.key)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .mathBank(ref, enabled: session.allowsCalculation(at: index))
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: reveal)
    }
}

/// 填空题 / 简答题的参考答案
struct ReferenceAnswerCard: View {
    let answer: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("参考答案", systemImage: "text.badge.checkmark")
                .font(.headline)
                .foregroundStyle(Theme.correct)
            MathText(answer)
                .font(.body.weight(.medium))
                .lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(24, tint: Theme.correct.opacity(0.12))
    }
}

/// 主观题自评：用于统计进度和错题本
struct SelfRateBar: View {
    let onRate: (Bool) -> Void

    var body: some View {
        HStack(spacing: 12) {
            button("没掌握", "xmark", Theme.wrong, false)
            button("掌握了", "checkmark", Theme.correct, true)
        }
    }

    private func button(_ title: String, _ icon: String, _ color: Color, _ value: Bool) -> some View {
        Button { onRate(value) } label: {
            Label(title, systemImage: icon)
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .buttonStyle(.glassProminent)
        .tint(color)
    }
}

struct RatedBanner: View {
    let mastered: Bool

    var body: some View {
        Label(mastered ? "已标记为掌握" : "没掌握，已加入错题本",
              systemImage: mastered ? "checkmark.seal.fill" : "bookmark.fill")
            .font(.headline)
            .foregroundStyle(mastered ? Theme.correct : Theme.wrong)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(22, tint: (mastered ? Theme.correct : Theme.wrong).opacity(0.14))
    }
}

struct OptionRow: View {
    let option: QOption
    let state: OptionState
    let isJudge: Bool
    var original: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 14) {
                ZStack {
                    Circle()
                        .fill(badgeFill)
                        .frame(width: 36, height: 36)
                    if let icon = icon {
                        Image(systemName: icon)
                            .font(.system(size: 16, weight: .heavy))
                            .foregroundStyle(.white)
                            .transition(.scale.combined(with: .opacity))
                            .symbolEffect(.bounce, value: state)
                    } else {
                        Text(isJudge ? (option.text.first.map { String($0) } ?? option.key) : option.key)
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(state == .selected ? .white : .primary)
                    }
                }
                FormulaFieldText(option.text).allowsHitTesting(false)
                    .font(.body.weight(state == .normal ? .regular : .semibold))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let original {
                    Text("原 " + original).font(.caption.bold()).foregroundStyle(.secondary).fixedSize()
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
            .contentShape(RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(PressableStyle(scale: 0.97))
        .glassCard(20, tint: tint, interactive: true)
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(borderColor, lineWidth: state == .normal ? 0 : 2)
        )
        .scaleEffect(state == .correct ? 1.02 : 1)
        .animation(.spring(response: 0.35, dampingFraction: 0.6), value: state)
    }

    private var icon: String? {
        switch state {
        case .correct: return "checkmark"
        case .wrong: return "xmark"
        case .missed: return "checkmark"
        default: return nil
        }
    }

    private var badgeFill: AnyShapeStyle {
        switch state {
        case .normal: return AnyShapeStyle(Color.primary.opacity(0.08))
        case .selected: return AnyShapeStyle(Theme.heroGradient)
        case .correct: return AnyShapeStyle(Theme.correct.gradient)
        case .wrong: return AnyShapeStyle(Theme.wrong.gradient)
        case .missed: return AnyShapeStyle(Theme.correct.opacity(0.6))
        }
    }

    private var tint: Color? {
        switch state {
        case .normal: return nil
        case .selected: return Theme.accent.opacity(0.25)
        case .correct: return Theme.correct.opacity(0.30)
        case .wrong: return Theme.wrong.opacity(0.30)
        case .missed: return Theme.correct.opacity(0.14)
        }
    }

    private var borderColor: Color {
        switch state {
        case .normal: return .clear
        case .selected: return Theme.accent.opacity(0.8)
        case .correct: return Theme.correct
        case .wrong: return Theme.wrong
        case .missed: return Theme.correct.opacity(0.6)
        }
    }
}

struct ResultBanner: View {
    let correct: Bool?
    let answer: String
    let mine: String?
    @State private var appear = false

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(color)
                .symbolEffect(.bounce, value: appear)
                .scaleEffect(appear ? 1 : 0.3)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                HStack(spacing: 10) {
                    Text("正确答案：\(answer)").foregroundStyle(Theme.correct)
                    if let m = mine, correct == false {
                        Text("你的答案：\(m)").foregroundStyle(Theme.wrong)
                    }
                }
                .font(.subheadline.weight(.semibold))
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .glassCard(22, tint: color.opacity(0.18))
        .onAppear {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.55)) { appear = true }
        }
    }

    private var icon: String {
        guard let c = correct else { return "book.fill" }
        return c ? "checkmark.seal.fill" : "xmark.octagon.fill"
    }

    private var title: String {
        guard let c = correct else { return "背题模式" }
        return c ? "回答正确！" : "回答错误，已加入错题本"
    }

    private var color: Color {
        guard let c = correct else { return Theme.violet }
        return c ? Theme.correct : Theme.wrong
    }
}

// MARK: - 答题卡

struct AnswerSheetView: View {
    @ObservedObject var session: QuizSession
    let onPick: (Int) -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                HStack(spacing: 16) {
                    legend(Theme.correct, "答对")
                    legend(Theme.wrong, "答错")
                    legend(Color.primary.opacity(0.15), "未做")
                    legend(Theme.accent, "当前")
                }
                .font(.caption)
                .padding(.top, 8)

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 6), spacing: 12) {
                    ForEach(0..<session.count, id: \.self) { i in
                        Button {
                            Feedback.tap()
                            onPick(i)
                        } label: {
                            Text("\(i + 1)")
                                .font(.system(.subheadline, design: .rounded).weight(.bold))
                                .foregroundStyle(textColor(i))
                                .frame(width: 44, height: 44)
                                .background(Circle().fill(fill(i)))
                                .overlay(Circle().strokeBorder(Theme.accent, lineWidth: i == session.index ? 2.5 : 0))
                        }
                        .buttonStyle(PressableStyle(scale: 0.9))
                    }
                }
                .padding()
            }
            .navigationTitle("答题卡 · 已做 \(session.answeredCount)/\(session.count)")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func fill(_ i: Int) -> Color {
        if let r = session.results[i] { return r ? Theme.correct.opacity(0.85) : Theme.wrong.opacity(0.85) }
        return Color.primary.opacity(0.08)
    }

    private func textColor(_ i: Int) -> Color {
        session.results[i] != nil ? .white : .primary
    }

    private func legend(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(c).frame(width: 10, height: 10)
            Text(t).foregroundStyle(.secondary)
        }
    }
}

// MARK: - 结算

struct SummaryOverlay: View {
    @ObservedObject var session: QuizSession
    let onRetryWrong: () -> Void
    let onClose: () -> Void
    let onReview: () -> Void
    @State private var shownProgress: Double = 0

    var body: some View {
        ZStack {
            Color.black.opacity(0.25).ignoresSafeArea()
                .onTapGesture(perform: onReview)

            VStack(spacing: 20) {
                Text(headline)
                    .font(.title2.weight(.heavy))
                ZStack {
                    RingView(progress: shownProgress, lineWidth: 16)
                    VStack(spacing: 2) {
                        Text("\(Int(shownProgress * 100))%")
                            .font(.system(size: 40, weight: .heavy, design: .rounded))
                            .contentTransition(.numericText())
                        Text("正确率").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 170, height: 170)

                HStack(spacing: 10) {
                    StatPill(value: session.answeredCount, label: "已答", icon: "pencil", color: Theme.accent)
                    StatPill(value: session.correctCount, label: "答对", icon: "checkmark", color: Theme.correct)
                    StatPill(value: session.wrongCount, label: "答错", icon: "xmark", color: Theme.wrong)
                }

                GlassEffectContainer(spacing: 10) {
                    VStack(spacing: 10) {
                        if session.wrongCount > 0 {
                            Button(action: onRetryWrong) {
                                Label("重做本轮错题（\(session.wrongCount)）", systemImage: "arrow.clockwise")
                                    .font(.headline)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                            }
                            .buttonStyle(.glassProminent)
                            .tint(Theme.wrong)
                        }
                        HStack(spacing: 10) {
                            Button(action: onReview) {
                                Text("回顾题目").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                            }
                            .buttonStyle(.glass)
                            Button(action: onClose) {
                                Text("完成").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                            }
                            .buttonStyle(.glassProminent)
                            .tint(Theme.accent)
                        }
                    }
                }
            }
            .padding(24)
            .glassCard(36)
            .padding(24)
        }
        .onAppear {
            withAnimation(.spring(response: 1.4, dampingFraction: 0.8).delay(0.2)) {
                shownProgress = session.recite ? 1 : session.accuracy
            }
        }
    }

    private var headline: String {
        if session.recite { return "背题完成 📖" }
        switch session.accuracy {
        case 0.9...: return "太厉害了！🏆"
        case 0.7..<0.9: return "表现不错！🎉"
        case 0.5..<0.7: return "继续加油 💪"
        default: return "多练练错题吧 📚"
        }
    }
}
