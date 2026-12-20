import SwiftUI
import ActivityKit

struct StudyLogSettings: View {
    @AppStorage("study.live.enabled") private var enabled = true

    var body: some View {
        Section(header: Text("学习记录")) {
            NavigationLink(destination: StudyLogView()) {
                Label("使用日志", systemImage: "clock.arrow.circlepath")
            }
            if #available(iOS 16.1, *) {
                Toggle(isOn: $enabled) {
                    Label("灵动岛与锁屏实时活动", systemImage: "waveform")
                }
                if enabled && !ActivityAuthorizationInfo().areActivitiesEnabled {
                    Text("实时活动不可用，请检查系统设置中的实时活动权限。")
                        .font(.footnote).foregroundColor(.secondary)
                }
            }
        }
    }
}

private extension StudyLogEntry {
    static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    static func date(_ ms: Int64) -> String {
        formatter.string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
    }

    var status: String {
        switch result {
        case "right": return "第 \(correctCount) 次答对"
        case "wrong": return "第 \(attempts - correctCount) 次答错"
        case "skip": return "未作答"
        case "ai": return "单题讲解"
        default: return "查看答案"
        }
    }
    var tint: Color {
        switch result {
        case "right": return .green
        case "wrong": return .red
        default: return .accentColor
        }
    }
}

struct StudyLogView: View {
    @EnvironmentObject private var store: QuizStore
    @State private var query = ""
    @State private var filter = 0
    @State private var confirm = false

    private var visible: [StudyLogEntry] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return store.user.studyLog.filter { row in
            if filter == 1 && row.result != "right" { return false }
            if filter == 2 && row.result != "wrong" { return false }
            if filter == 3 && !row.asked { return false }
            return term.isEmpty || [row.bank, row.stem, row.key, row.choice].contains { $0.localizedCaseInsensitiveContains(term) }
        }.sorted { $0.lastActivity > $1.lastActivity }
    }

    var body: some View {
        let entries = visible
        return VStack(spacing: 10) {
            TextField("搜索题库、题号、题干或所选答案", text: $query)
                .textFieldStyle(RoundedBorderTextFieldStyle()).padding(.horizontal)
            Picker("筛选", selection: $filter) {
                Text("全部").tag(0)
                Text("答对").tag(1)
                Text("答错").tag(2)
                Text("问过 AI").tag(3)
            }
            .pickerStyle(SegmentedPickerStyle()).padding(.horizontal)
            HStack {
                Text("\(entries.count) 条 · 按最近活动排序")
                Spacer()
                Button("清空日志") { confirm = true }.disabled(store.user.studyLog.isEmpty)
            }.font(.footnote).padding(.horizontal)
            List {
                if entries.isEmpty {
                    Text(store.user.studyLog.isEmpty ? "开始练习后，每次作答都会记录在这里。" : "没有符合条件的记录")
                        .foregroundColor(.secondary)
                }
                ForEach(entries) { row in
                    DisclosureGroup {
                        details(row)
                    } label: {
                        summary(row)
                    }
                    .padding(.vertical, 6)
                }
                Text("保留最近 5,000 条。思考时长累计前台看题时间；自评题计至查看答案，考试计至最后一次选择。仅记录 AI 操作，不记录追问原文。")
                    .font(.footnote).foregroundColor(.secondary)
            }
            .listStyle(PlainListStyle())
        }
        .navigationBarTitle("使用日志", displayMode: .inline)
        .alert(isPresented: $confirm) {
            Alert(title: Text("清空全部使用日志？"), message: Text("不会清除做题统计、错题或收藏。"),
                  primaryButton: .destructive(Text("清空")) { store.clearStudyLog() }, secondaryButton: .cancel())
        }
    }

    private func summary(_ row: StudyLogEntry) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(StudyLogEntry.date(row.at) + " · " + row.mode)
                .font(.caption).foregroundColor(.secondary)
            Text(row.stem).font(.headline).lineLimit(2).foregroundColor(.primary)
            Text(row.bank).font(.caption).lineLimit(1).foregroundColor(.secondary)
            Text(row.status).font(.subheadline.bold()).foregroundColor(row.tint)
            if !row.choice.isEmpty {
                Text("我的答案：" + row.choice).font(.subheadline).lineLimit(2).foregroundColor(.primary)
            }
            HStack {
                if row.result != "ai" {
                    Text(String(format: "思考 %.1f 秒", Double(row.durationMs) / 1000))
                }
                Text(row.asked ? "已提问 AI" : (row.ai.isEmpty ? "未提问 AI" : "仅查看 AI 缓存"))
            }.font(.caption).foregroundColor(.secondary)
        }
    }

    private func details(_ row: StudyLogEntry) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(row.key).font(.caption).foregroundColor(.secondary)
            Text(row.stem)
            if !row.choice.isEmpty { Text("我的答案：" + row.choice) }
            if !row.expected.isEmpty { Text("参考答案：" + row.expected) }
            Text("累计 \(row.attempts) 次 · 答对 \(row.correctCount) 次 · 答错 \(row.attempts - row.correctCount) 次")
            ForEach(row.ai.indices, id: \.self) { i in
                let event = row.ai[i]
                let names = ["ask": "请求 AI 讲解", "cache": "查看 AI 缓存", "retry": "重新生成", "follow": "继续追问"]
                Text(StudyLogEntry.date(event.at) + "  " + (names[event.kind] ?? "AI"))
                    .foregroundColor(.secondary)
            }
        }
        .font(.subheadline).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
    }
}
