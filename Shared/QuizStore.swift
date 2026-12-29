import Foundation
import Combine

/// 题库与学习数据的中心存储
final class QuizStore: ObservableObject {
    static let shared = QuizStore()

    @Published private(set) var banks: [QuestionBank] = []
    @Published private(set) var user = UserData() { didSet { invalidateCaches() } }
    /// 考试记录（新 → 旧）
    @Published var exams: [ExamRecord] = []
    @Published var importNotice: ImportNotice?
    @Published private(set) var isImporting = false
    /// 等待确认的全局备份
    @Published var pendingRestore: PendingRestore?

    private var bankIndex: [String: Int] = [:]
    private var questionIndex: [String: [String: Int]] = [:]
    let ioQueue = DispatchQueue(label: "com.shuati.store.io", qos: .utility)

    private let fm = FileManager.default

    // 统计缓存：用户数据或题库变化时失效，避免每次界面刷新都重复遍历
    private var wrongCache: [String: [QRef]] = [:]
    private var favCache: [String: [QRef]] = [:]
    private var statsCache: [String: BankStats] = [:]
    private var accuracyCache: Double?
    private var pendingSave: DispatchWorkItem?

    private func invalidateCaches() {
        wrongCache.removeAll(keepingCapacity: true)
        favCache.removeAll(keepingCapacity: true)
        statsCache.removeAll(keepingCapacity: true)
        accuracyCache = nil
    }

