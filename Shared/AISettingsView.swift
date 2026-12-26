import SwiftUI

/// Shared by the glass and compatibility editions; the surrounding form uses each app's settings style.
struct AISettingsView: View {
    @EnvironmentObject private var settings: SettingsStore
    @State private var editor: AIProvider?

    @ViewBuilder
    private func intensity(_ title: String, icon: String, value: Binding<String>) -> some View {
        Toggle(isOn: Binding(get: { !value.wrappedValue.isEmpty },
                             set: { value.wrappedValue = $0 ? "medium" : "" })) {
            Label(title, systemImage: icon)
        }
        if !value.wrappedValue.isEmpty {
            Picker(title + "思考强度", selection: value) {
                Text("低").tag("low")
                Text("中").tag("medium")
                Text("高").tag("high")
            }.pickerStyle(SegmentedPickerStyle())
        }
    }

    var body: some View {
        Form {
            providers
            Section(header: Text("自定义思考强度"), footer: Text("关闭时使用服务商默认设置。开启后需模型支持 reasoning_effort；较高强度可能更慢、消耗更多 Token。仅显示最终回答。")) {
                intensity("AI 老师", icon: "sparkles", value: $settings.teacherEffort)
                intensity("今日总结", icon: "chart.bar.fill", value: $settings.reviewEffort)
            }
            Section(header: Text("通用设置"), footer: Text("温度、联网搜索和提示词由所有服务商共用。")) {
                HStack {
                    Label("温度（创造性）", systemImage: "slider.horizontal.3")
                    Spacer()
                    Text(String(format: "%.1f", settings.aiTemperature)).foregroundColor(.secondary)
                }
                Slider(value: $settings.aiTemperature, in: 0...1.5, step: 0.1)
            }
            webSearch
            Section(header: Text("系统提示词"), footer: Text("可以自定义 AI 老师的讲解风格，例如“请结合法条讲解”或“用通俗的比喻讲解”。")) {
                TextEditor(text: $settings.aiSystemPrompt).frame(minHeight: 120)
                Button("恢复默认提示词") { settings.aiSystemPrompt = SettingsStore.defaultSystemPrompt }
            }
        }
        .aiFormStyle()
        .navigationBarTitle("AI 讲解接口", displayMode: .inline)
        .sheet(item: $editor) { provider in
            AIProviderEditor(original: provider, settings: settings)
        }
    }

    private var providers: some View {
        Section(header: Text("我的服务商"), footer:
            Text(settings.providers.items.isEmpty
                 ? "可添加多个兼容 OpenAI 的接口，也可以为同一服务商保存不同的模型或密钥。"
                 : "点按服务商即可切换。新请求使用勾选的接口，已缓存的讲解保持不变。")) {
            ForEach(settings.providers.items) { provider in
                providerRow(provider)
            }
            Button(action: { Feedback.tap(); editor = AIProvider() }) {
                Label("添加服务商", systemImage: "plus.circle.fill")
                    .font(.body.weight(.semibold)).frame(minHeight: 36)
            }
            if let active = settings.providers.active, active.configured {
                AIConnectionTest(provider: active)
            }
        }
    }

    private func providerRow(_ provider: AIProvider) -> some View {
        let selected = settings.providers.activeID == provider.id
        return HStack(spacing: 4) {
            Button(action: {
                guard !selected else { return }
                Feedback.select()
                settings.selectProvider(provider.id)
            }) {
                HStack(spacing: 12) {
                    Text(String(provider.name.prefix(1)).uppercased())
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundColor(selected ? .white : .accentColor)
                        .frame(width: 38, height: 38)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(LinearGradient(gradient: Gradient(colors: selected
                                ? [.accentColor, Color(red: 0.59, green: 0.36, blue: 0.96)]
                                : [Color.accentColor.opacity(0.15), Color.accentColor.opacity(0.09)]),
                                startPoint: .topLeading, endPoint: .bottomTrailing)))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(provider.name).font(.headline).lineLimit(1).foregroundColor(.primary)
                        Text(provider.configured ? provider.model : "待完善配置")
                            .font(.subheadline).foregroundColor(.secondary).lineLimit(1)
                        if let host = provider.endpointURL?.host {
                            Text(host).font(.caption).foregroundColor(.secondary).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 21)).foregroundColor(selected ? .accentColor : .secondary.opacity(0.45))
                }
                .padding(.vertical, 6).contentShape(Rectangle())
            }
            .buttonStyle(PlainButtonStyle())
            .accessibilityLabel(Text("\(provider.name)，\(provider.model)"))
            .accessibility(addTraits: selected ? .isSelected : [])
            Button(action: { Feedback.tap(); editor = provider }) {
                Image(systemName: "pencil").font(.body).foregroundColor(.secondary)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(PlainButtonStyle())
            .accessibilityLabel(Text("编辑 " + provider.name))
        }
    }

    private var webSearch: some View {
        Section(header: Text("联网搜索"), footer: Text("模型需支持工具调用。智谱 Web Search 可复用当前智谱接口的 Key，其他搜索服务需单独配置。")) {
            Toggle(isOn: $settings.webSearchEnabled) {
                Label("允许 AI 联网搜索", systemImage: "globe")
            }
            if settings.webSearchEnabled {
                Picker("搜索服务", selection: Binding(get: { settings.searchEngine },
                    set: { settings.selectSearchEngine($0); Feedback.select() })) {
                    ForEach(SearchEngine.allCases) { Text($0.title).tag($0) }
                }
                SecureField("搜索 API Key · " + settings.searchEngine.keyHint, text: $settings.searchKey)
                    .autocapitalization(.none).disableAutocorrection(true)
                if settings.searchEngine == .deepseek {
                    Text("搜索词和网址将发给 DeepSeek，按官方规则计费。此 Key 也可用于备考资料识别。").font(.footnote).foregroundColor(.secondary)
                }
                Text(WebSearch.effectiveKey(settings).isEmpty ? "填写搜索 Key 后，AI 才能联网" : "已启用：AI 会在需要时自动搜索")
                    .font(.footnote).foregroundColor(.secondary)
            }
        }
    }
}

