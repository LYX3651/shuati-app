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
                                   detail: settings.providers.active?.name ?? "未配置")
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

extension View {
    func aiFormStyle() -> some View {
        scrollContentBackground(.hidden).background(AuroraBackground(speed: 0.2))
    }
}
