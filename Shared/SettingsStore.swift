import Foundation
import Security
import Combine

struct AIPreset: Identifiable, Hashable {
    var id: String { name }
    var name: String
    var baseURL: String
    var model: String

    static let all: [AIPreset] = [
        AIPreset(name: "DeepSeek", baseURL: "https://api.deepseek.com/v1", model: "deepseek-chat"),
        AIPreset(name: "通义千问", baseURL: "https://dashscope.aliyuncs.com/compatible-mode/v1", model: "qwen-plus"),
        AIPreset(name: "Kimi (月之暗面)", baseURL: "https://api.moonshot.cn/v1", model: "moonshot-v1-8k"),
        AIPreset(name: "智谱 GLM", baseURL: "https://open.bigmodel.cn/api/paas/v4", model: "glm-4-flash"),
        AIPreset(name: "硅基流动", baseURL: "https://api.siliconflow.cn/v1", model: "deepseek-ai/DeepSeek-V3"),
        AIPreset(name: "豆包 (火山方舟)", baseURL: "https://ark.cn-beijing.volces.com/api/v3", model: "填写接入点ID"),
        AIPreset(name: "OpenAI", baseURL: "https://api.openai.com/v1", model: "gpt-4o-mini"),
        AIPreset(name: "Claude", baseURL: "https://api.anthropic.com/v1", model: "claude-sonnet-5-5")
    ]
}

