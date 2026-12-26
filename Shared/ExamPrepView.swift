import SwiftUI
import Combine
import UniformTypeIdentifiers

struct PrepLink: View {
    let bankID: String
    var body: some View {
        NavigationLink(destination: ExamPrepView(bankID: bankID)) {
            HStack(spacing: 12) {
                Image(systemName: "map.fill").font(.headline).foregroundColor(.white)
                    .frame(width: 36, height: 36).background(RoundedRectangle(cornerRadius: 12).fill(StudyLogStyle.violet))
                Text("备考中心").font(.headline)
                Spacer()
                Text("知识地图 · 倒计时 · 资料").font(.caption).foregroundColor(.secondary)
                Image(systemName: "chevron.right").font(.caption.bold()).foregroundColor(.secondary)
            }.padding(.vertical, 12).padding(.horizontal, 16).logSurface(22).contentShape(Rectangle())
        }.buttonStyle(PlainButtonStyle())
    }
}

private struct ExamCountdown: View {
    let exam: Date
    @State private var now = Date()
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    var body: some View {
        let seconds = max(0, Int(ceil(exam.timeIntervalSince(now))))
        let time = String(format: "%02d:%02d:%02d", seconds / 3600 % 24, seconds / 60 % 60, seconds % 60)
        VStack(alignment: .leading, spacing: 4) {
            Text(seconds == 0 ? "考试时间已到" : "\(seconds / 86400) 天  " + time)
                .font(.system(size: 30, weight: .heavy, design: .rounded)).monospacedDigit()
                .foregroundColor(StudyLogStyle.accent).minimumScaleFactor(0.65).lineLimit(1)
            Text(DateFormatter.localizedString(from: exam, dateStyle: .medium, timeStyle: .short))
                .font(.subheadline).foregroundColor(.secondary)
        }.onReceive(timer) { now = $0 }
    }
}

struct ExamPrepView: View {
    let bankID: String
    @EnvironmentObject private var store: QuizStore
    @ObservedObject private var settings = SettingsStore.shared
    @StateObject private var writer = PrepWriter()
    @State private var book = PrepNotebook()
    @State private var tab = 0
    @State private var editing = false
    @State private var draft = Date().addingTimeInterval(86400)
    @State private var alertInfo = ""
    @State private var open: String?
    @State private var weak = false
    @State private var quiz: QuizSession?
    @State private var picking = false
    @State private var pending: PrepImport?
    @State private var importing = false
    @State private var upload: URLSessionDataTask?
    @State private var token = UUID()
    @State private var notice = ""
    @State private var confirm: Confirmation?
    @State private var sourceID: UUID?

    private enum Confirmation: String, Identifiable {
        case uploadFile, generate, removeExam, removeSource, removeGuide
        var id: String { rawValue }
    }

