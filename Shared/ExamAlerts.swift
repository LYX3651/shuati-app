import Foundation
import UserNotifications

enum ExamAlerts {
    static func upcoming(_ exam: Date, now: Date = Date()) -> [Int] {
        [60, 30].filter { exam.addingTimeInterval(Double(-60 * $0)) > now }
    }

    static func cancel(_ id: String) {
        let ids = [60, 30].map { "prep.\(id).\($0)" }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }

    static func save(_ bank: QuestionBank, exam: Date, done: @escaping (String) -> Void) {
        cancel(bank.id)
        guard !upcoming(exam).isEmpty else { done("不足 30 分钟，不补发已过时的提醒"); return }
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { ok, _ in
            DispatchQueue.main.async {
                guard PrepNotebook.load(bank.id).exam == exam else { return }
                guard ok else { done("倒计时已保存，请允许通知后重新保存提醒"); return }
                let offsets = upcoming(exam)
                let group = DispatchGroup()
                var failed = false
                for minutes in offsets {
                    let content = UNMutableNotificationContent()
                    content.title = "\(bank.title) · 距考试 \(minutes) 分钟"
                    content.body = minutes == 60 ? "打开备考中心，回顾薄弱知识点和易错题。" : "查看最后 30 分钟速记，检查考试用品。"
                    content.sound = .default
                    let at = exam.addingTimeInterval(Double(-60 * minutes))
                    var calendar = Calendar(identifier: .gregorian)
                    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
                    let parts = calendar.dateComponents([.calendar, .timeZone, .year, .month, .day, .hour, .minute, .second], from: at)
                    let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
                    group.enter()
                    center.add(UNNotificationRequest(identifier: "prep.\(bank.id).\(minutes)", content: content, trigger: trigger)) { error in
                        DispatchQueue.main.async {
                            if error != nil { failed = true }
                            group.leave()
                        }
                    }
                }
                group.notify(queue: .main) {
                    if failed { done("部分提醒设置失败，请重新保存") }
                    else { done(offsets.isEmpty ? "提醒时点已过" : "已安排考前 " + offsets.map { String($0) }.joined(separator: "、") + " 分钟提醒") }
                }
            }
        }
    }
}
