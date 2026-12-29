import SwiftUI

struct MagicWorkbench: View {
    let image: UIImage
    @State var mode: InkIntent
    let didSend: () -> Void
    let pin: (String) -> Void
    let insert: (String) -> Void

    @Environment(\.presentationMode) private var presentation
    @ObservedObject private var settings = SettingsStore.shared
    @StateObject private var op = InkOperation()
    @State private var providerID = SettingsStore.shared.providers.activeID
    @State private var prompt = InkPrompt.solve
    @State private var asImage = true
    @State private var channelOverride: InkChannel?
    @State private var confirmTest = false
    @State private var question = ""
    @State private var attempted = false
    @State private var copied = false

    private var typed: String { op.text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var query: String { question.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var provider: AIProvider? { settings.providers.items.first { $0.id == providerID } }
    private var channel: InkChannel { channelOverride ?? InkChannel.preferred(for: provider) }
    private var needsOCR: Bool { mode != .ask || !asImage }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    preview
                    Picker("圈画操作", selection: $mode) {
                        ForEach(InkIntent.allCases) { item in Text(item.rawValue).tag(item) }
                    }.pickerStyle(SegmentedPickerStyle()).disabled(op.receiving)
                    if mode == .ask { options }
                    if needsOCR { editor }
                    if mode == .ask {
                        request
                    } else if mode == .solve {
                        arithmetic
                    } else if !typed.isEmpty {
                        save(text: typed, formula: false)
                    }
                }
                .padding(18).frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .background(Color(UIColor.systemGroupedBackground).edgesIgnoringSafeArea(.all))
            .navigationBarTitle("魔法圈画", displayMode: .inline)
            .navigationBarItems(trailing: Button("完成") { presentation.wrappedValue.dismiss() })
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .onAppear { recognizeIfNeeded() }
        .onChange(of: mode) { _ in recognizeIfNeeded() }
        .onChange(of: asImage) { _ in
            op.resetDiagnostics()
            recognizeIfNeeded()
        }
        .onChange(of: providerID) { _ in
            channelOverride = nil
            op.resetDiagnostics()
        }
        .alert(isPresented: $confirmTest) {
            Alert(title: Text("检测模型能否读图？"),
                  message: Text("仅向当前模型发送一张随机数字测试图，不含笔迹和问题。会消耗少量 Token。"),
                  primaryButton: .default(Text("开始检测")) {
                      if let p = provider { op.testImage(provider: p, channel: channel, settings: settings) }
                  }, secondaryButton: .cancel(Text("取消")))
        }
        .onDisappear { op.stop() }
    }

    private func recognizeIfNeeded() {
        guard needsOCR, !attempted, typed.isEmpty else { return }
        attempted = true
        op.recognize(image, math: mode != .read)
    }

