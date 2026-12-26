import Foundation
import Combine

// MARK: - 考试配置与记录

struct ExamConfig {
    /// nil 表示全部题库
    var bankId: String?
    var minutes: Int = 8
    var count: Int = 15
    var shuffleOptions = true

    static let minuteRange = 5...10
    /// 根据时长推荐题量（每题约 30 秒）
    static func suggestedCount(minutes: Int) -> Int { minutes * 2 }
}

/// 考试中的一道题：选项可能被打乱并重新编号
struct ExamQuestion: Identifiable {
    let ref: QRef
    /// 展示用的题目（选项已打乱、key 重新编为 A/B/C…）
    let question: Question
    /// 展示 key → 原始 key
    let keyMap: [String: String]
    var id: String { ref.key }

    func originalKeys(_ keys: [String]) -> [String] { keys.map { keyMap[$0] ?? $0 }.sorted() }
}

/// 一次考试中单题的结果（持久化）
struct ExamItem: Codable, Hashable {
    var key: String            // QRef.key
    var chapter: String
    var type: String           // QuestionType.rawValue
    var selected: [String]     // 原始 key
    var correct: Bool
    var seconds: Double
    /// 考试中展示的选项顺序（原始 key），用于回看
    var order: [String]
    var logID: String? = nil

    var ref: QRef? { QRef(key: key) }
    var answered: Bool { !selected.isEmpty }
}

struct ExamRecord: Codable, Identifiable, Hashable {
    var id: String = UUID().uuidString
    var date: Date
    var title: String
    var bankId: String?
    var limitSeconds: Int
    var usedSeconds: Double
    var timedOut: Bool
    var items: [ExamItem]
    var aiAnalysis: String?

    var total: Int { items.count }
    var correctCount: Int { items.filter { $0.correct }.count }
    var answeredCount: Int { items.filter { $0.answered }.count }
    var wrongCount: Int { items.filter { $0.answered && !$0.correct }.count }
    var unansweredCount: Int { total - answeredCount }
    var score: Int { total == 0 ? 0 : Int((Double(correctCount) / Double(total) * 100).rounded()) }
    var accuracy: Double { total == 0 ? 0 : Double(correctCount) / Double(total) }
    var avgSeconds: Double { answeredCount == 0 ? 0 : items.filter { $0.answered }.reduce(0) { $0 + $1.seconds } / Double(answeredCount) }

    var grade: String {
        switch score {
        case 90...: return "优秀"
        case 75..<90: return "良好"
        case 60..<75: return "及格"
        default: return "待加强"
        }
    }

    static func == (l: ExamRecord, r: ExamRecord) -> Bool { l.id == r.id && l.aiAnalysis == r.aiAnalysis }
    func hash(into h: inout Hasher) { h.combine(id) }
}

/// 知识点 / 题型统计
struct ExamGroupStat: Identifiable {
    var name: String
    var total: Int
    var correct: Int
    var seconds: Double
    var id: String { name }
    var accuracy: Double { total == 0 ? 0 : Double(correct) / Double(total) }
    var isWeak: Bool { accuracy < 0.6 || (total >= 2 && correct == 0) }
}

/// 考试报告：由记录计算出的各项数据
struct ExamReport {
    let record: ExamRecord
    let chapters: [ExamGroupStat]   // 由弱到强
    let types: [ExamGroupStat]
    let weak: [ExamGroupStat]
    let slowest: [ExamItem]
    let previousScore: Int?
    let history: [ExamRecord]       // 旧 → 新，最多 10 次

    init(record: ExamRecord, allExams: [ExamRecord]) {
        self.record = record
        func group(_ key: (ExamItem) -> String) -> [ExamGroupStat] {
            var dict: [String: ExamGroupStat] = [:]
            var order: [String] = []
            for it in record.items {
                let k = key(it)
                if dict[k] == nil { dict[k] = ExamGroupStat(name: k, total: 0, correct: 0, seconds: 0); order.append(k) }
                dict[k]!.total += 1
                if it.correct { dict[k]!.correct += 1 }
                dict[k]!.seconds += it.seconds
            }
            return order.compactMap { dict[$0] }
        }
        chapters = group { $0.chapter }.sorted { ($0.accuracy, -$0.total) < ($1.accuracy, -$1.total) }
        types = group { QuestionType(rawValue: $0.type)?.title ?? $0.type }
        weak = chapters.filter { $0.isWeak }
        slowest = record.items.filter { $0.answered }.sorted { $0.seconds > $1.seconds }.prefix(3).map { $0 }
        let older = allExams.filter { $0.date < record.date }.sorted { $0.date < $1.date }
        previousScore = older.last?.score
        history = Array((older + [record]).suffix(10))
    }

