import Foundation

/// 宽松的题库 JSON 解析器：兼容多种字段命名与答案写法
enum BankParser {

    enum ParseError: LocalizedError {
        case invalidJSON
        case noQuestions

        var errorDescription: String? {
            switch self {
            case .invalidJSON: return "题库文件不是有效的 JSON"
            case .noQuestions: return "题库中没有可识别的题目"
            }
        }
    }

    static func parse(data: Data, fallbackTitle: String) throws -> QuestionBank {
        // 优先尝试本应用的标准格式
        if let bank = try? makeDecoder().decode(QuestionBank.self, from: data), !bank.questions.isEmpty {
            return bank
        }
        guard let obj = try? JSONSerialization.jsonObject(with: data, options: [.allowFragments]) else {
            throw ParseError.invalidJSON
        }
        var title = fallbackTitle
        var subtitle: String?
        var id: String?
        var requiresCalculation: Bool?
        var rawQuestions: [Any] = []

        if let dict = obj as? [String: Any] {
            title = string(dict, ["title", "name", "标题", "题库名称"]) ?? fallbackTitle
            subtitle = string(dict, ["subtitle", "description", "desc", "说明"])
            id = string(dict, ["id", "bankId", "bank_id"])
            // JSONSerialization bridges both 1 and true to NSNumber.
            if isBool(dict["requiresCalculation"]) {
                requiresCalculation = dict["requiresCalculation"] as? Bool
            }
            for k in ["questions", "items", "data", "list", "题目"] {
                if let arr = dict[k] as? [Any] { rawQuestions = arr; break }
            }
        } else if let arr = obj as? [Any] {
            rawQuestions = arr
        }

        var questions: [Question] = []
        var usedIds = Set<String>()
        for (i, raw) in rawQuestions.enumerated() {
            guard let d = raw as? [String: Any], var q = parseQuestion(d, index: i) else { continue }
            if usedIds.contains(q.id) { q.id = q.id + "_\(i + 1)" }
            usedIds.insert(q.id)
            questions.append(q)
        }
        if questions.isEmpty { throw ParseError.noQuestions }

        let bankId = sanitize(id ?? title)
        return QuestionBank(id: bankId.isEmpty ? UUID().uuidString : bankId,
                            title: title,
                            subtitle: subtitle,
                            importedAt: Date(),
                            questions: questions,
                            requiresCalculation: requiresCalculation)
    }

