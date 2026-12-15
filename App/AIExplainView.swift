import SwiftUI

enum AISubject {
    case question(Question, QRef, [String]?)
    case exam(ExamRecord)
}

struct AIExplainView: View {
    let subject: AISubject

    init(question: Question, ref: QRef, userAnswer: [String]?) { subject = .question(question, ref, userAnswer) }
    init(exam: ExamRecord) { subject = .exam(exam) }

    @EnvironmentObject private var store: QuizStore

    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var chat = AIChatModel()
    @State private var input = ""
    @State private var copied = false
    @State private var showSettings = false
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        questionCard

                        if !settings.aiConfigured {
                            notConfiguredCard
                        }

                        ForEach(chat.visibleMessages) { msg in
                            MessageBubble(message: msg,
                                          streaming: chat.isStreaming && msg.id == chat.visibleMessages.last?.id)
                                .id(msg.id)
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                        }

                        if let err = chat.errorText {
                            VStack(alignment: .leading, spacing: 10) {
                                Label("出错了", systemImage: "exclamationmark.triangle.fill")
                                    .font(.headline)
                                    .foregroundStyle(Theme.wrong)
                                Text(err).font(.subheadline).foregroundStyle(.secondary)
                                Button("重试") { chat.regenerate() }
                                    .buttonStyle(.glass)
                            }
                            .padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .glassCard(22, tint: Theme.wrong.opacity(0.12))
                        }

                        Color.clear.frame(height: 1).id("bottom")
                    }
                    .padding()
                    .animation(.spring(response: 0.4, dampingFraction: 0.85), value: chat.visibleMessages.count)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: chat.visibleMessages.last?.content) { _, _ in
                    if chat.isStreaming {
                        withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo("bottom", anchor: .bottom) }
                    }
                }
            }
            .background(AuroraBackground(speed: 0.2))
            .safeAreaInset(edge: .bottom) { inputBar }
            .navigationTitle(isExam ? "AI 考试分析" : "AI 讲解")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        if let text = chat.firstAnswer {
                            UIPasteboard.general.string = text
                            Feedback.tap()
                            copied = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
                        }
                    } label: {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .disabled(chat.firstAnswer?.isEmpty ?? true)

                    Button {
                        Feedback.tap()
                        chat.regenerate()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(chat.isStreaming || !settings.aiConfigured)
                }
            }
            .sheet(isPresented: $showSettings) {
                NavigationStack { AISettingsView() }
            }
        }
        .onAppear {
            if settings.aiConfigured { begin() }
        }
        .onChange(of: settings.aiConfigured) { _, ok in
            if ok { begin() }
        }
        .onDisappear { chat.stop() }
    }

    private func begin() {
        switch subject {
        case .question(let q, let r, let a):
            chat.begin(question: q, ref: r, userAnswer: a)
        case .exam(let rec):
            let current = store.exam(rec.id) ?? rec
            let report = ExamReport(record: current, allExams: store.exams)
            chat.beginCustom(prompt: report.aiPrompt(store: store), cached: current.aiAnalysis) { text in
                store.setExamAnalysis(text, id: rec.id)
            }
        }
    }

    @ViewBuilder
    private var questionCard: some View {
        switch subject {
        case .question(let q, _, let a):
            questionCardView(q, userAnswer: a)
        case .exam(let rec):
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("考试分析", systemImage: "chart.bar.doc.horizontal.fill")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Capsule().fill(Theme.violet.opacity(0.18)))
                        .foregroundStyle(Theme.violet)
                    Spacer()
                    Text("\(rec.score) 分").font(.headline.weight(.heavy)).foregroundStyle(Theme.heroGradient)
                }
                Text(rec.title).font(.subheadline.weight(.medium))
                Text("答对 \(rec.correctCount)/\(rec.total) · 用时 \(ExamReport.duration(rec.usedSeconds))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(16)
            .glassCard(22)
        }
    }

    private func questionCardView(_ question: Question, userAnswer: [String]?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                TypeBadge(type: question.type)
                Spacer()
                if !question.type.isSubjective {
                    Text("答案 \(question.answerDisplay)")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.correct)
                }
            }
            Text(question.stem)
                .font(.subheadline.weight(.medium))
                .lineLimit(4)
            if let ua = userAnswer, !ua.isEmpty {
                Text("我的答案：\(question.display(for: ua))")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(question.isCorrect(ua) ? Theme.correct : Theme.wrong)
            }
        }
        .padding(16)
        .glassCard(22)
    }

    private var notConfiguredCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("尚未配置 AI 接口", systemImage: "key.fill")
                .font(.headline)
            Text("AI 讲解使用你自己的 API，支持 DeepSeek、通义千问、Kimi、智谱等所有 OpenAI 兼容接口。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button {
                showSettings = true
            } label: {
                Label("去配置", systemImage: "gearshape.fill").font(.headline)
            }
            .buttonStyle(.glassProminent)
            .tint(Theme.violet)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(24, tint: Theme.violet.opacity(0.12))
    }

    private var inputBar: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                TextField("继续追问，例如：B 选项为什么不对？", text: $input, axis: .vertical)
                    .lineLimit(1...4)
                    .focused($focused)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .submitLabel(.send)
                    .onSubmit(send)

                Button {
                    if chat.isStreaming { chat.stop() } else { send() }
                } label: {
                    Image(systemName: chat.isStreaming ? "stop.fill" : "arrow.up")
                        .font(.headline)
                        .frame(width: 30, height: 30)
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.circle)
                .tint(Theme.violet)
                .disabled(!chat.isStreaming && (input.trimmingCharacters(in: .whitespaces).isEmpty || !settings.aiConfigured))
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
    }

    private var isExam: Bool { if case .exam = subject { return true } else { return false } }

    private func send() {
        let t = input
        guard !t.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        Feedback.tap()
        input = ""
        chat.ask(t)
    }
}

