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

    /// 导入 Documents/in.zip → 恢复 → 再导出为 Documents/out.zip
    static func runBackup() {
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
                        // 顺便验证小组件的数据通道
                        DispatchQueue.global().asyncAfter(deadline: .now() + 1) {
                            let s = WidgetChannel.fetch()
                            log("done widget=\(s?.banks.count ?? -1) wrong=\(s?.wrongCount ?? -1)")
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