    static func makeDecoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    static func makeEncoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }

    static func sanitize(_ s: String) -> String {
        let bad = CharacterSet(charactersIn: "/\\:*?\"<>|\n\r\t")
        let parts = s.components(separatedBy: bad)
        return parts.joined(separator: "_").trimmingCharacters(in: .whitespaces)
    }

    // MARK: - 单题

    static func parseQuestion(_ d: [String: Any], index: Int) -> Question? {
        guard let stem = string(d, ["stem", "question", "title", "content", "题干", "题目"]),
              !stem.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }

        let id = string(d, ["id", "qid", "no", "number", "序号"]) ?? "q\(index + 1)"
        var options = parseOptions(d["options"] ?? d["choices"] ?? d["选项"])
        let rawAnswer = d["answer"] ?? d["answers"] ?? d["correct"] ?? d["答案"] ?? d["参考答案"]
        let typeString = string(d, ["type", "kind", "题型"])?.lowercased() ?? ""

        var type: QuestionType
        if ["multiple", "multi", "多选", "多选题", "checkbox", "mcq_multi"].contains(where: { typeString.contains($0) }) {
            type = .multiple
        } else if ["judge", "判断", "truefalse", "true_false", "tf", "bool"].contains(where: { typeString.contains($0) }) {
            type = .judge
        } else if ["single", "单选", "radio"].contains(where: { typeString.contains($0) }) {
            type = .single
        } else if ["fill", "blank", "填空", "completion"].contains(where: { typeString.contains($0) }) {
            type = .fill
        } else if ["essay", "short", "简答", "问答", "论述", "名词解释", "主观", "计算", "案例", "subjective"].contains(where: { typeString.contains($0) }) {
            type = .essay
        } else {
            // 推断题型
            let letters = answerLetters(rawAnswer)
            if options.isEmpty && !isBool(rawAnswer) && !isJudgeWord(rawAnswer) {
                type = stem.contains("__") ? .fill : .essay
            } else if options.isEmpty || isJudgeOptions(options) || isBool(rawAnswer) {
                type = .judge
            } else if letters.count > 1 {
                type = .multiple
            } else {
                type = .single
            }
        }

        var answer: [String]
        if type == .judge {
            if options.isEmpty || !isJudgeOptions(options) {
                options = [QOption(key: "A", text: "正确"), QOption(key: "B", text: "错误")]
            }
            answer = [judgeAnswer(rawAnswer, options: options)]
        } else if type.isSubjective {
            options = []
            answer = textAnswers(rawAnswer)
        } else {
            answer = answerLetters(rawAnswer)
            let keys = Set(options.map { $0.key })
            answer = answer.filter { keys.contains($0) }
            if answer.isEmpty { return nil }
            if answer.count > 1 { type = .multiple }
        }

        return Question(id: id,
                        type: type,
                        stem: stem.trimmingCharacters(in: .whitespacesAndNewlines),
                        options: options,
                        answer: type.isSubjective ? answer : answer.sorted(),
                        explanation: string(d, ["explanation", "analysis", "explain", "解析", "答案解析"]),
                        chapter: string(d, ["chapter", "section", "category", "章节", "分类"]),
                        image: string(d, ["image", "img", "picture", "图片"]),
                        topic: string(d, ["topic", "knowledgePoint", "knowledge_point", "知识点", "考点"]))
    }

    /// 填空 / 简答的文字答案：字符串为一条，数组按空的顺序保留
    static func textAnswers(_ raw: Any?) -> [String] {
        let items: [Any]
        if let arr = raw as? [Any] { items = arr } else if let r = raw { items = [r] } else { return [] }
        return items.compactMap { item -> String? in
            if item is NSNull { return nil }
            let t = "\(item)".trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? nil : t
        }
    }

    /// 没有选项时，判断答案是否像判断题（对 / 错 / A / B …）
    static func isJudgeWord(_ raw: Any?) -> Bool {
        guard let r = raw else { return false }
        let s = "\(r)".trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return ["正确", "对", "√", "✓", "是", "true", "t", "yes", "y", "right",
                "错误", "错", "×", "✗", "否", "false", "f", "no", "n", "wrong", "x", "a", "b"].contains(s)
    }

    static func parseOptions(_ raw: Any?) -> [QOption] {
        guard let raw = raw else { return [] }
        var result: [QOption] = []
        if let arr = raw as? [Any] {
            for (i, item) in arr.enumerated() {
                let defaultKey = letter(i)
                if let s = item as? String {
                    let (k, t) = splitOptionPrefix(s)
                    result.append(QOption(key: k ?? defaultKey, text: t))
                } else if let o = item as? [String: Any] {
                    let k = string(o, ["key", "label", "letter", "id"])?.uppercased() ?? defaultKey
                    let t = string(o, ["text", "content", "value", "title"]) ?? ""
                    result.append(QOption(key: k, text: t))
                }
            }
        } else if let dict = raw as? [String: Any] {
            for k in dict.keys.sorted() {
                if let v = dict[k] {
                    result.append(QOption(key: k.uppercased(), text: "\(v)"))
                }
            }
        }
        return result
    }

    static func splitOptionPrefix(_ s: String) -> (String?, String) {
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        let chars = Array(trimmed)
        guard chars.count >= 2, let first = chars.first, first.isASCII, first.isLetter else {
            return (nil, trimmed)
        }
        let seps: Set<Character> = [".", "．", "、", ":", "：", ")", "）", " "]
        if seps.contains(chars[1]) {
            let text = String(chars.dropFirst(2)).trimmingCharacters(in: .whitespaces)
            return (String(first).uppercased(), text)
        }
        return (nil, trimmed)
    }

    static func isJudgeOptions(_ options: [QOption]) -> Bool {
        guard options.count == 2 else { return false }
        let t = options.map { $0.text.trimmingCharacters(in: .whitespaces) }
        let positives = ["正确", "对", "√", "是", "true", "True", "T", "✓"]
        return positives.contains(t[0]) || positives.contains(t[1])
    }

    static func answerLetters(_ raw: Any?) -> [String] {
        guard let raw = raw else { return [] }
        var s = ""
        if let arr = raw as? [Any] {
            s = arr.map { "\($0)" }.joined(separator: ",")
        } else if let str = raw as? String {
            s = str
        } else if let n = raw as? Int {
            // 数字答案：0 -> A
            return [letter(n)]
        } else {
            s = "\(raw)"
        }
        var result: [String] = []
        for ch in s.uppercased() where ch >= "A" && ch <= "Z" {
            let l = String(ch)
            if !result.contains(l) { result.append(l) }
        }
        return result
    }

    static func judgeAnswer(_ raw: Any?, options: [QOption]) -> String {
        let positiveKey = options.first(where: { ["正确", "对", "√", "是", "true", "True", "T", "✓"].contains($0.text) })?.key ?? "A"
        let negativeKey = options.first(where: { $0.key != positiveKey })?.key ?? "B"
        if isBool(raw), let b = raw as? Bool { return b ? positiveKey : negativeKey }
        let s = "\(raw ?? "")".trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = s.lowercased()
        if ["正确", "对", "√", "✓", "是", "true", "t", "yes", "y", "1", "right"].contains(lower) { return positiveKey }
        if ["错误", "错", "×", "✗", "否", "false", "f", "no", "n", "0", "wrong", "x"].contains(lower) { return negativeKey }
        let up = s.uppercased()
        if options.contains(where: { $0.key == up }) { return up }
        return positiveKey
    }

    static func isBool(_ raw: Any?) -> Bool {
        if let n = raw as? NSNumber { return CFGetTypeID(n) == CFBooleanGetTypeID() }
        return false
    }

    static func letter(_ i: Int) -> String {
        let scalars = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        return i >= 0 && i < scalars.count ? String(scalars[i]) : "\(i + 1)"
    }

    static func string(_ d: [String: Any], _ keys: [String]) -> String? {
        for k in keys {
            if let v = d[k] {
                if let s = v as? String {
                    let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !t.isEmpty { return t }
                } else if let n = v as? NSNumber {
                    return n.stringValue
                }
            }
        }
        return nil
    }
}
