#if DEBUG
import SwiftUI
import WidgetKit

/// 仅用于调试构建：通过环境变量 SHUATI_DEMO 直接打开某个界面，供云端截图和备份互通测试使用
enum Demo {
    static let name = ProcessInfo.processInfo.environment["SHUATI_DEMO"]
    private static var documents: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }

    static func log(_ s: String) {
        try? s.write(to: documents.appendingPathComponent("demo.txt"), atomically: true, encoding: .utf8)
    }

    /// 打开到指定题型的练习
    static func session(_ type: QuestionType, reveal: Bool = false, recite: Bool = false) -> QuizSession? {
        let store = QuizStore.shared
        guard let bank = store.banks.first(where: { b in b.questions.contains { $0.type == type } }),
              let i = bank.questions.firstIndex(where: { $0.type == type }) else { return nil }
        let s = QuizSession(store: store, title: bank.title, mode: .custom, bankId: bank.id,
                            refs: store.refs(for: bank.id), startIndex: i, recite: recite)
        if reveal { s.reveal(record: false) }
        return s
    }

    static func report(_ name: String) -> some View {
        var data = UserData()
        let start = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 12))!
        for i in 0..<360 where i % 6 != 2 {
            let date = Calendar.current.date(byAdding: .day, value: -i, to: start)!
            let key = QuizStore.dayKey(date)
            let count = 12 + (i * 23 + i / 3) % 58
            data.daily[key] = count
            data.dailyCorrect[key] = count - count / 6
            data.studyMs[key] = Int64(count) * 37000
        }
        let period: ReportPeriod = name == "weekly" ? .week : (name == "monthly" ? .month : .year)
        return StudyReportView(period: period, date: start, fixture: data)
    }

    private static func checkStudyTime() -> Bool {
        var now: Int64 = 0
        var segments: [Int64] = []
        let timer = StudyTimer(now: { now }, record: { segments.append($0) })
        let reader = NSObject(), quiz = NSObject()
        let pdf = ObjectIdentifier(reader), practice = ObjectIdentifier(quiz)
        timer.set(pdf, active: true)
        now = 12_000
        timer.set(pdf, active: true)
        timer.set(practice, active: true)
        now = 60_000
        timer.flush()
        timer.set(practice, active: false)
        now += 750
        timer.set(pdf, active: false)
        timer.set(pdf, active: false)
        now += 90_000 // 后台时间不计入
        timer.set(pdf, active: true)
        now += 250
        timer.set(pdf, active: false)
        guard segments == [60_000, 750, 250] else { return false }

        let midnight = Calendar.current.startOfDay(for: Date())
        var data = UserData()
        data.addStudyTime(61_000, endingAt: midnight.addingTimeInterval(1))
        return data.studyMs[QuizStore.dayKey(midnight)] == 1_000 &&
            data.studyMs[QuizStore.dayKey(midnight.addingTimeInterval(-1))] == 60_000 &&
            data.totalStudyMs == 61_000 && data.daily.isEmpty && data.studyLog.isEmpty
    }

    private static func checkReport() -> Bool {
        var data = UserData()
        data.daily = ["2024-01-29": 2, "2024-02-25": 5, "2024-02-26": 2,
                      "2024-02-27": 4, "2024-02-29": 3, "2024-03-01": 99]
        data.dailyCorrect = ["2024-02-29": 3]
        data.studyMs = ["2024-02-29": 61000]
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = cal.date(from: DateComponents(year: 2024, month: 2, day: 29, hour: 12))!
        func build(_ p: ReportPeriod) -> StudyReport {
            StudyReport(user: data, exams: [], period: p, anchor: now, now: now, zone: cal.timeZone)
        }
        let week = build(.week), month = build(.month), year = build(.year)
        return week.total.count == 9 && week.total.accuracy == "33%" && week.lastIndex == 3 &&
            week.activeDays == 3 && week.longest == 2 && week.total.ms == 61000 &&
            month.leading == 3 && month.slices.count == 29 && month.total.count == 14 &&
            month.comparison == "比上月同期多 12 题" &&
            year.slices.count == 12 && year.slices[1].count == 14 && year.total.count == 16
    }

    static func reviewDate() -> Date { Date(timeIntervalSince1970: 1_765_100_000) }

    private static func checkPrep(_ store: QuizStore) -> Bool {
        guard let bank = store.bank("law-2026"), store.makeSession(bankId: nil, mode: .memory) == nil else { return false }
        let groups = TopicGroup.map(bank, records: store.user.records)
        let now = Date()
        let raw = #"{"items":[{"stem":"变式1","options":["一","二","三","四"],"answer":"B","why":"解释"},{"stem":"变式2","options":["一","二","三","四"],"answer":"B","why":"解释"},{"stem":"变式3","options":["一","二","三","四"],"answer":"B","why":"解释"}]}"#
        let ocr = Data(#"{"pages":[{"text":"<｜ref｜>标题<｜/ref｜><｜box｜>[[1,2]]<｜/box｜>第一段","finish_reason":"stop"},{"text":"第二段","finish_reason":"stop"}]}"#.utf8)
        let search = Data(#"{"results":[{"title":"资料","url":"https://example.org","summary":"内容","site_name":"示例","date":"2026-02-02"}]}"#.utf8)
        var book = PrepNotebook()
        book.sources = [StudySource(name: "提纲.md", text: "考前重点摘要")]
        guard groups.flatMap(\.questions).count == bank.questions.count,
              book.prompt(bank, records: store.user.records).contains("考前重点摘要"),
              ExamAlerts.upcoming(now.addingTimeInterval(3601), now: now) == [60, 30],
              ExamAlerts.upcoming(now.addingTimeInterval(3600), now: now) == [30],
              ExamAlerts.upcoming(now.addingTimeInterval(1800), now: now).isEmpty,
              WebSearch.parse(search).first?.site == "示例",
              (try? PrepImport.parse(ocr)) == "标题第一段\n第二段",
              TransferSet.read(raw, original: "原题")?.count == 3,
              TransferSet.read(raw, original: "变式1") == nil else { return false }
        return true
    }

    private static func checkMemory(_ store: QuizStore) -> Bool {
        let now = MemorySlot.date(1_765_100_000_789)
        guard let old = store.user.records["law-2026::1"],
              old.memory == MemorySlot(step: 0, due: 1_765_100_600_789),
              store.user.records["edu::1"]?.memory == nil else { return false }
        let before = MemoryPlan(store: store, bankID: "law-2026", now: now)
        let due = MemoryPlan(store: store, bankID: "law-2026", now: now.addingTimeInterval(600))
        guard before.ready.isEmpty, due.batch.map(\.key) == ["law-2026::1"] else { return false }
        var record = old
        let first = MemorySlot.next(old, correct: true, duration: 10_000, now: now)
        record.memory = first
        let boundary = MemorySlot.date(first.due)
        let second = MemorySlot.next(record, correct: true, duration: 5_000, now: boundary)
        return first.step == 1 && second.step == 2
            && MemorySlot.next(record, correct: true, duration: 10_000, now: now) == first
            && MemorySlot.next(record, correct: true, duration: 90_000, now: boundary).step == 1
            && MemorySlot.next(record, correct: false, duration: 10_000, now: now) == old.memory
    }

    private static func checkPractice(_ store: QuizStore) -> Bool {
        var filter = AnswerFilter()
        guard filter.push("<thi").isEmpty, filter.push("nk>private</th").isEmpty,
              filter.push("ink>答案<think>hidden</think>") == "答案",
              AnswerFilter.visible("x < 2") == "x < 2",
              AnswerFilter.visible("<think>unfinished").isEmpty else { return false }
        for bank in store.banks {
            for type in QuestionType.allCases {
                let questions = bank.questions.filter { $0.type == type }
                let session = store.makeSession(bankId: bank.id, mode: .byType(type))
                guard (session?.questions ?? []) == questions else { return false }
                guard let first = questions.first, first.options.count > 1,
                      type == .single || type == .multiple else { continue }
                let ref = QRef(bankId: bank.id, questionId: first.id)
                let item = ExamSession.prepare(first, ref: ref, shuffle: true, requireChange: true)
                guard item.question.options != first.options, item.originalKeys(item.question.answer) == first.answer.sorted(),
                      ExamSession.prepare(first, ref: ref, shuffle: false).question == first else { return false }
            }
        }
        return true
    }

    private static func checkDailyReview(_ logs: [StudyLogEntry], provider: AIProvider) throws -> Bool {
        let banks = ReviewBank.today(logs, now: reviewDate())
        guard let bank = banks.first(where: { $0.id == "law-2026" }), bank.rows.count == 1,
              let first = bank.rows.first else { return false }
        let plan = try ReviewPlan(bank: bank, provider: provider)
        guard plan.limit == 1, plan.requests == 1, let batch = plan.batches.first,
              batch.lines.contains(first.stem), !batch.lines.contains("test-key"),
              !batch.lines.contains("教育学") else { return false }
        let reply = #"{"gain":"收获","focus":"加强","picks":[{"id":1,"why":"回忆"},{"id":1,"why":"重复"},{"id":999,"why":"不存在"}]}"#
        let parsed = try plan.decode(reply, batch: batch)
        guard parsed.picks.map(\.id) == [1], plan.report(parsed).items.first?.row.key == first.key else { return false }
        let rows = (1...150).map { i in
            StudyLogEntry(id: "entry\(i)", key: "law-2026::\(i)", bank: first.bank,
                          stem: String(repeating: "题", count: 450), mode: first.mode, at: first.at, durationMs: 300_000,
                          choice: "A", expected: "B", result: "wrong", attempts: 1, correctCount: 0, ai: [])
        }
        guard let many = ReviewBank.today(rows + [first], now: reviewDate()).first else { return false }
        let large = try ReviewPlan(bank: many, provider: provider)
        let report = large.report(parsed)
        return large.requests > large.batches.count && large.batches.count > 5 && large.questions.count == 150
            && large.questions.reduce(0, { $0 + $1.count }) == 151
            && report.items.count == 4 && report.minutes == 29
    }

    /// 导入 Documents/in.zip → 恢复 → 再导出为 Documents/out.zip
    @MainActor static func runBackup() {
        guard checkMath() else { log("failed math desk"); return }
        let store = QuizStore.shared
        log("start")
        store.importFiles([documents.appendingPathComponent("in.zip")])
        poll("restore-pending", until: { store.pendingRestore != nil }) {
            guard store.pendingRestore?.content.locked != nil else { log("failed encrypted import"); return }
            store.unlockRestore(password: "ShuatiTest034")
            poll("unlocked", until: { store.pendingRestore?.content.settings != nil }) {
                store.confirmRestore()
            }
            poll("restored", until: { store.importNotice?.title == "恢复完成" }) {
                let settings = SettingsStore.shared
                let profiles = settings.providers
                guard profiles.items.count == 3, profiles.activeID == "study", settings.aiKey == "test-key",
                      AIProviders.load(.standard) == profiles,
                      BackupSettings(aiProviders: profiles).hasKeys
                else { log("failed provider import"); return }
                settings.selectProvider("quick")
                guard settings.aiKey == "test-key-fast", settings.aiModel == "deepseek-chat",
                      settings.aiBaseURL == "https://fast.example.org/v1",
                      AIProviders.load(.standard).activeID == "quick"
                else { log("failed provider selection"); return }
                var copy = AIProvider(name: "test", baseURL: "https://example.org/v1", model: "model", apiKey: "test-copy")
                copy.changeAddress("https://new.example.org/v1")
                guard copy.apiKey.isEmpty else { log("failed provider key separation"); return }
                copy.apiKey = "test-copy"
                settings.saveProvider(copy)
                settings.removeProvider(copy.id)
                settings.selectProvider("study")
                guard AIProviders.load(.standard) == profiles, settings.providers == profiles
                else { log("failed provider save/delete"); return }
                guard settings.teacherEffort == "low", settings.reviewEffort == "high" else { log("failed effort"); return }
                guard checkStudyTime() else { log("failed shared study timing"); return }
                guard checkReport() else { log("failed report"); return }
                guard checkPrep(store) else { log("failed prep"); return }
                guard checkMemory(store) else { log("failed memory"); return }
                guard checkPractice(store) else { log("failed practice"); return }
                guard let provider = profiles.active,
                      (try? checkDailyReview(store.user.studyLog, provider: provider)) == true
                else { log("failed daily review"); return }
                var ms: Int64 = 0
                let timer = StudyClock { ms }
                timer.show(1, active: true)
                ms += 500
                timer.show(1, active: false)
                ms += 10_000
                timer.show(1, active: true)
                ms += 300
                guard timer.finish(1) == 800,
                      let row = store.user.studyLog.first,
                      row.attempts - row.correctCount == 2, row.durationMs == 12_300, row.asked,
                      row.ai.map({ $0.kind }) == ["ask", "follow"]
                else { log("failed study history"); return }
                guard let id = store.banks.first(where: { !store.wrongRefs(bankId: $0.id).isEmpty })?.id,
                      let session = store.makeSession(bankId: id, mode: .randomWrong, recite: true),
                      session.recite, session.index == 0,
                      session.refs.map({ $0.key }).sorted() == store.wrongRefs(bankId: id).map({ $0.key }).sorted(),
                      store.makeSession(bankId: "missing", mode: .randomWrong) == nil
                else { log("failed random wrong practice"); return }
                store.exportBackup(password: "ShuatiTest034") { result in
                    switch result {
                    case .success(let url):
                        let out = documents.appendingPathComponent("out.zip")
                        try? FileManager.default.removeItem(at: out)
                        try? FileManager.default.copyItem(at: url, to: out)
                        // The bridge is short-lived. A slow simulator can spend over 20 seconds
                        // exporting the encrypted archive. Open a fresh window for this separate check.
                        store.publishWidget(force: true)
                        DispatchQueue.global().async {
                            for _ in 0..<8 {
                                if let snapshot = WidgetChannel.fetch() {
                                    log("done widget=\(snapshot.banks.count) wrong=\(snapshot.wrongCount)")
                                    return
                                }
                                Thread.sleep(forTimeInterval: 0.5)
                            }
                            log("failed widget fetch")
                        }
                    case .failure(let e): log("failed export \(e)")
                    }
                }
            }
        }
    }

    private static func poll(_ step: String, tries: Int = 100, until ok: @escaping () -> Bool, then: @escaping () -> Void) {
        if ok() { log(step); then(); return }
        guard tries > 0 else { log("failed \(step): \(QuizStore.shared.importNotice?.message ?? "timeout")"); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { poll(step, tries: tries - 1, until: ok, then: then) }
    }
}

/// 仅用于自动化测试：在临时目录生成空白 PDF，验证实际阅读页回传的学习时长。
struct PDFTimingDemo: View {
    @StateObject private var session = ReadingSession()
    @EnvironmentObject private var store: QuizStore
    @State private var before = QuizStore.shared.user

    var body: some View {
        VStack(spacing: 0) {
            let recorded = store.user.totalStudyMs > before.totalStudyMs && store.user.daily == before.daily
            Text(recorded ? "PDF 计时已保存" : "等待计时")
            ReadingTab(session: session)
        }
        .onAppear {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("timing.pdf")
            let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 320, height: 480))
            do {
                try renderer.writePDF(to: url) { context in context.beginPage() }
                _ = session.controller.openPDF(url)
            } catch { Demo.log("failed to create timing test PDF") }
        }
    }
}

/// 按真实尺寸展示小组件界面
struct DemoWidgets: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                HStack(spacing: 14) {
                    tile(158, 158) { TodayWidgetView(snapshot: .sample, date: Date(), family: .systemSmall) }
                    tile(158, 158) { BanksWidgetView(snapshot: .sample, date: Date(), family: .systemSmall) }
                }
                tile(338, 158) { TodayWidgetView(snapshot: .sample, date: Date(), family: .systemMedium) }
                tile(338, 158) { BanksWidgetView(snapshot: .sample, date: Date(), family: .systemMedium) }
                tile(158, 158) { TodayWidgetView(snapshot: nil, date: Date(), family: .systemSmall) }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 60)
        }
        .background(Color.gray.opacity(0.4).edgesIgnoringSafeArea(.all))
    }

    private func tile<V: View>(_ w: CGFloat, _ h: CGFloat, @ViewBuilder content: () -> V) -> some View {
        ZStack {
            WidgetBackdrop()
            content().padding(16)
        }
        .frame(width: w, height: h)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
#endif
