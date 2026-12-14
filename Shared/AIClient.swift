import Foundation
import Combine

struct ChatMessage: Identifiable, Equatable {
    let id = UUID()
    var role: String   // system / user / assistant
    var content: String
    var hidden: Bool = false
}

enum AIError: LocalizedError {
    case notConfigured
    case badURL
    case http(Int, String)
    case empty

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "还没有配置 AI 接口，请到「设置 → AI 讲解接口」填写 API 地址、密钥和模型"
        case .badURL: return "API 地址格式不正确"
        case .http(let code, let msg): return "请求失败（\(code)）：\(msg)"
        case .empty: return "AI 没有返回内容"
        }
    }
}

/// OpenAI 兼容的流式对话请求（基于 URLSessionDataDelegate，兼容 iOS 14）
final class AIStreamTask: NSObject, URLSessionDataDelegate {
    private var session: URLSession?
    private var task: URLSessionDataTask?
    private var lineBuffer = Data()
    private var raw = Data()
    private var statusCode = 200
    private var receivedDelta = false
    private var finished = false

    private let onDelta: (String) -> Void
    private let onComplete: (Error?) -> Void

    init(onDelta: @escaping (String) -> Void, onComplete: @escaping (Error?) -> Void) {
        self.onDelta = onDelta
        self.onComplete = onComplete
    }

    static func endpoint(from base: String) -> URL? {
        var s = base.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix("/") { s.removeLast() }
        guard !s.isEmpty else { return nil }
        if !s.lowercased().hasPrefix("http://") && !s.lowercased().hasPrefix("https://") { s = "https://" + s }
        if s.lowercased().hasSuffix("/chat/completions") { return URL(string: s) }
        return URL(string: s + "/chat/completions")
    }

    func start(messages: [ChatMessage], settings: SettingsStore, maxTokens: Int? = nil) {
        guard settings.aiConfigured else { finish(AIError.notConfigured); return }
        guard let url = AIStreamTask.endpoint(from: settings.aiBaseURL) else { finish(AIError.badURL); return }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 120
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        let key = settings.aiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        if url.host?.contains("anthropic.com") == true {
            req.setValue(key, forHTTPHeaderField: "x-api-key")
            req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        }

        var body: [String: Any] = [
            "model": settings.aiModel.trimmingCharacters(in: .whitespacesAndNewlines),
            "stream": true,
            "temperature": settings.aiTemperature,
            "messages": messages.map { ["role": $0.role, "content": $0.content] }
        ]
        if let m = maxTokens { body["max_tokens"] = m }
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)

        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 120
        config.timeoutIntervalForResource = 300
        let s = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        session = s
        let t = s.dataTask(with: req)
        task = t
        t.resume()
    }

    func cancel() {
        finished = true
        task?.cancel()
        session?.invalidateAndCancel()
        session = nil
    }

    // MARK: - URLSessionDataDelegate

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        if let http = response as? HTTPURLResponse { statusCode = http.statusCode }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        raw.append(data)
        guard statusCode == 200 else { return }
        lineBuffer.append(data)
        while let nl = lineBuffer.firstIndex(of: 10) {
            let lineData = lineBuffer.subdata(in: lineBuffer.startIndex..<nl)
            lineBuffer.removeSubrange(lineBuffer.startIndex...nl)
            guard var line = String(data: lineData, encoding: .utf8) else { continue }
            line = line.trimmingCharacters(in: .whitespacesAndNewlines)
            handleLine(line)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        session.finishTasksAndInvalidate()
        if let e = error {
            if (e as NSError).code == NSURLErrorCancelled { return }
            finish(e)
            return
        }
        if !lineBuffer.isEmpty, statusCode == 200, let line = String(data: lineBuffer, encoding: .utf8) {
            handleLine(line.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        if statusCode != 200 {
            finish(AIError.http(statusCode, AIStreamTask.errorMessage(from: raw)))
            return
        }
        if !receivedDelta {
            // 非流式返回的兼容处理
            if let obj = try? JSONSerialization.jsonObject(with: raw) as? [String: Any] {
                if let choices = obj["choices"] as? [[String: Any]],
                   let msg = choices.first?["message"] as? [String: Any],
                   let content = msg["content"] as? String, !content.isEmpty {
                    emit(content)
                } else if obj["error"] != nil {
                    finish(AIError.http(statusCode, AIStreamTask.errorMessage(from: raw)))
                    return
                }
            }
        }
        finish(receivedDelta ? nil : AIError.empty)
    }

    // MARK: - 解析

    private func handleLine(_ line: String) {
        guard line.hasPrefix("data:") else { return }
        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
        if payload == "[DONE]" || payload.isEmpty { return }
        guard let data = payload.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        if let choices = obj["choices"] as? [[String: Any]], let first = choices.first {
            if let delta = first["delta"] as? [String: Any], let content = delta["content"] as? String, !content.isEmpty {
                emit(content)
            } else if let msg = first["message"] as? [String: Any], let content = msg["content"] as? String, !content.isEmpty {
                emit(content)
            }
        }
    }

    private func emit(_ text: String) {
        receivedDelta = true
        DispatchQueue.main.async { [weak self] in
            guard let self = self, !self.finished else { return }
            self.onDelta(text)
        }
    }

    private func finish(_ error: Error?) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self, !self.finished else { return }
            self.finished = true
            self.onComplete(error)
        }
    }

    static func errorMessage(from data: Data) -> String {
        if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let err = obj["error"] as? [String: Any], let msg = err["message"] as? String { return msg }
            if let msg = obj["error"] as? String { return msg }
            if let msg = obj["message"] as? String { return msg }
        }
        let s = String(data: data, encoding: .utf8) ?? ""
        return s.isEmpty ? "未知错误" : String(s.prefix(300))
    }
}

