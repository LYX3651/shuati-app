import SwiftUI

struct FormulaOrganizerView: View {
    let bank: QuestionBank
    @EnvironmentObject private var store: QuizStore
    @ObservedObject private var settings = SettingsStore.shared
    @ObservedObject private var library = FormulaLibrary.shared
    @StateObject private var runner = FormulaOrganizer()
    @State private var providerID = SettingsStore.shared.providers.activeID
    @State private var excluded = Set<String>()
    @State private var page = 0
    @State private var notice: String?
    @State private var confirmReset = false

    private var provider: AIProvider? { settings.providers.items.first { $0.id == providerID } }
    private var saved: Int { library.layouts(bank.id).count }
    private var selected: Int { runner.changes.count - excluded.count }
    private var perPage: Int { 5 }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                if let notice = notice {
                    Text(notice).font(.subheadline).foregroundColor(StudyLogStyle.accent)
                }
                if let error = runner.message {
                    Text(error).font(.subheadline).foregroundColor(StudyLogStyle.wrong)
                }
                switch runner.phase {
                case .scanning:
                    HStack { ProgressView(); Text("正在本机检查题干和选项…") }
                case .ready:
                    if runner.plan.batches.isEmpty {
                        Label("没有发现新的待整理公式", systemImage: "checkmark.circle.fill")
                            .foregroundColor(StudyLogStyle.correct).padding(16)
                    } else { configuration }
                case .sending, .failed: progress
                case .preview: preview
                case .done:
                    Button("重新检查") { runner.load(bank) }
                }
                if saved > 0 && runner.phase == .ready {
                    Button(action: { confirmReset = true }) {
                        Label("全部恢复原样", systemImage: "arrow.uturn.backward")
                            .font(.subheadline).frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
            }.padding(16).frame(maxWidth: 720).frame(maxWidth: .infinity)
        }
        .background(StudyLogStyle.backdrop)
        .navigationBarTitle("AI 整理公式", displayMode: .inline)
        .onAppear { runner.load(bank) }
        .onDisappear { runner.stop() }
        .alert(isPresented: $confirmReset) {
            Alert(title: Text("恢复原题排版？"), message: Text("仅移除本题库的显示格式，做题记录和演算草稿不变。"),
                  primaryButton: .destructive(Text("恢复原样")) {
                      do {
                          try library.reset(bank.id)
                          notice = "已恢复原题排版。"
                          runner.load(bank)
                      } catch { notice = "恢复失败，请重试。" }
                  }, secondaryButton: .cancel())
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "function").font(.title2).foregroundColor(.white)
                    .frame(width: 46, height: 46)
                    .background(LinearGradient(gradient: Gradient(colors: [StudyLogStyle.accent, StudyLogStyle.violet]),
                                               startPoint: .topLeading, endPoint: .bottomTrailing))
                    .cornerRadius(15)
                VStack(alignment: .leading, spacing: 4) {
                    Text(bank.title).font(.headline).lineLimit(2)
                    Text("共 \(bank.questions.count) 题 · 已整理 \(saved) 处").font(.caption).foregroundColor(.secondary)
                }
            }
            Text("只整理题干和选项中的公式，不解题，不添加解析。只在本机改变排版，随时可以恢复原样。")
                .font(.subheadline).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
        }.padding(18).frame(maxWidth: .infinity, alignment: .leading).logSurface(24)
    }

    private var configuration: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("发现 \(runner.plan.ids.count) 个候选片段").font(.headline)
            if !settings.providers.items.isEmpty {
                Menu {
                    ForEach(settings.providers.items) { p in
                        Button("\(p.name) · \(p.model)") { providerID = p.id }
                    }
                } label: {
                    HStack {
                        Label(provider.map { "\($0.name) · \($0.model)" } ?? "选择服务商", systemImage: "server.rack")
                        Spacer()
                        Image(systemName: "chevron.down").font(.caption)
                    }
                }
            }
            if provider?.configured != true {
                Text("请先在设置中配置 AI 服务商。").font(.subheadline).foregroundColor(.secondary)
            }
            Text("仅将去重后的候选片段分 \(runner.plan.batches.count) 批发给所选模型，会消耗 Token。不附带答案、解析、图片或学习记录。")
                .font(.footnote).foregroundColor(.secondary)
            PrepAction(icon: "sparkles", title: "AI 一键整理公式") {
                if let p = provider {
                    notice = nil
                    excluded.removeAll()
                    page = 0
                    runner.start(p)
                }
            }.disabled(provider?.configured != true).opacity(provider?.configured == true ? 1 : 0.45)
        }.padding(18).logSurface(22)
    }

    private var progress: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("已完成 \(runner.completed) / \(runner.plan.batches.count) 批").font(.headline)
            ProgressView(value: Double(runner.completed), total: Double(max(1, runner.plan.batches.count)))
            HStack {
                Button("取消整理") { runner.stop() }
                Spacer()
                if runner.phase == .failed { Button("重试本批") { runner.next() } }
            }
        }.padding(18).logSurface(22)
    }

    @ViewBuilder private var preview: some View {
        if runner.changes.isEmpty {
            Text("没有需要更改的排版，原题保持不变。").padding(16)
            Button("返回") { runner.stop() }
        } else {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("排版预览").font(.headline)
                    Spacer()
                    Button("取消") { runner.stop() }
                }
                Text("已选 \(selected) / \(runner.changes.count) 处 · 相同原文合并展示").font(.caption).foregroundColor(.secondary)
                PrepAction(icon: "checkmark", title: "应用所选排版") { apply() }
                    .disabled(selected == 0).opacity(selected == 0 ? 0.45 : 1)
                if runner.changes.count > perPage {
                    HStack {
                        Button("上一页") { page -= 1 }.disabled(page == 0)
                        Spacer()
                        Text("\(page + 1) / \((runner.changes.count + perPage - 1) / perPage)").font(.caption)
                        Spacer()
                        Button("下一页") { page += 1 }.disabled((page + 1) * perPage >= runner.changes.count)
                    }.frame(minHeight: 36)
                }
            }.padding(16).logSurface(22)
            ForEach(Array(runner.changes.dropFirst(page * perPage).prefix(perPage))) { change in
                VStack(alignment: .leading, spacing: 10) {
                    Toggle(change.label, isOn: Binding(get: { !excluded.contains(change.id) }, set: { include in
                        if include { excluded.remove(change.id) } else { excluded.insert(change.id) }
                    })).font(.subheadline)
                    Text(verbatim: change.original).font(.subheadline).foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Divider()
                    MathText(change.formatted, size: 18, literal: true)
                        .environment(\.calculationEnabled, true)
                }.padding(16).logSurface(20)
            }
        }
    }

    private func apply() {
        guard let current = store.bank(bank.id), current.requiresCalculation == true,
              current.questions == bank.questions else {
            notice = "题库已变化，请重新进入后整理。"
            return
        }
        let rows = runner.changes.filter { !excluded.contains($0.id) }
        let patch = Dictionary(uniqueKeysWithValues: rows.map { ($0.original, $0.formatted) })
        guard !patch.isEmpty else { return }
        do {
            try library.apply(patch, to: bank.id)
            notice = "已应用 \(patch.count) 处排版，原题内容未改动。"
            runner.load(bank)
        } catch { notice = "保存失败，请检查设备可用空间。" }
    }
}
