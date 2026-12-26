import Foundation

/// 联网搜索服务商
enum SearchEngine: String, CaseIterable, Identifiable {
    case bocha, zhipu, tavily, deepseek

    var id: String { rawValue }

    var title: String {
        switch self {
        case .bocha: return "博查 Bocha"
        case .zhipu: return "智谱 Web Search"
        case .tavily: return "Tavily"
        case .deepseek: return "DeepSeek · 搜索与网页抓取"
        }
    }

    var keyHint: String {
        switch self {
        case .bocha: return "在 open.bochaai.com 获取，sk-..."
        case .zhipu: return "在 bigmodel.cn 获取；AI 接口用智谱时可留空"
        case .tavily: return "在 tavily.com 获取，tvly-..."
        case .deepseek: return "DeepSeek 官方 Key · 使用官方 AI 接口可留空"
        }
    }
}

struct SearchResult: Equatable, Hashable {
    var title: String
    var url: String
    var snippet: String
    var site: String?
    var date: String?
}

struct ToolCall: Equatable {
    var id: String
    var name: String
    var arguments: String
}

/// 在界面上展示的工具调用过程
struct ToolActivity: Identifiable, Equatable {
    enum Status: Equatable { case running, done, failed }
    let id = UUID()
    var kind: String          // search / fetch
    var title: String
    var status: Status = .running
    var detail: String = ""
    var sources: [SearchResult] = []
}

enum WebSearch {
    static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"

