import Foundation
import Combine

/// 一次练习会话（两个版本界面共用）
final class QuizSession: ObservableObject, Identifiable {
    let id = UUID()
    let clock = StudyClock()
    @Published private var mathRequested = false

    // Mixed practice can change banks on every jump. Keep the user's choice,
    // but never expose the desk or change automatic progression on a plain bank.
    func allowsCalculation(at i: Int) -> Bool {
        refs.indices.contains(i) && store.allowsCalculation(refs[i])
    }

    var allowsCalculation: Bool { allowsCalculation(at: index) }

    var mathMode: Bool {
        get { mathRequested && allowsCalculation }
        set { mathRequested = newValue && allowsCalculation }
    }

    let title: String
    let mode: QuizMode
    let bankId: String?
    let recite: Bool

    @Published private(set) var refs: [QRef]
    @Published private(set) var questions: [Question]
    @Published var index: Int {
        didSet {
            if persistsProgress, mode == .sequential, let b = bankId { store.setSequenceIndex(index, bankId: b) }
        }
    }
    @Published private(set) var pending: [Int: Set<String>] = [:]
    @Published private(set) var results: [Int: Bool] = [:]
    @Published private(set) var answers: [Int: [String]] = [:]
    /// 背题时已点开答案的题
    @Published private(set) var revealed: Set<Int> = []

    private let store: QuizStore
    private var persistsProgress = true
    private let shuffleOptions: Bool
    private var shuffled: [Int: ExamQuestion] = [:]

    // The displayed letters stay stable across page changes. Persist and explain original letters.
    private func prepareOptions() {
        shuffled.removeAll()
        guard shuffleOptions else { return }
        var display = questions
        for (i, q) in questions.enumerated() where (q.type == .single || q.type == .multiple) && (2...26).contains(q.options.count) {
            let item = ExamSession.prepare(q, ref: refs[i], shuffle: true, requireChange: true)
            shuffled[i] = item
            display[i] = item.question
        }
        questions = display
    }

    func originalLabel(_ key: String, at i: Int) -> String? {
        results[i] == false ? shuffled[i]?.keyMap[key] : nil
    }

    var teacherQuestion: Question { store.question(currentRef) ?? current }
    var teacherAnswer: [String]? { answers[index].map { shuffled[index]?.originalKeys($0) ?? $0 } }

    init(store: QuizStore, title: String, mode: QuizMode, bankId: String?, refs: [QRef], startIndex: Int, recite: Bool, shuffleOptions: Bool = false) {
        self.shuffleOptions = shuffleOptions
        self.store = store
        self.title = title
        self.mode = mode
        self.bankId = bankId
        self.recite = recite
        let valid = refs.filter { store.question($0) != nil }
        self.refs = valid
        self.questions = valid.compactMap { store.question($0) }
        self.index = min(max(startIndex, 0), max(valid.count - 1, 0))
        prepareOptions()
    }

    #if DEBUG
    var fixtureStore: QuizStore { store }

    static func mathFixture() -> QuizSession {
        if let name = Demo.name, name.hasPrefix("inline") {
            var bank = Demo.layoutBank
            bank.id = "debug-" + name
            bank.questions[0].explanation = "代入 x=2，得 2²+2×2+1=9。"
            let store = QuizStore(fixtureBanks: [bank])
            let s = QuizSession(store: store, title: bank.title, mode: .custom, bankId: bank.id,
                                refs: store.refs(for: bank.id), startIndex: 0, recite: false)
            if name != "inline" { s.reveal(record: false) }
            s.mathMode = name == "inline1440"
            return s
        }
        let questions = [
            Question(id: "area", type: .single, stem: "曲线 $y=x^2$ 与直线 $y=2x$ 围成的区域面积为（ ）。",
                     options: [QOption(key: "A", text: "1 / 3"), QOption(key: "B", text: "2 / 3"),
                               QOption(key: "C", text: "4 / 3"), QOption(key: "D", text: "8 / 3")],
                     answer: ["C"], explanation: "求出交点后计算 $\\int_0^2(2x-x^2)\\,dx$。", chapter: "定积分", image: nil),
            Question(id: "limit", type: .fill, stem: "求 $\\lim_{x\\to 0} \\frac{\\sin x}{x}$。",
                     options: [], answer: ["1"], explanation: nil, chapter: "极限", image: nil)
        ]
        let bank = QuestionBank(id: Demo.name?.hasPrefix("magic") == true ? "debug-magic" : "debug-math", title: "高等数学", subtitle: nil, importedAt: nil,
                                questions: questions, requiresCalculation: true)
        let store = QuizStore(fixtureBanks: [bank])
        let s = QuizSession(store: store, title: bank.title, mode: .custom, bankId: bank.id,
                            refs: store.refs(for: bank.id), startIndex: 0, recite: false)
        s.mathMode = true
        return s
    }
    #endif

    // MARK: - 当前题

