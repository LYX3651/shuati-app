import SwiftUI
import PencilKit

// The question and the notebook scroll independently. Keep the same canvas when
// resizing a split window, rotating the iPad, or expanding the writing area.
struct MathLayout<Content: View>: View {
    @ObservedObject var session: QuizSession
    let content: () -> Content
    @State private var expanded = false
    @State private var column: CGFloat?
    @State private var row: CGFloat = 0.48
    @GestureState private var drag: CGFloat = 0

    private func limit(_ size: CGFloat, total: CGFloat, side: Bool) -> CGFloat {
        let minimum: CGFloat = side ? 258 : 110
        let reserved: CGFloat = side ? 302 : 210
        return max(0, min(max(minimum, size), total - reserved))
    }

    private func grip(side: Bool, initial: CGFloat, total: CGFloat) -> some View {
        Capsule().fill(Color.secondary.opacity(0.46))
            .frame(width: side ? 4 : 46, height: side ? 52 : 4)
            .frame(width: side ? 24 : 76, height: side ? 76 : 20)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .global)
                .updating($drag) { value, state, _ in
                    state = side ? value.translation.width : value.translation.height
                }
                .onEnded { value in
                    let delta = side ? value.translation.width : value.translation.height
                    let fraction = limit(initial + delta, total: total, side: side) / max(total, 1)
                    if side { column = fraction } else { row = fraction }
                })
            .accessibilityLabel("调整题目区大小")
    }

    var body: some View {
        GeometryReader { geometry in
            let w = geometry.size.width
            let h = geometry.size.height
            let side = w >= 700 || (w >= 530 && h < 410)
            let total = side ? w : h
            let desired = side ? min(column == nil ? 540 : w, w * (column ?? 0.42)) : h * row
            let initial = limit(desired, total: total, side: side)
            let split = expanded ? 0 : limit(initial + drag, total: total, side: side)
            let left = side ? split : 0
            let top = side ? 0 : split
            ZStack(alignment: .topLeading) {
                if !expanded && (side || top > 0) {
                    ScrollView {
                        content()
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                    }
                    .id(session.index)
                    .frame(width: side ? left : w, height: side ? h : top)
                }
                NotebookView(ref: session.currentRef, question: session.teacherQuestion,
                             revealed: session.revealCurrent, expanded: $expanded, standalone: false,
                             logID: session.clock.logID(session.index))
                    .id(session.currentRef.key)
                    .frame(width: max(0, w - left), height: max(0, h - top))
                    .offset(x: left, y: top)
                if split > 0 {
                    grip(side: side, initial: initial, total: total)
                        .position(x: side ? left : w / 2, y: side ? h / 2 : top)
                }
            }
        }
    }
}

private struct NotebookView: View {
    let ref: QRef
    let question: Question
    let revealed: Bool
    @Binding var expanded: Bool
    let standalone: Bool
    let logID: String?
    @State private var draftLogID = UUID().uuidString
    @State private var selecting = false
    @EnvironmentObject private var store: QuizStore
    @Environment(\.scenePhase) private var phase
    @StateObject private var book: MathNotebook
    @State private var formulaMode = false
    @State private var confirmClear = false
    @State private var export: MathExport?

