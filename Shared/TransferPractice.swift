import SwiftUI

/// Deliberately no tools: study data cannot trigger links or web searches.
final class PrepWriter: ObservableObject {
    @Published var busy = false
    @Published var error: String?
    private var task: AIStreamTask?
    private var token = UUID()

    func stop() {
        token = UUID()
        task?.cancel()
        task = nil
        busy = false
    }

    func generate(_ instruction: String, input: String, provider: AIProvider, effort: String, done: @escaping (String) -> Void) {
        stop()
        error = nil
        busy = true
        let current = token
        var reply = ""
        let stream = AIStreamTask(onDelta: { reply += $0 }, onComplete: { [weak self] failure in
            guard let self, current == self.token else { return }
            self.task = nil
            self.busy = false
            if let failure {
                self.error = failure.localizedDescription.replacingOccurrences(of: provider.apiKey, with: "••••")
            } else {
                let text = reply.trimmingCharacters(in: .whitespacesAndNewlines)
                if text.isEmpty { self.error = "未收到正文，请重试" } else { done(text) }
            }
        })
        task = stream
        stream.start(apiMessages: [["role": "system", "content": instruction], ["role": "user", "content": input]],
                     tools: nil, provider: provider, temperature: 0.4, maxTokens: 3600, effort: effort)
    }
}

struct PrepAction: View {
    let icon: String
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon).font(.headline).foregroundColor(.white)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(Capsule().fill(LinearGradient(gradient: Gradient(colors: [StudyLogStyle.accent, StudyLogStyle.violet]),
                                                        startPoint: .leading, endPoint: .trailing)))
        }.buttonStyle(PlainButtonStyle())
    }
}

struct TransferPractice: View {
    @EnvironmentObject private var store: QuizStore
    @ObservedObject private var settings = SettingsStore.shared
    @StateObject private var writer = PrepWriter()
    let ref: QRef
    let logID: String
    @State private var items: [TransferSet.Item] = []
    @State private var answers = [Int: String]()
    @State private var confirm = false
    private let letters = ["A", "B", "C", "D"]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                if writer.busy { writer.stop() } else { confirm = true }
            } label: {
                HStack {
                    Image(systemName: "square.stack.3d.up.fill")
                    Text("AI 举一反三").font(.headline)
                    Spacer()
                    Text(writer.busy ? "停止生成" : (items.isEmpty ? "练 3 道变式题" : "换一组")).font(.subheadline)
                }.foregroundColor(StudyLogStyle.violet).contentShape(Rectangle())
            }.buttonStyle(PlainButtonStyle())
            if writer.busy { ProgressView() }
            if let error = writer.error { Text(error).font(.footnote).foregroundColor(StudyLogStyle.wrong) }
            if !items.isEmpty {
                Text("变式练习 · 已答 \(answers.count)/3 · 不计入原题成绩").font(.caption).foregroundColor(.secondary)
                ForEach(items.indices, id: \.self) { i in
                    Divider()
                    Text("\(i + 1). " + items[i].stem).font(.headline)
                    ForEach(letters.indices, id: \.self) { j in choice(i, j) }
                    if let pick = answers[i] {
                        Text((pick == items[i].answer ? "答对了" : "正确答案 " + items[i].answer) + " · " + items[i].why)
                            .font(.subheadline).lineSpacing(4)
                    }
                }
            }
        }.padding(16).logSurface(20)
        .onDisappear { writer.stop() }
        .alert(isPresented: $confirm) {
            if let p = settings.providers.active, p.configured {
                return Alert(title: Text("举一反三"), message: Text("将原题、选项、答案和解析文本发给 \(p.name) 生成 3 道单选题，消耗 Token。AI 出题可能有误。"),
                             primaryButton: .default(Text("生成")) { generate(p) }, secondaryButton: .cancel(Text("取消")))
            }
            return Alert(title: Text("请先在设置中配置 AI 服务"), dismissButton: .default(Text("知道了")))
        }
    }

    private func choice(_ i: Int, _ j: Int) -> some View {
        let key = letters[j]
        let pick = answers[i]
        let right = items[i].answer == key
        let color: Color = pick == nil ? .primary : (right ? StudyLogStyle.correct : (pick == key ? StudyLogStyle.wrong : .secondary))
        return Button {
            if pick == nil { answers[i] = key; Feedback.select() }
        } label: {
            HStack(alignment: .top) {
                Text(key).bold()
                Text(items[i].options[j]).frame(maxWidth: .infinity, alignment: .leading)
                if pick != nil && (right || pick == key) { Image(systemName: right ? "checkmark.circle.fill" : "xmark.circle.fill") }
            }.foregroundColor(color).padding(12).background(RoundedRectangle(cornerRadius: 14).fill(color.opacity(0.07)))
        }.buttonStyle(PlainButtonStyle())
    }

    private func generate(_ p: AIProvider) {
        guard let q = store.question(ref) else { return }
        store.recordAI("ask", ref: ref, logID: logID)
        writer.generate(PrepNotebook.variantPrompt, input: PrepNotebook.question(q), provider: p, effort: settings.teacherEffort) { raw in
            guard let result = TransferSet.read(raw, original: q.stem) else {
                writer.error = "模型返回的变式题格式不完整，请重新生成"; return
            }
            answers = [:]
            items = result
        }
    }
}