    static func deepKey(_ settings: SettingsStore) -> String {
        let key = (settings.searchEngine == .deepseek ? settings.searchKey : Keychain.get("searchKey_deepseek") ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !key.isEmpty { return key }
        guard let p = settings.providers.active, let url = p.endpointURL, url.scheme?.lowercased() == "https",
              url.host?.lowercased() == "api.deepseek.com", (url.port ?? 443) == 443 else { return "" }
        return p.trimmed.apiKey
    }

    static func effectiveKey(_ s: SettingsStore) -> String {
        if s.searchEngine == .deepseek { return deepKey(s) }
        let k = s.searchKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !k.isEmpty { return k }
        if s.searchEngine == .zhipu, let provider = s.providers.active,
           let host = provider.endpointURL?.host?.lowercased(), host == "bigmodel.cn" || host.hasSuffix(".bigmodel.cn") {
            return provider.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return ""
    }

    static func isAvailable(_ s: SettingsStore) -> Bool {
        s.webSearchEnabled && !effectiveKey(s).isEmpty
    }

    // MARK: - 搜索

    static func search(_ query: String, settings: SettingsStore, completion: @escaping (Result<[SearchResult], Error>) -> Void) {
        let key = effectiveKey(settings)
        guard !key.isEmpty else { completion(.failure(AIError.http(0, "未配置搜索 Key"))); return }
        var req: URLRequest
        var body: [String: Any]
        switch settings.searchEngine {
        case .deepseek:
            req = URLRequest(url: URL(string: "https://api.deepseek.com/v1/tools/search")!)
            body = ["query": query, "count": 8]
        case .bocha:
            req = URLRequest(url: URL(string: "https://api.bochaai.com/v1/web-search")!)
            body = ["query": query, "summary": true, "count": 8, "freshness": "noLimit"]
        case .zhipu:
            req = URLRequest(url: URL(string: "https://open.bigmodel.cn/api/paas/v4/web_search")!)
            body = ["search_query": String(query.prefix(70)), "search_engine": "search_std", "count": 8, "search_intent": false]
        case .tavily:
            req = URLRequest(url: URL(string: "https://api.tavily.com/search")!)
            body = ["query": query, "max_results": 8, "search_depth": "basic", "include_answer": false]
        }
        req.httpMethod = "POST"
        req.timeoutInterval = 30
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)

        URLSession.shared.dataTask(with: req) { data, resp, err in
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            let result: Result<[SearchResult], Error>
            if let e = err {
                result = .failure(e)
            } else if let d = data, code == 200 {
                result = .success(parse(d))
            } else {
                result = .failure(AIError.http(code, AIStreamTask.errorMessage(from: data ?? Data())))
            }
            DispatchQueue.main.async { completion(result) }
        }.resume()
    }

    /// 兼容多家返回格式：递归寻找包含 url/link 字段的对象数组
    static func parse(_ data: Data) -> [SearchResult] {
        guard let obj = try? JSONSerialization.jsonObject(with: data) else { return [] }
        var out: [SearchResult] = []
        func walk(_ v: Any) {
            if let arr = v as? [[String: Any]], arr.contains(where: { $0["url"] is String || $0["link"] is String }) {
                for d in arr {
                    guard let url = (d["url"] as? String) ?? (d["link"] as? String), url.hasPrefix("http") else { continue }
                    let title = (d["name"] as? String) ?? (d["title"] as? String) ?? url
                    let snippet = ["summary", "content", "snippet"].compactMap { d[$0] as? String }.first { !$0.isEmpty } ?? ""
                    out.append(SearchResult(title: title, url: url, snippet: snippet,
                                            site: (d["siteName"] as? String) ?? (d["media"] as? String) ?? (d["site_name"] as? String),
                                            date: (d["datePublished"] as? String) ?? (d["publish_date"] as? String) ?? (d["date"] as? String)))
                }
                return
            }
            if let dict = v as? [String: Any] {
                for (_, x) in dict where out.isEmpty { walk(x) }
            } else if let arr = v as? [Any] {
                for x in arr where out.isEmpty { walk(x) }
            }
        }
        walk(obj)
        return Array(out.prefix(8))
    }

    // MARK: - 读取网页

    static func fetchPage(_ urlString: String, settings: SettingsStore, completion: @escaping (Result<String, Error>) -> Void) {
        guard let url = URL(string: urlString.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            completion(.failure(AIError.badURL)); return
        }
        if settings.searchEngine == .deepseek {
            let key = deepKey(settings)
            guard !key.isEmpty else { completion(.failure(AIError.http(0, "缺少 DeepSeek Key"))); return }
            var request = URLRequest(url: URL(string: "https://api.deepseek.com/v1/tools/fetch")!)
            request.httpMethod = "POST"
            request.timeoutInterval = 40
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
            request.httpBody = try? JSONEncoder().encode(["url": url.absoluteString])
            URLSession.shared.dataTask(with: request) { data, response, error in
                let result = Result<String, Error> {
                    if let error { throw error }
                    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                    guard status == 200, let data,
                          let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                          let content = object["content"] as? String, !content.isEmpty else {
                        throw AIError.http(status, "DeepSeek 未取得网页正文")
                    }
                    return content
                }
                DispatchQueue.main.async { completion(result) }
            }.resume()
            return
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 20
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("zh-CN,zh;q=0.9,en;q=0.6", forHTTPHeaderField: "Accept-Language")
        URLSession.shared.dataTask(with: req) { data, resp, err in
            let result: Result<String, Error>
            if let e = err {
                result = .failure(e)
            } else if let d = data, let http = resp as? HTTPURLResponse, (200..<400).contains(http.statusCode) {
                result = .success(htmlToText(decode(d, response: http)))
            } else {
                result = .failure(AIError.http((resp as? HTTPURLResponse)?.statusCode ?? 0, "网页无法打开"))
            }
            DispatchQueue.main.async { completion(result) }
        }.resume()
    }

    static func decode(_ data: Data, response: HTTPURLResponse) -> String {
        let ct = (response.value(forHTTPHeaderField: "Content-Type") ?? "").lowercased()
        let head = String(decoding: data.prefix(2048), as: UTF8.self).lowercased()
        if ct.contains("gb") || head.contains("charset=gb") || head.contains("charset=\"gb") {
            let gb = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue))
            if let s = String(data: data, encoding: String.Encoding(rawValue: gb)) { return s }
        }
        return String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
    }