    init(ref: QRef, question: Question, revealed: Bool, expanded: Binding<Bool>, standalone: Bool, logID: String? = nil) {
        self.logID = logID
        self.ref = ref
        self.question = question
        self.revealed = revealed
        _expanded = expanded
        self.standalone = standalone
        _book = StateObject(wrappedValue: MathNotebook(MathArchive(ref, stem: question.stem)))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 3) {
                if selecting {
                    Label("魔法圈画", systemImage: "wand.and.stars")
                        .font(.headline).foregroundColor(.accentColor).padding(.leading, 9)
                    Spacer()
                    Button("取消") { selecting = false }.padding(.horizontal, 10).frame(height: 44)
                } else {
                    mode("手写", "pencil.tip", false)
                    mode("公式", "function", true)
                    Spacer(minLength: 2)
                    if !formulaMode {
                        tool("arrow.uturn.backward", "撤销") { book.canvas.undoManager?.undo() }
                        tool("arrow.uturn.forward", "重做") { book.canvas.undoManager?.redo() }
                    }
                    options
                    if !standalone {
                        tool(expanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                             expanded ? "显示题目" : "展开演算") { expanded.toggle() }
                    }
                }
            }
            .padding(.horizontal, 7).frame(height: 48)
            Divider()
            if formulaMode {
                FormulaPad(formula: $book.formula)
            } else {
                ZStack(alignment: .bottom) {
                    MathCanvas(book: book).frame(maxWidth: .infinity, maxHeight: .infinity)
                        .allowsHitTesting(!selecting)
                    if selecting {
                        MagicLasso(book: book, isActive: $selecting, formulaMode: $formulaMode) {
                            store.recordAI("ask", ref: ref, logID: logID ?? draftLogID)
                        }
                    } else {
                        MagicPins(book: book)
                        penBar.padding(.bottom, 10)
                    }
                }.clipped()
            }
            if let text = book.message {
                Button(action: { book.message = nil }) {
                    Text(text).font(.footnote).foregroundColor(.red).padding(8)
                }
            }
        }
        .background(Color(UIColor.systemBackground).opacity(0.87))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.55)))
        .shadow(color: Color(red: 0.18, green: 0.20, blue: 0.43).opacity(0.09), radius: 12, y: 5)
        .padding(.horizontal, 10).padding(.vertical, 8)
        #if DEBUG
        .onAppear {
            if Demo.name?.hasPrefix("magic") == true {
                book.canvas.drawing = Demo.magicDrawing
                selecting = true
            }
        }
        #endif
        .onChange(of: phase) { if $0 != .active { book.flush() } }
        .onDisappear { book.flush() }
        .alert(isPresented: $confirmClear) {
            Alert(title: Text("清除本题演算？"), message: Text("手写、圈画笔记、公式和历史版本将一并删除。"),
                  primaryButton: .destructive(Text("清除")) { book.clear() }, secondaryButton: .cancel())
        }
        .sheet(item: $export) { item in
            ShareSheet(url: item.url).onDisappear { item.dispose() }
        }
    }

    private func mode(_ title: String, _ icon: String, _ formula: Bool) -> some View {
        Button(action: { formulaMode = formula }) {
            HStack(spacing: 4) { Image(systemName: icon); Text(title) }
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(1).minimumScaleFactor(0.8)
                .foregroundColor(formulaMode == formula ? .white : .secondary)
                .padding(.horizontal, 9).frame(height: 34)
                .background(Capsule().fill(formulaMode == formula ? Color.accentColor : Color.clear))
                .frame(height: 44)
        }.accessibilityLabel(Text(title))
    }

    private func tool(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 16, weight: .semibold))
                .frame(minWidth: 30, idealWidth: 40, maxWidth: 40, minHeight: 44)
                .contentShape(Rectangle())
        }.accessibilityLabel(Text(label))
    }

    private var penBar: some View {
        HStack(spacing: 2) {
            ForEach(0..<MathNotebook.inks.count, id: \.self) { i in
                Button(action: { book.colorIndex = i }) {
                    let ink = Color(MathNotebook.inks[i])
                    Circle().fill(ink).frame(width: 21, height: 21)
                        .padding(3)
                        .overlay(Circle().stroke(!book.erasing && book.colorIndex == i ? ink : Color.clear, lineWidth: 2))
                        .frame(width: 36, height: 44).contentShape(Rectangle())
                }.accessibilityLabel(Text(["墨黑", "靛蓝", "朱红"][i] + "画笔"))
            }
            Divider().frame(height: 20).padding(.horizontal, 4)
            Menu {
                ForEach([CGFloat(1.5), 2.5, 5], id: \.self) { width in
                    Button(width == 1.5 ? "细笔" : (width == 5 ? "粗笔" : "标准")) { book.thickness = width }
                }
            } label: {
                Capsule().fill(Color.primary).frame(width: 20, height: book.thickness)
                    .frame(width: 40, height: 44).contentShape(Rectangle())
            }.accessibilityLabel("笔画粗细")
            tool("pencil.slash", "橡皮擦") { book.erasing.toggle() }
                .foregroundColor(book.erasing ? .accentColor : .primary)
                .background(Circle().fill(Color.accentColor.opacity(book.erasing ? 0.14 : 0)))
            tool("wand.and.stars", "魔法圈画") { selecting = true }
                .foregroundColor(.white)
                .background(Circle().fill(LinearGradient(gradient: Gradient(colors: [.accentColor, .purple]),
                                                       startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 35, height: 35))
        }
        .fixedSize(horizontal: true, vertical: false)
        .padding(.horizontal, 8).padding(.vertical, 2)
        .background(Capsule().fill(Color(UIColor.systemBackground).opacity(0.96)))
        .overlay(Capsule().stroke(Color.gray.opacity(0.16)))
        .shadow(color: Color.black.opacity(0.14), radius: 9, y: 3)
    }

    private var options: some View {
        Menu {
            Menu("纸张") {
                ForEach(PaperStyle.allCases, id: \.self) { style in
                    Button(action: { book.paper = style }) {
                        if book.paper == style { Label(style.rawValue, systemImage: "checkmark") }
                        else { Text(style.rawValue) }
                    }
                }
            }
            Toggle("仅用 Apple Pencil 书写", isOn: $book.pencilOnly)
            Button("回到纸张顶部") {
                book.canvas.setZoomScale(1, animated: false)
                book.canvas.setContentOffset(.zero, animated: true)
            }
            if !book.history.isEmpty {
                Menu("恢复历史草稿") {
                    ForEach(book.history, id: \.date) { page in
                        Button(DateFormatter.localizedString(from: page.date, dateStyle: .short, timeStyle: .medium)) {
                            book.restore(page)
                        }
                    }
                }
            }
            Button(action: share) {
                Label(revealed ? "导出 PDF（含解析）" : "导出 PDF（不含答案）", systemImage: "square.and.arrow.up")
            }
            Button(action: { confirmClear = true }) { Label("清除本题演算", systemImage: "trash") }
        } label: {
            Image(systemName: "ellipsis.circle").font(.system(size: 19, weight: .medium))
                .frame(width: 36, height: 44)
        }.accessibilityLabel("演算选项")
    }

    private func share() {
        book.flush()
        let image = store.imageURL(for: question, bankId: ref.bankId).flatMap { ImageCache.image(at: $0) }
        do {
            export = try MathExport.make(question: question, image: image, revealed: revealed,
                                         formula: book.formula, drawing: book.canvas.drawing, pins: book.pins)
        } catch { book.message = "导出失败：\(error.localizedDescription)" }
    }
}

struct MathDraftLink: View {
    @Environment(\.calculationEnabled) private var enabled
    let ref: QRef
    let question: Question
    @State private var show = false
    var body: some View {
        if enabled && MathArchive(ref, stem: question.stem).exists {
            Button(action: { show = true }) {
                Label("查看演算草稿", systemImage: "pencil.tip").padding(12)
            }
            .sheet(isPresented: $show) {
                NavigationView {
                    NotebookView(ref: ref, question: question, revealed: true, expanded: .constant(true), standalone: true)
                        .navigationBarTitle("演算草稿", displayMode: .inline)
                        .navigationBarItems(trailing: Button("完成") { show = false })
                }.navigationViewStyle(StackNavigationViewStyle())
            }
        }
    }
}