struct MessageBubble: View {
    let message: ChatMessage
    let streaming: Bool
    @State private var dots = 0

    var body: some View {
        if message.role == "user" {
            HStack {
                Spacer(minLength: 50)
                Text(message.content)
                    .font(.body)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.heroGradient))
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .foregroundStyle(Theme.heroGradient)
                        .symbolEffect(.variableColor.iterative, options: .repeating, isActive: streaming)
                    Text("AI 老师").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                    if streaming {
                        Text(statusText).font(.caption).foregroundStyle(.secondary)
                            .contentTransition(.opacity)
                    }
                }
                if !message.reasoning.isEmpty {
                    ReasoningView(text: message.reasoning, live: streaming && message.content.isEmpty)
                }
                if !message.activities.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(message.activities) { ToolActivityRow(activity: $0) }
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
                if message.content.isEmpty {
                    if streaming && message.reasoning.isEmpty { TypingDots() }
                } else {
                    RichText(text: message.content, streaming: streaming)
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(24)
        }
    }
}

extension MessageBubble {
    var statusText: String {
        if let a = message.activities.last(where: { $0.status == .running }) {
            return a.kind == "search" ? "正在联网搜索…" : "正在阅读网页…"
        }
        if message.content.isEmpty && !message.reasoning.isEmpty { return "正在深度思考…" }
        return message.content.isEmpty ? "正在思考…" : "正在输出…"
    }
}

/// 推理模型的思考过程（可折叠）
struct ReasoningView: View {
    let text: String
    let live: Bool
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { expanded.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "brain.head.profile")
                    Text(live ? "思考中…" : "思考过程")
                    Spacer()
                    Image(systemName: "chevron.down")
                        .rotationEffect(.degrees(expanded ? 180 : 0))
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            if expanded || live {
                Text(live ? String(text.suffix(400)) : text)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(expanded ? nil : 6)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.primary.opacity(0.05)))
    }
}

/// 联网搜索 / 读取网页的过程卡片
struct ToolActivityRow: View {
    let activity: ToolActivity
    @State private var showSources = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                ZStack {
                    if activity.status == .running {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: activity.status == .done
                              ? (activity.kind == "search" ? "magnifyingglass" : "doc.text")
                              : "exclamationmark.triangle.fill")
                            .foregroundStyle(activity.status == .done ? Theme.accent : Theme.wrong)
                    }
                }
                .frame(width: 18)
                VStack(alignment: .leading, spacing: 1) {
                    Text(activity.kind == "search" ? "搜索：\(activity.title)" : "阅读：\(activity.title)")
                        .font(.footnote.weight(.semibold))
                        .lineLimit(1)
                    if !activity.detail.isEmpty {
                        Text(activity.detail).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
                if !activity.sources.isEmpty {
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(showSources ? 180 : 0))
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                guard !activity.sources.isEmpty else { return }
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { showSources.toggle() }
            }
            if showSources {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(activity.sources.enumerated()), id: \.offset) { i, r in
                        if let url = URL(string: r.url) {
                            Link(destination: url) {
                                HStack(alignment: .top, spacing: 6) {
                                    Text("\(i + 1)").font(.caption2.weight(.bold)).foregroundStyle(Theme.accent)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(r.title).font(.caption.weight(.medium)).lineLimit(1)
                                        Text(r.site ?? url.host ?? r.url).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.leading, 26)
                .transition(.opacity)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.accent.opacity(0.08)))
    }
}

struct TypingDots: View {
    @State private var phase = false

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { i in
                Circle()
                    .fill(Theme.violet)
                    .frame(width: 8, height: 8)
                    .scaleEffect(phase ? 1 : 0.4)
                    .opacity(phase ? 1 : 0.3)
                    .animation(.easeInOut(duration: 0.6).repeatForever().delay(Double(i) * 0.2), value: phase)
            }
        }
        .onAppear { phase = true }
    }
}
