import Foundation

// 全局备份：题库 + 学习记录 + 考试记录 + 全部设置，三个版本（iOS / iOS Lite / 安卓）通用。
//
// ZIP 结构（与安卓 Backup.kt 保持一致，日期一律为毫秒时间戳）：
//   backup.json              清单：format / version / platform / createdAt / 数量
//   settings.json (v1) 或 settings.enc (v2，加密所有设置及 AI、搜索 Key)
//   userdata.json            做题记录、错题、收藏、AI 讲解、进度、每日统计
//   exams.json               考试记录
//   banks/<序号>/bank.json    题库及其图片

struct BackupManifest: Codable, Equatable {
    static let formatName = "shuati-backup"
    static let currentVersion = 2

    var format: String
    var version: Int
    var appVersion: String
    var platform: String
    var createdAt: Date
    var bankCount: Int
    var questionCount: Int
    var examCount: Int

    var platformTitle: String {
        switch platform {
        case "ios": return "iOS 版"
        case "ios-lite": return "iOS 兼容版"
        case "android": return "安卓版"
        default: return platform
        }
    }
}

struct BackupSettings: Codable, Equatable {
    var soundEnabled: Bool?
    var hapticsEnabled: Bool?
    var autoRemoveThreshold: Int?
    var autoNextOnCorrect: Bool?
    var animatedBackground: Bool?
    var aiBaseURL: String?
    var aiModel: String?
    var aiSystemPrompt: String?
    var aiTemperature: Double?
    var teacherEffort: String?
    var reviewEffort: String?
    var aiKey: String?
    var webSearchEnabled: Bool?
    var searchEngine: String?
    /// 各搜索服务商的 Key：bocha / zhipu / tavily
    var searchKeys: [String: String]?
    var aiProviders: AIProviders?

    var hasKeys: Bool {
        !(aiKey ?? "").isEmpty || aiProviders?.items.contains(where: { !$0.apiKey.isEmpty }) == true ||
            searchKeys?.values.contains(where: { !$0.isEmpty }) == true
    }
}

struct BackupBank {
    var bank: QuestionBank
    /// 存放 bank.json 与图片的目录
    var directory: URL
}

struct BackupContent {
    var manifest: BackupManifest
    var settings: BackupSettings?
    var locked: LockedSettings? = nil
    var user: UserData
    var exams: [ExamRecord]
    var banks: [BackupBank]
}

enum BackupCodec {

    enum BackupError: LocalizedError {
        case notBackup
        case newerVersion
        case damaged(String)

        var errorDescription: String? {
            switch self {
            case .notBackup: return "这不是刷题 App 的备份文件"
            case .newerVersion: return "这份备份来自更新版本的 App，请先升级再导入"
            case .damaged(let part): return "备份文件不完整或已损坏（\(part)）"
            }
        }
    }

    // MARK: 编解码：日期为毫秒整数，读取时兼容 ISO8601