    var count: Int { questions.count }
    var current: Question { questions[index] }
    var currentRef: QRef { refs[index] }
    var isFirst: Bool { index == 0 }
    var isLast: Bool { index >= count - 1 }

    func question(at i: Int) -> Question { questions[i] }
    func ref(at i: Int) -> QRef { refs[i] }

    func isAnswered(_ i: Int) -> Bool { results[i] != nil }
    var currentAnswered: Bool { isAnswered(index) }
    var revealCurrent: Bool { isRevealed(index) }

    /// 该题是否按背题方式练习：手动开启背题模式，或遇到填空题 / 简答题时自动开启
    func isReciting(_ i: Int) -> Bool { recite || questions[i].type.isSubjective }
    var currentReciting: Bool { isReciting(index) }
    /// 答案是否已显示：背题时需点「查看答案」，普通练习作答后显示
    func isRevealed(_ i: Int) -> Bool { isAnswered(i) || revealed.contains(i) }
    func reveal(record: Bool = true) {
        guard !isRevealed(index) else { return }
        revealed.insert(index)
        if record { log([], correct: nil) }
    }

    private func log(_ selected: [String], correct: Bool?) {
        let duration = clock.finish(index)
        store.recordStudy([StudyAction(id: clock.logID(index), ref: currentRef, question: current,
            mode: recite ? "背题 · " + mode.title : mode.title,
            selected: shuffled[index]?.originalKeys(selected) ?? selected, displayed: selected,
            correct: correct, durationMs: duration)])
    }
    var currentResult: Bool? { results[index] }
    var currentPending: Set<String> { pending[index] ?? [] }
    var currentUserAnswer: [String] { answers[index] ?? [] }

    var answeredCount: Int { results.count }
    var correctCount: Int { results.values.filter { $0 }.count }
    var wrongCount: Int { results.values.filter { !$0 }.count }
    var accuracy: Double { answeredCount == 0 ? 0 : Double(correctCount) / Double(answeredCount) }
    var allAnswered: Bool { !recite && answeredCount >= count }
    var progress: Double { count == 0 ? 0 : Double(index + 1) / Double(count) }

    var wrongRefsInSession: [QRef] {
        results.filter { !$0.value }.keys.sorted().map { refs[$0] }
    }

    func optionState(_ key: String, at i: Int? = nil) -> OptionState {
        let idx = i ?? index
        let q = questions[idx]
        let answered = isAnswered(idx)
        if isRevealed(idx) {
            let userKeys = answers[idx] ?? []
            if q.answer.contains(key) {
                if !answered { return .correct }
                return userKeys.contains(key) ? .correct : .missed
            }
            if userKeys.contains(key) { return .wrong }
            return .normal
        }
        return (pending[idx] ?? []).contains(key) ? .selected : .normal
    }

    // MARK: - 作答

    /// 点击选项。单选/判断题直接提交并返回结果；多选题只切换选择返回 nil
    @discardableResult
    func tapOption(_ key: String) -> Bool? {
        guard !currentAnswered, !currentReciting else { return nil }
        switch current.type {
        case .fill, .essay:
            return nil
        case .single, .judge:
            return submit([key])
        case .multiple:
            var set = pending[index] ?? []
            if set.contains(key) { set.remove(key) } else { set.insert(key) }
            pending[index] = set
            return nil
        }
    }

    @discardableResult
    func submitPending() -> Bool? {
        guard !currentAnswered, !currentReciting else { return nil }
        let keys = Array(currentPending).sorted()
        guard !keys.isEmpty else { return nil }
        return submit(keys)
    }

    /// 主观题看完答案后的自我评价：掌握记为答对，没掌握加入错题本
    @discardableResult
    func selfRate(_ mastered: Bool) -> Bool? {
        guard current.type.isSubjective, !currentAnswered else { return nil }
        revealed.insert(index)
        answers[index] = []
        results[index] = mastered
        log([], correct: mastered)
        return mastered
    }

    private func submit(_ keys: [String]) -> Bool {
        let q = current
        let correct = q.isCorrect(keys)
        answers[index] = keys
        results[index] = correct
        log(keys, correct: correct)
        return correct
    }

    // MARK: - 导航

    @discardableResult
    func next() -> Bool {
        guard index < count - 1 else { return false }
        index += 1
        return true
    }

    @discardableResult
    func previous() -> Bool {
        guard index > 0 else { return false }
        index -= 1
        return true
    }

    func jump(to i: Int) {
        guard i >= 0 && i < count else { return }
        index = i
    }

    var firstUnansweredIndex: Int? {
        (0..<count).first { results[$0] == nil }
    }

    /// 用新的题目列表重新开始（例如“重做本轮错题”）
    func restart(with newRefs: [QRef]) {
        let qs = newRefs.compactMap { store.question($0) }
        guard !qs.isEmpty else { return }
        clock.reset()
        persistsProgress = false
        pending = [:]
        results = [:]
        answers = [:]
        revealed = []
        refs = newRefs.filter { store.question($0) != nil }
        questions = qs
        prepareOptions()
        index = 0
    }
}
