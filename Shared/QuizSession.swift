import Foundation
import Combine

/// 一次练习会话（两个版本界面共用）
final class QuizSession: ObservableObject, Identifiable {
    let id = UUID()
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

    private let store: QuizStore
    private var persistsProgress = true

    init(store: QuizStore, title: String, mode: QuizMode, bankId: String?, refs: [QRef], startIndex: Int, recite: Bool) {
        self.store = store
        self.title = title
        self.mode = mode
        self.bankId = bankId
        self.recite = recite
        self.refs = refs
        self.questions = refs.compactMap { store.question($0) }
        self.index = min(max(startIndex, 0), max(refs.count - 1, 0))
    }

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
    var revealCurrent: Bool { recite || currentAnswered }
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
        if answered || recite {
            let userKeys = answers[idx] ?? []
            if q.answer.contains(key) {
                if recite && !answered { return .correct }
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
        guard !currentAnswered, !recite else { return nil }
        switch current.type {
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
        guard !currentAnswered, !recite else { return nil }
        let keys = Array(currentPending).sorted()
        guard !keys.isEmpty else { return nil }
        return submit(keys)
    }

    private func submit(_ keys: [String]) -> Bool {
        let q = current
        let correct = q.isCorrect(keys)
        answers[index] = keys
        results[index] = correct
        store.recordAnswer(currentRef, selected: keys, correct: correct)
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
        persistsProgress = false
        pending = [:]
        results = [:]
        answers = [:]
        refs = newRefs.filter { store.question($0) != nil }
        questions = qs
        index = 0
    }
}