    /// 本地规则生成的复习建议（不依赖 AI）
    var suggestions: [String] {
        var s: [String] = []
        let r = record
        if !weak.isEmpty {
            s.append("重点复习：" + weak.prefix(3).map { "「\($0.name)」（正确率 \(Int($0.accuracy * 100))%）" }.joined(separator: "、"))
        }
        if r.wrongCount > 0 { s.append("本次答错 \(r.wrongCount) 题已加入错题本，建议 24 小时内重做一遍，巩固记忆。") }
        if r.unansweredCount > 0 {
            s.append(r.timedOut ? "有 \(r.unansweredCount) 题因时间不足未作答，注意控制单题用时，遇到难题先跳过。"
                                : "有 \(r.unansweredCount) 题未作答，考试中尽量不留空。")
        }
        if let t = types.min(by: { $0.accuracy < $1.accuracy }), types.count > 1, t.accuracy < r.accuracy {
            s.append("「\(t.name)」正确率最低（\(Int(t.accuracy * 100))%），可针对该题型多做练习。")
        }
        if r.avgSeconds > 45 { s.append("平均每题用时 \(Int(r.avgSeconds)) 秒，偏慢，熟练掌握后可提高作答速度。") }
        if let p = previousScore {
            if r.score > p { s.append("比上次提高了 \(r.score - p) 分，继续保持！") }
            else if r.score < p { s.append("比上次下降了 \(p - r.score) 分，建议回顾薄弱知识点后再测。") }
        }
        if s.isEmpty { s.append("各知识点掌握良好，可以增加题量或换一个题库继续挑战。") }
        return s
    }

    /// 交给 AI 分析的提示
    func aiPrompt(store: QuizStore) -> String {
        let r = record
        var s = "下面是我刚完成的一次模拟考试的数据，请帮我分析。\n\n"
        s += "【概况】\(r.title)，共 \(r.total) 题，答对 \(r.correctCount) 题，答错 \(r.wrongCount) 题，未作答 \(r.unansweredCount) 题，得分 \(r.score)/100；"
        s += "限时 \(r.limitSeconds / 60) 分钟，实际用时 \(ExamReport.duration(r.usedSeconds))\(r.timedOut ? "（超时自动交卷）" : "")，平均每题 \(Int(r.avgSeconds)) 秒。\n"
        if history.count > 1 { s += "【历次得分】" + history.map { "\($0.score)" }.joined(separator: " → ") + "\n" }
        s += "\n【各知识点（章节）正确率】\n"
        for c in chapters { s += "- \(c.name)：\(c.correct)/\(c.total)（\(Int(c.accuracy * 100))%），用时 \(Int(c.seconds)) 秒\n" }
        s += "\n【各题型正确率】\n"
        for t in types { s += "- \(t.name)：\(t.correct)/\(t.total)\n" }
        let wrong = r.items.filter { !$0.correct }
        if !wrong.isEmpty {
            s += "\n【错题与未答题】\n"
            for (i, it) in wrong.prefix(20).enumerated() {
                guard let ref = it.ref, let q = store.question(ref) else { continue }
                s += "\(i + 1). [\(it.chapter)·\(q.type.shortTitle)] \(String(q.stem.prefix(120)))\n"
                for o in q.options { s += "   \(o.key). \(String(o.text.prefix(60)))\n" }
                s += "   正确答案：\(q.answerDisplay)；我的答案：\(q.display(for: it.selected))\n"
            }
        }
        s += """

        请用 Markdown 输出以下内容（800 字以内）：
        ### 总体评价
        ### 薄弱知识点
        逐条分析我在哪些知识点上薄弱、错误原因可能是什么（概念混淆、记忆不牢、审题等）。
        ### 建议重点训练
        按优先级列出需要训练的知识点，并给出具体的练习方法。
        ### 复习计划
        给出接下来 3～7 天的复习安排（可以用表格）。
        ### 易错提醒
        结合错题总结需要特别注意的易混点。
        """
        return s
    }