    var documentsURL: URL {
        fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    var banksURL: URL {
        documentsURL.appendingPathComponent("Banks", isDirectory: true)
    }

    private var userDataURL: URL {
        documentsURL.appendingPathComponent("userdata.json")
    }

    #if DEBUG
    init(fixtureBanks: [QuestionBank]) {
        setBanks(fixtureBanks)
    }
    #endif

    private init() {
        BackupCodec.recoverIfNeeded(banksURL: banksURL)
        try? fm.createDirectory(at: banksURL, withIntermediateDirectories: true)
        loadUserData()
        loadBanks()
        seedSampleIfNeeded()
        loadExams()
        NotificationCenter.default.addObserver(forName: Notification.Name("UIApplicationWillResignActiveNotification"),
                                               object: nil, queue: .main) { [weak self] _ in
            self?.flushSave()
            self?.publishWidget(force: true)
        }
        DispatchQueue.main.async { [weak self] in self?.publishWidget(force: true) }
    }

    // MARK: - 加载

    private func loadUserData() {
        guard let data = try? Data(contentsOf: userDataURL),
              let u = try? BankParser.makeDecoder().decode(UserData.self, from: data) else { return }
        user = u
    }

    private func loadBanks() {
        var result: [QuestionBank] = []
        let dirs = (try? fm.contentsOfDirectory(at: banksURL, includingPropertiesForKeys: nil)) ?? []
        for dir in dirs {
            let file = dir.appendingPathComponent("bank.json")
            guard let data = try? Data(contentsOf: file) else { continue }
            if var bank = try? BankParser.parse(data: data, fallbackTitle: dir.lastPathComponent) {
                bank.id = dir.lastPathComponent
                result.append(bank)
            }
        }
        result.sort { ($0.importedAt ?? .distantPast) > ($1.importedAt ?? .distantPast) }
        setBanks(result)
    }

    private func setBanks(_ list: [QuestionBank]) {
        banks = list
        invalidateCaches()
        bankIndex = [:]
        questionIndex = [:]
        for (i, b) in list.enumerated() {
            bankIndex[b.id] = i
            var qi: [String: Int] = [:]
            for (j, q) in b.questions.enumerated() { qi[q.id] = j }
            questionIndex[b.id] = qi
        }
    }

    private func seedSampleIfNeeded() {
        let key = "didSeedSampleBank"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        guard banks.isEmpty, let data = SampleBank.json.data(using: .utf8),
              var bank = try? BankParser.parse(data: data, fallbackTitle: "示例题库") else { return }
        bank.importedAt = Date()
        let dir = banksURL.appendingPathComponent(bank.id, isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        if let encoded = try? BankParser.makeEncoder().encode(bank) {
            try? encoded.write(to: dir.appendingPathComponent("bank.json"), options: .atomic)
        }
        setBanks([bank] + banks)
    }

    // MARK: - 保存

    /// 合并短时间内的多次修改，在后台线程编码写入，避免答题时主线程卡顿
    private func saveUser() {
        pendingSave?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.flushSave() }
        pendingSave = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    /// 合并了顺序练习进度的完整用户数据
    var userSnapshot: UserData {
        var snapshot = user
        for (k, v) in QuizStore.sequenceOverrides { snapshot.sequence[k] = v }
        return snapshot
    }

    func flushSave() {
        pendingSave?.cancel()
        pendingSave = nil
        let snapshot = userSnapshot
        let url = userDataURL
        publishWidget()
        ioQueue.async {
            if let data = try? BankParser.makeEncoder().encode(snapshot) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }

    func setImporting(_ v: Bool) { isImporting = v }

    /// 恢复备份：整体替换内存数据并落盘
    func replaceAll(banks list: [QuestionBank], user u: UserData, exams e: [ExamRecord]) {
        QuizStore.sequenceOverrides = [:]
        let kept = Set(list.map(\.id))
        for bank in banks { try? FormulaLibrary.shared.reset(bank.id) }
        for bank in banks where !kept.contains(bank.id) { PrepNotebook.remove(bank.id); MathArchive.remove(bank.id) }
        ImageCache.clear()
        user = u
        setBanks(list.sorted { ($0.importedAt ?? .distantPast) > ($1.importedAt ?? .distantPast) })
        exams = e.sorted { $0.date > $1.date }
        flushSave()
        saveExams()
        publishWidget(force: true)
    }

    // MARK: - 桌面小组件

    /// 把最新统计交给桌面小组件
    func publishWidget(force: Bool = false) {
        let studied = lastStudied
        let list = banks.map { b -> WidgetBank in
            let s = stats(for: b.id)
            return WidgetBank(id: b.id, title: b.title, total: s.total, answered: s.answered, correct: s.correct,
                              lastStudied: studied[b.id])
        }
        let recent = Set(WidgetSnapshot.recentKeys(400))
        WidgetBridge.shared.publish(WidgetSnapshot(updatedAt: Date(),
                                                   daily: user.daily.filter { recent.contains($0.key) },
                                                   dailyCorrect: user.dailyCorrect.filter { recent.contains($0.key) },
                                                   studyMs: user.studyMs.filter { recent.contains($0.key) },
                                                   wrongCount: wrongCount,
                                                   banks: list),
                                    force: force)
    }

    /// 每个题库最近一次做题的时间
    private var lastStudied: [String: Date] {
        var result: [String: Date] = [:]
        for (k, r) in user.records {
            guard let id = QRef(key: k)?.bankId else { continue }
            if let d = result[id], d >= r.date { continue }
            result[id] = r.date
        }
        return result
    }

    // MARK: - 查询

    /// 有错题的题库（按题库分组）
    var wrongGroups: [BankGroup] {
        banks.map { BankGroup(bankId: $0.id, title: $0.title, count: wrongRefs(bankId: $0.id).count) }.filter { $0.count > 0 }
    }

    /// 有收藏的题库（按题库分组）
    var favoriteGroups: [BankGroup] {
        banks.map { BankGroup(bankId: $0.id, title: $0.title, count: favoriteRefs(bankId: $0.id).count) }.filter { $0.count > 0 }
    }

    func bank(_ id: String) -> QuestionBank? {
        guard let i = bankIndex[id], i < banks.count else { return nil }
        return banks[i]
    }

    func allowsCalculation(_ ref: QRef) -> Bool {
        bank(ref.bankId)?.requiresCalculation == true
    }

    func question(_ ref: QRef) -> Question? {
        guard let b = bank(ref.bankId), let qi = questionIndex[ref.bankId]?[ref.questionId], qi < b.questions.count else { return nil }
        return b.questions[qi]
    }

    func imageURL(for question: Question, bankId: String) -> URL? {
        guard let path = question.image, !path.isEmpty else { return nil }
        let url = banksURL.appendingPathComponent(bankId, isDirectory: true).appendingPathComponent(path)
        return fm.fileExists(atPath: url.path) ? url : nil
    }

    func refs(for bankId: String) -> [QRef] {
        bank(bankId)?.questions.map { QRef(bankId: bankId, questionId: $0.id) } ?? []
    }

    func isFavorite(_ ref: QRef) -> Bool { user.favorites[ref.key] != nil }
    func isWrong(_ ref: QRef) -> Bool { user.wrong[ref.key] != nil }
    func wrongEntry(_ ref: QRef) -> WrongEntry? { user.wrong[ref.key] }
    func record(_ ref: QRef) -> AnswerRecord? { user.records[ref.key] }

    func wrongRefs(bankId: String? = nil) -> [QRef] {
        let key = bankId ?? "*"
        if let c = wrongCache[key] { return c }
        let all: [QRef]
        if let c = wrongCache["*"] {
            all = c
        } else {
            all = user.wrong
                .sorted { $0.value.lastWrong > $1.value.lastWrong }
                .compactMap { QRef(key: $0.key) }
                .filter { question($0) != nil }
            wrongCache["*"] = all
        }
        let result = bankId == nil ? all : all.filter { $0.bankId == bankId }
        wrongCache[key] = result
        return result
    }

    func favoriteRefs(bankId: String? = nil) -> [QRef] {
        let key = bankId ?? "*"
        if let c = favCache[key] { return c }
        let all: [QRef]
        if let c = favCache["*"] {
            all = c
        } else {
            all = user.favorites
                .sorted { $0.value > $1.value }
                .compactMap { QRef(key: $0.key) }
                .filter { question($0) != nil }
            favCache["*"] = all
        }
        let result = bankId == nil ? all : all.filter { $0.bankId == bankId }
        favCache[key] = result
        return result
    }

    func stats(for bankId: String) -> BankStats {
        if let c = statsCache[bankId] { return c }
        let s = computeStats(bankId)
        statsCache[bankId] = s
        return s
    }

    private func computeStats(_ bankId: String) -> BankStats {
        guard let b = bank(bankId) else { return BankStats(total: 0, answered: 0, correct: 0, wrongBook: 0, favorites: 0) }
        var answered = 0
        var correct = 0
        for q in b.questions {
            if let r = user.records[QRef(bankId: bankId, questionId: q.id).key] {
                answered += 1
                if r.correct { correct += 1 }
            }
        }
        return BankStats(total: b.questions.count,
                         answered: answered,
                         correct: correct,
                         wrongBook: wrongRefs(bankId: bankId).count,
                         favorites: favoriteRefs(bankId: bankId).count)
    }

    var totalQuestions: Int { banks.reduce(0) { $0 + $1.questions.count } }
    var wrongCount: Int { wrongRefs().count }
    var favoriteCount: Int { favoriteRefs().count }

    var overallAccuracy: Double {
        if let c = accuracyCache { return c }
        let rs = user.records.values
        let attempts = rs.reduce(0) { $0 + $1.attempts }
        let correct = rs.reduce(0) { $0 + $1.correctCount }
        let v = attempts == 0 ? 0 : Double(correct) / Double(attempts)
        accuracyCache = v
        return v
    }

    var todayCount: Int { user.daily[QuizStore.dayKey(Date())] ?? 0 }
    var todayCorrect: Int { user.dailyCorrect[QuizStore.dayKey(Date())] ?? 0 }
    var todayStudyMinutes: Int { Int((user.studyMs[QuizStore.dayKey(Date())] ?? 0) / 60000) }
    var totalStudyMinutes: Int { Int(user.totalStudyMs / 60000) }

    /// 包括退出阅读页、锁屏和进入后台时最后一段，直接排入写入队列。
    func addStudyTime(_ ms: Int64) {
        guard ms > 0 else { return }
        user.addStudyTime(ms, endingAt: Date())
        flushSave()
    }

    var streakDays: Int {
        var day = Date()
        var count = 0
        if (user.daily[QuizStore.dayKey(day)] ?? 0) == 0 {
            day = Calendar.current.date(byAdding: .day, value: -1, to: day) ?? day
        }
        while (user.daily[QuizStore.dayKey(day)] ?? 0) > 0 {
            count += 1
            guard let prev = Calendar.current.date(byAdding: .day, value: -1, to: day) else { break }
            day = prev
        }
        return count
    }

    /// 最近 7 天每日做题数（从旧到新）
    var lastSevenDays: [(label: String, count: Int)] {
        let f = DateFormatter()
        f.dateFormat = "E"
        f.locale = Locale(identifier: "zh_CN")
        return (0..<7).reversed().map { offset in
            let d = Calendar.current.date(byAdding: .day, value: -offset, to: Date()) ?? Date()
            return (f.string(from: d), user.daily[QuizStore.dayKey(d)] ?? 0)
        }
    }

    static func dayKey(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    // MARK: - 修改

    /// One commit for a complete exam. Ungraded actions never alter accuracy or the wrong book.
    func recordStudy(_ actions: [StudyAction]) {
        guard !actions.isEmpty else { return }
        var u = user
        let ids = Set(actions.map { $0.id })
        let previous = u.studyLog.filter { ids.contains($0.id) }
        if !previous.isEmpty { u.studyLog.removeAll { ids.contains($0.id) } }


        for action in actions {
            if let correct = action.correct {
                apply(&u, ref: action.ref, selected: action.selected, correct: correct, duration: action.durationMs)
            }
            let ai = previous.first(where: { $0.id == action.id && $0.key == action.ref.key })?.ai ?? []
            u.studyLog.append(action.entry(bank: bank(action.ref.bankId)?.title ?? action.ref.bankId,
                                          record: u.records[action.ref.key], ai: ai))
        }
        if u.studyLog.count > StudyLogEntry.limit { u.studyLog.removeFirst(u.studyLog.count - StudyLogEntry.limit) }
        user = u
        saveUser()
    }

    func recordAI(_ kind: String, ref: QRef, logID: String) {
        var u = user
        let event = StudyAI(at: StudyLogEntry.now, kind: kind)
        if let index = u.studyLog.lastIndex(where: { $0.id == logID && $0.key == ref.key }) {
            var entry = u.studyLog.remove(at: index)
            entry.ai.append(event)
            u.studyLog.append(entry)
        } else if let q = question(ref) {
            let action = StudyAction(id: logID, ref: ref, question: q, mode: "单题讲解", ungraded: "ai")
            u.studyLog.append(action.entry(bank: bank(ref.bankId)?.title ?? ref.bankId,
                                          record: u.records[ref.key], ai: [event]))
            if u.studyLog.count > StudyLogEntry.limit { u.studyLog.removeFirst() }
        } else { return }
        user = u
        saveUser()
    }

    func clearStudyLog() {
        user.studyLog = []
        saveUser()
    }

    private func apply(_ u: inout UserData, ref: QRef, selected: [String], correct: Bool, duration: Int64) {
        let now = Date()
        var r = u.records[ref.key] ?? AnswerRecord(selected: [], correct: false, date: now, attempts: 0, correctCount: 0)
        r.memory = MemorySlot.next(u.records[ref.key], correct: correct, duration: duration, now: now)
        r.selected = selected
        r.correct = correct
        r.date = now
        r.attempts += 1
        if correct { r.correctCount += 1 }
        u.records[ref.key] = r

        if correct {
            if var w = u.wrong[ref.key] {
                w.streak += 1
                let threshold = SettingsStore.shared.autoRemoveThreshold
                if threshold > 0 && w.streak >= threshold {
                    u.wrong[ref.key] = nil
                } else {
                    u.wrong[ref.key] = w
                }
            }
        } else {
            var w = u.wrong[ref.key] ?? WrongEntry(wrongCount: 0, streak: 0, lastWrong: now, lastSelected: [])
            w.wrongCount += 1
            w.streak = 0
            w.lastWrong = now
            w.lastSelected = selected
            u.wrong[ref.key] = w
        }

        let day = QuizStore.dayKey(now)
        u.daily[day, default: 0] += 1
        if correct { u.dailyCorrect[day, default: 0] += 1 }
    }

    func setFavorite(_ favorite: Bool, for ref: QRef) {
        guard isFavorite(ref) != favorite else { return }
        user.favorites[ref.key] = favorite ? Date() : nil
        saveUser()
    }

    @discardableResult
    func toggleFavorite(_ ref: QRef) -> Bool {
        let favorite = !isFavorite(ref)
        setFavorite(favorite, for: ref)
        return favorite
    }

    func addToWrong(_ ref: QRef) {
        guard user.wrong[ref.key] == nil else { return }
        user.wrong[ref.key] = WrongEntry(wrongCount: 1, streak: 0, lastWrong: Date(), lastSelected: [])
        saveUser()
    }

    func removeWrong(_ ref: QRef) {
        user.wrong[ref.key] = nil
        saveUser()
    }

    func clearWrong(bankId: String? = nil) {
        if let id = bankId {
            user.wrong = user.wrong.filter { QRef(key: $0.key)?.bankId != id }
        } else {
            user.wrong = [:]
        }
        saveUser()
    }

    func clearFavorites(bankId: String? = nil) {
        if let id = bankId {
            user.favorites = user.favorites.filter { QRef(key: $0.key)?.bankId != id }
        } else {
            user.favorites = [:]
        }
        saveUser()
    }

    func resetProgress(bankId: String) {
        var u = user
        u.studyLog.removeAll { QRef(key: $0.key)?.bankId == bankId }
        u.records = u.records.filter { QRef(key: $0.key)?.bankId != bankId }
        u.sequence[bankId] = nil
        QuizStore.sequenceOverrides[bankId] = nil
        user = u
        saveUser()
    }

    func resetAllRecords() {
        var u = user
        u.studyLog = []
        u.records = [:]
        u.sequence = [:]
        QuizStore.sequenceOverrides = [:]
        u.daily = [:]
        u.dailyCorrect = [:]
        user = u
        saveUser()
    }

    /// 顺序练习进度不触发界面刷新（翻题时频繁变化），保存时再合并
    private static var sequenceOverrides: [String: Int] = [:]

    func sequenceIndex(bankId: String) -> Int { QuizStore.sequenceOverrides[bankId] ?? user.sequence[bankId] ?? 0 }

    func setSequenceIndex(_ i: Int, bankId: String) {
        guard sequenceIndex(bankId: bankId) != i else { return }
        QuizStore.sequenceOverrides[bankId] = i
        saveUser()
    }

    func cachedAI(_ ref: QRef) -> String? { user.aiCache[ref.key] }

    func setCachedAI(_ text: String?, for ref: QRef) {
        user.aiCache[ref.key] = text
        saveUser()
    }

    func deleteBank(_ id: String) {
        PrepNotebook.remove(id)
        try? FormulaLibrary.shared.reset(id)
        MathArchive.remove(id)
        try? fm.removeItem(at: banksURL.appendingPathComponent(id, isDirectory: true))
        var u = user
        let keep: (String) -> Bool = { QRef(key: $0)?.bankId != id }
        u.studyLog.removeAll { !keep($0.key) }
        u.records = u.records.filter { keep($0.key) }
        u.wrong = u.wrong.filter { keep($0.key) }
        u.favorites = u.favorites.filter { keep($0.key) }
        u.aiCache = u.aiCache.filter { keep($0.key) }
        u.sequence[id] = nil
        user = u
        saveUser()
        setBanks(banks.filter { $0.id != id })
        publishWidget(force: true)
    }

    func renameBank(_ id: String, title: String) {
        guard var b = bank(id) else { return }
        b.title = title
        writeBank(b)
        setBanks(banks.map { $0.id == id ? b : $0 })
    }

    private func writeBank(_ bank: QuestionBank) {
        let dir = banksURL.appendingPathComponent(bank.id, isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        if let data = try? BankParser.makeEncoder().encode(bank) {
            try? data.write(to: dir.appendingPathComponent("bank.json"), options: .atomic)
        }
    }

    // MARK: - 会话

    func makeSession(bankId: String?, mode: QuizMode, recite: Bool = false, refs customRefs: [QRef]? = nil, shuffleOptions: Bool = false) -> QuizSession? {
        var refs: [QRef] = []
        var startIndex = 0
        switch mode {
        case .sequential:
            guard let id = bankId else { return nil }
            refs = self.refs(for: id)
            startIndex = min(sequenceIndex(bankId: id), max(refs.count - 1, 0))
        case .random:
            if let id = bankId { refs = self.refs(for: id) } else { refs = banks.flatMap { self.refs(for: $0.id) } }
            refs.shuffle()
        case .byType(let type):
            guard let id = bankId, let b = bank(id) else { return nil }
            refs = b.questions.filter { $0.type == type }.map { QRef(bankId: id, questionId: $0.id) }
        case .chapter(let c):
            guard let id = bankId, let b = bank(id) else { return nil }
            refs = b.questions.filter { $0.chapter == c }.map { QRef(bankId: id, questionId: $0.id) }
        case .wrong, .randomWrong:
            refs = wrongRefs(bankId: bankId)
            if mode == .randomWrong { refs.shuffle() }
        case .favorites:
            refs = favoriteRefs(bankId: bankId)
        case .memory:
            guard let id = bankId, !id.isEmpty, bank(id) != nil else { return nil }
            refs = MemoryPlan(store: self, bankID: id).batch
        case .custom:
            refs = (customRefs ?? []).filter { question($0) != nil }
        }
        guard !refs.isEmpty else { return nil }
        let title: String
        if case .chapter(let c) = mode {
            title = c
        } else if let id = bankId, let b = bank(id) {
            title = mode == .sequential || mode == .random ? b.title : "\(b.title) · \(mode.title)"
        } else {
            title = mode.title
        }
        return QuizSession(store: self, title: title, mode: mode, bankId: bankId, refs: refs, startIndex: startIndex, recite: recite, shuffleOptions: shuffleOptions)
    }

    // MARK: - 导入

    func importFiles(_ urls: [URL], completion: (([QuestionBank]) -> Void)? = nil) {
        guard !urls.isEmpty else { return }
        isImporting = true
        let banksURL = self.banksURL
        ioQueue.async {
            var imported: [QuestionBank] = []
            var errors: [String] = []
            var restore: PendingRestore?
            for url in urls {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                do {
                    switch try QuizStore.importFile(url, banksURL: banksURL) {
                    case .banks(let list): imported += list
                    case .backup(let p):
                        if let old = restore { try? FileManager.default.removeItem(at: old.tempDir) }
                        restore = p
                    }
                } catch {
                    errors.append("\(url.lastPathComponent)：\(error.localizedDescription)")
                }
                // 清理系统复制进来的副本（Inbox 或 <Bundle ID>-Inbox）
                if url.path.contains("Inbox/") { try? FileManager.default.removeItem(at: url) }
            }
            DispatchQueue.main.async {
                self.isImporting = false
                if !imported.isEmpty {
                    let ids = Set(imported.map { $0.id })
                    for id in ids { try? FormulaLibrary.shared.reset(id) }
                    var list = self.banks.filter { !ids.contains($0.id) }
                    list.insert(contentsOf: imported, at: 0)
                    self.setBanks(list)
                    self.publishWidget(force: true)
                }
                if let r = restore {
                    self.cancelRestore()
                    self.pendingRestore = r
                    // 只选了备份文件：等用户确认，不弹导入结果
                    if imported.isEmpty && errors.isEmpty { return }
                }
                let total = imported.reduce(0) { $0 + $1.questions.count }
                if errors.isEmpty {
                    self.importNotice = ImportNotice(success: true,
                                                     title: "导入成功",
                                                     message: "已导入 \(imported.count) 个题库，共 \(total) 道题")
                } else {
                    let ok = imported.isEmpty ? "" : "成功导入 \(imported.count) 个题库（\(total) 题）。\n"
                    self.importNotice = ImportNotice(success: !imported.isEmpty,
                                                     title: imported.isEmpty ? "导入失败" : "部分导入成功",
                                                     message: ok + errors.joined(separator: "\n"))
                }
                if !imported.isEmpty { Feedback.complete() } else { Feedback.wrong() }
                completion?(imported)
            }
        }
    }

    private enum ImportResult {
        case banks([QuestionBank])
        case backup(PendingRestore)
    }

    private static func importFile(_ url: URL, banksURL: URL) throws -> ImportResult {
        let fm = FileManager.default
        let ext = url.pathExtension.lowercased()
        let baseName = url.deletingPathExtension().lastPathComponent

        if ext == "json" {
            let data = try Data(contentsOf: url)
            var bank = try BankParser.parse(data: data, fallbackTitle: baseName)
            bank.importedAt = Date()
            try save(bank, assetsFrom: nil, banksURL: banksURL)
            return .banks([bank])
        }

        // 解压 ZIP
        let temp = fm.temporaryDirectory.appendingPathComponent("import-" + UUID().uuidString, isDirectory: true)
        var keepTemp = false
        defer { if !keepTemp { try? fm.removeItem(at: temp) } }
        try MiniZip.extract(zipURL: url, to: temp)

        // 全局备份：先读取校验，确认后再恢复
        if let root = BackupCodec.locate(in: temp) {
            let content = try BackupCodec.read(from: root)
            keepTemp = true
            return .backup(PendingRestore(content: content, tempDir: temp))
        }

        var jsonFiles: [URL] = []
        if let e = fm.enumerator(at: temp, includingPropertiesForKeys: nil) {
            for case let f as URL in e where f.pathExtension.lowercased() == "json" {
                jsonFiles.append(f)
            }
        }
        // 优先 bank.json
        let preferred = jsonFiles.filter { $0.lastPathComponent.lowercased() == "bank.json" }
        let candidates = preferred.isEmpty ? jsonFiles : preferred
        guard !candidates.isEmpty else {
            throw NSError(domain: "Import", code: 1, userInfo: [NSLocalizedDescriptionKey: "压缩包中没有找到题库 JSON 文件"])
        }

        var result: [QuestionBank] = []
        var lastError: Error?
        for file in candidates.sorted(by: { $0.path < $1.path }) {
            do {
                let data = try Data(contentsOf: file)
                let fallback = candidates.count == 1 ? baseName : file.deletingPathExtension().lastPathComponent
                var bank = try BankParser.parse(data: data, fallbackTitle: fallback)
                bank.importedAt = Date()
                try save(bank, assetsFrom: file.deletingLastPathComponent(), banksURL: banksURL)
                result.append(bank)
            } catch {
                lastError = error
            }
        }
        if result.isEmpty, let e = lastError { throw e }
        return .banks(result)
    }

    private static func save(_ bank: QuestionBank, assetsFrom dir: URL?, banksURL: URL) throws {
        let fm = FileManager.default
        let dest = banksURL.appendingPathComponent(bank.id, isDirectory: true)
        if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
        try fm.createDirectory(at: dest, withIntermediateDirectories: true)
        if let dir = dir {
            let items = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
            for item in items where item.pathExtension.lowercased() != "json" {
                try? fm.copyItem(at: item, to: dest.appendingPathComponent(item.lastPathComponent))
            }
        }
        let data = try BankParser.makeEncoder().encode(bank)
        try data.write(to: dest.appendingPathComponent("bank.json"), options: .atomic)
    }
}
