import Foundation

/// A per-question interval and an absolute millisecond deadline, also used in Android backups.
struct MemorySlot: Codable, Equatable {
    let step: Int
    let due: Int64
    static let days = [0, 1, 2, 4, 7, 15, 30, 60]

    static func ms(_ date: Date) -> Int64 { Int64((date.timeIntervalSince1970 * 1000).rounded()) }
    static func date(_ ms: Int64) -> Date { Date(timeIntervalSince1970: Double(ms) / 1000) }

    static func schedule(step: Int, from date: Date, calendar: Calendar) -> Self {
        if step == 0 { return Self(step: 0, due: ms(date) + 600_000) }
        let day = calendar.date(byAdding: .day, value: days[step], to: date) ?? date
        return Self(step: step, due: ms(calendar.startOfDay(for: day)))
    }

    // Old records have no spacing history. Use only the last graded attempt, not a fabricated streak.
    static func current(_ record: AnswerRecord, calendar: Calendar = .current) -> Self {
        if let slot = record.memory, days.indices.contains(slot.step), slot.due > 0 { return slot }
        return schedule(step: record.correct ? 1 : 0, from: record.date, calendar: calendar)
    }

    static func next(_ old: AnswerRecord?, correct: Bool, duration: Int64, now: Date,
                     calendar: Calendar = .current) -> Self {
        guard correct else { return schedule(step: 0, from: now, calendar: calendar) }
        guard let old else { return schedule(step: 1, from: now, calendar: calendar) }
        let previous = current(old, calendar: calendar)
        if previous.step > 0 && ms(now) < previous.due { return previous }
        let advance = duration >= 90_000 ? 0 : 1
        let step = min(days.count - 1, max(1, previous.step + advance))
        return schedule(step: step, from: now, calendar: calendar)
    }

    var interval: String { step == 0 ? "10 分钟" : "\(Self.days[step]) 天" }

    func timeText(now: Date) -> String {
        let date = Self.date(due)
        if due <= Self.ms(now) { return "已到期" }
        if Calendar.current.isDate(date, inSameDayAs: now) {
            return "今天 " + String(LogFormat.clock.string(from: date).prefix(5))
        }
        return LogFormat.day(date)
    }
}

struct MemoryItem: Identifiable {
    let ref: QRef
    let bank: String
    let stem: String
    let slot: MemorySlot
    let priority: Int
    var id: String { ref.key }
}

struct MemoryPlan {
    static let batchSize = 20
    let now: Date
    let days: [Date]
    var ready: [MemoryItem] = []
    var week = Array(repeating: [MemoryItem](), count: 7)
    var total = 0
    var overdue = 0
    var nextDue: MemorySlot?
    var later: Int { week[0].count - ready.count }

    init(store: QuizStore, bankID: String, now: Date = Date(), calendar: Calendar = .current) {
        self.now = now
        let start = calendar.startOfDay(for: now)
        let dates = (0...7).map { calendar.date(byAdding: .day, value: $0, to: start) ?? start }
        days = Array(dates.prefix(7))
        let limits = dates.map(MemorySlot.ms)
        let timestamp = MemorySlot.ms(now)
        let asked = Set(store.user.studyLog.filter(\.asked).map(\.key))
        for (key, record) in store.user.records {
            guard record.attempts > 0, let ref = QRef(key: key), bankID.isEmpty || ref.bankId == bankID,
                  let q = store.question(ref), let bank = store.bank(ref.bankId) else { continue }
            let slot = MemorySlot.current(record, calendar: calendar)
            total += 1
            if slot.due < limits[0] { overdue += 1 }
            if slot.due > timestamp && (nextDue == nil || slot.due < nextDue!.due) { nextDue = slot }
            guard slot.due < limits[7] else { continue }
            let priority = (record.correct ? 0 : 4) + (asked.contains(key) ? 2 : 0)
                + (record.attempts > record.correctCount ? 1 : 0)
            let item = MemoryItem(ref: ref, bank: bank.title, stem: q.stem, slot: slot, priority: priority)
            let index = limits.dropFirst().prefix { $0 <= slot.due }.count
            week[index].append(item)
        }
        for i in week.indices {
            week[i].sort { a, b in
                if a.slot.due != b.slot.due { return a.slot.due < b.slot.due }
                if a.priority != b.priority { return a.priority > b.priority }
                return a.id < b.id
            }
        }
        ready = week[0].filter { $0.slot.due <= timestamp }
    }

    var batch: [QRef] { ready.prefix(Self.batchSize).map(\.ref) }
}
