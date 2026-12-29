import Foundation
import Combine

struct ChatMessage: Identifiable, Equatable {
    let id = UUID()
    var role: String   // system / user / assistant / tool
    var content: String
    var hidden: Bool = false
    /// 推理模型的思考过程
    var reasoning: String = ""
    var toolCalls: [ToolCall] = []
    var toolCallId: String? = nil
    /// 界面上展示的联网搜索过程
    var activities: [ToolActivity] = []

    var apiDict: [String: Any] {
        var d: [String: Any] = ["role": role, "content": content]
        if !toolCalls.isEmpty {
            d["tool_calls"] = toolCalls.map {
                ["id": $0.id, "type": "function", "function": ["name": $0.name, "arguments": $0.arguments]]
            }
            if !reasoning.isEmpty { d["reasoning_content"] = reasoning }
        }
        if let t = toolCallId { d["tool_call_id"] = t }
        return d
    }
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

struct AnswerFilter {
    // Some compatible endpoints mix <think> spans into content, even across SSE frames.
    private var pending = ""
    private var hidden = false
    mutating func push(_ text: String, final: Bool = false) -> String {
        var output = ""
        for char in text {
            pending.append(char)
            let marker = hidden ? "</think>" : "<think>"
            while !marker.hasPrefix(pending.lowercased()) {
                let first = pending.removeFirst()
                if !hidden { output.append(first) }
            }
            if pending.lowercased() == marker { pending = ""; hidden.toggle() }
        }
        if final && !hidden { output += pending; pending = "" }
        return output
    }

    static func visible(_ text: String) -> String {
        var filter = Self()
        return filter.push(text, final: true)
    }
}

/// OpenAI 兼容的流式对话请求（基于 URLSessionDataDelegate，兼容 iOS 14）
final class AIStreamTask: NSObject, URLSessionDataDelegate {
    private var answerFilter = AnswerFilter()
    private var session: URLSession?
    private var task: URLSessionDataTask?
    private var lineBuffer = Data()
    private var raw = Data()
    private var statusCode = 200
    private var receivedDelta = false
    private var imageRequest = false
    private var finished = false

    private let onDelta: (String) -> Void
    private let onReasoning: (String) -> Void
    private let onComplete: (Error?) -> Void
    /// 按 index 累积的工具调用（流式分片）
    private var toolParts: [Int: ToolCall] = [:]

    /// 本轮结束后模型请求调用的工具
    var toolCalls: [ToolCall] {
        toolParts.keys.sorted().compactMap { toolParts[$0] }.filter { !$0.name.isEmpty }.enumerated().map { i, c in
            var c = c
            if c.id.isEmpty { c.id = "call_\(i)_\(Int(Date().timeIntervalSince1970))" }
            return c
        }
    }