final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()

    static let defaultSystemPrompt = "你是一位耐心、专业的考试辅导老师。请用简洁清晰的中文讲解题目，重点说明考点、正确答案的依据，以及每个错误选项错在哪里，最后给出便于记忆的技巧。"

    private let defaults = UserDefaults.standard

    @Published var soundEnabled: Bool { didSet { defaults.set(soundEnabled, forKey: "soundEnabled") } }
    @Published var hapticsEnabled: Bool { didSet { defaults.set(hapticsEnabled, forKey: "hapticsEnabled") } }
    /// 错题连续答对多少次后自动移出错题本，0 表示不自动移出
    @Published var autoRemoveThreshold: Int { didSet { defaults.set(autoRemoveThreshold, forKey: "autoRemoveThreshold") } }
    @Published var autoNextOnCorrect: Bool { didSet { defaults.set(autoNextOnCorrect, forKey: "autoNextOnCorrect") } }
    /// 动态背景（关闭可省电、减少卡顿）
    @Published var animatedBackground: Bool { didSet { defaults.set(animatedBackground, forKey: "animatedBackground") } }

    @Published var aiBaseURL: String { didSet { defaults.set(aiBaseURL, forKey: "aiBaseURL") } }
    @Published var aiModel: String { didSet { defaults.set(aiModel, forKey: "aiModel") } }
    @Published var aiSystemPrompt: String { didSet { defaults.set(aiSystemPrompt, forKey: "aiSystemPrompt") } }
    @Published var aiTemperature: Double { didSet { defaults.set(aiTemperature, forKey: "aiTemperature") } }
    @Published var aiKey: String { didSet { Keychain.set(aiKey, for: "aiKey") } }

    /// 允许 AI 联网搜索
    @Published var webSearchEnabled: Bool { didSet { defaults.set(webSearchEnabled, forKey: "webSearchEnabled") } }
    @Published var searchEngine: SearchEngine { didSet { defaults.set(searchEngine.rawValue, forKey: "searchEngine") } }
    @Published var searchKey: String { didSet { Keychain.set(searchKey, for: "searchKey_" + searchEngine.rawValue) } }

    private init() {
        let d = UserDefaults.standard
        soundEnabled = d.object(forKey: "soundEnabled") as? Bool ?? true
        hapticsEnabled = d.object(forKey: "hapticsEnabled") as? Bool ?? true
        autoRemoveThreshold = d.object(forKey: "autoRemoveThreshold") as? Int ?? 2
        autoNextOnCorrect = d.object(forKey: "autoNextOnCorrect") as? Bool ?? false
        animatedBackground = d.object(forKey: "animatedBackground") as? Bool ?? true
        aiBaseURL = d.string(forKey: "aiBaseURL") ?? "https://api.deepseek.com/v1"
        aiModel = d.string(forKey: "aiModel") ?? "deepseek-chat"
        aiSystemPrompt = d.string(forKey: "aiSystemPrompt") ?? SettingsStore.defaultSystemPrompt
        aiTemperature = d.object(forKey: "aiTemperature") as? Double ?? 0.7
        aiKey = Keychain.get("aiKey") ?? ""
        webSearchEnabled = d.object(forKey: "webSearchEnabled") as? Bool ?? true
        let engine = SearchEngine(rawValue: d.string(forKey: "searchEngine") ?? "") ?? .bocha
        searchEngine = engine
        searchKey = Keychain.get("searchKey_" + engine.rawValue) ?? ""
    }

    var aiConfigured: Bool {
        !aiKey.trimmingCharacters(in: .whitespaces).isEmpty && !aiBaseURL.trimmingCharacters(in: .whitespaces).isEmpty && !aiModel.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// 切换搜索服务商时载入对应的 Key
    func selectSearchEngine(_ e: SearchEngine) {
        searchEngine = e
        searchKey = Keychain.get("searchKey_" + e.rawValue) ?? ""
    }

    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.3.0"
    }

    // MARK: - 全局备份

    func backup() -> BackupSettings {
        var keys: [String: String] = [:]
        for e in SearchEngine.allCases { keys[e.rawValue] = Keychain.get("searchKey_" + e.rawValue) ?? "" }
        keys[searchEngine.rawValue] = searchKey
        return BackupSettings(soundEnabled: soundEnabled, hapticsEnabled: hapticsEnabled,
                              autoRemoveThreshold: autoRemoveThreshold, autoNextOnCorrect: autoNextOnCorrect,
                              animatedBackground: animatedBackground,
                              aiBaseURL: aiBaseURL, aiModel: aiModel, aiSystemPrompt: aiSystemPrompt,
                              aiTemperature: (aiTemperature * 100).rounded() / 100, aiKey: aiKey,
                              webSearchEnabled: webSearchEnabled, searchEngine: searchEngine.rawValue, searchKeys: keys)
    }

    func apply(_ b: BackupSettings) {
        if let v = b.soundEnabled { soundEnabled = v }
        if let v = b.hapticsEnabled { hapticsEnabled = v }
        if let v = b.autoRemoveThreshold { autoRemoveThreshold = v }
        if let v = b.autoNextOnCorrect { autoNextOnCorrect = v }
        if let v = b.animatedBackground { animatedBackground = v }
        if let v = b.aiBaseURL { aiBaseURL = v }
        if let v = b.aiModel { aiModel = v }
        if let v = b.aiSystemPrompt { aiSystemPrompt = v }
        if let v = b.aiTemperature { aiTemperature = v }
        if let v = b.aiKey { aiKey = v }
        if let v = b.webSearchEnabled { webSearchEnabled = v }
        for e in SearchEngine.allCases {
            if let v = b.searchKeys?[e.rawValue] { Keychain.set(v, for: "searchKey_" + e.rawValue) }
        }
        selectSearchEngine(b.searchEngine.flatMap { SearchEngine(rawValue: $0) } ?? searchEngine)
    }

    func apply(_ preset: AIPreset) {
        aiBaseURL = preset.baseURL
        aiModel = preset.model
    }
}

enum Keychain {
    private static let service = "com.shuati.app.secure"

    static func set(_ value: String, for account: String) {
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(base as CFDictionary)
        UserDefaults.standard.removeObject(forKey: "kc_fallback_" + account)
        guard !value.isEmpty, let data = value.data(using: .utf8) else { return }
        var add = base
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let status = SecItemAdd(add as CFDictionary, nil)
        if status != errSecSuccess {
            // 钥匙串不可用时退回 UserDefaults（例如部分侧载环境）
            UserDefaults.standard.set(value, forKey: "kc_fallback_" + account)
        }
    }

    static func get(_ account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecSuccess, let data = item as? Data, let s = String(data: data, encoding: .utf8) {
            return s
        }
        return UserDefaults.standard.string(forKey: "kc_fallback_" + account)
    }
}