    init(bankID: String, initialTab: Int = 0) {
        self.bankID = bankID
        _tab = State(initialValue: initialTab)
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            if let bank = store.bank(bankID) {
                LazyVStack(alignment: .leading, spacing: 16) {
                    schedule(bank)
                    Picker("备考", selection: $tab) {
                        Text("知识点掌握地图").tag(0)
                        Text("备考资料").tag(1)
                    }.pickerStyle(SegmentedPickerStyle())
                    if tab == 0 { mastery(bank) } else { materials(bank) }
                }.padding(16).frame(maxWidth: 720).frame(maxWidth: .infinity)
            }
        }.background(StudyLogStyle.backdrop)
        .navigationBarTitle("备考中心", displayMode: .inline)
        .onAppear {
            book = PrepNotebook.load(bankID)
            if let exam = book.exam, exam > Date() { draft = exam }
        }
        .onDisappear {
            writer.stop()
            token = UUID()
            upload?.cancel()
            importing = false
        }
        .fullScreenCover(item: $quiz) { session in
            MemoryQuizView(session: session).environmentObject(store).environmentObject(settings)
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.item]) { result in
            switch result {
            case .success(let url): read(url)
            case .failure(let error): notice = error.localizedDescription
            }
        }
        .alert(item: $confirm) { confirmation($0) }
    }

    private func save(_ updated: PrepNotebook) -> Bool {
        guard store.bank(bankID) != nil else { return false }
        do { try updated.save(bankID); book = updated; return true }
        catch { notice = "保存失败：" + error.localizedDescription; return false }
    }

    private func schedule(_ bank: QuestionBank) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(bank.title, systemImage: "book.fill").font(.caption.bold()).foregroundColor(.secondary).lineLimit(2)
            HStack {
                Label("考试倒计时", systemImage: "calendar.badge.clock").font(.headline)
                Spacer()
                Button(editing ? "收起" : (book.exam == nil ? "设置时间" : "修改")) {
                    editing.toggle()
                }.disabled(importing || writer.busy)
            }
            if let exam = book.exam { ExamCountdown(exam: exam) }
            if editing {
                DatePicker("考试时间", selection: $draft, in: Date()..., displayedComponents: [.date, .hourAndMinute])
                    .labelsHidden().environment(\.locale, Locale(identifier: "zh_CN"))
                HStack {
                    Button("保存并设置提醒") {
                        let date = Date(timeIntervalSince1970: floor(draft.timeIntervalSince1970 / 60) * 60)
                        guard date > Date() else { alertInfo = "请选择未来的时间"; return }
                        var updated = book
                        updated.exam = date
                        guard save(updated) else { alertInfo = notice; return }
                        editing = false
                        alertInfo = "正在设置提醒…"
                        ExamAlerts.save(bank, exam: date) { alertInfo = $0 }
                    }.font(.headline)
                    Spacer()
                    if book.exam != nil {
                        Button("取消考试") { confirm = .removeExam }.foregroundColor(StudyLogStyle.wrong)
                    }
                }.disabled(writer.busy || importing)
            }
            Text(alertInfo.isEmpty ? "考前 1 小时、30 分钟本机提醒 · 仅提醒未来时点" : alertInfo)
                .font(.footnote).foregroundColor(.secondary)
            if book.exam != nil && tab == 0 {
                Button { tab = 1 } label: {
                    Label(book.guide.isEmpty ? "准备考前冲刺讲义" : "查看考前冲刺讲义", systemImage: "sparkles")
                }.font(.subheadline.bold())
            }
        }.padding(18).logSurface(24)
    }

    @ViewBuilder private func mastery(_ bank: QuestionBank) -> some View {
        let groups = TopicGroup.map(bank, records: store.user.records)
        let learned = groups.filter { $0.state == "已掌握" }.count
        let low = groups.filter { $0.state == "需加强" }
        HStack(spacing: 16) {
            ZStack {
                StudyLogStyle.ring(Double(learned) / Double(max(1, groups.count)))
                Text("\(learned)/\(groups.count)").font(.subheadline.bold()).minimumScaleFactor(0.6).lineLimit(1).padding(7)
            }.frame(width: 68, height: 68)
            VStack(alignment: .leading, spacing: 6) {
                Text("掌握情况").font(.headline)
                Text("已掌握 \(learned)  ·  需加强 \(low.count)").font(.subheadline)
                Button(weak ? "查看全部" : "只看需加强") { weak.toggle(); open = nil }.font(.footnote.bold())
            }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(16).logSurface(22)
        Text("按知识点分组，缺少标签时用章节或题型。每题取最近一次成绩：低于 60% 需加强，全部练过且正确率达 80% 视为掌握。")
            .font(.footnote).foregroundColor(.secondary).lineSpacing(3)
        if weak && low.isEmpty { Text("暂无需加强的分组").foregroundColor(.secondary) }
        ForEach(weak ? low : groups) { group in
            topicCard(group)
        }
    }

    private func topicCard(_ group: TopicGroup) -> some View {
        let active = open == group.id
        let tint = group.seen == 0 ? Color.secondary : (group.accuracy < 60 ? StudyLogStyle.wrong :
            (group.state == "已掌握" ? StudyLogStyle.correct : StudyLogStyle.accent))
        return VStack(alignment: .leading, spacing: 11) {
            Button { open = active ? nil : group.id } label: {
                VStack(spacing: 10) {
                    HStack {
                        Text(group.id).font(.headline).foregroundColor(.primary)
                        Spacer()
                        Text(group.state).font(.caption.bold()).foregroundColor(tint).fixedSize()
                        Image(systemName: active ? "chevron.up" : "chevron.down").font(.caption)
                    }
                    ProgressView(value: Double(group.right), total: Double(max(1, group.seen))).accentColor(tint)
                    HStack {
                        Text("已练 \(group.seen)/\(group.questions.count) · 最近答对 \(group.right)")
                        Spacer()
                        Text(group.seen == 0 ? "暂无成绩" : "正确率 \(group.accuracy)%").bold()
                    }.font(.caption).foregroundColor(.secondary)
                }.contentShape(Rectangle())
            }.buttonStyle(PlainButtonStyle())
            if active {
                let ranked: [Question] = ([false, nil, true] as [Bool?]).flatMap { score in
                    group.questions.filter { store.user.records[bankID + "::" + $0.id]?.correct == score }
                }
                ForEach(Array(ranked.prefix(3))) { q in
                    Text("#\(q.id)  \(q.stem)").font(.subheadline).lineLimit(2)
                }
                PrepAction(icon: "play.fill", title: "专项练习 · \(ranked.count) 题") {
                    let refs = ranked.map { QRef(bankId: bankID, questionId: $0.id) }
                    quiz = store.makeSession(bankId: bankID, mode: .custom, refs: refs)
                }
            }
        }.padding(16).logSurface(20)
    }

    @ViewBuilder private func materials(_ bank: QuestionBank) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("本题库资料", systemImage: "folder.fill").font(.headline)
                Spacer()
                Text("\(book.sources.count)/8").font(.caption).foregroundColor(.secondary)
            }
            Text("TXT、MD 本机读取。Word、PPT、图片、PDF 需确认后上传至 DeepSeek OCR。每份限 20 MB、12 万字。识别文本和讲义仅保存在本机，不含在全局备份中。")
                .font(.footnote).lineSpacing(3).foregroundColor(.secondary)
            ForEach(book.sources) { source in
                Divider()
                HStack {
                    Button {
                        sourceID = sourceID == source.id ? nil : source.id
                    } label: {
                        VStack(alignment: .leading) {
                            Text(source.name).lineLimit(2)
                            Text("\(source.text.count) 字 · 点按预览").font(.caption).foregroundColor(.secondary)
                        }
                    }
                    Spacer()
                    Button { sourceID = source.id; confirm = .removeSource } label: {
                        Image(systemName: "trash").foregroundColor(StudyLogStyle.wrong).padding(8)
                    }.disabled(importing || writer.busy)
                }
                if sourceID == source.id { Text(String(source.text.prefix(500))).font(.footnote).lineSpacing(3) }
            }
            if importing { ProgressView("正在读取资料…") }
            else if book.sources.count < 8 {
                Button { picking = true } label: { Label("添加资料", systemImage: "plus.circle.fill").font(.headline) }
                    .disabled(writer.busy)
            }
            if !notice.isEmpty { Text(notice).font(.footnote).foregroundColor(StudyLogStyle.wrong) }
        }.padding(16).logSurface(22)
        VStack(alignment: .leading, spacing: 12) {
            Label("考前冲刺讲义", systemImage: "sparkles").font(.headline)
            Text(book.sources.isEmpty ? "没有上传资料，将按本题库、解析和掌握情况生成。" : "优先参考已添加资料，结合本题库的薄弱点与解析。")
                .font(.subheadline).foregroundColor(.secondary)
            if writer.busy {
                ProgressView("正在生成…")
                Button("停止生成") { writer.stop() }
            } else {
                PrepAction(icon: "sparkles", title: book.guide.isEmpty ? "生成备考资料" : "重新生成") { confirm = .generate }
                    .disabled(importing)
            }
            if let error = writer.error { Text(error).font(.footnote).foregroundColor(StudyLogStyle.wrong) }
            if !book.guide.isEmpty {
                Divider()
                if let date = book.generated {
                    Text("上次生成 · " + DateFormatter.localizedString(from: date, dateStyle: .short, timeStyle: .short))
                        .font(.caption).foregroundColor(.secondary)
                }
                Text(book.guide).lineSpacing(6)
                HStack {
                    Button("复制讲义") { UIPasteboard.general.string = book.guide }
                    Spacer()
                    Button("删除讲义") { confirm = .removeGuide }.foregroundColor(StudyLogStyle.wrong)
                }.disabled(writer.busy)
            }
        }.padding(16).logSurface(22)
    }

    private func confirmation(_ action: Confirmation) -> Alert {
        let cancel = Alert.Button.cancel(Text("取消")) { pending = nil }
        switch action {
        case .generate:
            guard let p = settings.providers.active, p.configured, let bank = store.bank(bankID) else {
                return Alert(title: Text("请先在设置中配置 AI 服务"))
            }
            let info = "将本题库的掌握统计、题目及解析节选和 \(book.sources.count) 份资料的文字节选发给 \(p.name)（\(p.endpointURL?.host ?? "")）。长资料抽取开头、中部、结尾，题目错题优先。可能大量消耗 Token，生成内容请核对。"
            return Alert(title: Text("生成冲刺讲义？"), message: Text(info), primaryButton: .default(Text("生成")) {
                let prompt = book.prompt(bank, records: store.user.records)
                writer.generate(PrepNotebook.guidePrompt, input: prompt, provider: p, effort: settings.reviewEffort) { text in
                    var updated = book
                    updated.guide = text
                    updated.generated = Date()
                    _ = save(updated)
                }
            }, secondaryButton: cancel)
        case .uploadFile:
            guard let file = pending else { return Alert(title: Text("请重新选择文件")) }
            let key = WebSearch.deepKey(settings)
            guard !key.isEmpty else {
                return Alert(title: Text("需要 DeepSeek 官方 Key"), message: Text("请在设置中选择 DeepSeek 官方 AI 服务，或在联网搜索的 DeepSeek 项填入 Key。"),
                             dismissButton: .default(Text("知道了")) { pending = nil })
            }
            return Alert(title: Text("上传至 DeepSeek OCR？"), message: Text("将上传《\(file.name)》完整文件进行文字识别，可能产生费用。原文件不在本机重复保存。"),
                         primaryButton: .default(Text("上传识别")) {
                importing = true
                pending = nil
                let current = token
                upload = file.recognize(key: key) { result in
                    if current == token { accept(result) }
                }
            }, secondaryButton: cancel)
        case .removeExam:
            return Alert(title: Text("移除倒计时和两次提醒？"), primaryButton: .destructive(Text("移除")) {
                var updated = book
                updated.exam = nil
                if save(updated) { ExamAlerts.cancel(bankID); editing = false; alertInfo = "" }
            }, secondaryButton: cancel)
        case .removeSource:
            return Alert(title: Text("删除这份资料？"), message: Text("已有讲义不会自动删除。"), primaryButton: .destructive(Text("删除")) {
                var updated = book
                updated.sources.removeAll { $0.id == sourceID }
                _ = save(updated)
            }, secondaryButton: cancel)
        case .removeGuide:
            return Alert(title: Text("删除讲义？"), primaryButton: .destructive(Text("删除")) {
                var updated = book
                updated.guide = ""
                updated.generated = nil
                _ = save(updated)
            }, secondaryButton: cancel)
        }
    }

    private func read(_ url: URL) {
        notice = ""
        importing = true
        let current = token
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { () throws -> (PrepImport, StudySource?) in
                let file = try PrepImport.read(url)
                return (file, file.local ? try file.plain() : nil)
            }
            DispatchQueue.main.async {
                guard token == current else { return }
                importing = false
                switch result {
                case .success(let (file, source)):
                    if let source { accept(.success(source)) }
                    else { pending = file; confirm = .uploadFile }
                case .failure(let error): notice = error.localizedDescription
                }
            }
        }
    }

    private func accept(_ result: Result<StudySource, Error>) {
        importing = false
        upload = nil
        switch result {
        case .success(let source):
            guard !book.sources.contains(where: { $0.text == source.text }) else { notice = "本题库已有相同内容"; return }
            var updated = book
            updated.sources.append(source)
            _ = save(updated)
        case .failure(let error): notice = error.localizedDescription
        }
    }
}
