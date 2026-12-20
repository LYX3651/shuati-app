import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: QuizStore
    @EnvironmentObject private var settings: SettingsStore
    @State private var confirmAction: DangerAction?
    @State private var showFormat = false
    @State private var exporting = false
    @State private var showPassword = false
    @State private var exportPassword: String?
    @State private var exported: SharedFile?
    @State private var exportError: String?

    enum DangerAction: Identifiable {
        case clearWrong, clearFavorites, clearRecords, clearAI
        var id: Int { hashValue }
        var title: String {
            switch self {
            case .clearWrong: return "清空全部错题"
            case .clearFavorites: return "清空全部收藏"
            case .clearRecords: return "清空全部做题记录"
            case .clearAI: return "清空 AI 讲解缓存"
            }
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                StudyLogSettings()
                Section {
                    NavigationLink {
                        AISettingsView()
                    } label: {
                        SettingRow(icon: "sparkles", color: Theme.violet, title: "AI 讲解接口",
                                   detail: settings.aiConfigured ? settings.aiModel : "未配置")
                    }
                } header: {
                    Text("AI")
                }

                Section {
                    Toggle(isOn: $settings.soundEnabled) {
                        SettingRow(icon: "speaker.wave.2.fill", color: Theme.pink, title: "答题音效")
                    }
                    Toggle(isOn: $settings.hapticsEnabled) {
                        SettingRow(icon: "iphone.radiowaves.left.and.right", color: Theme.cyan, title: "触感反馈")
                    }
                    Toggle(isOn: $settings.autoNextOnCorrect) {
                        SettingRow(icon: "forward.fill", color: Theme.correct, title: "答对自动下一题")
                    }
                    Toggle(isOn: $settings.animatedBackground) {
                        SettingRow(icon: "wand.and.rays", color: Theme.violet, title: "动态背景")
                    }
                    Picker(selection: $settings.autoRemoveThreshold) {
                        Text("不自动移出").tag(0)
                        Text("答对 1 次").tag(1)
                        Text("连续答对 2 次").tag(2)
                        Text("连续答对 3 次").tag(3)
                        Text("连续答对 5 次").tag(5)
                    } label: {
                        SettingRow(icon: "checkmark.arrow.trianglehead.counterclockwise", color: Theme.wrong, title: "错题自动移出")
                    }
                } header: {
                    Text("练习")
                }
                .tint(Theme.accent)

                Section {
                    ForEach(store.banks) { b in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(b.title).lineLimit(1)
                                Text("\(b.questions.count) 题").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                    }
                    .onDelete { idx in
                        let ids = idx.map { store.banks[$0].id }
                        ids.forEach { store.deleteBank($0) }
                    }
                    Button {
                        FilePicker.pick()
                    } label: {
                        SettingRow(icon: "square.and.arrow.down.fill", color: Theme.accent, title: "导入题库（.zip / .json）")
                    }
                    Button {
                        showFormat = true
                    } label: {
                        SettingRow(icon: "doc.text.fill", color: .gray, title: "题库格式说明")
                    }
                } header: {
                    Text("题库管理")
                } footer: {
                    Text("左滑可删除题库。也可在「文件」或微信中选择题库文件，用本应用打开即可一键导入。")
                }

                Section {
                    Button { export() } label: {
                        HStack {
                            SettingRow(icon: "square.and.arrow.up.fill", color: Theme.correct, title: "导出全局备份")
                            Spacer()
                            if exporting { ProgressView() }
                        }
                    }
                    .disabled(exporting)
                    .sheet(isPresented: $showPassword, onDismiss: {
                        if let password = exportPassword {
                            exportPassword = nil
                            writeBackup(password: password)
                        }
                    }) {
                        ScrollView {
                            BackupPasswordForm(creating: true, submit: {
                                exportPassword = $0
                                showPassword = false
                            }, cancel: { showPassword = false })
                        }
                    }
                    Button { FilePicker.pick(multiple: false) } label: {
                        SettingRow(icon: "arrow.trianglehead.2.clockwise.rotate.90", color: Theme.violet, title: "从备份恢复")
                    }
                } header: {
                    Text("全局备份")
                } footer: {
                    Text("包含全部题库、做题记录、错题、收藏、考试记录、AI 讲解和所有设置。iOS 版、iOS 兼容版、安卓版的备份可以互相导入。\n如果在这里选不了文件，可以在「文件」App 里长按备份，点「分享」，再选择刷题 App。\n配置了 AI 或搜索 Key 时，导出需设置密码。仅设置加密，题库和记录仍可读取。")
                }

                Section {
                    ForEach([DangerAction.clearWrong, .clearFavorites, .clearRecords, .clearAI]) { a in
                        Button(role: .destructive) { confirmAction = a } label: {
                            Text(a.title)
                        }
                    }
                } header: {
                    Text("数据")
                }

                Section {
                    HStack {
                        Text("版本")
                        Spacer()
                        Text(SettingsStore.appVersion)
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("题目总数")
                        Spacer()
                        Text("\(store.totalQuestions)").foregroundStyle(.secondary)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(AuroraBackground(speed: 0.2))
            .navigationTitle("设置")
            .sheet(isPresented: $showFormat) { FormatHelpView() }
            .sheet(item: $exported) { f in ShareSheet(url: f.url).presentationDetents([.medium, .large]) }
            .alert("导出失败", isPresented: Binding(get: { exportError != nil }, set: { if !$0 { exportError = nil } })) {
                Button("好", role: .cancel) {}
            } message: {
                Text(exportError ?? "")
            }
            .confirmationDialog(confirmAction?.title ?? "", isPresented: Binding(get: { confirmAction != nil }, set: { if !$0 { confirmAction = nil } }), titleVisibility: .visible) {
                Button("确认清空", role: .destructive) {
                    guard let a = confirmAction else { return }
                    switch a {
                    case .clearWrong: store.clearWrong()
                    case .clearFavorites: store.clearFavorites()
                    case .clearRecords: store.resetAllRecords()
                    case .clearAI:
                        for key in store.user.aiCache.keys {
                            if let r = QRef(key: key) { store.setCachedAI(nil, for: r) }
                        }
                    }
                    Feedback.tap()
                }
            } message: {
                Text("此操作不可撤销")
            }
        }
    }

    private func export() {
        Feedback.tap()
        if settings.backup().hasKeys {
            showPassword = true
        } else {
            writeBackup(password: nil)
        }
    }

    private func writeBackup(password: String?) {
        exporting = true
        store.exportBackup(password: password) { result in
            exporting = false
            switch result {
            case .success(let url): exported = SharedFile(url: url)
            case .failure(let e): exportError = e.localizedDescription
            }
        }
    }
}

struct SettingRow: View {
    let icon: String
    let color: Color
    let title: String
    var detail: String? = nil

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(color.gradient))
            Text(title).foregroundStyle(.primary)
            if let d = detail {
                Spacer()
                Text(d).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }
}

