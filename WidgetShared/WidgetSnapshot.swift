import Foundation

// 主应用与小组件扩展共用的数据

struct WidgetBank: Codable, Identifiable, Hashable {
    var id: String
    var title: String
    var total: Int
    var answered: Int
    var correct: Int
    var lastStudied: Date?

    var progress: Double { total == 0 ? 0 : min(1, Double(answered) / Double(total)) }
}

struct WidgetSnapshot: Codable {
    var updatedAt: Date
    /// 每日做题数，键为 yyyy-MM-dd；由小组件按当天日期取值，跨天后自动归零
    var daily: [String: Int]
    var dailyCorrect: [String: Int]
    /// 每日做题时长（毫秒）
    var dailyStudyMinutes: [String: Int]
    /// 历史总做题时长（毫秒）
    var totalStudyMinutes: Int
    var wrongCount: Int
    var banks: [WidgetBank]

    static func key(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func day(_ date: Date, offset: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: offset, to: date) ?? date
    }

    static func recentKeys(_ days: Int) -> [String] {
        let now = Date()
        return (0..<days).map { key(day(now, offset: -$0)) }
    }

    func count(on date: Date) -> Int { daily[WidgetSnapshot.key(date)] ?? 0 }

    func studyMinutes(on date: Date) -> Int { (dailyStudyMinutes[WidgetSnapshot.key(date)] ?? 0) / 60000 }

    func accuracy(on date: Date) -> Double {
        let n = count(on: date)
        return n == 0 ? 0 : Double(dailyCorrect[WidgetSnapshot.key(date)] ?? 0) / Double(n)
    }

    /// 连续学习天数；今天还没做题时从昨天算起
    func streak(on date: Date) -> Int {
        var d = date
        if count(on: d) == 0 { d = WidgetSnapshot.day(d, offset: -1) }
        var n = 0
        while count(on: d) > 0 {
            n += 1
            d = WidgetSnapshot.day(d, offset: -1)
        }
        return n
    }

    /// 最近 7 天（旧 → 新）
    func week(endingAt date: Date) -> [(label: String, count: Int)] {
        let names = ["日", "一", "二", "三", "四", "五", "六"]
        return (0..<7).reversed().map { i in
            let d = WidgetSnapshot.day(date, offset: -i)
            let w = Calendar.current.component(.weekday, from: d)
            return (label: names[(w - 1) % 7], count: count(on: d))
        }
    }

    /// 最近学过的题库排在前面
    var banksByRecent: [WidgetBank] {
        banks.enumerated().sorted { a, b in
            let x = a.element.lastStudied ?? .distantPast
            let y = b.element.lastStudied ?? .distantPast
            return x == y ? a.offset < b.offset : x > y
        }.map { $0.element }
    }

    static var sample: WidgetSnapshot {
        let now = Date()
        var daily: [String: Int] = [:]
        var correct: [String: Int] = [:]
        var minutes: [String: Int] = [:]
        for (i, n) in [36, 52, 18, 40, 25, 60, 31].enumerated() {
            daily[key(day(now, offset: -i))] = n
            correct[key(day(now, offset: -i))] = n * 4 / 5
            minutes[key(day(now, offset: -i))] = n * 2 * 60000 // 平均每题2分钟，存储为毫秒
        }
        return WidgetSnapshot(updatedAt: now, daily: daily, dailyCorrect: correct,
                            dailyStudyMinutes: minutes, totalStudyMinutes: 350 * 60000, wrongCount: 12, banks: [
            WidgetBank(id: "1", title: "民法题库", total: 320, answered: 214, correct: 180, lastStudied: now),
            WidgetBank(id: "2", title: "教育学基础", total: 500, answered: 160, correct: 120, lastStudied: day(now, offset: -1)),
            WidgetBank(id: "3", title: "时事政治", total: 180, answered: 45, correct: 40, lastStudied: day(now, offset: -2))
        ])
    }
}

/// 主应用 → 小组件的本机数据通道。
///
/// 侧载安装时签名工具通常不保留 App Group 权限，小组件读不到主应用的文件，
/// 因此改用仅限本机的回环连接：主应用更新数据时短暂监听 127.0.0.1，
/// 小组件刷新时取走快照并缓存到自己的目录，之后不依赖主应用也能显示。
enum WidgetChannel {
    /// 两个 iOS 版本可同时安装，各用一组端口
    static var ports: [UInt16] {
        let lite = (Bundle.main.object(forInfoDictionaryKey: "ShuatiFlavor") as? String) == "lite"
        return lite ? [47_841, 47_842, 47_843] : [47_831, 47_832, 47_833]
    }

    static var flavor: String { (Bundle.main.object(forInfoDictionaryKey: "ShuatiFlavor") as? String) ?? "main" }

    struct Envelope: Codable {
        var magic = "shuati-widget-1"
        var flavor: String
        var snapshot: WidgetSnapshot
    }

    static func encode(_ s: WidgetSnapshot) -> Data? { try? JSONEncoder().encode(Envelope(flavor: flavor, snapshot: s)) }

    static func decode(_ data: Data) -> WidgetSnapshot? {
        guard let e = try? JSONDecoder().decode(Envelope.self, from: data),
              e.magic == "shuati-widget-1", e.flavor == flavor else { return nil }
        return e.snapshot
    }

    static func address(_ port: UInt16) -> sockaddr_in {
        var a = sockaddr_in()
        a.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        a.sin_family = sa_family_t(AF_INET)
        a.sin_port = in_port_t(port).bigEndian
        a.sin_addr.s_addr = inet_addr("127.0.0.1")
        return a
    }

    /// 从主应用取一次快照（主应用未运行时立即失败）
    static func fetch() -> WidgetSnapshot? {
        for port in ports {
            let fd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
            guard fd >= 0 else { continue }
            defer { Darwin.close(fd) }
            var tv = timeval(tv_sec: 2, tv_usec: 0)
            setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
            var one: Int32 = 1
            setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))
            var addr = address(port)
            let ok = withUnsafePointer(to: &addr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
            guard ok == 0 else { continue }
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 16_384)
            while data.count < 4_000_000 {
                let n = Darwin.recv(fd, &buffer, buffer.count, 0)
                if n <= 0 { break }
                data.append(contentsOf: buffer[0..<n])
            }
            if let s = decode(data) { return s }
        }
        return nil
    }
}