    static func duration(_ seconds: Double) -> String {
        let s = Int(seconds.rounded())
        return s >= 60 ? "\(s / 60) 分 \(s % 60) 秒" : "\(s) 秒"
    }
}

// MARK: - 考试会话

final class ExamSession: ObservableObject, Identifiable {
    let id = UUID()
    let title: String
    let config: ExamConfig
    let questions: [ExamQuestion]
    let startDate = Date()
    let deadline: Date

    @Published var index = 0
    @Published private(set) var answers: [Int: Set<String>] = [:]
    @Published private(set) var record: ExamRecord?

    let clock = StudyClock()
    private var choices: [Int: (at: Int64, ms: Int64)] = [:]

    var count: Int { questions.count }
    var current: ExamQuestion { questions[index] }
    var answeredCount: Int { answers.values.filter { !$0.isEmpty }.count }
    var isFirst: Bool { index == 0 }
    var isLast: Bool { index >= count - 1 }
    var progress: Double { count == 0 ? 0 : Double(index + 1) / Double(count) }
    var finished: Bool { record != nil }

    func isAnswered(_ i: Int) -> Bool { !(answers[i] ?? []).isEmpty }
    func selected(_ i: Int) -> Set<String> { answers[i] ?? [] }

    /// 抽题：按章节分层随机，让知识点覆盖更全面
    init?(config: ExamConfig, store: QuizStore) {
        let pool = store.examPool(bankId: config.bankId)
        guard !pool.isEmpty else { return nil }
        var groups: [String: [QRef]] = [:]
        for r in pool {
            let c = store.question(r)?.chapter?.trimmingCharacters(in: .whitespaces) ?? ""
            groups[c.isEmpty ? "_" : c, default: []].append(r)
        }
        var buckets = groups.values.map { $0.shuffled() }.shuffled()
        var picked: [QRef] = []
        let n = min(max(config.count, 1), pool.count)
        while picked.count < n {
            var progressed = false
            for i in buckets.indices where picked.count < n {
                if let r = buckets[i].popLast() { picked.append(r); progressed = true }
            }
            if !progressed { break }
            buckets.removeAll { $0.isEmpty }
        }
        picked.shuffle()

        let prepared: [ExamQuestion] = picked.compactMap { ref in
            guard let q = store.question(ref) else { return nil }
            return ExamSession.prepare(q, ref: ref, shuffle: config.shuffleOptions)
        }
        guard !prepared.isEmpty else { return nil }
        questions = prepared
        self.config = config
        let bankTitle = config.bankId.flatMap { store.bank($0)?.title } ?? "全部题库"
        title = "\(bankTitle) · 模拟考试"
        deadline = startDate.addingTimeInterval(TimeInterval(config.minutes * 60))
    }

    /// 打乱选项并重新编号（判断题保持原顺序）
    static func prepare(_ q: Question, ref: QRef, shuffle: Bool, requireChange: Bool = false) -> ExamQuestion {
        guard shuffle, q.type != .judge, q.options.count > 1 else {
            return ExamQuestion(ref: ref, question: q, keyMap: Dictionary(uniqueKeysWithValues: q.options.map { ($0.key, $0.key) }))
        }
        let letters = (0..<q.options.count).map { String(UnicodeScalar(UInt8(65 + min($0, 25)))) }
        var shuffled = q.options.shuffled()
        if requireChange && shuffled.map(\.key) == q.options.map(\.key) {
            shuffled.swapAt(0, 1)
        }
        var map: [String: String] = [:]
        var reverse: [String: String] = [:]
        var opts: [QOption] = []
        for (i, o) in shuffled.enumerated() {
            map[letters[i]] = o.key
            reverse[o.key] = letters[i]
            opts.append(QOption(key: letters[i], text: o.text))
        }
        var nq = q
        nq.options = opts
        nq.answer = q.answer.compactMap { reverse[$0] }.sorted()
        return ExamQuestion(ref: ref, question: nq, keyMap: map)
    }

    func remaining(at date: Date = Date()) -> TimeInterval { max(0, deadline.timeIntervalSince(date)) }

