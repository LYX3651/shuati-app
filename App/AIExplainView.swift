import SwiftUI

struct AIExplainView: View {
    let question: Question
    let ref: QRef
    let userAnswer: [String]?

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
            .navigationTitle("AI 讲解")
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
            if settings.aiConfigured {
                chat.begin(question: question, ref: ref, userAnswer: userAnswer)
            }
        }
        .onChange(of: settings.aiConfigured) { _, ok in
            if ok { chat.begin(question: question, ref: ref, userAnswer: userAnswer) }
        }
        .onDisappear { chat.stop() }
    }

    private var questionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                TypeBadge(type: question.type)
                Spacer()
                Text("答案 \(question.answerDisplay)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.correct)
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
                        Text("正在思考…").font(.caption).foregroundStyle(.secondary)
                    }
                }
                if message.content.isEmpty {
                    TypingDots()
                } else {
                    MarkdownText(text: message.content)
                        .textSelection(.enabled)
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(24)
        }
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
