import Foundation

enum ReportPeriod: Int, CaseIterable {
    case week, month, year
    var unit: String { ["周", "月", "年"][rawValue] }
    var component: Calendar.Component { [.weekOfYear, .month, .year][rawValue] }
}

struct ReportSlice {
    let date: Date
    let label: String
    var count = 0
    var right = 0
    var ms: Int64 = 0

    var accuracy: String { count == 0 ? "—" : "\(Int((Double(right) * 100 / Double(count)).rounded()))%" }
    var duration: String {
        let minutes = ms / 60000
        if ms == 0 { return "0 分" }
        if minutes == 0 { return "\(max(1, ms / 1000)) 秒" }
        if minutes < 60 { return "\(minutes) 分" }
        return "\(minutes / 60) 时 \(minutes % 60) 分"
    }
    mutating func add(_ day: ReportSlice) {
        count += day.count
        right += day.right
        ms += day.ms
    }
}

/// Calendar totals survive log rotation. Bank and AI details are deliberately kept separate.
struct StudyReport {
    let period: ReportPeriod
    let previous: Date
    let next: Date
    let isCurrent: Bool
    let title: String
    let leading: Int
    let total: ReportSlice
    let slices: [ReportSlice]
    let lastIndex: Int
    let comparison: String
    let activeDays: Int
    let longest: Int
    let best: ReportSlice?
    let requests: Int
    let examCount: Int
    let banks: [ReportSlice]

    init(user: UserData, exams: [ExamRecord], period: ReportPeriod, anchor: Date, now: Date, zone: TimeZone = .current) {
        self.period = period
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        cal.firstWeekday = 2
        let today = cal.startOfDay(for: now)
        let range = cal.dateInterval(of: period.component, for: min(anchor, now))!
        let start = range.start
        let end = range.end
        let prior = cal.date(byAdding: period.component, value: -1, to: start)!
        let current = end > today
        previous = prior
        next = end
        isCurrent = current
        leading = (cal.component(.weekday, from: start) + 5) % 7
        func short(_ date: Date) -> String {
            "\(cal.component(.month, from: date))月\(cal.component(.day, from: date))日"
        }
        let year = cal.component(.year, from: start)
        switch period {
        case .week:
            let last = cal.date(byAdding: .day, value: -1, to: end)!
            let lastYear = cal.component(.year, from: last)
            title = "\(year)年" + short(start) + " – " + (lastYear == year ? "" : "\(lastYear)年") + short(last)
        case .month: title = "\(year)年\(cal.component(.month, from: start))月"
        case .year: title = "\(year)年"
        }

        let weekdays = ["一", "二", "三", "四", "五", "六", "日"]
        var all = ReportSlice(date: start, label: "")
        var rows = [ReportSlice]()
        var top: ReportSlice?
        var active = 0, run = 0, streak = 0, last = 0
        var date = start
        while date < end {
            let parts = cal.dateComponents([.year, .month, .day], from: date)
            let key = String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
            let available = date <= today
            let n = available ? max(0, user.daily[key] ?? 0) : 0
            let right = min(n, max(0, user.dailyCorrect[key] ?? 0))
            let duration = available ? max(0, user.studyMs[key] ?? 0) : 0
            let day = ReportSlice(date: date, label: short(date), count: n, right: right, ms: duration)
            if period == .year {
                if rows.isEmpty || parts.day == 1 { rows.append(ReportSlice(date: date, label: "\(parts.month!)月")) }
                rows[rows.count - 1].add(day)
            } else {
                let label = period == .week ? weekdays[rows.count] : "\(parts.day!)"
                rows.append(ReportSlice(date: date, label: label, count: n, right: right, ms: duration))
            }
            if available { last = rows.count - 1 }
            if n > 0 {
                active += 1
                run += 1
                streak = max(streak, run)
                if n > (top?.count ?? 0) { top = day }
            } else { run = 0 }
            all.add(day)
            date = cal.date(byAdding: .day, value: 1, to: date)!
        }
        total = all
        slices = rows
        lastIndex = last
        activeDays = active
        longest = streak
        best = top
        let prevLast = current ? cal.date(byAdding: period.component, value: -1, to: today)! :
            cal.date(byAdding: .day, value: -1, to: start)!
        var before = 0
        date = prior
        while date <= prevLast && date < start {
            let c = cal.dateComponents([.year, .month, .day], from: date)
            let key = String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
            before += max(0, user.daily[key] ?? 0)
            date = cal.date(byAdding: .day, value: 1, to: date)!
        }
        let difference = all.count - before
        let label = "上" + period.unit + (current ? "同期" : "")
        comparison = before == 0 ? label + "暂无作答" : (difference == 0 ? "与" + label + "持平" :
            "比" + label + (difference > 0 ? "多 " : "少 ") + "\(abs(difference)) 题")

        let until = min(end, cal.date(byAdding: .day, value: 1, to: today)!)
        let lower = MemorySlot.ms(start), upper = MemorySlot.ms(until)
        examCount = exams.filter { $0.date >= start && $0.date < until }.count
        var counts = [String: ReportSlice]()
        var calls = 0
        for log in user.studyLog {
            calls += log.ai.filter { $0.kind != "cache" && $0.at >= lower && $0.at < upper }.count
            guard log.at >= lower, log.at < upper, log.result == "right" || log.result == "wrong",
                  let bank = QRef(key: log.key)?.bankId else { continue }
            var slice = counts[bank] ?? ReportSlice(date: start, label: log.bank)
            slice.count += 1
            if log.result == "right" { slice.right += 1 }
            counts[bank] = slice
        }
        requests = calls
        banks = counts.sorted { ($0.value.count, $0.key) > ($1.value.count, $1.key) }.map(\.value)
    }
}