/// AI 讲解对话模型
final class AIChatModel: ObservableObject {
    @Published private(set) var messages: [ChatMessage] = []
    @Published private(set) var isStreaming = false
    @Published var errorText: String?

    private var task: AIStreamTask?
    private var ref: QRef?
    private let settings = SettingsStore.shared
    private let store = QuizStore.shared

    var visibleMessages: [ChatMessage] { messages.filter { !$0.hidden && $0.role != "system" } }

    /// 打开讲解：有缓存直接展示，否则请求
    func begin(question: Question, ref: QRef, userAnswer: [String]?) {
        guard messages.isEmpty else { return }
        self.ref = ref
        messages = [
            ChatMessage(role: "system", content: settings.aiSystemPrompt, hidden: true),
            ChatMessage(role: "user", content: AIChatModel.prompt(for: question, userAnswer: userAnswer), hidden: true)
        ]
        if let cached = store.cachedAI(ref), !cached.isEmpty {
            messages.append(ChatMessage(role: "assistant", content: cached))
        } else {
            run()
        }
    }

    func regenerate() {
        guard !isStreaming else { return }
        // 保留系统提示和第一条题目消息
        messages = Array(messages.prefix(2))
        if let r = ref { store.setCachedAI(nil, for: r) }
        run()
    }

    func ask(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !isStreaming else { return }
        messages.append(ChatMessage(role: "user", content: t))
        run()
    }

    func stop() {
        task?.cancel()
        task = nil
        isStreaming = false
    }

    var firstAnswer: String? {
        messages.first(where: { $0.role == "assistant" })?.content
    }

    private func run() {
        errorText = nil
        isStreaming = true
        let history = messages
        let isFirstAnswer = !messages.contains { $0.role == "assistant" }
        messages.append(ChatMessage(role: "assistant", content: ""))
        let assistantID = messages[messages.count - 1].id

        let t = AIStreamTask(onDelta: { [weak self] delta in
            guard let self = self, let i = self.messages.firstIndex(where: { $0.id == assistantID }) else { return }
            self.messages[i].content += delta
        }, onComplete: { [weak self] error in
            guard let self = self else { return }
            self.isStreaming = false
            self.task = nil
            if let e = error {
                self.errorText = e.localizedDescription
                if let i = self.messages.firstIndex(where: { $0.id == assistantID }), self.messages[i].content.isEmpty {
                    self.messages.remove(at: i)
                }
            } else if isFirstAnswer, let r = self.ref,
                      let i = self.messages.firstIndex(where: { $0.id == assistantID }) {
                self.store.setCachedAI(self.messages[i].content, for: r)
            }
        })
        task = t
        t.start(messages: history, settings: settings)
    }

    static func prompt(for q: Question, userAnswer: [String]?) -> String {
        var s = "请讲解下面这道\(q.type.title)。\n\n【题干】\n\(q.stem)\n\n【选项】\n"
        for o in q.options { s += "\(o.key). \(o.text)\n" }
        s += "\n【正确答案】\(q.answerDisplay)\n"
        if let ua = userAnswer, !ua.isEmpty {
            s += "【我的答案】\(q.display(for: ua))\(q.isCorrect(ua) ? "（答对了）" : "（答错了）")\n"
        }
        if let e = q.explanation, !e.isEmpty { s += "【参考解析】\(e)\n" }
        s += """

        请用 Markdown 按以下结构输出，总字数控制在 500 字以内：
        ### 考点
        ### 正确答案解析
        ### 错误选项分析
        ### 记忆技巧
        """
        if let ua = userAnswer, !ua.isEmpty, !q.isCorrect(ua) {
            s += "\n另外请特别指出我选错的原因和容易混淆的地方。"
        }
        return s
    }

    /// 测试连接
    static func testConnection(settings: SettingsStore, completion: @escaping (Result<String, Error>) -> Void) {
        var reply = ""
        var holder: AIStreamTask?
        holder = AIStreamTask(onDelta: { reply += $0 }, onComplete: { error in
            if let e = error { completion(.failure(e)) } else { completion(.success(reply)) }
            holder = nil
        })
        holder?.start(messages: [ChatMessage(role: "user", content: "请只回复：连接成功")], settings: settings, maxTokens: 20)
    }
}