    /// 选择选项；返回 true 表示单选/判断已作答（可自动跳到下一题）
    @discardableResult
    func tap(_ key: String) -> Bool {
        guard !finished else { return false }
        choices[index] = (StudyLogEntry.now, clock.elapsed(index))
        var s = answers[index] ?? []
        if current.question.type == .multiple {
            if s.contains(key) { s.remove(key) } else { s.insert(key) }
            answers[index] = s
            return false
        }
        answers[index] = [key]
        return true
    }

    func go(_ i: Int) {
        guard i >= 0, i < count else { return }
        index = i
    }

    /// 交卷：评分、写入做题记录与错题本、保存考试记录
    @discardableResult
    func submit(store: QuizStore, timedOut: Bool = false) -> ExamRecord {
        if let r = record { return r }
        let now = Date()
        var items: [ExamItem] = []
        var results: [StudyAction] = []
        for (i, eq) in questions.enumerated() {
            let sel = Array(answers[i] ?? []).sorted()
            let orig = eq.originalKeys(sel)
            let ok = !sel.isEmpty && Set(sel) == Set(eq.question.answer)
            let chapter = eq.question.chapter?.trimmingCharacters(in: .whitespaces) ?? ""
            let choice = sel.isEmpty ? nil : choices[i]
            let duration = choice?.ms ?? clock.elapsed(i)
            let logID = clock.logID(i)
            items.append(ExamItem(key: eq.ref.key, chapter: chapter.isEmpty ? "未分类" : chapter, type: eq.question.type.rawValue,
                                  selected: orig, correct: ok, seconds: Double(duration) / 1000,
                                  order: eq.question.options.map { eq.keyMap[$0.key] ?? $0.key }, logID: logID))
            results.append(StudyAction(id: logID, ref: eq.ref, question: eq.question, mode: "模拟考试",
                selected: orig, displayed: sel, correct: sel.isEmpty ? nil : ok,
                at: choice?.at ?? StudyLogEntry.now, durationMs: duration, ungraded: "skip"))
        }
        store.recordStudy(results)
        let r = ExamRecord(date: startDate, title: title, bankId: config.bankId, limitSeconds: config.minutes * 60,
                           usedSeconds: min(now.timeIntervalSince(startDate), Double(config.minutes * 60)),
                           timedOut: timedOut, items: items)
        store.addExam(r)
        record = r
        return r
    }
}

// MARK: - 存储

extension QuizStore {
    /// 可用于考试的题目：填空、简答无法自动判分，不参与抽题
    func examPool(bankId: String?) -> [QRef] {
        let list = bankId.map { id in banks.filter { $0.id == id } } ?? banks
        return list.flatMap { b in
            b.questions.filter { !$0.type.isSubjective }.map { QRef(bankId: b.id, questionId: $0.id) }
        }
    }

    func examPoolCount(bankId: String?) -> Int {
        let list = bankId.map { id in banks.filter { $0.id == id } } ?? banks
        return list.reduce(0) { n, b in n + b.questions.reduce(0) { $0 + ($1.type.isSubjective ? 0 : 1) } }
    }

    var examsURL: URL { documentsURL.appendingPathComponent("exams.json") }

    func loadExams() {
        guard let data = try? Data(contentsOf: examsURL),
              let list = try? BankParser.makeDecoder().decode([ExamRecord].self, from: data) else { return }
        exams = list.sorted { $0.date > $1.date }
    }

    func saveExams() {
        let snapshot = exams
        let url = examsURL
        DispatchQueue.global(qos: .utility).async {
            if let data = try? BankParser.makeEncoder().encode(snapshot) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }

    func addExam(_ r: ExamRecord) {
        exams.insert(r, at: 0)
        if exams.count > 200 { exams.removeLast(exams.count - 200) }
        saveExams()
    }

    func deleteExam(_ id: String) {
        exams.removeAll { $0.id == id }
        saveExams()
    }

    func clearExams() {
        exams = []
        saveExams()
    }

    func setExamAnalysis(_ text: String?, id: String) {
        guard let i = exams.firstIndex(where: { $0.id == id }) else { return }
        exams[i].aiAnalysis = text
        saveExams()
    }

    func exam(_ id: String) -> ExamRecord? { exams.first { $0.id == id } }

    var examAverage: Int {
        guard !exams.isEmpty else { return 0 }
        return Int((Double(exams.reduce(0) { $0 + $1.score }) / Double(exams.count)).rounded())
    }

    var examBest: Int { exams.map { $0.score }.max() ?? 0 }
}
