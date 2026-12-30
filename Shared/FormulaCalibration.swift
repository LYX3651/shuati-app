import SwiftUI

/// The surrounding page supplies a reference only for calculation-enabled banks.
struct FormulaCalibration: View {
    @Environment(\.formulaRef) private var ref
    let part: FormulaPart
    let allowAI: Bool

    init(_ part: FormulaPart, allowAI: Bool = true) {
        self.part = part
        self.allowAI = allowAI
    }

    var body: some View {
        if let ref = ref {
            CalibrationControl(ref: ref, part: part, allowAI: allowAI)
                .id(ref)
                .layoutPriority(1)
        }
    }
}

private struct CalibrationControl: View {
    let ref: QRef
    let part: FormulaPart
    let allowAI: Bool
    @EnvironmentObject private var store: QuizStore
    @ObservedObject private var library = FormulaLibrary.shared
    @ObservedObject private var settings = SettingsStore.shared
    @StateObject private var runner = FormulaOrganizer()
    @State private var snapshot: Question?
    @State private var notice: String?
    @State private var noticeID = UUID()

    var body: some View {
        let applied = !library.overrides(ref, part: part).isEmpty
        let title = (applied ? "恢复" : "校准") + part.title
        HStack(spacing: 0) {
            if snapshot != nil {
                Button(action: cancel) {
                    HStack(spacing: 5) {
                        ProgressView().scaleEffect(0.7)
                        Text("取消")
                    }
                    .padding(.horizontal, 10).frame(minHeight: 36).contentShape(Rectangle())
                }
                .accessibilityLabel(Text("取消校准" + part.title))
            } else {
                Button {
                    if applied { save([:]) } else { start(nil) }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: applied ? "arrow.uturn.backward" : "wand.and.stars")
                        Text(notice ?? title)
                    }
                    .padding(.horizontal, 9).frame(minHeight: 36).contentShape(Rectangle())
                }
                .accessibilityLabel(Text(notice ?? title))
                if !applied, allowAI, let provider = settings.providers.active, provider.configured {
                    Capsule().fill(Color.accentColor.opacity(0.25)).frame(width: 1, height: 14)
                    Button { start(provider) } label: {
                        Text("AI").frame(minWidth: 38, minHeight: 36).contentShape(Rectangle())
                    }
                    .accessibilityLabel(Text("AI 校准" + part.title))
                    .accessibilityHint(Text("仅将候选公式发送到当前 AI 服务商，消耗 Token"))
                }
            }
        }
        .buttonStyle(PlainButtonStyle())
        .font(.system(size: 12, weight: .semibold))
        .lineLimit(1).minimumScaleFactor(0.82)
        .foregroundColor(.accentColor)
        .background(Capsule().fill(Color.accentColor.opacity(0.11)).padding(.vertical, 3))
        .onChange(of: runner.phase) { phase in
            guard let question = snapshot else { return }
            switch phase {
            case .preview:
                defer { cancel() }
                guard store.allowsCalculation(ref), store.question(ref) == question else {
                    show("题目已更新")
                    return
                }
                let changes = runner.changes.filter {
                    library.display($0.original, ref: ref, part: part) != $0.formatted
                }
                guard !changes.isEmpty else { show("无需校准"); return }
                save(Dictionary(uniqueKeysWithValues: changes.map { ($0.original, $0.formatted) }))
            case .failed, .done:
                cancel()
                show("校准失败")
            default: break
            }
        }
        .onDisappear(perform: cancel)
    }

    private func start(_ provider: AIProvider?) {
        guard snapshot == nil, store.allowsCalculation(ref), let q = store.question(ref) else { return }
        notice = nil
        snapshot = q
        runner.calibrate(q, part: part, using: provider)
    }

    private func cancel() {
        snapshot = nil
        runner.stop()
    }

    private func save(_ changes: [String: String]) {
        notice = nil
        do { try library.set(changes, for: ref, part: part) }
        catch { show("保存失败") }
    }

    private func show(_ text: String) {
        let id = UUID()
        noticeID = id
        notice = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            if noticeID == id { notice = nil }
        }
    }
}
