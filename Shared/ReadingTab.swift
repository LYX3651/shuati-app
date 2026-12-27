import SwiftUI

/// One reader per window. Only load WebKit on the first visit or an incoming PDF.
@MainActor
final class ReadingSession: ObservableObject {
    @Published var showSettings = false { didSet { updateTiming() } }

    private var readingPDF = false
    private var foreground = false

    func setForeground(_ active: Bool) {
        foreground = active
        updateTiming()
    }

    private func updateTiming() {
        StudyTimer.shared.set(ObjectIdentifier(self), active: foreground && readingPDF && !showSettings)
    }

    lazy var controller: YDReaderController = {
        let page = YDReaderController()
        page.pdfReadingChanged = { [weak self] reading in
            self?.readingPDF = reading
            self?.updateTiming()
        }
        page.request = { [weak self] action, payload, id in
            self?.receive(action, payload, id)
        }
        return page
    }()

    private var provider: AIProvider?
    private var revision = UUID().uuidString
    private var pending: NSNumber?
    private var stream: AIStreamTask?

    // Never expose API addresses, credentials or raw HTTP errors to the document view.
    private func receive(_ action: String, _ payload: [String: Any], _ id: NSNumber) {
        let settings = SettingsStore.shared
        let selected = settings.providers.active
        switch action {
        case "profile":
            if selected != provider {
                cancel()
                provider = selected
                revision = UUID().uuidString
            }
            let info: [String: Any] = [
                "revision": revision, "name": selected?.name ?? "", "model": selected?.model ?? "",
                "configured": settings.aiConfigured, "search": WebSearch.isAvailable(settings)
            ]
            controller.reply(id, data: info, error: nil)
            return
        case "settings":
            showSettings = true
            controller.reply(id, data: nil, error: nil)
            return
        case "cancel":
            cancel()
            controller.reply(id, data: nil, error: nil)
            return
        default: break
        }

        guard let current = selected, current.configured, current == provider,
              payload["revision"] as? String == revision else {
            controller.reply(id, data: nil, error: "请确认当前 AI 服务商后重新提问")
            return
        }
        guard pending == nil else {
            controller.reply(id, data: nil, error: "请等待当前回答完成")
            return
        }
        pending = id
        if action == "search" {
            guard WebSearch.isAvailable(settings), let query = payload["query"] as? String,
                  !query.isEmpty, query.count <= 400 else {
                finish(id, error: "请在刷题设置中启用联网搜索")
                return
            }
            WebSearch.search(query, settings: settings) { [weak self] result in
                guard case .success(let hits) = result else {
                    self?.finish(id, error: "联网搜索失败，请检查搜索设置")
                    return
                }
                self?.finish(id, data: hits.prefix(5).map {
                    ["title": $0.title, "url": $0.url, "content": String($0.snippet.prefix(1200))]
                })
            }
            return
        }
        guard action == "chat", let messages = payload["messages"] as? [[String: String]],
              (2...16).contains(messages.count), messages.first?["role"] == "system",
              messages.last?["role"] == "user",
              messages.enumerated().allSatisfy({ index, m in
                  let roles = index == 0 ? ["system"] : ["user", "assistant"]
                  return m.count == 2 && roles.contains(m["role"] ?? "") && m["content"] != nil
              }), messages.reduce(0, { $0 + ($1["content"]?.utf8.count ?? 0) }) <= 1_000_000 else {
            finish(id, error: "提问内容过长或格式有误，请缩小阅读范围")
            return
        }

        var answer = ""
        let task = AIStreamTask(onDelta: { answer += $0 }, onComplete: { [weak self] error in
            if error != nil {
                self?.finish(id, error: "AI 请求失败，请在刷题设置中测试当前服务商或缩短提问范围")
            } else {
                self?.finish(id, data: answer)
            }
        })
        stream = task
        let limit = (payload["limit"] as? Int).map { min(max($0, 256), 4096) }
        task.start(apiMessages: messages, tools: nil, provider: current, temperature: settings.aiTemperature,
                   maxTokens: limit, effort: settings.teacherEffort)
    }

    private func finish(_ id: NSNumber, data: Any? = nil, error: String? = nil) {
        guard pending == id else { return }
        pending = nil
        stream = nil
        controller.reply(id, data: data, error: error)
    }

    func cancel() {
        stream?.cancel()
        if let id = pending { finish(id, error: "已停止") }
    }
}

private struct ReadingPage: UIViewControllerRepresentable {
    let session: ReadingSession

    func makeUIViewController(context: Context) -> YDReaderController { session.controller }
    func updateUIViewController(_ controller: YDReaderController, context: Context) {}
}

struct ReadingTab: View {
    @ObservedObject var session: ReadingSession
    @Environment(\.scenePhase) private var phase
    @State private var visible = false

    var body: some View {
        ReadingPage(session: session)
            .onAppear {
                visible = true
                session.setForeground(phase == .active)
                resume()
            }
            .onDisappear {
                visible = false
                session.setForeground(false)
                session.controller.setVisible(false)
                session.cancel()
            }
            .onChange(of: phase) { next in
                guard visible else { return }
                session.setForeground(next == .active)
                if next == .active { resume() }
            }
            .sheet(isPresented: $session.showSettings, onDismiss: resume) {
                NavigationView {
                    AISettingsView()
                        .navigationBarItems(trailing: Button("完成") { session.showSettings = false })
                }
                .navigationViewStyle(StackNavigationViewStyle())
            }
    }

    private func resume() {
        session.controller.setVisible(true)
        session.controller.becameActive()
    }
}
