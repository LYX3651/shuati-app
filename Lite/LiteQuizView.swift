import SwiftUI

struct LiteQuizView: View {
    @ObservedObject var session: QuizSession
    @EnvironmentObject private var store: QuizStore
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.presentationMode) private var presentationMode
    @State private var showSheet = false
    @State private var showAI = false
    @State private var showSummary = false

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                ProgressView(value: session.progress)
                    .padding(.horizontal)
                    .padding(.top, 4)
                if session.mathMode {
                    MathLayout(session: session) { questionPage }
                } else {
                    ScrollView {
                        questionPage
                            .padding()
                    }
                }
                bottomBar
            }
            .background(LiteAurora())
            .navigationBarTitle(Text("\(session.index + 1) / \(session.count)"), displayMode: .inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("关闭") { presentationMode.wrappedValue.dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 15) {
                        if session.allowsCalculation {
                            Button(action: { Feedback.select(); session.mathMode.toggle() }) {
                                Image(systemName: "pencil.tip")
                                    .frame(width: 32, height: 32)
                                    .background(Circle().fill(LiteColor.accent.opacity(session.mathMode ? 0.16 : 0)))
                            }.accessibilityLabel(Text(session.mathMode ? "收起演算" : "数学演算"))
                        }
                        Button(action: { showSheet = true }) {
                            Image(systemName: "square.grid.2x2")
                        }
                        Button(action: {
                            if store.toggleFavorite(session.currentRef) { Feedback.favorite() } else { Feedback.tap() }
                        }) {
                            Image(systemName: store.isFavorite(session.currentRef) ? "star.fill" : "star")
                                .foregroundColor(store.isFavorite(session.currentRef) ? LiteColor.gold : LiteColor.accent)
                        }
                    }
                }
            }
            .modifier(StudyFocus(clock: session.clock, index: session.index, count: session.count,
                                 exam: false, paused: showSheet || showAI || showSummary))
            .sheet(isPresented: $showSheet) {
                LiteAnswerSheet(session: session) { i in
                    showSheet = false
                    session.jump(to: i)
                }
            }
            .background(
                EmptyView().sheet(isPresented: $showAI) {
                    LiteAIView(question: session.teacherQuestion, ref: session.currentRef, userAnswer: session.teacherAnswer, logID: session.clock.logID(session.index))
                        .environmentObject(settings)
                        .environmentObject(store)
                }
            )
            .background(
                EmptyView().sheet(isPresented: $showSummary) {
                    LiteSummaryView(session: session, onRetry: {
                        showSummary = false
                        session.restart(with: session.wrongRefsInSession)
                    }, onClose: {
                        showSummary = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                            presentationMode.wrappedValue.dismiss()
                        }
                    })
                }
            )
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private var questionPage: some View {
        LiteQuestionContent(session: session, onTap: tap, onSubmit: submit, onRate: rate, onAI: { showAI = true })
    }

    private var bottomBar: some View {
        HStack {
            Button(action: prev) {
                Label("上一题", systemImage: "chevron.left")
            }
            .disabled(session.isFirst)
            Spacer()
            Text("✓\(session.correctCount)  ✗\(session.wrongCount)")
                .font(.subheadline)
                .foregroundColor(.secondary)
            Spacer()
            if session.isLast {
                Button(action: finish) {
                    Text("完成").bold()
                }
            } else {
                Button(action: next) {
                    HStack {
                        Text("下一题")
                        Image(systemName: "chevron.right")
                    }
                }
            }
        }
        .font(.system(.subheadline, design: .rounded))
        .padding(.horizontal, 18).frame(height: 52)
        .liteGlass(26).padding(.horizontal, 12).padding(.vertical, 6)
    }

    private func tap(_ key: String) {
        let isMulti = session.current.type == .multiple
        let result = session.tapOption(key)
        if isMulti && result == nil {
            Feedback.select()
            return
        }
        if let r = result { react(r) }
    }

    private func submit() {
        if let r = session.submitPending() { react(r) }
    }

    private func rate(_ mastered: Bool) {
        if let r = session.selfRate(mastered) { react(r) }
    }

    private func react(_ correct: Bool) {
        if correct {
            Feedback.correct()
            if !session.mathMode && settings.autoNextOnCorrect && !session.isLast {
                let i = session.index
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                    if !session.mathMode && session.index == i { next() }
                }
            }
        } else {
            Feedback.wrong()
        }
        if session.allAnswered && !session.mathMode {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { if !session.mathMode { finish() } }
        }
    }

    private func next() {
        Feedback.swipe()
        withAnimation { _ = session.next() }
    }

    private func prev() {
        Feedback.swipe()
        withAnimation { _ = session.previous() }
    }

    private func finish() {
        if session.answeredCount == 0 && !session.recite {
            presentationMode.wrappedValue.dismiss()
            return
        }
        Feedback.complete()
        showSummary = true
    }
}

