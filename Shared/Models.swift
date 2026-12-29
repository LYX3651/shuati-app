import Foundation

// MARK: - 题目模型

enum QuestionType: String, Codable, CaseIterable {
    case single
    case multiple
    case judge
    case fill
    case essay

    /// 主观题：无法自动判分，按背题方式练习
    var isSubjective: Bool { self == .fill || self == .essay }

    var title: String {
        switch self {
        case .single: return "单选题"
        case .multiple: return "多选题"
        case .judge: return "判断题"
        case .fill: return "填空题"
        case .essay: return "简答题"
        }
    }

    var shortTitle: String {
        switch self {
        case .single: return "单选"
        case .multiple: return "多选"
        case .judge: return "判断"
        case .fill: return "填空"
        case .essay: return "简答"
        }
    }
}

struct QOption: Codable, Hashable, Identifiable {
    var key: String
    var text: String
    var id: String { key }
}

struct Question: Codable, Hashable, Identifiable {
    var id: String
    var type: QuestionType
    var stem: String
    var options: [QOption]
    var answer: [String]
    var explanation: String?
    var chapter: String?
    var image: String?
    var topic: String? = nil

    /// 正确答案的展示文字，例如 "AC" 或 "正确"
    var answerDisplay: String {
        if type == .essay { return answer.joined(separator: "\n") }
        if type == .fill {
            return answer.count > 1 ? answer.enumerated().map { "(\($0.offset + 1)) \($0.element)" }.joined(separator: "\n") : (answer.first ?? "")
        }
        if type == .judge {
            let texts = options.filter { answer.contains($0.key) }.map { $0.text }
            if !texts.isEmpty { return texts.joined(separator: "、") }
        }
        return answer.sorted().joined()
    }

    func display(for keys: [String]) -> String {
        if keys.isEmpty { return "未作答" }
        if type == .judge {
            let texts = options.filter { keys.contains($0.key) }.map { $0.text }
            if !texts.isEmpty { return texts.joined(separator: "、") }
        }
        return keys.sorted().joined()
    }

    func isCorrect(_ keys: [String]) -> Bool {
        Set(keys) == Set(answer)
    }

    /// 主观题参考答案（缺失时给出提示）
    var referenceAnswer: String {
        let a = answerDisplay
        return a.isEmpty ? "题库没有提供参考答案，可以使用 AI 讲解" : a
    }
}

struct QuestionBank: Codable, Identifiable, Hashable {
    var id: String
    var title: String
    var subtitle: String?
    var importedAt: Date?
    var questions: [Question]
    // Missing on legacy banks and backups. Only an explicit JSON true opts in.
    var requiresCalculation: Bool? = nil

