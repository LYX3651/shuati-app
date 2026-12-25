import Foundation

struct AIProvider: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    var name = ""
    var baseURL = ""
    var model = ""
    var apiKey = ""

    var trimmed: AIProvider {
        AIProvider(id: id, name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                   baseURL: baseURL.trimmingCharacters(in: .whitespacesAndNewlines),
                   model: model.trimmingCharacters(in: .whitespacesAndNewlines),
                   apiKey: apiKey.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    var endpointURL: URL? {
        let address = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty, !address.contains(where: { $0.isWhitespace }),
              let url = URL(string: address.contains("://") ? address : "https://" + address),
              let scheme = url.scheme?.lowercased(), ["https", "http"].contains(scheme),
              url.host?.isEmpty == false, url.user == nil, url.password == nil,
              url.query == nil, url.fragment == nil else { return nil }
        return url
    }

    var configured: Bool {
        let p = trimmed
        return p.endpointURL != nil && !p.model.isEmpty && !p.apiKey.isEmpty
    }

    mutating func changeAddress(_ value: String) {
        if baseURL != value && !baseURL.isEmpty { apiKey = "" }
        baseURL = value
    }

    mutating func fill(_ preset: AIPreset) {
        changeAddress(preset.baseURL)
        name = preset.name
        model = preset.model
    }
}

/// Selection and credentials travel together; names and URLs need not be unique.
struct AIProviders: Codable, Equatable {
    var items: [AIProvider] = []
    var activeID = ""
    var active: AIProvider? { items.first { $0.id == activeID } }

    static func legacy(_ address: String?, _ model: String?, _ key: String?) -> Self {
        let preset = AIPreset.all[0]
        guard address != nil || model != nil || !(key ?? "").isEmpty else { return Self() }
        let base = address ?? preset.baseURL
        let name = AIPreset.all.first { $0.baseURL == base }?.name ?? "自定义接口"
        let p = AIProvider(name: name, baseURL: base, model: model ?? preset.model, apiKey: key ?? "")
        return Self(items: [p], activeID: p.id)
    }

    func normalized() -> Self {
        var ids = Set<String>()
        var list = items
        for i in list.indices {
            if list[i].id.isEmpty || !ids.insert(list[i].id).inserted {
                list[i].id = UUID().uuidString
            }
        }
        return Self(items: list, activeID: ids.contains(activeID) ? activeID : (list.first?.id ?? ""))
    }

    mutating func save(_ p: AIProvider) {
        if let i = items.firstIndex(where: { $0.id == p.id }) { items[i] = p }
        else { items.append(p); activeID = p.id }
    }

    mutating func remove(_ id: String) {
        items.removeAll { $0.id == id }
        if activeID == id { activeID = items.first?.id ?? "" }
    }

    // Only metadata goes to defaults. Each secret uses its own Keychain account.
    private static let storageKey = "aiProviders.v1"
    private static func account(_ id: String) -> String { "aiProviderKey_" + id }

    static func load(_ defaults: UserDefaults) -> Self {
        if let data = defaults.data(forKey: storageKey),
           var saved = try? JSONDecoder().decode(Self.self, from: data) {
            for i in saved.items.indices {
                let id = saved.items[i].id
                saved.items[i].apiKey = Keychain.get(account(id)) ?? ""
            }
            return saved.normalized()
        }
        let migrated = legacy(defaults.string(forKey: "aiBaseURL"), defaults.string(forKey: "aiModel"), Keychain.get("aiKey"))
        if !migrated.items.isEmpty {
            migrated.persist(replacing: Self(), in: defaults)
            Keychain.set("", for: "aiKey")
            defaults.removeObject(forKey: "aiBaseURL")
            defaults.removeObject(forKey: "aiModel")
        }
        return migrated
    }

    func persist(replacing old: Self, in defaults: UserDefaults) {
        var metadata = self
        let previous = Dictionary(uniqueKeysWithValues: old.items.map { ($0.id, $0.apiKey) })
        for i in items.indices {
            let p = items[i]
            if previous[p.id] != p.apiKey { Keychain.set(p.apiKey, for: Self.account(p.id)) }
            metadata.items[i].apiKey = ""
        }
        guard let data = try? JSONEncoder().encode(metadata) else { return }
        defaults.set(data, forKey: Self.storageKey)
        let kept = Set(items.map(\.id))
        for id in previous.keys where !kept.contains(id) { Keychain.set("", for: Self.account(id)) }
    }
}
