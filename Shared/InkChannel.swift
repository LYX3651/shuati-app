import Foundation

/// Scope the choice to a single magic-lasso sheet. Do not change how providers,
/// normal tutor sessions, or other text-only features are configured.
enum InkChannel: String, CaseIterable {
    case messages = "Claude 原生"
    case chat = "OpenAI 兼容"

    static func preferred(for provider: AIProvider?) -> InkChannel {
        guard let p = provider?.trimmed, let base = p.endpointURL else { return .chat }
        let path = base.path.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if path == "messages" || path.hasSuffix("/messages") { return .messages }
        if path.hasSuffix("chat/completions") { return .chat }
        let model = p.model.lowercased()
        // An OpenAI-only gateway may also advertise Claude models. Never guess
        // a new endpoint on an unrelated custom host; allow an explicit override.
        let host = base.host?.lowercased() ?? ""
        if host == "api.anthropic.com" || (host == "api.ikuncode.ai" && model.hasPrefix("claude-")) {
            return .messages
        }
        return .chat
    }

    private func endpoint(_ provider: AIProvider) throws -> URL {
        guard var url = provider.endpointURL else { throw AIError.badURL }
        let path = url.path.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if path == "messages" || path.hasSuffix("/messages") {
            if self == .messages { return url }
            url = url.deletingLastPathComponent()
        } else if path == "chat/completions" || path.hasSuffix("/chat/completions") {
            if self == .chat { return url }
            url = url.deletingLastPathComponent().deletingLastPathComponent()
        }
        if self == .messages {
            if url.path.isEmpty || url.path == "/" { url.appendPathComponent("v1") }
            return url.appendingPathComponent("messages")
        }
        return url.appendingPathComponent("chat").appendingPathComponent("completions")
    }

    /// Only a masked PNG and the explicitly entered question are available here.
    /// A probe uses the same wire path, with no access to the user's selection.
    func request(provider: AIProvider, png: Data, prompt: InkPrompt, question: String,
                 temperature: Double, effort: String, probe: Bool = false) throws -> URLRequest {
        let p = provider.trimmed
        guard p.configured else { throw AIError.notConfigured }
        guard png.starts(with: [137,80,78,71,13,10,26,10]) else { throw AIError.empty }
        let url = try endpoint(p)
        let system = probe ? "严格按要求读图，只回复图中的数字。" : InkPrompt.system
        let instruction = probe ? "请读取附件中的数字，只输出数字；没收到图片就回复 NO_IMAGE。"
            : "请处理随本条消息附上的手写图片。若未收到图片，只回复 NO_IMAGE。\n" + prompt.task(question)
        let encoded = png.base64EncodedString()
        let cap = probe ? 256 : 3200
        switch self {
        case .messages:
            let parts: [[String: Any]] = [
                ["type": "image", "source": ["type": "base64", "media_type": "image/png", "data": encoded]],
                ["type": "text", "text": instruction]
            ]
            let messages: [[String: Any]] = [["role": "user", "content": parts]]
            var body: [String: Any] = [
                "model": p.model, "max_tokens": cap, "stream": true, "system": system,
                "messages": messages
            ]
            if !probe, !effort.isEmpty { body["output_config"] = ["effort": effort] }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = 120
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue("text/event-stream", forHTTPHeaderField: "Accept")
            req.setValue(p.apiKey, forHTTPHeaderField: "x-api-key")
            req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
            req.httpBody = try JSONSerialization.data(withJSONObject: body, options: [.withoutEscapingSlashes])
            return req
        case .chat:
            let parts: [[String: Any]] = [
                ["type": "text", "text": instruction],
                ["type": "image_url", "image_url": ["url": "data:image/png;base64," + encoded]]
            ]
            let messages: [[String: Any]] = [
                ["role": "system", "content": system], ["role": "user", "content": parts]
            ]
            return try AIStreamTask.chatRequest(url: url, apiMessages: messages, tools: nil, provider: p,
                                                temperature: temperature, maxTokens: cap, effort: probe ? "" : effort)
        }
    }

    /// Native Messages can return an SSE event or one completed message.
    /// Deliberately ignore thinking, signatures, tool input and metadata.
    static func visibleText(_ object: [String: Any]) -> String? {
        if let blocks = object["content"] as? [[String: Any]] {
            return blocks.compactMap { block -> String? in
                guard block["type"] as? String == "text" else { return nil }
                return block["text"] as? String
            }.joined(separator: "\n")
        }
        switch object["type"] as? String {
        case "content_block_start":
            guard let block = object["content_block"] as? [String: Any],
                  block["type"] as? String == "text" else { return nil }
            return block["text"] as? String
        case "content_block_delta":
            guard let delta = object["delta"] as? [String: Any],
                  delta["type"] as? String == "text_delta" else { return nil }
            return delta["text"] as? String
        default: return nil
        }
    }

    static func reportsMissingImage(_ reply: String) -> Bool {
        let answer = String(reply.prefix(220)).lowercased()
        if answer.contains("no_image") { return true }
        let missing = ["没收到", "没有收到", "未收到", "没有看到", "看不到", "未提供", "没有图片",
                       "can't see", "cannot see", "no image", "didn't receive", "not attached"]
        return missing.contains(where: { answer.contains($0) }) &&
            ["图片", "图像", "附件", "笔迹", "image", "attachment"].contains(where: { answer.contains($0) })
    }
}