struct LiteQuestionContent: View {
    @ObservedObject var session: QuizSession
    @EnvironmentObject private var store: QuizStore
    let onTap: (String) -> Void
    let onSubmit: () -> Void
    let onRate: (Bool) -> Void
    let onAI: () -> Void

    var body: some View {
        let q = session.current
        let ref = session.currentRef
        let reveal = session.revealCurrent
        let reciting = session.currentReciting

        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(q.type.title)
                        .font(.caption)
                        .bold()
                        .foregroundColor(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(LiteColor.accent))
                    if let c = q.chapter {
                        Text(c).font(.caption).foregroundColor(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if let w = store.wrongEntry(ref) {
                        Text("已错 \(w.wrongCount) 次").font(.caption).foregroundColor(LiteColor.wrong)
                    }
                    FormulaCalibration(.question)
                }
                FormulaFieldText(q.stem, size: 19)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)

                if let url = store.imageURL(for: q, bankId: ref.bankId), let img = ImageCache.image(at: url) {
                    Image(uiImage: img).resizable().scaledToFit()
                }
            }.padding(18).frame(maxWidth: .infinity, alignment: .leading).liteGlass()

            ForEach(q.options) { opt in
                LiteOptionRow(option: opt, state: session.optionState(opt.key), original: session.originalLabel(opt.key, at: session.index)) {
                    onTap(opt.key)
                }
            }

            if reciting && !reveal {
                Button(action: {
                    Feedback.tap()
                    session.reveal()
                }) {
                    HStack {
                        Image(systemName: "eye")
                        Text("查看答案").bold()
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 12).fill(LiteColor.accent))
                }
            }

            if q.type == .multiple && !reveal && !reciting {
                Button(action: onSubmit) {
                    Text("提交答案")
                        .bold()
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(RoundedRectangle(cornerRadius: 12).fill(session.currentPending.isEmpty ? Color.gray : LiteColor.accent))
                }
                .disabled(session.currentPending.isEmpty)
            }

            if reveal {
                VStack(alignment: .leading, spacing: 8) {
                    if let r = session.currentResult {
                        Label(q.type.isSubjective ? (r ? "已标记为掌握" : "没掌握，已加入错题本")
                                                 : (r ? "回答正确" : "回答错误，已加入错题本"),
                              systemImage: r ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .font(.headline)
                            .foregroundColor(r ? LiteColor.correct : LiteColor.wrong)
                    }
                    if q.type.isSubjective {
                        Text("参考答案").font(.subheadline).bold()
                        MathText(q.referenceAnswer)
                            .foregroundColor(LiteColor.correct)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text("正确答案：\(q.answerDisplay)")
                            .foregroundColor(LiteColor.correct)
                    }
                    if session.currentResult == false && !q.type.isSubjective {
                        Text("你的答案：\(q.display(for: session.currentUserAnswer))")
                            .foregroundColor(LiteColor.wrong)
                    }
                    if session.mode == .memory, session.currentAnswered, let slot = store.record(ref)?.memory {
                        MemoryNext(slot: slot)
                    }
                    if let e = q.explanation, !e.isEmpty {
                        Divider()
                        HStack {
                            Text("解析").font(.subheadline).bold()
                            Spacer(minLength: 0)
                            FormulaCalibration(.explanation)
                        }
                        FormulaFieldText(e, part: .explanation).font(.body).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .liteGlass()

                if q.type.isSubjective && session.currentResult == nil {
                    HStack(spacing: 12) {
                        rateButton("没掌握", LiteColor.wrong) { onRate(false) }
                        rateButton("掌握了", LiteColor.correct) { onRate(true) }
                    }
                }

                Button(action: onAI) {
                    HStack {
                        Image(systemName: "sparkles")
                        Text(store.cachedAI(ref) == nil ? "AI 讲解" : "查看 AI 讲解")
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.purple))
                }
                TransferPractice(ref: ref, logID: session.clock.logID(session.index)).id(ref.key)
            }
        }
        .mathBank(ref, enabled: session.allowsCalculation)
    }
}