    var chapters: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for q in questions {
            if let c = q.chapter, !c.isEmpty, !seen.contains(c) {
                seen.insert(c)
                result.append(c)
            }
        }
        return result
    }

    static func == (lhs: QuestionBank, rhs: QuestionBank) -> Bool {
        lhs.id == rhs.id && lhs.questions.count == rhs.questions.count && lhs.title == rhs.title
            && lhs.requiresCalculation == rhs.requiresCalculation
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

/// 题目引用：题库 + 题目 id
struct QRef: Hashable, Codable, Identifiable {
    var bankId: String
    var questionId: String

    var key: String { bankId + "::" + questionId }
    var id: String { key }

    init(bankId: String, questionId: String) {
        self.bankId = bankId
        self.questionId = questionId
    }

    init?(key: String) {
        guard let range = key.range(of: "::") else { return nil }
        bankId = String(key[key.startIndex..<range.lowerBound])
        questionId = String(key[range.upperBound...])
    }
}

// MARK: - 用户数据

struct AnswerRecord: Codable {
    var selected: [String]
    var correct: Bool
    var date: Date
    var attempts: Int
    var correctCount: Int
    var memory: MemorySlot? = nil
}

struct WrongEntry: Codable {
    var wrongCount: Int
    var streak: Int
    var lastWrong: Date
    var lastSelected: [String]
}

struct UserData: Codable {
    var studyLog: [StudyLogEntry] = []
    var records: [String: AnswerRecord] = [:]
    var wrong: [String: WrongEntry] = [:]
    var favorites: [String: Date] = [:]
    var aiCache: [String: String] = [:]
    var sequence: [String: Int] = [:]
    var daily: [String: Int] = [:]
    var dailyCorrect: [String: Int] = [:]
    /// 每日学习时长（毫秒），包括答题、考试、背题和研读 PDF 的前台时间，key 格式同 daily
    var studyMs: [String: Int64] = [:]

    var totalStudyMs: Int64 { studyMs.values.reduce(0, +) }

    /// 计时器每段最多 6 小时。跨午夜时，只将零点后的部分计入新的一天。
    mutating func addStudyTime(_ ms: Int64, endingAt end: Date) {
        guard ms > 0 else { return }
        let midnight = Calendar.current.startOfDay(for: end)
        let today = min(ms, Int64((end.timeIntervalSince(midnight) * 1000).rounded()))
        if today > 0 { studyMs[QuizStore.dayKey(end), default: 0] += today }
        if ms > today {
            let previous = midnight.addingTimeInterval(-1)
            studyMs[QuizStore.dayKey(previous), default: 0] += ms - today
        }
    }

    init() {}

    enum CodingKeys: String, CodingKey {
        case records, wrong, favorites, aiCache, sequence, daily, dailyCorrect, studyLog, studyMs
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        studyLog = (try? c.decodeIfPresent([StudyLogEntry].self, forKey: .studyLog)) ?? []
        records = (try? c.decodeIfPresent([String: AnswerRecord].self, forKey: .records)) ?? [:]
        wrong = (try? c.decodeIfPresent([String: WrongEntry].self, forKey: .wrong)) ?? [:]
        favorites = (try? c.decodeIfPresent([String: Date].self, forKey: .favorites)) ?? [:]
        aiCache = (try? c.decodeIfPresent([String: String].self, forKey: .aiCache)) ?? [:]
        sequence = (try? c.decodeIfPresent([String: Int].self, forKey: .sequence)) ?? [:]
        daily = (try? c.decodeIfPresent([String: Int].self, forKey: .daily)) ?? [:]
        dailyCorrect = (try? c.decodeIfPresent([String: Int].self, forKey: .dailyCorrect)) ?? [:]
        // 0.3.7 的 dailyStudyMinutes / totalStudyMinutes 单位混乱，不再读取；首次升级时按使用日志里的思考时长估算历史
        studyMs = (try? c.decodeIfPresent([String: Int64].self, forKey: .studyMs)) ?? UserData.estimatedStudyTime(studyLog)
    }

    static func estimatedStudyTime(_ log: [StudyLogEntry]) -> [String: Int64] {
        var result: [String: Int64] = [:]
        for e in log where e.durationMs > 0 {
            let c = Calendar.current.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: Double(e.at) / 1000))
            let key = String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
            result[key, default: 0] += e.durationMs
        }
        return result
    }
}

/// 错题本 / 收藏按题库分组后的一项
struct BankGroup: Identifiable, Hashable {
    var bankId: String
    var title: String
    var count: Int
    var id: String { bankId }
}

struct BankStats {
    var total: Int
    var answered: Int
    var correct: Int
    var wrongBook: Int
    var favorites: Int

    var accuracy: Double { answered == 0 ? 0 : Double(correct) / Double(answered) }
    var progress: Double { total == 0 ? 0 : Double(answered) / Double(total) }
}

enum QuizMode: Equatable {
    case sequential
    case random
    case chapter(String)
    case byType(QuestionType)
    case wrong
    case randomWrong
    case favorites
    case memory
    case custom

    var title: String {
        switch self {
        case .sequential: return "顺序练习"
        case .random: return "随机练习"
        case .chapter(let c): return c
        case .byType(let type): return type.title + "专项"
        case .wrong: return "错题练习"
        case .randomWrong: return "错题随机练习"
        case .favorites: return "收藏练习"
        case .memory: return "记忆复习"
        case .custom: return "专项练习"
        }
    }
}

enum OptionState: Equatable {
    case normal
    case selected
    case correct
    case wrong
    case missed
}

struct ImportNotice: Identifiable, Equatable {
    let id = UUID()
    var success: Bool
    var title: String
    var message: String
}