private struct AIProviderEditor: View {
    @Environment(\.presentationMode) private var presentation
    @ObservedObject var settings: SettingsStore
    @State private var draft: AIProvider
    @State private var reveal = false
    @State private var confirm = false
    private let editing: Bool

    init(original: AIProvider, settings: SettingsStore) {
        self.settings = settings
        _draft = State(initialValue: original)
        editing = settings.providers.items.contains { $0.id == original.id }
    }

    var body: some View {
        NavigationView {
            Form {
                Section(footer: Text("支持 OpenAI 兼容接口（/chat/completions）。选择预设可快速填入名称、地址和模型。")) {
                    Menu {
                        ForEach(AIPreset.all) { p in
                            Button(p.name) { Feedback.select(); reveal = false; draft.fill(p) }
                        }
                    } label: {
                        HStack {
                            Label("使用服务商预设", systemImage: "wand.and.stars")
                            Spacer()
                            Image(systemName: "chevron.down").font(.caption)
                        }
                    }
                }
                Section(header: Text("接口配置"), footer: Text("修改 API 地址后需重新填写 Key。取消编辑不会更改已保存的配置。")) {
                    field("显示名称", "例如：工作账号", $draft.name)
                    field("API 地址", "https://api.example.com/v1", Binding(
                        get: { draft.baseURL }, set: { draft.changeAddress($0); reveal = false }))
                        .keyboardType(.URL)
                    if !draft.baseURL.isEmpty && draft.endpointURL == nil {
                        Text("请填写有效的 HTTP 或 HTTPS 地址，不含账号、查询参数或片段。")
                            .font(.footnote).foregroundColor(.red)
                    }
                    field("模型名称", "例如：deepseek-chat", $draft.model)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("API Key").font(.caption).foregroundColor(.secondary)
                        HStack {
                            if reveal { TextField("填写 API Key", text: $draft.apiKey) }
                            else { SecureField("填写 API Key", text: $draft.apiKey) }
                            Button(action: { reveal.toggle() }) {
                                Image(systemName: reveal ? "eye.slash" : "eye").frame(width: 44, height: 44)
                            }
                            .buttonStyle(PlainButtonStyle())
                            .accessibilityLabel(Text(reveal ? "隐藏密钥" : "显示密钥"))
                        }.autocapitalization(.none).disableAutocorrection(true)
                    }
                }
                Section { AIConnectionTest(provider: draft.trimmed) }
                if editing {
                    Section {
                        Button("删除服务商") { confirm = true }.foregroundColor(.red)
                    }
                }
            }
            .aiFormStyle()
            .navigationBarTitle(editing ? "编辑服务商" : "添加服务商", displayMode: .inline)
            .navigationBarItems(leading: Button("取消") { presentation.wrappedValue.dismiss() },
                trailing: Button(editing ? "保存" : "保存并启用") {
                    settings.saveProvider(draft)
                    Feedback.select()
                    presentation.wrappedValue.dismiss()
                }.disabled(draft.trimmed.name.isEmpty || !draft.configured))
            .alert(isPresented: $confirm) {
                Alert(title: Text("删除「\(draft.name)」？"), message: Text(removalMessage),
                      primaryButton: .destructive(Text("删除")) {
                          settings.removeProvider(draft.id)
                          presentation.wrappedValue.dismiss()
                      }, secondaryButton: .cancel(Text("取消")))
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private var removalMessage: String {
        if draft.id == settings.providers.activeID {
            if let next = settings.providers.items.first(where: { $0.id != draft.id }) {
                return "此配置及密钥将从本机移除，随后切换到「\(next.name)」。"
            }
            return "此配置及密钥将从本机移除。重新添加前将无法请求 AI 讲解。"
        }
        return "此配置及密钥将从本机移除，不影响当前服务商。"
    }

    private func field(_ title: String, _ hint: String, _ binding: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption).foregroundColor(.secondary)
            TextField(hint, text: binding).autocapitalization(.none).disableAutocorrection(true)
        }.padding(.vertical, 3)
    }
}

private struct AIConnectionTest: View {
    let provider: AIProvider
    @State private var token: UUID?
    @State private var result: (Bool, String)?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button(action: test) {
                HStack {
                    Label(token == nil ? "测试连接" : "测试中…", systemImage: "bolt.horizontal.circle.fill")
                    Spacer()
                    if token != nil { ProgressView() }
                }.frame(minHeight: 36)
            }
            .disabled(token != nil || !provider.configured)
            if let status = result {
                Label(status.1, systemImage: status.0 ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .font(.footnote).foregroundColor(status.0 ? .green : .red)
            }
        }
        .onChange(of: provider) { _ in token = nil; result = nil }
    }

    private func test() {
        let request = UUID()
        token = request
        result = nil
        AIChatModel.testConnection(provider: provider) { response in
            guard token == request else { return }
            token = nil
            switch response {
            case .success:
                Feedback.correct()
                result = (true, "连接成功")
            case .failure(let error):
                Feedback.wrong()
                result = (false, error.localizedDescription.replacingOccurrences(of: provider.apiKey, with: "••••"))
            }
        }
    }
}