    private var preview: some View {
        VStack(spacing: 10) {
            HStack {
                Label("圈内笔迹", systemImage: "lasso").font(.headline)
                Spacer()
                Button(copied ? "已复制图片" : "复制图片") {
                    UIPasteboard.general.image = image
                    copied = true
                }.font(.subheadline)
            }
            Image(uiImage: image).resizable().scaledToFit()
                .frame(maxWidth: .infinity, minHeight: 62, maxHeight: 164)
                .padding(8).background(Color.white).cornerRadius(14)
                .accessibilityLabel("圈选图片预览")
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("本机识别", systemImage: "iphone").font(.headline)
                Spacer()
                if op.scanning { ProgressView() }
                else {
                    Button("重新识别") { op.recognize(image, math: mode != .read) }
                        .font(.subheadline).disabled(op.receiving)
                }
            }
            TextEditor(text: $op.text)
                .font(.system(size: 18, design: .monospaced))
                .autocapitalization(.none).disableAutocorrection(true)
                .frame(height: 80).padding(5).background(Color(UIColor.systemBackground))
                .cornerRadius(14).accessibilityLabel("核对选区文字")
                .disabled(op.receiving)
            Text(op.notice ?? (mode == .solve
                ? "请核对数字和运算符，可直接修改。支持四则、括号、幂、根号和三角函数（弧度）。"
                : "可以编辑识别出的文字。手写、分式和上下标可能识别不准。"))
                .font(.footnote).foregroundColor(.secondary)
        }
    }

    @ViewBuilder private var arithmetic: some View {
        if !typed.isEmpty {
            switch Result(catching: { try InkCalculation.solve(typed) }) {
            case .success(let result):
                VStack(alignment: .leading, spacing: 12) {
                    Text("本机计算结果").font(.subheadline).foregroundColor(.secondary)
                    Text(result.value).font(.system(size: 32, weight: .bold, design: .rounded))
                        .foregroundColor(.accentColor).minimumScaleFactor(0.55).lineLimit(1)
                        .accessibilityIdentifier("magic.value")
                    if !result.steps.isEmpty {
                        DisclosureGroup("查看运算步骤") {
                            Text(result.steps.joined(separator: "\n"))
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                        }
                    }
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(UIColor.secondarySystemGroupedBackground)).cornerRadius(16)
                save(text: result.value, formula: true)
            case .failure(let problem):
                Text(problem.localizedDescription).font(.subheadline).foregroundColor(.orange)
            }
        }
    }

    private var imageTools: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Menu {
                    ForEach(InkChannel.allCases, id: \.self) { choice in
                        Button(choice.rawValue) {
                            channelOverride = choice
                            op.resetDiagnostics()
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "photo")
                        Text(channel.rawValue)
                        Image(systemName: "chevron.down").font(.caption)
                    }
                }.accessibilityLabel("图片接口")
                Spacer()
                Button("检测读图") { confirmTest = true }
                    .disabled(provider?.configured != true)
            }
            .font(.subheadline).frame(minHeight: 32)
            if let notice = op.testNotice {
                Text(notice).font(.footnote)
                    .foregroundColor(op.needsRecovery ? .orange : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var options: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !settings.providers.items.isEmpty {
                Menu {
                    ForEach(settings.providers.items) { p in
                        Button("\(p.name) · \(p.model)") { providerID = p.id }
                    }
                } label: {
                    HStack {
                        Image(systemName: "server.rack")
                        Text(provider.map { "\($0.name) · \($0.model)" } ?? "选择服务商")
                        Spacer()
                        Image(systemName: "chevron.down").font(.caption)
                    }
                }
            }
            if provider?.configured != true {
                Text("请先在「设置 → AI 服务商」中配置接口、密钥和模型。")
                    .font(.subheadline).foregroundColor(.secondary)
            }
            Picker("发送内容", selection: $asImage) {
                Text("圈内图片").tag(true)
                Text("仅文字").tag(false)
            }.pickerStyle(SegmentedPickerStyle())
            if asImage { imageTools }
            Menu {
                ForEach(InkPrompt.allCases, id: \.self) { choice in
                    Button(choice.rawValue) { prompt = choice }
                }
            } label: {
                HStack {
                    Label(prompt.rawValue, systemImage: "sparkles")
                    Spacer()
                    Image(systemName: "chevron.down").font(.caption)
                }
            }
            TextField(prompt == .custom ? "输入要问的问题" : "补充问题（选填）", text: $question)
                .textFieldStyle(RoundedBorderTextFieldStyle())
        }
        .padding(14).background(Color(UIColor.secondarySystemGroupedBackground)).cornerRadius(16)
        .disabled(op.receiving)
    }

    @ViewBuilder private var request: some View {
        if op.receiving {
            HStack {
                ProgressView()
                Text(op.testing ? "正在检测读图…" : "AI 正在回答…")
                Spacer()
                Button("停止") { op.stop() }
            }
        } else {
            Text(asImage ? "点击发送后，将上方图片和问题交给所选服务商。需要支持图片的模型，会消耗 Token。"
                 : "点击发送后，仅发送编辑框内的文字和问题，不附图片。会消耗 Token。")
                .font(.footnote).foregroundColor(.secondary)
            Button(action: send) {
                Label(asImage ? "发送圈内图片" : "仅发送文字", systemImage: "paperplane.fill")
                    .font(.headline).foregroundColor(.white)
                    .frame(maxWidth: .infinity, minHeight: 48).background(Color.accentColor).cornerRadius(16)
            }
            .opacity(canSend ? 1 : 0.46).disabled(!canSend)
        }
        if let failure = op.failure {
            Text(failure).foregroundColor(.red).font(.subheadline)
        }
        if op.needsRecovery && asImage && !op.receiving {
            Button(action: { asImage = false }) {
                Label("转为文字，核对后发送", systemImage: "doc.text")
            }
        }
        if !op.response.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Label(op.responseType?.rawValue ?? "AI 回答", systemImage: "sparkles").font(.headline)
                if op.responseType == .formula || op.responseType == .read {
                    Text(op.response)
                } else {
                    RichText(text: op.response, streaming: op.receiving, fontSize: 16)
                }
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(UIColor.secondarySystemGroupedBackground)).cornerRadius(16)
            if !op.receiving { save(text: op.response, formula: op.responseType == .formula) }
        }
    }

    private var canSend: Bool {
        provider?.configured == true && (asImage || (!typed.isEmpty && !op.scanning))
            && (prompt != .custom || !query.isEmpty)
    }

    private func send() {
        guard canSend, let p = provider else { return }
        op.send(provider: p, prompt: prompt, question: query, image: asImage ? image : nil,
                channel: channel, settings: settings)
        if op.receiving { didSend() }
    }

    private func save(text: String, formula: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Button("复制") { UIPasteboard.general.string = text }
                Spacer()
                if formula {
                    Button("写入公式") {
                        let source = text.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "$")))
                        insert(source)
                        presentation.wrappedValue.dismiss()
                    }
                    Spacer()
                }
                Button("贴回草稿") {
                    pin(text)
                    presentation.wrappedValue.dismiss()
                }
            }
            .font(.headline).frame(minHeight: 42)
            Text("贴回后可拖动笔记，轻点展开，长按缩放或移除。")
                .font(.footnote).foregroundColor(.secondary)
        }
    }
}