    init(onDelta: @escaping (String) -> Void, onReasoning: @escaping (String) -> Void = { _ in }, onComplete: @escaping (Error?) -> Void) {
        self.onDelta = onDelta
        self.onReasoning = onReasoning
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

    func start(apiMessages: [[String: Any]], tools: [[String: Any]]?, provider: AIProvider?, temperature: Double, maxTokens: Int? = nil, effort: String = "") {
        guard let provider, provider.configured else { finish(AIError.notConfigured); return }
        guard let url = AIStreamTask.endpoint(from: provider.baseURL) else { finish(AIError.badURL); return }
        do {
            start(request: try Self.chatRequest(url: url, apiMessages: apiMessages, tools: tools,
                                                provider: provider, temperature: temperature,
                                                maxTokens: maxTokens, effort: effort))
        } catch { finish(error) }
    }

    static func chatRequest(url: URL, apiMessages: [[String: Any]], tools: [[String: Any]]?,
                            provider: AIProvider, temperature: Double, maxTokens: Int?, effort: String) throws -> URLRequest {

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 120
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        let key = provider.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        if url.host?.contains("anthropic.com") == true {
            req.setValue(key, forHTTPHeaderField: "x-api-key")
            req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        }

        var body: [String: Any] = [
            "model": provider.model.trimmingCharacters(in: .whitespacesAndNewlines),
            "stream": true,
            "messages": apiMessages
        ]
        if effort.isEmpty {
            body["temperature"] = temperature
            if let m = maxTokens { body["max_tokens"] = m }
        } else {
            body["reasoning_effort"] = effort
            if maxTokens != nil { body[url.host == "api.openai.com" ? "max_completion_tokens" : "max_tokens"] = 8192 }
        }
        if let t = tools, !t.isEmpty {
            body["tools"] = t
            body["tool_choice"] = "auto"
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: body, options: [.withoutEscapingSlashes])
        return req
    }

    func start(request req: URLRequest, image: Bool = false) {
        imageRequest = image
        let config = image ? URLSessionConfiguration.ephemeral : URLSessionConfiguration.default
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

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        // Never forward the selection or native x-api-key to a redirected endpoint.
        completionHandler(imageRequest ? nil : request)
    }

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
                   let msg = choices.first?["message"] as? [String: Any] {
                    if let r = msg["reasoning_content"] as? String, !r.isEmpty { emitReasoning(r) }
                    if let calls = msg["tool_calls"] as? [[String: Any]] { collectToolCalls(calls) }
                    if let content = msg["content"] as? String, !content.isEmpty { emit(content) }
                } else if imageRequest, let answer = InkChannel.visibleText(obj), !answer.isEmpty {
                    emit(answer)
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
        if imageRequest {
            if obj["type"] as? String == "error" || obj["error"] != nil {
                finish(AIError.http(statusCode, AIStreamTask.errorMessage(from: data)))
                return
            }
            if let answer = InkChannel.visibleText(obj), !answer.isEmpty { emit(answer); return }
        }
        if let choices = obj["choices"] as? [[String: Any]], let first = choices.first {
            let delta = (first["delta"] as? [String: Any]) ?? (first["message"] as? [String: Any]) ?? [:]
            if let r = (delta["reasoning_content"] as? String) ?? (delta["reasoning"] as? String), !r.isEmpty {
                emitReasoning(r)
            }
            if let calls = delta["tool_calls"] as? [[String: Any]] { collectToolCalls(calls) }
            if let content = delta["content"] as? String, !content.isEmpty { emit(content) }
        }
    }

    private func collectToolCalls(_ calls: [[String: Any]]) {
        receivedDelta = true
        for (n, c) in calls.enumerated() {
            let idx = (c["index"] as? Int) ?? n
            var part = toolParts[idx] ?? ToolCall(id: "", name: "", arguments: "")
            if let id = c["id"] as? String, !id.isEmpty { part.id = id }
            if let f = c["function"] as? [String: Any] {
                if let name = f["name"] as? String, !name.isEmpty { part.name = name }
                if let a = f["arguments"] as? String { part.arguments += a }
                else if let a = f["arguments"], JSONSerialization.isValidJSONObject(a),
                        let d = try? JSONSerialization.data(withJSONObject: a) {
                    part.arguments += String(decoding: d, as: UTF8.self)
                }
            }
            toolParts[idx] = part
        }
    }

    private func emitReasoning(_ text: String) {
        receivedDelta = true
        DispatchQueue.main.async { [weak self] in
            guard let self = self, !self.finished else { return }
            self.onReasoning(text)
        }
    }

    private func emit(_ text: String) {
        receivedDelta = true
        DispatchQueue.main.async { [weak self] in
            guard let self = self, !self.finished else { return }
            let visible = self.answerFilter.push(text)
            if !visible.isEmpty { self.onDelta(visible) }
        }
    }

    private func finish(_ error: Error?) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self, !self.finished else { return }
            let tail = self.answerFilter.push("", final: true)
            if !tail.isEmpty { self.onDelta(tail) }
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
    private var studyID = UUID().uuidString
    /// 非题目讲解（如考试分析）的结果缓存回调
    private var onCache: ((String?) -> Void)?
    private var runToken = UUID()
    private var toolRounds = 0
    private var toolsUnsupported = false
    private let settings = SettingsStore.shared
    private let store = QuizStore.shared

    var visibleMessages: [ChatMessage] { messages.filter { !$0.hidden && $0.role != "system" } }

    /// 打开讲解：有缓存直接展示，否则请求
    func begin(question: Question, ref: QRef, userAnswer: [String]?, logID: String? = nil) {
        guard messages.isEmpty else { return }
        self.ref = ref
        if let logID { studyID = logID }
        messages = [
            ChatMessage(role: "system", content: settings.aiSystemPrompt, hidden: true),
            ChatMessage(role: "user", content: AIChatModel.prompt(for: question, userAnswer: userAnswer), hidden: true)
        ]
        if let cached = store.cachedAI(ref).map(AnswerFilter.visible), !cached.isEmpty {
            store.recordAI("cache", ref: ref, logID: studyID)
            messages.append(ChatMessage(role: "assistant", content: cached))
        } else {
            store.recordAI("ask", ref: ref, logID: studyID)
            run()
        }
    }

    /// 自定义对话（考试分析等）：cached 不为空时直接展示
    func beginCustom(prompt: String, cached: String?, onCache: @escaping (String?) -> Void) {
        guard messages.isEmpty else { return }
        self.ref = nil
        self.onCache = onCache
        messages = [
            ChatMessage(role: "system", content: settings.aiSystemPrompt, hidden: true),
            ChatMessage(role: "user", content: prompt, hidden: true)
        ]
        if let c = cached.map(AnswerFilter.visible), !c.isEmpty {
            messages.append(ChatMessage(role: "assistant", content: c))
        } else {
            run()
        }
    }

    func regenerate() {
        guard !isStreaming else { return }
        if let ref { store.recordAI("retry", ref: ref, logID: studyID) }
        // 保留系统提示和第一条题目消息
        messages = Array(messages.prefix(2))
        if let r = ref { store.setCachedAI(nil, for: r) } else { onCache?(nil) }
        run()
    }

    func ask(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !isStreaming else { return }
        if let ref { store.recordAI("follow", ref: ref, logID: studyID) }
        messages.append(ChatMessage(role: "user", content: t))
        run()
    }

    func stop() {
        runToken = UUID()
        task?.cancel()
        task = nil
        isStreaming = false
        messages.removeAll { $0.role == "assistant" && !$0.hidden && $0.content.isEmpty && $0.activities.isEmpty && $0.reasoning.isEmpty }
    }

    var firstAnswer: String? {
        messages.first(where: { $0.role == "assistant" && !$0.hidden })?.content
    }

    /// 发送给模型的系统提示：用户自定义提示 + 格式约定 + 联网说明
    private func systemContent(tools: Bool) -> String {
        var s = settings.aiSystemPrompt
        s += "\n\n输出格式：使用 Markdown；数学公式用 LaTeX，行内公式写在 $...$ 中，独立公式写在 $$...$$ 中；对比类内容可使用 Markdown 表格；代码放在代码块中。"
        if tools {
            s += "\n\n今天是 \(AITools.today())。你可以调用 web_search 联网搜索、fetch_page 阅读网页。题目涉及较新的时事、政策、会议精神、法规或数据，或你不确定答案依据时，请先搜索核实再作答，并在回答末尾用「参考来源」列出所用链接（Markdown 链接格式）；常识性内容不必搜索。"
        }
        return s
    }

    private func index(of id: UUID) -> Int? { messages.firstIndex(where: { $0.id == id }) }

    private var requestProvider: AIProvider?

    private func run() {
        if requestProvider != settings.providers.active { toolsUnsupported = false }
        requestProvider = settings.providers.active
        errorText = nil
        isStreaming = true
        toolRounds = 0
        runToken = UUID()
        let isFirstAnswer = !messages.contains { $0.role == "assistant" && !$0.hidden }
        messages.append(ChatMessage(role: "assistant", content: ""))
        round(assistantID: messages[messages.count - 1].id, isFirstAnswer: isFirstAnswer, token: runToken)
    }

    private func round(assistantID: UUID, isFirstAnswer: Bool, token: UUID, allowTools: Bool = true) {
        guard token == runToken, let ai = index(of: assistantID) else { return }
        let useTools = allowTools && !toolsUnsupported && WebSearch.isAvailable(settings) && toolRounds < 4
        var api = messages[..<ai].map { $0.apiDict }
        if let first = api.first, (first["role"] as? String) == "system" {
            api[0]["content"] = systemContent(tools: useTools)
        }
        var roundText = ""
        var roundReasoning = ""

        var holder: AIStreamTask?
        let t = AIStreamTask(onDelta: { [weak self] delta in
            guard let self = self, token == self.runToken, let i = self.index(of: assistantID) else { return }
            roundText += delta
            self.messages[i].content += delta
        }, onReasoning: { [weak self] r in
            guard let self = self, token == self.runToken else { return }
            if useTools { roundReasoning += r }
        }, onComplete: { [weak self] error in
            guard let self = self, token == self.runToken else { return }
            let calls = holder?.toolCalls ?? []
            holder = nil
            if let e = error {
                // 部分接口不支持 tools 参数：去掉工具重试一次
                if useTools, roundText.isEmpty, let ae = e as? AIError, case .http(let code, _) = ae, [400, 404, 422, 500, 501].contains(code) {
                    self.toolsUnsupported = true
                    self.round(assistantID: assistantID, isFirstAnswer: isFirstAnswer, token: token, allowTools: false)
                    return
                }
                self.finish(assistantID: assistantID, isFirstAnswer: isFirstAnswer, error: e)
                return
            }
            if useTools, !calls.isEmpty {
                self.toolRounds += 1
                self.runTools(calls, text: roundText, reasoning: roundReasoning,
                              assistantID: assistantID, isFirstAnswer: isFirstAnswer, token: token)
                return
            }
            self.finish(assistantID: assistantID, isFirstAnswer: isFirstAnswer, error: nil)
        })
        holder = t
        task = t
        t.start(apiMessages: api, tools: useTools ? AITools.definitions : nil,
                provider: requestProvider, temperature: settings.aiTemperature, effort: settings.teacherEffort)
    }

    private func runTools(_ calls: [ToolCall], text: String, reasoning: String,
                          assistantID: UUID, isFirstAnswer: Bool, token: UUID) {
        guard let ai = index(of: assistantID) else { return }
        var call = ChatMessage(role: "assistant", content: text, hidden: true)
        call.toolCalls = calls
        call.reasoning = reasoning
        messages.insert(call, at: ai)

        var results = [String](repeating: "", count: calls.count)
        var remaining = calls.count
        for (n, c) in calls.enumerated() {
            AITools.execute(c, settings: settings, start: { [weak self] act in
                guard let self = self, token == self.runToken, let i = self.index(of: assistantID) else { return }
                self.messages[i].activities.append(act)
            }, update: { [weak self] act in
                guard let self = self, token == self.runToken, let i = self.index(of: assistantID),
                      let k = self.messages[i].activities.firstIndex(where: { $0.id == act.id }) else { return }
                self.messages[i].activities[k] = act
            }, completion: { [weak self] result in
                guard let self = self, token == self.runToken else { return }
                results[n] = result
                remaining -= 1
                guard remaining == 0, let ai = self.index(of: assistantID) else { return }
                for (k, c) in calls.enumerated() {
                    var m = ChatMessage(role: "tool", content: results[k], hidden: true)
                    m.toolCallId = c.id
                    self.messages.insert(m, at: ai + k)
                }
                self.round(assistantID: assistantID, isFirstAnswer: isFirstAnswer, token: token)
            })
        }
    }

    private func finish(assistantID: UUID, isFirstAnswer: Bool, error: Error?) {
        isStreaming = false
        task = nil
        guard let i = index(of: assistantID) else { return }
        if let e = error {
            errorText = e.localizedDescription
            if messages[i].content.isEmpty && messages[i].activities.isEmpty { messages.remove(at: i) }
        } else if messages[i].content.isEmpty {
            errorText = AIError.empty.localizedDescription
            if messages[i].activities.isEmpty { messages.remove(at: i) }
        } else if isFirstAnswer {
            if let r = ref { store.setCachedAI(messages[i].content, for: r) } else { onCache?(messages[i].content) }
        }
    }

    static func prompt(for q: Question, userAnswer: [String]?) -> String {
        if q.type.isSubjective {
            var s = "请讲解下面这道\(q.type.title)。\n\n【题目】\n\(q.stem)\n"
            s += q.answer.isEmpty ? "\n（题库没有提供参考答案，请先给出准确、完整的答案）\n" : "\n【参考答案】\n\(q.answerDisplay)\n"
            if let e = q.explanation, !e.isEmpty { s += "【参考解析】\(e)\n" }
            return s + "\n请用 Markdown 按以下结构输出，总字数控制在 500 字以内：\n### 考点\n### 答案要点\n### 解析\n### 记忆技巧"
        }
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
    static func testConnection(provider: AIProvider, completion: @escaping (Result<String, Error>) -> Void) {
        var reply = ""
        var holder: AIStreamTask?
        holder = AIStreamTask(onDelta: { reply += $0 }, onComplete: { error in
            if let e = error { completion(.failure(e)) } else { completion(.success(reply)) }
            holder = nil
        })
        holder?.start(apiMessages: [ChatMessage(role: "user", content: "请只回复：连接成功").apiDict],
                      tools: nil, provider: provider, temperature: SettingsStore.shared.aiTemperature, maxTokens: 20)
    }
}