private func rateButton(_ title: String, _ color: Color, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Text(title)
            .bold()
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding()
            .background(RoundedRectangle(cornerRadius: 12).fill(color))
    }
}

struct LiteOptionRow: View {
    let option: QOption
    let state: OptionState
    var original: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 12) {
                Text(option.key)
                    .bold()
                    .foregroundColor(state == .normal ? .primary : .white)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(badge))
                FormulaFieldText(option.text).allowsHitTesting(false)
                    .foregroundColor(.primary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if let original {
                    Text("原 " + original).font(.caption.bold()).foregroundColor(.secondary).fixedSize()
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 18).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(border, lineWidth: state == .normal ? 1 : 2))
        }
        .buttonStyle(PlainButtonStyle())
    }

    private var badge: Color {
        switch state {
        case .normal: return Color(UIColor.tertiarySystemFill)
        case .selected: return LiteColor.accent
        case .correct, .missed: return LiteColor.correct
        case .wrong: return LiteColor.wrong
        }
    }

    private var fill: Color {
        switch state {
        case .normal: return Color(UIColor.secondarySystemGroupedBackground).opacity(0.80)
        case .selected: return LiteColor.accent.opacity(0.12)
        case .correct: return LiteColor.correct.opacity(0.15)
        case .missed: return LiteColor.correct.opacity(0.08)
        case .wrong: return LiteColor.wrong.opacity(0.15)
        }
    }

    private var border: Color {
        switch state {
        case .normal: return Color(UIColor.separator)
        case .selected: return LiteColor.accent
        case .correct, .missed: return LiteColor.correct
        case .wrong: return LiteColor.wrong
        }
    }
}

struct LiteAnswerSheet: View {
    @ObservedObject var session: QuizSession
    let onPick: (Int) -> Void

    var body: some View {
        NavigationView {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 12) {
                    ForEach(0..<session.count, id: \.self) { i in
                        Button(action: { onPick(i) }) {
                            Text("\(i + 1)")
                                .bold()
                                .foregroundColor(session.results[i] == nil ? .primary : .white)
                                .frame(width: 42, height: 42)
                                .background(Circle().fill(color(i)))
                                .overlay(Circle().stroke(LiteColor.accent, lineWidth: i == session.index ? 2 : 0))
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
                .padding()
            }
            .navigationBarTitle(Text("答题卡（\(session.answeredCount)/\(session.count)）"), displayMode: .inline)
        }
    }

    private func color(_ i: Int) -> Color {
        if let r = session.results[i] { return r ? LiteColor.correct : LiteColor.wrong }
        return Color(UIColor.tertiarySystemFill)
    }
}

struct LiteSummaryView: View {
    @ObservedObject var session: QuizSession
    let onRetry: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            Text(session.recite ? "背题完成" : "练习完成").font(.largeTitle).bold()
            if !session.recite {
                Text("\(Int(session.accuracy * 100))%")
                    .font(.system(size: 60, weight: .heavy, design: .rounded))
                    .foregroundColor(LiteColor.accent)
                Text("答对 \(session.correctCount) 题 · 答错 \(session.wrongCount) 题")
                    .foregroundColor(.secondary)
            }
            Spacer()
            if session.wrongCount > 0 {
                Button(action: onRetry) {
                    Text("重做本轮错题")
                        .bold()
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(RoundedRectangle(cornerRadius: 12).fill(LiteColor.wrong))
                }
            }
            Button(action: onClose) {
                Text("完成")
                    .bold()
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 12).fill(LiteColor.accent))
            }
        }
        .padding(24)
    }
}