    static func makeEncoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .custom { date, encoder in
            var c = encoder.singleValueContainer()
            try c.encode(Int64((date.timeIntervalSince1970 * 1000).rounded()))
        }
        return e
    }

    static func makeDecoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { decoder in
            let c = try decoder.singleValueContainer()
            if let ms = try? c.decode(Double.self) { return Date(timeIntervalSince1970: ms / 1000) }
            let s = try c.decode(String.self)
            if let date = ISO8601DateFormatter().date(from: s) { return date }
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "无法识别的日期")
        }
        return d
    }

    /// 严格解析：任何一部分格式不对都报错，避免恢复出残缺数据
    private struct StrictUser: Decodable {
        var studyLog: [StudyLogEntry]?
        var records: [String: AnswerRecord]?
        var wrong: [String: WrongEntry]?
        var favorites: [String: Date]?
        var aiCache: [String: String]?
        var sequence: [String: Int]?
        var daily: [String: Int]?
        var dailyCorrect: [String: Int]?
    }

    // MARK: 写入

    static func write(_ content: BackupContent, to url: URL, password: String? = nil) throws {
        guard let settings = content.settings, content.locked == nil else { throw BackupError.damaged("设置") }
        if settings.hasKeys && password == nil { throw LockedSettings.Failure.passwordRequired }
        let enc = makeEncoder()
        var manifest = content.manifest
        manifest.version = password == nil ? 1 : BackupManifest.currentVersion
        let header = try enc.encode(manifest)
        let json = try enc.encode(settings)
        let payload = try password.map { try LockedSettings.seal(json, password: $0, manifest: header) } ?? json
        let fm = FileManager.default
        try? fm.removeItem(at: url)
        let zip = try ZipWriter(url: url)
        try zip.add("backup.json", data: header)
        try zip.add(password == nil ? "settings.json" : "settings.enc", data: payload)
        try zip.add("userdata.json", data: enc.encode(content.user))
        try zip.add("exams.json", data: enc.encode(content.exams))
        for (i, item) in content.banks.enumerated() {
            let prefix = String(format: "banks/%04d/", i + 1)
            try zip.add(prefix + "bank.json", data: enc.encode(item.bank))
            for asset in assets(in: item.directory) {
                try autoreleasepool {
                    try zip.add(prefix + asset.path, data: Data(contentsOf: asset.url, options: .mappedIfSafe))
                }
            }
        }
        zip.finish()
    }

    /// 题库目录下除 JSON 以外的文件（图片），路径相对于该目录
    static func assets(in dir: URL) -> [(path: String, url: URL)] {
        let fm = FileManager.default
        var result: [(path: String, url: URL)] = []
        func walk(_ d: URL, _ prefix: String) {
            let items = (try? fm.contentsOfDirectory(at: d, includingPropertiesForKeys: [.isDirectoryKey])) ?? []
            for item in items.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                let path = prefix + item.lastPathComponent
                if (try? item.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                    walk(item, path + "/")
                } else if item.pathExtension.lowercased() != "json" {
                    result.append((path: path, url: item))
                }
            }
        }
        walk(dir, "")
        return result
    }

    // MARK: 读取

    /// 在解压目录中查找备份根目录（允许外面多套一层文件夹）
    static func locate(in dir: URL) -> URL? {
        let fm = FileManager.default
        if fm.fileExists(atPath: dir.appendingPathComponent("backup.json").path) { return dir }
        let subs = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        return subs.first { fm.fileExists(atPath: $0.appendingPathComponent("backup.json").path) }
    }

    static func read(from root: URL) throws -> BackupContent {
        let dec = makeDecoder()
        func load<T: Decodable>(_ type: T.Type, _ name: String, _ label: String) throws -> T {
            guard let data = try? Data(contentsOf: root.appendingPathComponent(name)) else { throw BackupError.damaged("缺少\(label)") }
            do { return try dec.decode(type, from: data) } catch { throw BackupError.damaged(label + reason(error)) }
        }
        guard let data = try? Data(contentsOf: root.appendingPathComponent("backup.json")),
              let manifest = try? dec.decode(BackupManifest.self, from: data),
              manifest.format == BackupManifest.formatName else { throw BackupError.notBackup }
        guard manifest.version <= BackupManifest.currentVersion else { throw BackupError.newerVersion }

        let encrypted = root.appendingPathComponent("settings.enc")
        let settings: BackupSettings?
        let locked: LockedSettings?
        if manifest.version == 2 {
            guard !FileManager.default.fileExists(atPath: root.appendingPathComponent("settings.json").path),
                  let bytes = try? Data(contentsOf: encrypted), bytes.count > 44 else {
                throw BackupError.damaged("加密设置")
            }
            settings = nil
            locked = LockedSettings(data: bytes, manifest: data)
        } else {
            guard manifest.version == 1, !FileManager.default.fileExists(atPath: encrypted.path) else {
                throw BackupError.damaged("设置格式")
            }
            settings = try load(BackupSettings.self, "settings.json", "设置")
            locked = nil
        }
        let raw = try load(StrictUser.self, "userdata.json", "学习记录")
        let exams = try load([ExamRecord].self, "exams.json", "考试记录")
        var user = UserData()
        user.studyLog = Array((raw.studyLog ?? []).suffix(StudyLogEntry.limit))
        user.records = raw.records ?? [:]
        user.wrong = raw.wrong ?? [:]
        user.favorites = raw.favorites ?? [:]
        user.aiCache = raw.aiCache ?? [:]
        user.sequence = raw.sequence ?? [:]
        user.daily = raw.daily ?? [:]
        user.dailyCorrect = raw.dailyCorrect ?? [:]

        var banks: [BackupBank] = []
        var seen = Set<String>()
        let dirs = (try? FileManager.default.contentsOfDirectory(at: root.appendingPathComponent("banks"), includingPropertiesForKeys: nil)) ?? []
        for dir in dirs.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            guard let data = try? Data(contentsOf: dir.appendingPathComponent("bank.json")) else { continue }
            let bank: QuestionBank
            do { bank = try dec.decode(QuestionBank.self, from: data) } catch { throw BackupError.damaged("题库 \(dir.lastPathComponent)" + reason(error)) }
            // id 会用作文件夹名，必须是单层的安全名称
            guard !bank.id.isEmpty, bank.id != ".", bank.id != "..", !bank.id.contains("/"), !seen.contains(bank.id) else {
                throw BackupError.damaged("题库 \(bank.title)")
            }
            seen.insert(bank.id)
            banks.append(BackupBank(bank: bank, directory: dir))
        }
        guard banks.count == manifest.bankCount else { throw BackupError.damaged("题库数量不符") }
        return BackupContent(manifest: manifest, settings: settings, locked: locked, user: user, exams: exams, banks: banks)
    }

    /// 解析出错的字段位置，便于定位问题
    private static func reason(_ error: Error) -> String {
        guard let e = error as? DecodingError else { return "" }
        let path: [CodingKey]
        switch e {
        case .typeMismatch(_, let c), .valueNotFound(_, let c), .dataCorrupted(let c): path = c.codingPath
        case .keyNotFound(let k, let c): path = c.codingPath + [k]
        @unknown default: path = []
        }
        return path.isEmpty ? "" : "：" + path.map { $0.stringValue }.joined(separator: ".")
    }

    // MARK: 安装题库

    /// 写好新的题库目录后整体替换旧目录；中途失败会还原旧数据
    static func installBanks(_ banks: [BackupBank], at banksURL: URL) throws {
        let fm = FileManager.default
        let parent = banksURL.deletingLastPathComponent()
        let fresh = parent.appendingPathComponent("Banks.new", isDirectory: true)
        let old = parent.appendingPathComponent("Banks.old", isDirectory: true)
        try? fm.removeItem(at: fresh)
        try fm.createDirectory(at: fresh, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: fresh) }
        let enc = BankParser.makeEncoder()
        for item in banks {
            let dest = fresh.appendingPathComponent(item.bank.id, isDirectory: true)
            try fm.createDirectory(at: dest, withIntermediateDirectories: true)
            try enc.encode(item.bank).write(to: dest.appendingPathComponent("bank.json"), options: .atomic)
            for asset in assets(in: item.directory) {
                var target = dest
                for c in asset.path.split(separator: "/") { target.appendPathComponent(String(c)) }
                try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                try fm.copyItem(at: asset.url, to: target)
            }
        }
        try? fm.removeItem(at: old)
        if fm.fileExists(atPath: banksURL.path) { try fm.moveItem(at: banksURL, to: old) }
        do {
            try fm.moveItem(at: fresh, to: banksURL)
        } catch {
            try? fm.moveItem(at: old, to: banksURL)
            throw error
        }
        try? fm.removeItem(at: old)
    }

    /// 上次恢复中途被系统终止时，把旧题库目录放回原位
    static func recoverIfNeeded(banksURL: URL) {
        let fm = FileManager.default
        let old = banksURL.deletingLastPathComponent().appendingPathComponent("Banks.old", isDirectory: true)
        guard fm.fileExists(atPath: old.path) else { return }
        if fm.fileExists(atPath: banksURL.path) { try? fm.removeItem(at: old) } else { try? fm.moveItem(at: old, to: banksURL) }
    }
}