    static func htmlToText(_ html: String) -> String {
        var s = html
        let patterns = [
            "<script[\\s\\S]*?</script>", "<style[\\s\\S]*?</style>", "<noscript[\\s\\S]*?</noscript>",
            "<svg[\\s\\S]*?</svg>", "<!--[\\s\\S]*?-->", "<head[\\s\\S]*?</head>",
            "<nav[\\s\\S]*?</nav>", "<footer[\\s\\S]*?</footer>"
        ]
        for p in patterns { s = s.replacingOccurrences(of: p, with: " ", options: [.regularExpression, .caseInsensitive]) }
        s = s.replacingOccurrences(of: "<(br|/p|/div|/li|/h[1-6]|/tr)[^>]*>", with: "\n", options: [.regularExpression, .caseInsensitive])
        s = s.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        s = decodeEntities(s)
        s = s.replacingOccurrences(of: "[ \\t\\u{00A0}\\u{3000}]+", with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: "\\s*\\n\\s*", with: "\n", options: .regularExpression)
        s = s.replacingOccurrences(of: "\\n{2,}", with: "\n", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func decodeEntities(_ s: String) -> String {
        var r = s
        let map = ["&nbsp;": " ", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&apos;": "'", "&ensp;": " ", "&emsp;": " ", "&mdash;": "—", "&ndash;": "–", "&hellip;": "…", "&ldquo;": "“", "&rdquo;": "”", "&lsquo;": "‘", "&rsquo;": "’", "&middot;": "·"]
        for (k, v) in map { r = r.replacingOccurrences(of: k, with: v) }
        if let re = try? NSRegularExpression(pattern: "&#(x?)([0-9a-fA-F]+);") {
            let ns = r as NSString
            var out = ""
            var last = 0
            for m in re.matches(in: r, range: NSRange(location: 0, length: ns.length)) {
                out += ns.substring(with: NSRange(location: last, length: m.range.location - last))
                let hex = ns.substring(with: m.range(at: 1)) == "x"
                let num = ns.substring(with: m.range(at: 2))
                if let v = UInt32(num, radix: hex ? 16 : 10), let u = Unicode.Scalar(v) { out.append(Character(u)) }
                last = m.range.location + m.range.length
            }
            out += ns.substring(from: last)
            r = out
        }
        return r.replacingOccurrences(of: "&amp;", with: "&")
    }
}

/// 提供给 AI 的工具
enum AITools {
    static var definitions: [[String: Any]] {
        [
            [
                "type": "function",
                "function": [
                    "name": "web_search",
                    "description": "联网搜索。当题目涉及较新的时事、政策、会议精神、法规修订、统计数据，或你对相关知识不确定时调用；常识性内容无需搜索。",
                    "parameters": [
                        "type": "object",
                        "properties": [
                            "query": ["type": "string", "description": "搜索关键词，精炼准确，例如题干中的关键表述"]
                        ],
                        "required": ["query"]
                    ]
                ]
            ],
            [
                "type": "function",
                "function": [
                    "name": "fetch_page",
                    "description": "打开网页读取正文。当搜索摘要信息不足、需要核对原文时使用。",
                    "parameters": [
                        "type": "object",
                        "properties": [
                            "url": ["type": "string", "description": "网页地址（来自搜索结果）"]
                        ],
                        "required": ["url"]
                    ]
                ]
            ]
        ]
    }

    static func argument(_ call: ToolCall, _ name: String) -> String {
        if let d = call.arguments.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
           let v = obj[name] as? String {
            return v
        }
        return call.arguments.trimmingCharacters(in: CharacterSet(charactersIn: "{}\" \n"))
    }

    static func today() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月d日"
        return f.string(from: Date())
    }

    /// 执行工具；update 用于实时刷新界面上的过程卡片，completion 返回给模型的文本
    static func execute(_ call: ToolCall, settings: SettingsStore,
                        start: @escaping (ToolActivity) -> Void,
                        update: @escaping (ToolActivity) -> Void,
                        completion: @escaping (String) -> Void) {
        switch call.name {
        case "web_search":
            let q = argument(call, "query")
            var act = ToolActivity(kind: "search", title: q)
            start(act)
            WebSearch.search(q, settings: settings) { result in
                switch result {
                case .success(let list):
                    act.status = .done
                    act.sources = list
                    act.detail = list.isEmpty ? "没有找到结果" : "找到 \(list.count) 条结果"
                    update(act)
                    if list.isEmpty { completion("没有搜索到与「\(q)」相关的结果。"); return }
                    var s = "搜索「\(q)」的结果（今天是 \(today())）：\n"
                    for (i, r) in list.enumerated() {
                        s += "\n[\(i + 1)] \(r.title)\n链接：\(r.url)\n"
                        if let d = r.date, !d.isEmpty { s += "日期：\(d)\n" }
                        s += "摘要：\(String(r.snippet.prefix(600)))\n"
                    }
                    completion(s)
                case .failure(let e):
                    act.status = .failed
                    act.detail = e.localizedDescription
                    update(act)
                    completion("搜索失败：\(e.localizedDescription)。请根据已有知识作答，并说明未能联网核实。")
                }
            }
        case "fetch_page":
            let u = argument(call, "url")
            var act = ToolActivity(kind: "fetch", title: URL(string: u)?.host ?? u)
            start(act)
            WebSearch.fetchPage(u, settings: settings) { result in
                switch result {
                case .success(let text):
                    act.status = .done
                    act.detail = "已读取 \(min(text.count, 6000)) 字"
                    update(act)
                    completion(text.isEmpty ? "网页没有可读取的正文。" : "网页 \(u) 的正文（节选）：\n" + String(text.prefix(6000)))
                case .failure(let e):
                    act.status = .failed
                    act.detail = e.localizedDescription
                    update(act)
                    completion("网页读取失败：\(e.localizedDescription)")
                }
            }
        default:
            completion("未知工具：\(call.name)")
        }
    }
}
