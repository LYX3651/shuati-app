import Foundation

/// Stable across platforms; all times are epoch milliseconds except the active duration.
struct StudyAI: Codable, Equatable {
    var at: Int64
    var kind: String
}

struct StudyLogEntry: Codable, Identifiable {
    static let limit = 5000
    let id: String
    let key: String
    let bank: String
    let stem: String
    let mode: String
    let at: Int64
    let durationMs: Int64
    let choice: String
    let expected: String
    let result: String
    let attempts: Int
    let correctCount: Int
    var ai: [StudyAI]

    static var now: Int64 { Int64(Date().timeIntervalSince1970 * 1000) }
    var asked: Bool { ai.contains { $0.kind != "cache" } }
    var lastActivity: Int64 { max(at, ai.last?.at ?? 0) }
}

struct StudyAction {
    var id: String
    var ref: QRef
    var question: Question
    var mode: String
    var selected: [String] = []
    var displayed: [String]? = nil
    var correct: Bool? = nil
    var at: Int64 = StudyLogEntry.now
    var durationMs: Int64 = 0
    var ungraded = "view"

    func entry(bank: String, record: AnswerRecord?, ai: [StudyAI]) -> StudyLogEntry {
        func options(_ keys: [String]) -> String {
            keys.map { key in
                guard let o = question.options.first(where: { $0.key == key }) else { return key }
                return "\(key). \(o.text)"
            }.joined(separator: " · ")
        }
        let choice: String
        if let correct, question.type.isSubjective {
            choice = correct ? "自评：已掌握" : "自评：未掌握"
        } else {
            choice = options(displayed ?? selected)
        }
        let expected = question.type.isSubjective ? question.answerDisplay : options(question.answer)
        return StudyLogEntry(id: id, key: ref.key, bank: bank, stem: String(question.stem.prefix(500)),
                             mode: mode, at: at, durationMs: durationMs, choice: String(choice.prefix(500)),
                             expected: String(expected.prefix(500)), result: correct.map { $0 ? "right" : "wrong" } ?? ungraded,
                             attempts: record?.attempts ?? 0, correctCount: record?.correctCount ?? 0, ai: ai)
    }
}

/// One monotonic stopwatch per session. Visits accumulate across navigation, not overlays.
final class StudyClock {
    private let now: () -> Int64
    private var started: Int64?
    private var index = 0
    private var accumulated: [Int: Int64] = [:]
    private var frozen: Set<Int> = []
    private var runID = UUID().uuidString

    init(now: @escaping () -> Int64 = { Int64(ProcessInfo.processInfo.systemUptime * 1000) }) {
        self.now = now
    }

    func logID(_ i: Int) -> String { "\(runID):\(i)" }

    func show(_ i: Int, active: Bool) {
        if index == i && (started != nil) == active { return }
        let time = now()
        if let started, !frozen.contains(index) { accumulated[index, default: 0] += max(0, time - started) }
        index = i
        started = active ? time : nil
    }

    func elapsed(_ i: Int) -> Int64 {
        var ms = accumulated[i] ?? 0
        if let started, i == index, !frozen.contains(i) { ms += max(0, now() - started) }
        return ms
    }

    func finish(_ i: Int) -> Int64 {
        let ms = elapsed(i)
        accumulated[i] = ms
        frozen.insert(i)
        return ms
    }

    func reset() {
        accumulated.removeAll()
        frozen.removeAll()
        runID = UUID().uuidString
        index = 0
        if started != nil { started = now() }
    }
}