struct AISettingsView: View {
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss
    @State private var showKey = false
    @State private var testing = false
    @State private var testResult: (Bool, String)?

    var body: some View {
        Form {
            Section {
                Menu {
                    ForEach(AIPreset.all) { p in
                        Button(p.name) {
                            Feedback.select()
                            withAnimation { settings.apply(p) }
                        }
                    }
                } label: {
                    HStack {
                        Label("快速选择服务商", systemImage: "wand.and.stars")
                        Spacer()
                        Image(systemName: "chevron.up.chevron.down").font(.caption).foregroundStyle(.secondary)
                    }
                }
            } footer: {
                Text("支持所有 OpenAI 兼容接口（/chat/completions）。选择预设后再填写自己的 API Key 即可。")
            }

            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text("API 地址").font(.caption).foregroundStyle(.secondary)
                    TextField("https://api.example.com/v1", text: $settings.aiBaseURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("API Key").font(.caption).foregroundStyle(.secondary)
                    HStack {
                        Group {
                            if showKey {
                                TextField("sk-...", text: $settings.aiKey)
                            } else {
                                SecureField("sk-...", text: $settings.aiKey)
                            }
                        }
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        Button {
                            showKey.toggle()
                        } label: {
                            Image(systemName: showKey ? "eye.slash" : "eye").foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("模型名称").font(.caption).foregroundStyle(.secondary)
                    TextField("例如 deepseek-chat", text: $settings.aiModel)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("温度（创造性）").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Text(String(format: "%.1f", settings.aiTemperature)).font(.caption.monospacedDigit())
                    }
                    Slider(value: $settings.aiTemperature, in: 0...1.5, step: 0.1)
                        .tint(Theme.violet)
                }
            } header: {
                Text("接口配置")
            } footer: {
                Text("API Key 仅保存在本机钥匙串中，只会发送到你填写的 API 地址。")
            }

            Section {
                Button {
                    test()
                } label: {
                    HStack {
                        Label("测试连接", systemImage: "bolt.horizontal.circle.fill")
                        Spacer()
                        if testing { ProgressView() }
                    }
                }
                .disabled(testing || !settings.aiConfigured)
                if let r = testResult {
                    Label(r.1, systemImage: r.0 ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .foregroundStyle(r.0 ? Theme.correct : Theme.wrong)
                        .font(.subheadline)
                        .transition(.opacity)
                }
            }

            Section {
                Toggle(isOn: $settings.webSearchEnabled.animation()) {
                    Label("允许 AI 联网搜索", systemImage: "globe")
                }
                .tint(Theme.accent)
                if settings.webSearchEnabled {
                    Picker(selection: Binding(get: { settings.searchEngine },
                                              set: { settings.selectSearchEngine($0); Feedback.select() })) {
                        ForEach(SearchEngine.allCases) { Text($0.title).tag($0) }
                    } label: {
                        Label("搜索服务", systemImage: "magnifyingglass")
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("搜索 API Key").font(.caption).foregroundStyle(.secondary)
                        SecureField(settings.searchEngine.keyHint, text: $settings.searchKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                    if WebSearch.effectiveKey(settings).isEmpty {
                        Label("填写搜索 Key 后，AI 才能联网", systemImage: "exclamationmark.circle")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    } else {
                        Label("已启用：AI 会在需要时自动搜索", systemImage: "checkmark.circle.fill")
                            .font(.footnote)
                            .foregroundStyle(Theme.correct)
                    }
                }
            } header: {
                Text("联网搜索")
            } footer: {
                Text("遇到较新的时事、政策类题目时，AI 会自行决定是否联网搜索并阅读网页，回答末尾附参考来源。需要模型支持工具调用（DeepSeek、通义千问、Kimi、智谱、GPT 等均支持）。博查、Tavily 注册即送免费额度；AI 接口用智谱时，选「智谱 Web Search」可直接复用 AI 的 Key。")
            }

            Section {
                TextEditor(text: $settings.aiSystemPrompt)
                    .frame(minHeight: 120)
                Button("恢复默认提示词") {
                    settings.aiSystemPrompt = SettingsStore.defaultSystemPrompt
                }
            } header: {
                Text("系统提示词")
            } footer: {
                Text("可以自定义 AI 老师的讲解风格，例如“请结合法条讲解”或“用通俗的比喻讲解”。")
            }
        }
        .scrollContentBackground(.hidden)
        .background(AuroraBackground(speed: 0.2))
        .navigationTitle("AI 讲解接口")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func test() {
        testing = true
        testResult = nil
        AIChatModel.testConnection(settings: settings) { result in
            testing = false
            withAnimation {
                switch result {
                case .success(let text):
                    Feedback.correct()
                    testResult = (true, "连接成功：\(text.prefix(40))")
                case .failure(let e):
                    Feedback.wrong()
                    testResult = (false, e.localizedDescription)
                }
            }
        }
    }
}
